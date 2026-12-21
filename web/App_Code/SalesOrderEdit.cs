using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Security.Cryptography;
using System.Text;

// Editing an existing sales order (edit_sales_order.aspx): header fields (payment type, order type, notes) and the lines
// (quantity, size, UOM, price, discount of existing lines; lines can be added and removed, but at least one must remain).
//  - Allowed in Draft, New, On Hold, Approved and Processed orders that have no invoice, no reservation and no production entry.
//  - Final quantity, line amounts and order totals are recalculated here; the client preview is never trusted.
//  - Tax rates of an existing line are kept as saved (sio_item_tax / sio_item_cess); only lines the user changed are rewritten.
//    A new line takes its tax, price class and sales unit from the item master, like new_sales_order.aspx.
//  - After saving, the order status is recalculated (SalesOrderStatus.TryUpdateSalesOrderStatus).

public class SalesOrderEditLine
{
    // sioId > 0: an existing line. sioId <= 0: a new line for item itbsId. Existing lines that are not submitted are removed.
    public int sioId;
    public int itbsId;
    public decimal qty;
    public decimal length;
    public decimal width;
    // The width in metres as typed (Item Specification width is always metres). null when the client only sends width (in the UOM's linear unit).
    public decimal? widthM;
    // Length typed as Feet + Inch (both null = typed as one number). When set, length is recalculated from them on the server.
    public decimal? lenFeet;
    public decimal? lenInch;
    public int tumIdCust;
    public decimal price;
    // The price as the user entered it: per Price UOM, tax-inclusive (1) or tax-exclusive (0). When priceUomId > 0 the server derives
    // the line price from these; price (the stored sio_price form) is only used by clients that do not send them.
    public decimal priceEntered;
    public int priceUomId;
    public int priceTaxInclusive;
    public decimal discountRate;
    // Optional item remark. null leaves the saved remark as it is; an empty text clears it.
    public string note;
    // Optional Print Name of this line. null leaves the saved one as it is; an empty text goes back to the item master's Print Name.
    public string printName;
}

// The price of a saved line as it was entered. Lines saved before the entry was kept (the columns are NULL) show sio_price
// in the line's UOM, with the branch's tax mode.
public sealed class EditPriceEntry
{
    public decimal Entered;
    public int UomId;
    public int Inclusive;
    public bool Stored;
}

public class SalesOrderEditRequest
{
    public int smoId;
    public string token;
    public int paymentType;
    public int orderType;
    public string note;
    // Manual round off of the order (may be negative; added to smo_netamount). null keeps the saved round off.
    public decimal? roundOff;
    public List<SalesOrderEditLine> lines = new List<SalesOrderEditLine>();
}

public class SalesOrderEditResult
{
    public bool ok;
    public string message = "";
}

public sealed class SalesOrderEditItem
{
    public int itbsId;
    public string code;
    public string name;
    public string printName;
    public decimal stock;
    public decimal tax;
    public decimal cess;
    public int uomId;
    public decimal price;
    public string specType;
    public string specValue;
}

public sealed class EditUom
{
    public int TypeId;
    public decimal Factor;
    // Factor of the default UOM of the category (metre for Length, square metre for Area); 0 when none is configured.
    public decimal BaseFactor;
    public string TypeName;
    public string Name;
}

public sealed class EditLineBase
{
    public int TumCust;
    public decimal Qty, Length, Width;
    // Width in metres (the stored sio_width_m, else derived from Width); 0 when the UOM takes no width.
    public decimal WidthM;
    // Feet + Inch the length was typed in; null when it was typed as one number.
    public decimal? Feet, Inch;
}

public static class SalesOrderEdit
{
    public const int MaxNoteLength = 500;
    const decimal Tolerance = 0.00005m;

    sealed class EditException : Exception
    {
        public EditException(string message) : base(message) { }
    }

    static DataTable Sel(mySqlConnection db, bool tx, string sql, params MySqlParameter[] ps)
    {
        return tx ? db.SelectQueryForTransaction(sql, ps) : db.SelectQuery(sql, ps);
    }

    static string Scalar(mySqlConnection db, bool tx, string sql, params MySqlParameter[] ps)
    {
        return Convert.ToString(tx ? db.SelectScalarForTransaction(sql, ps) : db.SelectScalar(sql, ps));
    }

    // TINYINT(1) columns come back from the driver as Boolean, whose text ("True") is not a number
    static int I(object o) { int v; if (o is bool) return (bool)o ? 1 : 0; return o == null || o == DBNull.Value || !int.TryParse(Convert.ToString(o), out v) ? 0 : v; }
    static decimal D(object o) { decimal v; return o == null || o == DBNull.Value || !decimal.TryParse(Convert.ToString(o), out v) ? 0m : v; }
    static bool Same(decimal a, decimal b) { return Math.Abs(a - b) <= Tolerance; }
    static decimal Rnd(decimal v, int acc) { return Math.Round(v, acc, MidpointRounding.AwayFromZero); }

    // The tax mode an order was saved with (branch_tax_method / branch_tax_inclusive). The branch's current setting only fills in for orders without it,
    // so changing the branch later does not change how the saved prices are read (invoicing reads the same saved values).
    public static int OrderFlag(DataRow order, string column, int branchValue)
    {
        return order.Table.Columns.Contains(column) && order[column] != DBNull.Value ? I(order[column]) : branchValue;
    }

    // sio_finalqty is always in the item's sales UOM; the UOM saved on the line is only a fallback when the item has none (older lines could hold the customer's UOM).
    public static int SalesUomOf(int storedUom, int itemSalesUom)
    {
        return itemSalesUom > 0 ? itemSalesUom : storedUom;
    }

    public static bool IsEditableStatus(int status)
    {
        return SalesOrderStatus.IsUnapproved(status) || status == SalesOrderStatus.OnHold
            || status == SalesOrderStatus.Approved || status == SalesOrderStatus.Processed;
    }

    public static Dictionary<int, EditUom> LoadUoms(mySqlConnection db, bool tx)
    {
        var uoms = new Dictionary<int, EditUom>();
        foreach (DataRow r in Sel(db, tx, "select u.tum_id,u.tum_name,u.tum_type_id,u.tum_convertion_fac,t.tumt_name,d.tum_convertion_fac as def_fac from tbl_item_uom u "
            + "left join tbl_item_uom_type t on t.tumt_id=u.tum_type_id left join tbl_item_uom d on d.tum_id=t.tum_id").Rows)
            uoms[I(r["tum_id"])] = new EditUom { TypeId = I(r["tum_type_id"]), Factor = D(r["tum_convertion_fac"]), BaseFactor = D(r["def_fac"]), TypeName = Convert.ToString(r["tumt_name"]), Name = Convert.ToString(r["tum_name"]) };
        return uoms;
    }

    public const decimal InchInMetres = 0.0254m;

    // The length typed as Feet + Inch, in the linear unit of the line's UOM: (feet x 12 + inch) x 0.0254 m divided by the metres in one unit
    // (a Length UOM is that many metres per unit, an Area UOM its square root). Returns an error text, or null when the length was calculated.
    public static string FeetInchLength(decimal? feet, decimal? inch, EditUom cust, out decimal length)
    {
        length = 0m;
        decimal ft = feet ?? 0m, inc = inch ?? 0m;
        if (!NeedsLength(cust)) return "Feet + Inch can only be used with a Length or Area unit of measure.";
        if (ft < 0 || inc < 0) return "Feet and inches cannot be negative.";
        if (inc >= 12m) return "Inches must be less than 12.";
        if (ft + inc <= 0m) return "Enter the length in feet and inches.";
        if (cust.Factor <= 0 || cust.BaseFactor <= 0) return "No default unit of measure is configured for the length of the selected unit.";
        decimal ratio = cust.Factor / cust.BaseFactor;
        decimal metresPerUnit = NeedsWidth(cust) ? WidthMeters.UnitMetres(cust) : ratio;
        if (metresPerUnit <= 0m) return "No default unit of measure is configured for the length of the selected unit.";
        length = Math.Round((ft * 12m + inc) * InchInMetres / metresPerUnit, 6, MidpointRounding.AwayFromZero);
        return length > 0m ? null : "Enter the length in feet and inches.";
    }

    public static bool NeedsLength(EditUom u)
    {
        return u != null && (string.Equals(u.TypeName, "Length", StringComparison.OrdinalIgnoreCase) || string.Equals(u.TypeName, "Area", StringComparison.OrdinalIgnoreCase));
    }

    static bool NeedsWidth(EditUom u)
    {
        return u != null && string.Equals(u.TypeName, "Area", StringComparison.OrdinalIgnoreCase);
    }

    // The customer-entered values of a saved line, as the edit form shows them. Lines saved without a customer UOM fall back to
    // the line's own UOM. Dimensions the UOM does not use are zero, so the form and the server compare like with like.
    public static EditLineBase BaseOf(DataRow r, DataTable cols, Dictionary<int, EditUom> uoms)
    {
        var b = new EditLineBase();
        int tum = I(r["tum_id"]);
        decimal piece = cols.Columns.Contains("sio_no_piece") ? D(r["sio_no_piece"]) : 0m;
        int cust = cols.Columns.Contains("tum_id_cust") ? I(r["tum_id_cust"]) : 0;
        EditUom u;
        if (cust > 0)
        {
            b.TumCust = cust;
            b.Qty = piece;
            b.Length = cols.Columns.Contains("sio_length_cust_fraction") ? D(r["sio_length_cust_fraction"]) : 0m;
            b.Width = cols.Columns.Contains("sio_width_cust_fraction") ? D(r["sio_width_cust_fraction"]) : 0m;
        }
        else
        {
            b.TumCust = tum;
            uoms.TryGetValue(tum, out u);
            b.Length = cols.Columns.Contains("sio_length") ? D(r["sio_length"]) : 0m;
            b.Width = cols.Columns.Contains("sio_width") ? D(r["sio_width"]) : 0m;
            b.Qty = piece > 0 ? piece : (NeedsLength(u) ? 0m : D(r["sio_finalqty"]));
        }
        uoms.TryGetValue(b.TumCust, out u);
        if (!NeedsLength(u)) b.Length = 0m;
        if (!NeedsWidth(u)) b.Width = 0m;
        if (b.Width > 0m)
        {
            decimal stored = cols.Columns.Contains("sio_width_m") ? D(r["sio_width_m"]) : 0m;
            b.WidthM = stored > 0m ? stored : WidthMeters.FromUnit(b.Width, u);
        }
        if (NeedsLength(u) && cols.Columns.Contains("sio_len_feet") && cols.Columns.Contains("sio_len_inch")
            && (r["sio_len_feet"] != DBNull.Value || r["sio_len_inch"] != DBNull.Value))
        {
            b.Feet = D(r["sio_len_feet"]);
            b.Inch = D(r["sio_len_inch"]);
        }
        return b;
    }

    public static EditPriceEntry PriceEntryOf(DataRow r, DataTable cols, int taxMethod, int branchInclusive)
    {
        if (cols.Columns.Contains("sio_price_entered") && cols.Columns.Contains("sio_price_tum_id") && cols.Columns.Contains("sio_price_tax_inclusive")
            && r["sio_price_entered"] != DBNull.Value && r["sio_price_tum_id"] != DBNull.Value && r["sio_price_tax_inclusive"] != DBNull.Value)
            return new EditPriceEntry { Entered = D(r["sio_price_entered"]), UomId = I(r["sio_price_tum_id"]), Inclusive = I(r["sio_price_tax_inclusive"]) == 1 ? 1 : 0, Stored = true };
        return new EditPriceEntry { Entered = D(r["sio_price"]), UomId = I(r["tum_id"]), Inclusive = taxMethod != 0 && branchInclusive == 1 ? 1 : 0, Stored = false };
    }

    // The line price (sio_price form) from the entered price, its UOM and tax mode; throws EditException when they are invalid.
    static decimal PriceFromEntry(SalesOrderEditLine s, string name, Dictionary<int, EditUom> uoms, EditUom sales, decimal rate, decimal cess, int taxMethod, int branchInclusive)
    {
        EditUom pu;
        if (s.priceUomId <= 0 || !uoms.TryGetValue(s.priceUomId, out pu))
            throw new EditException(name + ": select a valid price unit of measure.");
        if (s.priceTaxInclusive != 0 && s.priceTaxInclusive != 1)
            throw new EditException(name + ": select whether the price includes tax.");
        decimal excl;
        string err = SalesOrderPrice.ToSalesExclusive(s.priceEntered, s.priceTaxInclusive == 1, rate, cess, pu.Factor, pu.TypeId, sales.Factor, sales.TypeId, out excl);
        if (err != null)
            throw new EditException(name + ": " + err);
        return SalesOrderPrice.BranchPrice(excl, taxMethod, branchInclusive, rate, cess);
    }

    // Returns an error text, or null when the final quantity (in the line's UOM) was calculated.
    public static string CalcFinal(Dictionary<int, EditUom> uoms, int custUom, int targetUom, decimal qty, decimal len, decimal wid, out decimal final)
    {
        return CalcFinal(uoms, custUom, targetUom, qty, len, wid, 0m, out final);
    }

    // An Area line is length (metres) x width (metres) x quantity, the length converted with the linear unit of the UOM (feet x 0.305, inch x 0.0254).
    // widM is the width in metres; when it is 0 it is derived from wid (the width in the UOM's unit).
    public static string CalcFinal(Dictionary<int, EditUom> uoms, int custUom, int targetUom, decimal qty, decimal len, decimal wid, decimal widM, out decimal final)
    {
        final = 0m;
        EditUom c, t;
        if (!uoms.TryGetValue(custUom, out c) || c.Factor <= 0) return "Select a valid unit of measure.";
        if (!uoms.TryGetValue(targetUom, out t) || t.Factor <= 0) return "The unit of measure of the line is invalid.";
        if (c.TypeId != t.TypeId) return "The selected unit of measure cannot be converted to the unit of the line.";
        decimal mult = qty > 0 ? qty : 1m, bas;
        if (!NeedsLength(c))
        {
            if (qty <= 0) return "Enter a valid quantity.";
            bas = qty;
        }
        else
        {
            if (len <= 0) return "Length is required.";
            if (NeedsWidth(c) && wid <= 0 && widM <= 0) return "Width is required.";
            decimal k = NeedsWidth(c) ? WidthMeters.UnitMetres(c) : 0m;
            if (k > 0m)
            {
                decimal metres = widM > 0m ? widM : WidthMeters.FromUnit(wid, c);
                final = Math.Round(len * k * metres * mult * c.BaseFactor / t.Factor, 4, MidpointRounding.AwayFromZero);
                return final > 0 ? null : "The final quantity must be greater than zero.";
            }
            bas = NeedsWidth(c) ? len * wid * mult : len * mult;
        }
        final = Math.Round(bas * c.Factor / t.Factor, 4, MidpointRounding.AwayFromZero);
        return final > 0 ? null : "The final quantity must be greater than zero.";
    }

    // Length/width in the linear unit of the line's UOM (an Area UOM's linear unit: SQMT 1 m, SQFT 0.305 m, SQINCH 0.0254 m), shared by the new order, the edit page and the mobile sync.
    public static decimal? ToSalesLinear(decimal value, EditUom cust, EditUom sales, bool isWidth)
    {
        if (value <= 0 || cust == null || sales == null) return null;
        bool length = string.Equals(sales.TypeName, "Length", StringComparison.OrdinalIgnoreCase);
        bool area = string.Equals(sales.TypeName, "Area", StringComparison.OrdinalIgnoreCase);
        if (!length && !area) return null;
        if (length && isWidth) return null;
        decimal ratio = cust.Factor / sales.Factor;
        decimal linear = ratio;
        if (area)
        {
            decimal kc = WidthMeters.UnitMetres(cust), ks = WidthMeters.UnitMetres(sales);
            linear = kc > 0m && ks > 0m ? kc / ks : (decimal)Math.Sqrt((double)ratio);
        }
        return Math.Round(value * linear, 4, MidpointRounding.AwayFromZero);
    }

    // Why the order cannot be edited ("" when it can).
    public static string EditBlock(mySqlConnection db, bool tx, int smoId, int status, string invoiceNo)
    {
        if (!IsEditableStatus(status))
            return "A sales order that is " + (SalesOrderStatus.Name(status) == "" ? "in this status" : SalesOrderStatus.Name(status)) + " cannot be edited.";
        var o = new MySqlParameter("@o", smoId);
        if (Scalar(db, tx, "select count(*) from tbl_sales_master where sm_refid=@o and sm_is_inter_stock_transfer_invoice=0", o) != "0")
            return "This sales order already has an invoice and can no longer be edited.";
        if (Scalar(db, tx, "select count(*) from tbl_item_batchstock_reserve r inner join tbl_sales_items_order sio on sio.sio_id=r.sio_id "
            + "where sio.smo_id=@o2 and r.itbsr_qty>0", new MySqlParameter("@o2", smoId)) != "0")
            return "Stock is reserved for this sales order. Release the reservations to edit it.";
        string docNo = ProductionService.DocNoFor(smoId, invoiceNo);
        if (Scalar(db, tx, "select count(*) from tbl_item_pro_master where itpm_doc_no=@d1 or itpm_doc_no=@d2",
            new MySqlParameter("@d1", docNo), new MySqlParameter("@d2", "SO-" + smoId)) != "0")
            return "A production entry exists for this sales order, so it can no longer be edited.";
        return "";
    }

    // Items that can be added to the order: available items of the order's warehouse (in stock unless zero-stock orders are allowed).
    public static List<SalesOrderEditItem> SearchItems(int staffId, string staffType, int smoId, string term)
    {
        var list = new List<SalesOrderEditItem>();
        if (staffType == "2" || smoId <= 0)
            return list;
        var db = new mySqlConnection();
        DataTable o = db.SelectQuery("select smo.* from tbl_sales_master_order smo "
            + "where smo.smo_id=@o and smo.branch_id in (select branch_id from tbl_user_branches where user_id=@u)",
            new MySqlParameter[] { new MySqlParameter("@o", smoId), new MySqlParameter("@u", staffId) });
        if (o.Rows.Count == 0)
            return list;
        if (EditBlock(db, false, smoId, I(o.Rows[0]["smo_delivery_status"]), Convert.ToString(o.Rows[0]["smo_invoice_no"])) != "")
            return list;
        int allowZero = I(db.SelectScalar("select ss_allow_zero_stock_order from tbl_system_settings"));
        int priceClass = PriceClass(db, false, o.Rows[0]);
        string like = "%" + (term ?? "").Trim().Replace("\\", "\\\\").Replace("%", "\\%").Replace("_", "\\_") + "%";
        DataTable dt = db.SelectQuery("        select tis.itbs_id,tis.itm_code,tis.itm_name,im.itsv_printing_name,tis.itbs_stock,tis.itm_mrp,tp.tp_tax_percentage,        tp.tp_cess,im.itsv_uom_sales,spw.itst_name,spw.itsv_name,"
            + "(select tip_price from tbl_item_pricelist tip where tip.tpm_id=@tpm and tip.itbs_id=tis.itbs_id limit 1) as classPrice "
            + "from tbl_itembranch_stock tis inner join tbl_tax_profile tp on tp.tp_tax_code=tis.tp_tax_code inner join tbl_item_master im on im.itm_id=tis.itm_id "
                    + "left join tbl_item_master_spe_values spw on im.itsv_spec_width=spw.itsv_id "
            + "where (tis.itm_name like @t or tis.itm_code like @t) and tis.branch_id=@b and tis.itbs_available=1 and tis.itm_code not in ('1234567891234')"
            + (allowZero == 0 ? " and tis.itbs_stock>0" : "") + " order by tis.itm_name limit 20",
            new MySqlParameter[] { new MySqlParameter("@tpm", priceClass), new MySqlParameter("@t", like), new MySqlParameter("@b", I(o.Rows[0]["branch_id"])) });
        foreach (DataRow r in dt.Rows)
            list.Add(new SalesOrderEditItem
            {
                itbsId = I(r["itbs_id"]), code = Convert.ToString(r["itm_code"]), name = Convert.ToString(r["itm_name"]),
                                printName = Convert.ToString(r["itsv_printing_name"]).Trim(),
                stock = D(r["itbs_stock"]), tax = D(r["tp_tax_percentage"]), cess = D(r["tp_cess"]), uomId = I(r["itsv_uom_sales"]),
                price = r["classPrice"] != DBNull.Value ? D(r["classPrice"]) : D(r["itm_mrp"]),
                specType = Convert.ToString(r["itst_name"]), specValue = Convert.ToString(r["itsv_name"])
            });
        return list;
    }

    // Price class of the order (saved with the order, otherwise the customer's current class).
    static int PriceClass(mySqlConnection db, bool tx, DataRow m)
    {
        int pc = m.Table.Columns.Contains("smo_price_class") ? I(m["smo_price_class"]) : 0;
        return pc > 0 ? pc : I(Scalar(db, tx, "select cust_type from tbl_customer where cust_id=@c", new MySqlParameter("@c", I(m["cust_id"]))));
    }

    // Fingerprint of everything the edit can change; a stale form is rejected instead of overwriting someone else's change.
    public static string Token(mySqlConnection db, bool tx, int smoId)
    {
        DataTable m = Sel(db, tx, "select * from tbl_sales_master_order where smo_id=@o", new MySqlParameter("@o", smoId));
        DataTable l = Sel(db, tx, "select * from tbl_sales_items_order where smo_id=@o order by sio_id", new MySqlParameter("@o", smoId));
        var sb = new StringBuilder();
        if (m.Rows.Count > 0)
            foreach (string c in new[] { "smo_delivery_status", "smo_netamount", "smo_roundoff", "smo_specialnote", "smo_payment_type", "smo_order_type" })
                if (m.Columns.Contains(c)) sb.Append(c).Append('=').Append(Convert.ToString(m.Rows[0][c])).Append('|');
        foreach (DataRow r in l.Rows)
            foreach (string c in new[] { "sio_id", "sio_finalqty", "sio_price", "sio_price_entered", "sio_price_tum_id", "sio_price_tax_inclusive", "sio_discount_rate", "sio_no_piece", "tum_id_cust", "sio_length_cust_fraction", "sio_width_cust_fraction", "sio_width_m", "sio_len_feet", "sio_len_inch", "sio_item_note", "sio_print_name" })
                if (l.Columns.Contains(c)) sb.Append(c).Append('=').Append(Convert.ToString(r[c])).Append('|');
        using (var sha = SHA1.Create())
            return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(sb.ToString()))).Replace("-", "");
    }

    sealed class SetList
    {
        readonly DataTable cols;
        public readonly List<string> Sets = new List<string>();
        public readonly List<MySqlParameter> Params = new List<MySqlParameter>();
        public SetList(DataTable cols) { this.cols = cols; }

        // Columns that do not exist in this database are skipped.
        public void Add(string col, object value)
        {
            if (!cols.Columns.Contains(col)) return;
            Sets.Add(col + "=@p" + Params.Count);
            Params.Add(new MySqlParameter("@p" + Params.Count, value ?? DBNull.Value));
        }
    }

    // A dimension the line no longer uses: stays NULL when it was NULL, otherwise 0.
    static object Unset(DataRow r, DataTable cols, string col)
    {
        return cols.Columns.Contains(col) && r[col] == DBNull.Value ? (object)DBNull.Value : 0m;
    }

    static string Norm(object o)
    {
        string s = Convert.ToString(o).Trim();
        return s == "" ? "0" : s;
    }

    public static SalesOrderEditResult Save(int staffId, string staffType, SalesOrderEditRequest req)
    {
        var result = new SalesOrderEditResult();
        var db = new mySqlConnection();
        bool started = false;
        try
        {
            if (req == null || req.smoId <= 0 || req.lines == null)
                throw new EditException("Invalid request.");
            if (staffType == "2")
                throw new EditException("You do not have permission to edit this sales order.");
            if (req.paymentType < 0 || req.paymentType > 3 || req.orderType < 0 || req.orderType > 3)
                throw new EditException("Invalid payment type or order type.");
            string note = req.note ?? "";
            if (req.roundOff.HasValue && (Math.Abs(req.roundOff.Value) > InvoiceRoundOff.Max || Math.Round(req.roundOff.Value, 2, MidpointRounding.AwayFromZero) != req.roundOff.Value))
                throw new EditException("Enter a valid round off (up to 2 decimal places).");

            db.BeginTransaction();
            started = true;
            var o = new MySqlParameter("@o", req.smoId);

            DataTable mt = db.SelectQueryForTransaction("select * from tbl_sales_master_order where smo_id=@o "
                + "and branch_id in (select branch_id from tbl_user_branches where user_id=@u) for update",
                new MySqlParameter[] { o, new MySqlParameter("@u", staffId) });
            if (mt.Rows.Count == 0)
                throw new EditException("The sales order was not found.");
            DataRow m = mt.Rows[0];

            string block = EditBlock(db, true, req.smoId, I(m["smo_delivery_status"]), Convert.ToString(m["smo_invoice_no"]));
            if (block != "")
                throw new EditException(block);
            if (Token(db, true, req.smoId) != (req.token ?? ""))
                throw new EditException("This sales order was changed by someone else. Reload the page and try again.");

            DataTable lines = db.SelectQueryForTransaction("select * from tbl_sales_items_order where smo_id=@o order by row_no,sio_id for update",
                new MySqlParameter[] { new MySqlParameter("@o", req.smoId) });
            var submitted = new Dictionary<int, SalesOrderEditLine>();
            var added = new List<SalesOrderEditLine>();
            foreach (SalesOrderEditLine sl in req.lines)
            {
                if (sl == null)
                    throw new EditException("Invalid order lines.");
                if (sl.sioId > 0)
                {
                    if (submitted.ContainsKey(sl.sioId))
                        throw new EditException("Invalid order lines.");
                    submitted[sl.sioId] = sl;
                }
                else
                {
                    if (sl.itbsId <= 0)
                        throw new EditException("Each new item needs a valid item selection.");
                    added.Add(sl);
                }
            }
            if (submitted.Count + added.Count == 0)
                throw new EditException("A sales order must have at least one item.");
            foreach (int id in submitted.Keys)
                if (lines.Select("sio_id=" + id).Length == 0)
                    throw new EditException("The order lines have changed. Reload the page and try again.");

            int acc = I(db.SelectScalarForTransaction("select ss_decimal_accuracy from tbl_system_settings"));
            if (acc <= 0) acc = 2;
            int allowZero = I(db.SelectScalarForTransaction("select ss_allow_zero_stock_order from tbl_system_settings"));
            DataTable br = db.SelectQueryForTransaction("select branch_tax_method,branch_tax_inclusive,branch_state_id from tbl_branch where branch_id=@b",
                new MySqlParameter[] { new MySqlParameter("@b", I(m["branch_id"])) });
            int taxMethod = OrderFlag(m, "branch_tax_method", br.Rows.Count > 0 ? I(br.Rows[0]["branch_tax_method"]) : 0);
            int inclusive = OrderFlag(m, "branch_tax_inclusive", br.Rows.Count > 0 ? I(br.Rows[0]["branch_tax_inclusive"]) : 0);
            Dictionary<int, EditUom> uoms = LoadUoms(db, true);

            decimal sTotal = 0, sDisc = 0, sNet = 0, sTaxable = 0, sTax = 0;
            bool anyLineChanged = false;
            var lineUpdates = new List<KeyValuePair<int, SetList>>();
            var noteUpdates = new Dictionary<int, string>();
            var printUpdates = new Dictionary<int, string>();
            var removed = new List<int>();

            foreach (DataRow r in lines.Rows)
            {
                int sioId = I(r["sio_id"]);
                SalesOrderEditLine s;
                if (!submitted.TryGetValue(sioId, out s))
                {
                    removed.Add(sioId);
                    anyLineChanged = true;
                    continue;
                }
                if (s.note != null && lines.Columns.Contains("sio_item_note"))
                {
                    string newNote = ItemRemark.Clean(s.note);
                    if (ItemRemark.TooLong(newNote))
                        throw new EditException("A remark can have at most " + ItemRemark.MaxLength + " characters.");
                    if (newNote != ItemRemark.Clean(Convert.ToString(r["sio_item_note"])))
                        noteUpdates[sioId] = newNote;
                }
                if (s.printName != null && lines.Columns.Contains("sio_print_name"))
                {
                    string typed = PrintName.Clean(s.printName);
                    if (PrintName.TooLong(typed))
                        throw new EditException("A Print Name can have at most " + PrintName.MaxLength + " characters.");
                    string master = Scalar(db, true, "select itsv_printing_name from tbl_item_master where itm_id=@pm", new MySqlParameter("@pm", I(r["itm_id"])));
                    string newPrint = PrintName.Stored(typed, master);
                    if (newPrint != PrintName.Clean(Convert.ToString(r["sio_print_name"])))
                        printUpdates[sioId] = newPrint;
                }
                string name = Convert.ToString(r["itm_name"]);
                int target = SalesUomOf(I(r["tum_id"]), I(Scalar(db, true, "select itsv_uom_sales from tbl_item_master where itm_id=@im", new MySqlParameter("@im", I(r["itm_id"])))));
                // Same correction as the edit page applies on load, so a line is only seen as changed when the user changed it.
                if (target != I(r["tum_id"])) r["tum_id"] = target;

                decimal total = D(r["sio_total"]), disc = D(r["sio_discount_amount"]), tax = D(r["sio_tax_amount"]), net = D(r["sio_net_amount"]);
                decimal taxable = lines.Columns.Contains("sio_tax_excluded_total") ? D(r["sio_tax_excluded_total"]) : net - tax;

                EditLineBase b = BaseOf(r, lines, uoms);
                EditUom cu;
                uoms.TryGetValue(s.tumIdCust, out cu);
                decimal qty = s.qty, len = NeedsLength(cu) ? s.length : 0m, wid = NeedsWidth(cu) ? s.width : 0m;
                // Width in metres: as typed, else derived from the width in the UOM's unit (clients that only send that)
                decimal widM = NeedsWidth(cu) ? (WidthMeters.ForLine(s.widthM, wid, cu) ?? 0m) : 0m;
                decimal? feet = null, inch = null;
                if (s.lenFeet.HasValue || s.lenInch.HasValue)
                {
                    string ferr = FeetInchLength(s.lenFeet, s.lenInch, cu, out len);
                    if (ferr != null)
                        throw new EditException(name + ": " + ferr);
                    feet = s.lenFeet ?? 0m;
                    inch = s.lenInch ?? 0m;
                }
                EditPriceEntry pe = PriceEntryOf(r, lines, taxMethod, inclusive);
                bool useEntry = s.priceUomId > 0;
                bool priceChanged = useEntry
                    ? !Same(s.priceEntered, pe.Entered) || s.priceUomId != pe.UomId || s.priceTaxInclusive != pe.Inclusive
                    : !Same(s.price, D(r["sio_price"]));
                // A client that sends the width in metres is compared in metres (what the user sees and typed); an older one in the UOM's unit.
                bool widthChanged = s.widthM.HasValue ? !Same(widM, b.WidthM) : !Same(wid, b.Width);
                bool changed = s.tumIdCust != b.TumCust || !Same(qty, b.Qty) || !Same(len, b.Length) || widthChanged
                    || feet.HasValue != b.Feet.HasValue || !Same(feet ?? 0m, b.Feet ?? 0m) || !Same(inch ?? 0m, b.Inch ?? 0m)
                    || priceChanged || !Same(s.discountRate, D(r["sio_discount_rate"]));

                if (changed)
                {
                    anyLineChanged = true;
                    if (!useEntry && s.price < 0)
                        throw new EditException(name + ": enter a valid price.");
                    if (s.discountRate < 0 || s.discountRate > 100)
                        throw new EditException(name + ": discount must be between 0 and 100.");
                    decimal final;
                    string err = CalcFinal(uoms, s.tumIdCust, target, qty, len, wid, widM, out final);
                    if (err != null)
                        throw new EditException(name + ": " + err);

                    decimal oldFinal = D(r["sio_finalqty"]);
                    if (final > oldFinal && !Same(final, oldFinal) && allowZero == 0)
                    {
                        string stock = Scalar(db, true, "select itbs_stock from tbl_itembranch_stock where itbs_id=@i", new MySqlParameter("@i", I(r["itbs_id"])));
                        decimal avail;
                        if (!decimal.TryParse(stock, out avail)) avail = 0m;
                        if (final > avail)
                            throw new EditException("Insufficient stock for " + name + ".");
                    }

                    decimal rate = D(r["sio_item_tax"]);
                    decimal cess = lines.Columns.Contains("sio_item_cess") ? D(r["sio_item_cess"]) : 0m;
                    if (taxMethod == 0) { rate = 0; cess = 0; }
                    EditUom sales = uoms[target];
                    // A line whose entry was kept is always recalculated from it (so its price stays exact); an older line keeps its saved price unless the user changed it.
                    bool fromEntry = useEntry && (priceChanged || pe.Stored);
                    decimal linePrice = fromEntry ? PriceFromEntry(s, name, uoms, sales, rate, cess, taxMethod, inclusive)
                        : (priceChanged ? s.price : D(r["sio_price"]));
                    decimal basePrice = linePrice;
                    if (taxMethod != 0 && inclusive == 1)
                    {
                        if (cess > 0) basePrice = 10000m * linePrice / (10000m + 100m * rate + rate * cess);
                        else basePrice = linePrice / (rate / 100m + 1m);
                    }
                    decimal real = basePrice * final;
                    decimal discAmt = real * s.discountRate / 100m;
                    decimal netBase = real - discAmt;
                    decimal taxAmt = netBase * rate / 100m;
                    taxAmt = taxAmt + taxAmt * cess / 100m;
                    decimal netAmt = netBase + taxAmt;

                    total = Rnd(real, acc);
                    disc = Rnd(discAmt, acc);
                    tax = Rnd(taxAmt, acc);
                    net = Rnd(netAmt, acc);
                    taxable = net - tax;

                    var set = new SetList(lines);
                    set.Add("sio_no_piece", qty);
                    set.Add("tum_id", target);
                    set.Add("sio_length", ToSalesLinear(len, cu, sales, false) ?? Unset(r, lines, "sio_length"));
                    set.Add("sio_width", ToSalesLinear(wid, cu, sales, true) ?? Unset(r, lines, "sio_width"));
                    set.Add("tum_id_cust", s.tumIdCust);
                    set.Add("sio_length_cust_fraction", len > 0 ? (object)len : DBNull.Value);
                    set.Add("sio_width_cust_fraction", wid > 0 ? (object)wid : DBNull.Value);
                    set.Add("sio_width_m", widM > 0m ? (object)widM : DBNull.Value);
                    set.Add("sio_len_feet", feet.HasValue ? (object)feet.Value : DBNull.Value);
                    set.Add("sio_len_inch", inch.HasValue ? (object)inch.Value : DBNull.Value);
                    set.Add("sio_finalqty", final);
                    set.Add("sio_price", Rnd(linePrice, acc));
                    if (fromEntry)
                    {
                        set.Add("sio_price_entered", SalesOrderPrice.Entered(s.priceEntered));
                        set.Add("sio_price_tum_id", s.priceUomId);
                        set.Add("sio_price_tax_inclusive", s.priceTaxInclusive);
                    }
                    set.Add("sio_discount_rate", s.discountRate);
                    set.Add("sio_total", total);
                    set.Add("sio_discount_amount", disc);
                    set.Add("sio_tax_amount", tax);
                    set.Add("sio_net_amount", net);
                    set.Add("sio_tax_excluded_total", taxable);
                    lineUpdates.Add(new KeyValuePair<int, SetList>(sioId, set));
                }

                sTotal += total; sDisc += disc; sTax += tax; sNet += net; sTaxable += taxable;
            }

            var inserts = new List<Dictionary<string, object>>();
            DataRow template = lines.Rows.Count > 0 ? lines.Rows[0] : null;
            if (added.Count > 0)
            {
                anyLineChanged = true;
                DataTable cust = db.SelectQueryForTransaction("select cust_state from tbl_customer where cust_id=@c", new MySqlParameter[] { new MySqlParameter("@c", I(m["cust_id"])) });
                bool sameState = br.Rows.Count > 0 && cust.Rows.Count > 0 && Convert.ToString(br.Rows[0]["branch_state_id"]) == Convert.ToString(cust.Rows[0]["cust_state"]);
                int priceClass = PriceClass(db, true, m);
                int nextRow = 0;
                foreach (DataRow lr in lines.Rows)
                    nextRow = Math.Max(nextRow, I(lr["row_no"]) + 1);
                if (lines.Rows.Count == 0)
                    throw new EditException("The order lines have changed. Reload the page and try again.");

                var addedByItem = new Dictionary<int, decimal>();
                foreach (SalesOrderEditLine s in added)
                {
                    DataTable it = db.SelectQueryForTransaction("select tis.itbs_id,tis.itm_id,tis.itm_name,tis.itbs_stock,tis.itm_commision,tp.tp_tax_percentage,tp.tp_cess,im.itm_type,im.itsv_uom_sales,im.itsv_printing_name,"
                        + "(select tip_price from tbl_item_pricelist tip where tip.tpm_id=@tpm and tip.itbs_id=tis.itbs_id limit 1) as classPrice "
                        + "from tbl_itembranch_stock tis inner join tbl_tax_profile tp on tp.tp_tax_code=tis.tp_tax_code inner join tbl_item_master im on im.itm_id=tis.itm_id "
                        + "where tis.branch_id=@b and tis.itbs_id=@i and tis.itbs_available=1",
                        new MySqlParameter[] { new MySqlParameter("@tpm", priceClass), new MySqlParameter("@b", I(m["branch_id"])), new MySqlParameter("@i", s.itbsId) });
                    if (it.Rows.Count == 0)
                        throw new EditException("An item is not available in the warehouse of this sales order.");
                    DataRow d = it.Rows[0];
                    string name = Convert.ToString(d["itm_name"]);

                    if (s.priceUomId <= 0 && s.price < 0)
                        throw new EditException(name + ": enter a valid price.");
                    if (s.discountRate < 0 || s.discountRate > 100)
                        throw new EditException(name + ": discount must be between 0 and 100.");
                    if (ItemRemark.TooLong(ItemRemark.Clean(s.note)))
                        throw new EditException("A remark can have at most " + ItemRemark.MaxLength + " characters.");
                    if (PrintName.TooLong(PrintName.Clean(s.printName)))
                        throw new EditException("A Print Name can have at most " + PrintName.MaxLength + " characters.");
                    int target = I(d["itsv_uom_sales"]);
                    if (target <= 0)
                        throw new EditException("Sales unit of measure is not configured for " + name + ".");
                    EditUom cu2, sales;
                    uoms.TryGetValue(s.tumIdCust, out cu2);
                    uoms.TryGetValue(target, out sales);
                    decimal qty = s.qty, len = NeedsLength(cu2) ? s.length : 0m, wid = NeedsWidth(cu2) ? s.width : 0m;
                    decimal widM2 = NeedsWidth(cu2) ? (WidthMeters.ForLine(s.widthM, wid, cu2) ?? 0m) : 0m;
                    decimal? feet = null, inch = null;
                    if (s.lenFeet.HasValue || s.lenInch.HasValue)
                    {
                        string ferr = FeetInchLength(s.lenFeet, s.lenInch, cu2, out len);
                        if (ferr != null)
                            throw new EditException(name + ": " + ferr);
                        feet = s.lenFeet ?? 0m;
                        inch = s.lenInch ?? 0m;
                    }
                    decimal final;
                    string err = CalcFinal(uoms, s.tumIdCust, target, qty, len, wid, widM2, out final);
                    if (err != null)
                        throw new EditException(name + ": " + err);
                    // The same item can be added on several lines, so the stock is checked against their total
                    decimal addedSoFar;
                    addedByItem.TryGetValue(s.itbsId, out addedSoFar);
                    addedSoFar += final;
                    addedByItem[s.itbsId] = addedSoFar;
                    if (allowZero == 0 && addedSoFar > D(d["itbs_stock"]))
                        throw new EditException("Insufficient stock for " + name + ".");

                    decimal rate = D(d["tp_tax_percentage"]);
                    decimal cess = D(d["tp_cess"]);
                    decimal comm = D(d["itm_commision"]);
                    if (taxMethod == 0) { rate = 0; cess = 0; }
                    bool fromEntry = s.priceUomId > 0;
                    decimal linePrice = fromEntry ? PriceFromEntry(s, name, uoms, sales, rate, cess, taxMethod, inclusive) : s.price;
                    decimal basePrice = linePrice;
                    if (taxMethod != 0 && inclusive == 1)
                    {
                        if (cess > 0) basePrice = 10000m * linePrice / (10000m + 100m * rate + rate * cess);
                        else basePrice = linePrice / (rate / 100m + 1m);
                    }
                    decimal real = basePrice * final;
                    decimal discAmt = real * s.discountRate / 100m;
                    decimal netBase = real - discAmt;
                    decimal taxAmt = netBase * rate / 100m;
                    taxAmt = taxAmt + taxAmt * cess / 100m;
                    decimal netAmt = netBase + taxAmt;
                    decimal total = Rnd(real, acc), disc = Rnd(discAmt, acc), tax = Rnd(taxAmt, acc), net = Rnd(netAmt, acc);

                    // Columns that are not set here keep the values of an existing line of the order.
                    var v = new Dictionary<string, object>
                    {
                        { "smo_id", req.smoId }, { "row_no", nextRow++ }, { "itbs_id", s.itbsId }, { "itm_id", I(d["itm_id"]) }, { "itm_name", name },
                        { "itm_type", I(d["itm_type"]) }, { "tum_id", target }, { "sio_no_piece", qty },
                        { "sio_length", ToSalesLinear(len, cu2, sales, false) ?? Unset(template, lines, "sio_length") },
                        { "sio_width", ToSalesLinear(wid, cu2, sales, true) ?? Unset(template, lines, "sio_width") },
                        { "tum_id_cust", s.tumIdCust },
                        { "sio_length_cust_fraction", len > 0 ? (object)len : DBNull.Value },
                        { "sio_width_cust_fraction", wid > 0 ? (object)wid : DBNull.Value },
                        { "sio_width_m", widM2 > 0m ? (object)widM2 : DBNull.Value },
                        { "sio_len_feet", feet.HasValue ? (object)feet.Value : DBNull.Value },
                        { "sio_len_inch", inch.HasValue ? (object)inch.Value : DBNull.Value },
                        { "sio_finalqty", final },
                        { "sio_org_price", d["classPrice"] == DBNull.Value ? Rnd(linePrice, acc) : Rnd(D(d["classPrice"]), acc) },
                        { "sio_price", Rnd(linePrice, acc) },
                        { "sio_price_entered", fromEntry ? (object)SalesOrderPrice.Entered(s.priceEntered) : DBNull.Value },
                        { "sio_price_tum_id", fromEntry ? (object)s.priceUomId : DBNull.Value },
                        { "sio_price_tax_inclusive", fromEntry ? (object)s.priceTaxInclusive : DBNull.Value },
                        { "sio_discount_rate", s.discountRate }, { "sio_total", total },
                        { "sio_discount_amount", disc }, { "sio_tax_amount", tax }, { "sio_net_amount", net },
                        { "sio_tax_excluded_total", net - tax }, { "sio_item_tax", rate }, { "sio_item_cess", cess },
                        { "sio_item_cgst", taxMethod == 2 && sameState ? Rnd(rate / 2m, acc) : 0m },
                        { "sio_item_sgst", taxMethod == 2 && sameState ? Rnd(rate / 2m, acc) : 0m },
                        { "sio_item_igst", taxMethod == 2 && !sameState ? rate : 0m },
                        { "sio_item_utgst", 0m },
                        { "itm_commision", comm }, { "itm_commisionamt", Rnd((taxMethod == 0 ? netBase : netAmt) * comm / 100m, acc) },
                        { "sio_foc", 0 }, { "sio_approval_status", 0 }, { "sio_itm_type", 0 }, { "ofr_id", 0 }, { "ofritm_id", 0 },
                        { "sio_item_note", ItemRemark.Clean(s.note) },
                        { "sio_print_name", PrintName.Stored(s.printName, d["itsv_printing_name"]) }
                    };
                    inserts.Add(v);
                    sTotal += total; sDisc += disc; sTax += tax; sNet += net; sTaxable += net - tax;
                }
            }

            var head = new SetList(mt);
            if (Norm(m["smo_payment_type"]) != req.paymentType.ToString()) head.Add("smo_payment_type", req.paymentType);
            if (Norm(m["smo_order_type"]) != req.orderType.ToString()) head.Add("smo_order_type", req.orderType);
            if (Convert.ToString(m["smo_specialnote"]).Replace("\r\n", "\n") != note.Replace("\r\n", "\n"))
            {
                if (note.Length > MaxNoteLength)
                    throw new EditException("Notes are limited to " + MaxNoteLength + " characters.");
                head.Add("smo_specialnote", note);
            }
            decimal storedRound = m.Table.Columns.Contains("smo_roundoff") && m["smo_roundoff"] != DBNull.Value ? D(m["smo_roundoff"]) : 0m;
            decimal newRound = req.roundOff ?? storedRound;
            bool roundChanged = !Same(newRound, storedRound);
            if (anyLineChanged || roundChanged)
            {
                if (sNet + newRound < 0)
                    throw new EditException("The net amount cannot be negative.");
                head.Add("smo_total", sTotal);
                head.Add("smo_discount_amount", sDisc);
                head.Add("smo_netamount", sNet + newRound);
                head.Add("smo_tax_excluded_amt", sTaxable);
                head.Add("smo_tax_amount", sTax);
                head.Add("smo_roundoff", newRound);
                head.Add("smo_discount_rate", (sTaxable + sDisc) == 0 ? 0m : Rnd(sDisc * 100m / (sTaxable + sDisc), acc));
            }
            if (head.Sets.Count == 0 && lineUpdates.Count == 0 && noteUpdates.Count == 0 && printUpdates.Count == 0)
            {
                db.RollBackTransaction();
                started = false;
                result.ok = true;
                result.message = "No changes to save.";
                return result;
            }
            head.Add("smo_last_updated_date", BranchClock.NowInTransaction(db, Convert.ToString(m["branch_id"])).ToString(BranchClock.StorageFormat));

            foreach (var u in lineUpdates)
            {
                var ps = new List<MySqlParameter>(u.Value.Params);
                ps.Add(new MySqlParameter("@sio", u.Key));
                ps.Add(new MySqlParameter("@smo", req.smoId));
                db.ExecuteQueryForTransaction("update tbl_sales_items_order set " + string.Join(",", u.Value.Sets) + " where sio_id=@sio and smo_id=@smo", ps.ToArray());
            }
            foreach (var n in noteUpdates)
            {
                db.ExecuteQueryForTransaction("update tbl_sales_items_order set sio_item_note=@n where sio_id=@sio and smo_id=@smo",
                    new MySqlParameter[] { new MySqlParameter("@n", (object)n.Value ?? DBNull.Value), new MySqlParameter("@sio", n.Key), new MySqlParameter("@smo", req.smoId) });
            }
            foreach (var n in printUpdates)
            {
                db.ExecuteQueryForTransaction("update tbl_sales_items_order set sio_print_name=@n where sio_id=@sio and smo_id=@smo",
                    new MySqlParameter[] { new MySqlParameter("@n", (object)n.Value ?? DBNull.Value), new MySqlParameter("@sio", n.Key), new MySqlParameter("@smo", req.smoId) });
            }
            foreach (int sioId in removed)
            {
                // Reservation rows are already blocked by EditBlock; this only clears leftover empty rows so the line can be deleted.
                db.ExecuteQueryForTransaction("delete from tbl_item_batchstock_reserve where sio_id=@s", new MySqlParameter[] { new MySqlParameter("@s", sioId) });
                db.ExecuteQueryForTransaction("delete from tbl_sales_items_order where sio_id=@s and smo_id=@o", new MySqlParameter[] { new MySqlParameter("@s", sioId), new MySqlParameter("@o", req.smoId) });
            }
            foreach (Dictionary<string, object> v in inserts)
            {
                var names = new List<string>();
                var marks = new List<string>();
                var ips = new List<MySqlParameter>();
                foreach (DataColumn c in lines.Columns)
                {
                    if (c.ColumnName == "sio_id") continue;
                    object value;
                    if (!v.TryGetValue(c.ColumnName, out value))
                        value = template[c.ColumnName];
                    names.Add("`" + c.ColumnName + "`");
                    marks.Add("@c" + ips.Count);
                    ips.Add(new MySqlParameter("@c" + ips.Count, value ?? DBNull.Value));
                }
                db.ExecuteQueryForTransaction("insert into tbl_sales_items_order (" + string.Join(",", names) + ") values (" + string.Join(",", marks) + ")", ips.ToArray());
            }
            var hp = new List<MySqlParameter>(head.Params);
            hp.Add(new MySqlParameter("@smo", req.smoId));
            db.ExecuteQueryForTransaction("update tbl_sales_master_order set " + string.Join(",", head.Sets) + " where smo_id=@smo", hp.ToArray());
            // The status follows the saved order (for example a Processed order without reservations returns to Approved); Draft, New and On Hold stay as they are.
            SalesOrderStatus.TryUpdateSalesOrderStatus(db, req.smoId, staffId);

            db.CommitTransaction();
            started = false;
            result.ok = true;
            result.message = "Sales order updated.";
        }
        catch (EditException ex)
        {
            Rollback(db, started);
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            Rollback(db, started);
            new LogClass("salesordererror").write(ex);
            result.message = "Unable to save the sales order. No changes were saved. Please try again.";
        }
        finally
        {
            try { db.CloseConnection(); } catch (Exception) { }
        }
        return result;
    }

    static void Rollback(mySqlConnection db, bool started)
    {
        if (!started) return;
        try { db.RollBackTransaction(); }
        catch (Exception ex) { new LogClass("salesordererror").write(ex); }
    }
}
