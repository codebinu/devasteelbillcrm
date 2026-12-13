using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;

// Shipping address of a sales order or a sales invoice (tbl_sales_order_shp_address: sosa_id, cust_id, sm_id, smo_id, sosa_address).
//  - A sales order owns the row (smo_id = order, sm_id = 0).
//  - An invoice owns the row (sm_id = invoice, smo_id = the order it was created from, 0 for a direct invoice).
//  Each document has at most one row; an empty address removes the row. The address is free multi-line text stored with "\n" line breaks.
//  Customer billing address (tbl_customer.cust_address) is never touched here.
public sealed class ShippingAddressResult
{
    public bool ok;
    public string message = "";
    public string address = "";
    public List<string> addresses = new List<string>();
}

public static class ShippingAddress
{
    public const int MaxLength = 500;
    public const int MaxSuggestions = 20;

    // Text with "\n" line breaks and no surrounding blanks, or null when there is no address.
    public static string Clean(string address)
    {
        if (address == null) return null;
        string s = address.Replace("\r\n", "\n").Replace('\r', '\n').Trim();
        return s.Length == 0 ? null : s;
    }

    public static bool TooLong(string cleaned)
    {
        return cleaned != null && cleaned.Length > MaxLength;
    }

    static ShippingAddressResult Fail(string message)
    {
        return new ShippingAddressResult { ok = false, message = message };
    }

    static DataTable Select(mySqlConnection db, bool tx, string sql, params MySqlParameter[] ps)
    {
        return tx ? db.SelectQueryForTransaction(sql, ps) : db.SelectQuery(sql, ps);
    }

    // Non-transactional ExecuteQuery reports failure by returning false; the transactional one throws.
    static bool Exec(mySqlConnection db, bool tx, string sql, params MySqlParameter[] ps)
    {
        return tx ? db.ExecuteQueryForTransaction(sql, ps) : db.ExecuteQuery(sql, ps);
    }

    // The saved address of one order / invoice ("" when none).
    public static string ForOrder(mySqlConnection db, int smoId)
    {
        return Read(db, false, "smo_id=@k and sm_id=0", smoId);
    }

    public static string ForInvoice(mySqlConnection db, int smId)
    {
        return Read(db, false, "sm_id=@k", smId);
    }

    static string Read(mySqlConnection db, bool tx, string where, int key)
    {
        DataTable dt = Select(db, tx, "select sosa_address from tbl_sales_order_shp_address where " + where + " order by sosa_id limit 1", new MySqlParameter("@k", key));
        if (dt == null || dt.Rows.Count == 0 || dt.Rows[0][0] == DBNull.Value) return "";
        return Clean(Convert.ToString(dt.Rows[0][0])) ?? "";
    }

    // Distinct addresses already used for the customer, newest first.
    public static List<string> ForCustomer(mySqlConnection db, int custId)
    {
        var list = new List<string>();
        if (custId <= 0) return list;
        DataTable dt = db.SelectQuery("select sosa_address from tbl_sales_order_shp_address where cust_id=@c and trim(sosa_address)<>'' "
            + "group by sosa_address order by max(sosa_id) desc limit " + MaxSuggestions, new MySqlParameter[] { new MySqlParameter("@c", custId) });
        if (dt != null)
            foreach (DataRow r in dt.Rows)
            {
                string a = Clean(Convert.ToString(r[0]));
                if (a != null && !list.Contains(a)) list.Add(a);
            }
        return list;
    }

    // Customer address book: a row with sm_id = 0 and smo_id = 0 keeps an address of the customer for the picker, so changing or removing
    // a document's address never makes the previous address disappear from the customer's saved addresses.
    static bool Keep(mySqlConnection db, bool tx, int custId, string clean)
    {
        if (clean == null || custId <= 0) return true;
        DataTable dt = Select(db, tx, "select sosa_id from tbl_sales_order_shp_address where cust_id=@c and sm_id=0 and smo_id=0 and sosa_address=@a limit 1",
            new MySqlParameter("@c", custId), new MySqlParameter("@a", clean));
        if (dt != null && dt.Rows.Count > 0) return true;
        return Exec(db, tx, "insert into tbl_sales_order_shp_address (cust_id,sm_id,smo_id,sosa_address) values (@c,0,0,@a)",
            new MySqlParameter("@c", custId), new MySqlParameter("@a", clean));
    }

    // Creates, updates or (for an empty address) deletes the row of one document. Never creates a second row for the same document.
    // tx: the caller already opened db's transaction; a failure throws and the caller rolls back.
    static void Write(mySqlConnection db, bool tx, string where, int key, int smoId, int smId, int custId, string address)
    {
        string clean = Clean(address);
        DataTable dt = Select(db, tx, "select sosa_id,sosa_address from tbl_sales_order_shp_address where " + where + " order by sosa_id", new MySqlParameter("@k", key));
        // the address being replaced or removed stays available to the customer
        bool ok = true;
        foreach (DataRow r in dt.Rows)
            ok = ok && Keep(db, tx, custId, r["sosa_address"] == DBNull.Value ? null : Clean(Convert.ToString(r["sosa_address"])));
        ok = ok && Keep(db, tx, custId, clean);
        if (!ok)
            throw new InvalidOperationException("The shipping address could not be saved.");
        if (clean == null)
        {
            ok = dt.Rows.Count == 0 || Exec(db, tx, "delete from tbl_sales_order_shp_address where " + where, new MySqlParameter("@k", key));
        }
        else if (dt.Rows.Count == 0)
        {
            ok = Exec(db, tx, "insert into tbl_sales_order_shp_address (cust_id,sm_id,smo_id,sosa_address) values (@c,@m,@o,@a)",
                new MySqlParameter("@c", custId), new MySqlParameter("@m", smId), new MySqlParameter("@o", smoId), new MySqlParameter("@a", clean));
        }
        else
        {
            int first = Convert.ToInt32(dt.Rows[0]["sosa_id"]);
            ok = Exec(db, tx, "update tbl_sales_order_shp_address set sosa_address=@a,cust_id=@c where sosa_id=@id",
                new MySqlParameter("@a", clean), new MySqlParameter("@c", custId), new MySqlParameter("@id", first));
            if (ok && dt.Rows.Count > 1)
                ok = Exec(db, tx, "delete from tbl_sales_order_shp_address where " + where + " and sosa_id<>@id", new MySqlParameter("@k", key), new MySqlParameter("@id", first));
        }
        if (!ok)
            throw new InvalidOperationException("The shipping address could not be saved.");
    }

    public static void SaveForOrder(mySqlConnection db, int smoId, int custId, string address)
    {
        Write(db, false, "smo_id=@k and sm_id=0", smoId, smoId, 0, custId, address);
    }

    // For the invoice saver: runs inside its transaction. smoId is 0 for a direct invoice.
    public static void SaveForInvoiceInTransaction(mySqlConnection db, int smId, int smoId, int custId, string address)
    {
        Write(db, true, "sm_id=@k", smId, smoId, smId, custId, address);
    }

    // ---- page-method helpers (same scoping as ItemRemark: branches of the user, own documents for a salesman) ----

    // The customer of a sales order the user may see; 0 when not found. status is the order's delivery status.
    static int OrderCustomer(mySqlConnection db, int staffId, string staffType, int smoId, out int status)
    {
        status = -1;
        string sql = "select smo.cust_id,smo.smo_delivery_status from tbl_sales_master_order smo where smo.smo_id=@o "
            + "and smo.branch_id in (select branch_id from tbl_user_branches where user_id=@u)";
        var ps = new List<MySqlParameter> { new MySqlParameter("@o", smoId), new MySqlParameter("@u", staffId) };
        if (staffType == "2")
        {
            sql += " and smo.smo_userid=@owner";
            ps.Add(new MySqlParameter("@owner", staffId));
        }
        DataTable dt = db.SelectQuery(sql, ps.ToArray());
        if (dt == null || dt.Rows.Count == 0) return 0;
        int.TryParse(Convert.ToString(dt.Rows[0]["smo_delivery_status"]), out status);
        return Convert.ToInt32(dt.Rows[0]["cust_id"]);
    }

    static int InvoiceCustomer(mySqlConnection db, int staffId, string staffType, int smId, out int status, out int smoId)
    {
        status = -1;
        smoId = 0;
        string sql = "select sm.cust_id,sm.sm_delivery_status,ifnull(sm.sm_refid,0) as ref_id,sm.sm_is_inter_stock_transfer_invoice as transfer from tbl_sales_master sm where sm.sm_id=@m "
            + "and sm.branch_id in (select branch_id from tbl_user_branches where user_id=@u)";
        var ps = new List<MySqlParameter> { new MySqlParameter("@m", smId), new MySqlParameter("@u", staffId) };
        if (staffType == "2")
        {
            sql += " and sm.sm_userid=@owner";
            ps.Add(new MySqlParameter("@owner", staffId));
        }
        DataTable dt = db.SelectQuery(sql, ps.ToArray());
        if (dt == null || dt.Rows.Count == 0) return 0;
        int.TryParse(Convert.ToString(dt.Rows[0]["sm_delivery_status"]), out status);
        // sm_refid is the sales order only for invoices created from one (not for inter stock transfer invoices)
        int transfer;
        int.TryParse(Convert.ToString(dt.Rows[0]["transfer"]), out transfer);
        if (transfer == 0)
            int.TryParse(Convert.ToString(dt.Rows[0]["ref_id"]), out smoId);
        return Convert.ToInt32(dt.Rows[0]["cust_id"]);
    }

    // Addresses of a customer, for the pickers of the creation pages.
    public static ShippingAddressResult LoadForCustomer(int pageId, int custId)
    {
        int staffId;
        string staffType;
        ItemRemark.RequireStaff(pageId, out staffId, out staffType);
        try
        {
            return new ShippingAddressResult { ok = true, addresses = ForCustomer(new mySqlConnection(), custId) };
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            return Fail("Unable to load the shipping addresses. Please try again.");
        }
    }

    // The saved addresses of the customer of one order / invoice, plus the address of the document itself.
    public static ShippingAddressResult LoadForOrderPage(int pageId, int smoId)
    {
        int staffId, status;
        string staffType;
        ItemRemark.RequireStaff(pageId, out staffId, out staffType);
        try
        {
            var db = new mySqlConnection();
            int custId = OrderCustomer(db, staffId, staffType, smoId, out status);
            if (custId <= 0) return Fail("The sales order was not found.");
            return new ShippingAddressResult { ok = true, address = ForOrder(db, smoId), addresses = ForCustomer(db, custId) };
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            return Fail("Unable to load the shipping addresses. Please try again.");
        }
    }

    public static ShippingAddressResult LoadForInvoicePage(int pageId, int smId)
    {
        int staffId, status, smoId;
        string staffType;
        ItemRemark.RequireStaff(pageId, out staffId, out staffType);
        try
        {
            var db = new mySqlConnection();
            int custId = InvoiceCustomer(db, staffId, staffType, smId, out status, out smoId);
            if (custId <= 0) return Fail("The invoice was not found.");
            return new ShippingAddressResult { ok = true, address = ForInvoice(db, smId), addresses = ForCustomer(db, custId) };
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            return Fail("Unable to load the shipping addresses. Please try again.");
        }
    }

    // Sets or clears the address of one order. A cancelled order is read-only. Nothing else of the order changes.
    public static ShippingAddressResult SaveOrderAddress(int pageId, int smoId, string address)
    {
        int staffId, status;
        string staffType;
        ItemRemark.RequireStaff(pageId, out staffId, out staffType);
        try
        {
            string clean = Clean(address);
            if (TooLong(clean))
                return Fail("A shipping address can have at most " + MaxLength + " characters.");
            var db = new mySqlConnection();
            int custId = OrderCustomer(db, staffId, staffType, smoId, out status);
            if (custId <= 0) return Fail("The sales order was not found.");
            if (SalesOrderStatus.IsCancelled(status))
                return Fail("A cancelled sales order can no longer be changed.");
            SaveForOrder(db, smoId, custId, clean);
            return new ShippingAddressResult { ok = true, address = clean ?? "" };
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            return Fail("Unable to save the shipping address. Please try again.");
        }
    }

    // Sets or clears the address of one invoice. A cancelled or rejected invoice is read-only. Nothing else of the invoice changes.
    public static ShippingAddressResult SaveInvoiceAddress(int pageId, int smId, string address)
    {
        int staffId, status, smoId;
        string staffType;
        ItemRemark.RequireStaff(pageId, out staffId, out staffType);
        try
        {
            string clean = Clean(address);
            if (TooLong(clean))
                return Fail("A shipping address can have at most " + MaxLength + " characters.");
            var db = new mySqlConnection();
            int custId = InvoiceCustomer(db, staffId, staffType, smId, out status, out smoId);
            if (custId <= 0) return Fail("The invoice was not found.");
            if (status == SalesOrderStatus.InvoiceCancelled || status == SalesOrderStatus.InvoiceRejected)
                return Fail("A cancelled or rejected invoice can no longer be changed.");
            Write(db, false, "sm_id=@k", smId, smoId, smId, custId, clean);
            return new ShippingAddressResult { ok = true, address = clean ?? "" };
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            return Fail("Unable to save the shipping address. Please try again.");
        }
    }
}
