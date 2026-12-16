using commonfunction;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Web;
using MySql.Data.MySqlClient;

// Printable sales order, either headed "Quotation" or "Sales Order". The item name is the line's Print Name (tbl_sales_items_order.sio_print_name, else the
// item's tbl_item_master.itsv_printing_name) or the Spec Name stored on the order line (tbl_sales_items_order.itm_name).
public partial class web_sales_print_sales_order : System.Web.UI.Page
{
    protected DataRow Order, Branch;
    protected DataTable Items;
    protected string ErrorMessage = "";
    protected string DocTitle = "Sales Order";
    protected bool UsePrintName;
    protected string ShipText = "";
    protected decimal TotalQty;

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(7);

        DocTitle = Request.QueryString["title"] == "quotation" ? "Quotation" : "Sales Order";
        UsePrintName = Request.QueryString["name"] != "spec";

        int smoId;
        if (!int.TryParse(Request.QueryString["smoId"], NumberStyles.None, CultureInfo.InvariantCulture, out smoId) || smoId <= 0)
        {
            ErrorMessage = "Invalid sales order id.";
            return;
        }
        try
        {
            int staffId;
            var c = Request.Cookies["invntrystaffId"];
            if (c == null || !int.TryParse(c.Value, out staffId))
            {
                ErrorMessage = "Session expired. Please login again.";
                return;
            }
            var t = Request.Cookies["invntrystaffTypeID"];
            string staffType = t != null ? t.Value : "";

            string sql = "select smo.smo_id,smo.smo_invoice_no,smo.branch_id,ifnull(smo.branch_tax_method,tbx.branch_tax_method) as tax_method,ifnull(smo.branch_tax_inclusive,tbx.branch_tax_inclusive) as tax_inclusive,"
                + "tc.cust_name,tc.cust_tax_reg_id,tc.cust_phone,tc.cust_address,tc.cust_city,tc.cust_email,"
                + "smo.smo_total,smo.smo_discount_amount,smo.smo_tax_amount,smo.smo_tax_excluded_amt,smo.smo_netamount,smo.smo_roundoff,"
                + "DATE_FORMAT(smo.smo_date,'%d-%b-%Y') as orderDate,trim(concat_ws(' ',ud.first_name,ud.last_name)) as seller_name "
                + "from tbl_sales_master_order smo inner join tbl_customer tc on tc.cust_id=smo.cust_id "
                + "left join tbl_branch tbx on tbx.branch_id=smo.branch_id "
                + "left join tbl_user_details ud on ud.user_id=smo.smo_userid "
                + "where smo.smo_id=@id and smo.branch_id in (select branch_id from tbl_user_branches where user_id=@u)";
            var ps = new List<MySqlParameter> { new MySqlParameter("@id", smoId), new MySqlParameter("@u", staffId) };
            if (staffType == "2")
            {
                sql += " and smo.smo_userid=@u2";
                ps.Add(new MySqlParameter("@u2", staffId));
            }

            mySqlConnection db = new mySqlConnection();
            DataTable dt = db.SelectQuery(sql, ps.ToArray());
            if (dt == null || dt.Rows.Count == 0)
            {
                ErrorMessage = "Sales order not found.";
                return;
            }
            Order = dt.Rows[0];

            DataTable br = db.SelectQuery("select branch_name,branch_address,branch_reg_id,branch_email,branch_country_name from tbl_branch where branch_id=@b",
                new MySqlParameter[] { new MySqlParameter("@b", Order["branch_id"]) });
            Branch = br != null && br.Rows.Count > 0 ? br.Rows[0] : null;
            ShipText = ShippingAddress.ForOrder(db, smoId);

            Items = db.SelectQuery("select sio.*,"
                + "(select tis.itm_code from tbl_itembranch_stock tis where tis.itbs_id=sio.itbs_id limit 1) as itm_code,"
                + "(select m.itsv_printing_name from tbl_item_master m where m.itm_id=sio.itm_id limit 1) as itm_print_name,"
                + "(select u.tum_name from tbl_item_uom u where u.tum_id=sio.tum_id limit 1) as uom "
                + "from tbl_sales_items_order sio where sio.smo_id=@id order by sio.row_no,sio.sio_id",
                new MySqlParameter[] { new MySqlParameter("@id", smoId) });
            Items.Columns.Add("print_item", typeof(string));
            Items.Columns.Add("price_text", typeof(string));
            Items.Columns.Add("price_note", typeof(string));
            var uomNames = new Dictionary<int, string>();
            foreach (DataRow ur in db.SelectQuery("select tum_id,tum_name from tbl_item_uom").Rows)
                uomNames[Convert.ToInt32(ur["tum_id"])] = Convert.ToString(ur["tum_name"]);
            foreach (DataRow r in Items.Rows)
            {
                string pn = PrintName.Effective(PrintName.SavedOf(r, "sio_print_name"), r["itm_print_name"]);
                r["print_item"] = UsePrintName && pn != "" ? pn : Convert.ToString(r["itm_name"]);
                string priceText, priceNote;
                SalesOrderPrice.LineUnitPrice(r, Items, uomNames, (int)Dec(Order["tax_method"]), (int)Dec(Order["tax_inclusive"]), out priceText, out priceNote);
                r["price_text"] = priceText;
                r["price_note"] = priceNote;
                TotalQty += Dec(r["sio_finalqty"]);
            }
        }
        catch (Exception ex)
        {
            Order = null;
            new LogClass("salesordererror").write(ex);
            ErrorMessage = "Unable to load the sales order. Please try again.";
        }
    }

    protected string Enc(object o)
    {
        return o == null || o == DBNull.Value ? "" : HttpUtility.HtmlEncode(Convert.ToString(o));
    }

    protected string EncLines(object o)
    {
        return Enc(o).Replace("\r\n", "\n").Replace("\n", "<br />");
    }

    // The branch address is stored with simple formatting tags (br, b, i, u, strong, em, p); only those are kept, everything else stays encoded.
    // Line breaks typed next to <br> tags, and repeated <br> tags, would print as blank lines, so each run of breaks becomes one.
    protected string BranchHtml(object o)
    {
        string s = System.Text.RegularExpressions.Regex.Replace(Enc(o), @"&lt;(/?)(br|b|i|u|strong|em|p)\s*(/?)&gt;", "<$1$2$3>", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
        s = System.Text.RegularExpressions.Regex.Replace(s, @"(\s*(<br\s*/?>|\r\n|\n|\r)\s*)+", "<br />", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
        return System.Text.RegularExpressions.Regex.Replace(s, @"^(<br />)+|(<br />)+$", "");
    }

    protected decimal Dec(object o)
    {
        decimal d;
        return o == null || o == DBNull.Value || !decimal.TryParse(Convert.ToString(o, CultureInfo.InvariantCulture), NumberStyles.Any, CultureInfo.InvariantCulture, out d) ? 0 : d;
    }

    protected string Money(object o)
    {
        return Dec(o).ToString("0.00", CultureInfo.InvariantCulture);
    }

    protected string Qty(object o)
    {
        return Dec(o).ToString("0.###", CultureInfo.InvariantCulture);
    }

    protected string Pct(object o)
    {
        return Dec(o).ToString("0.####", CultureInfo.InvariantCulture);
    }
}
