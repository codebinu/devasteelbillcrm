using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Web;

// Optional item-level remark of a sales order line (tbl_sales_items_order.sio_item_note) or an invoice line (tbl_sales_items.si_item_note).
// An empty remark is stored as NULL. Saving a remark touches only the note column, never the amounts, stock or status of the document.
public sealed class ItemRemarkResult
{
    public bool ok;
    public string message = "";
}

public static class ItemRemark
{
    public const int MaxLength = 500;

    // Trimmed remark, or null when there is none.
    public static string Clean(string note)
    {
        if (note == null) return null;
        string s = note.Replace("\r\n", "\n").Trim();
        return s.Length == 0 ? null : s;
    }

    public static bool TooLong(string cleaned)
    {
        return cleaned != null && cleaned.Length > MaxLength;
    }

    // Placeholder for a server-rendered row; item-remark.js turns it into the remark button (withText: also shows the remark text, for a Remark column).
    // A read-only row without a remark shows nothing.
    public static string Slot(object note, bool readOnly, bool withText)
    {
        string n = note == null || note == DBNull.Value ? "" : Convert.ToString(note);
        if (readOnly && Clean(n) == null) return "";
        return "<span class=\"item-remark-slot\" data-note=\"" + HttpUtility.HtmlAttributeEncode(n) + "\"" + (readOnly ? " data-readonly=\"1\"" : "") + (withText ? " data-text=\"1\"" : "") + "></span>";
    }

    public static string Slot(object note, bool readOnly)
    {
        return Slot(note, readOnly, false);
    }

    // For the shared invoice saver, which builds its INSERT as text.
    public static string SqlValue(string note)
    {
        string c = Clean(note);
        return c == null ? "NULL" : "'" + MySqlHelper.EscapeString(c.Length > MaxLength ? c.Substring(0, MaxLength) : c) + "'";
    }

    // Same cookie validation as the sales pages' page methods; throws 401 when the session is not valid.
    public static void RequireStaff(int pageId, out int staffId, out string staffType)
    {
        staffId = 0;
        staffType = "";
        var context = HttpContext.Current;
        if (context == null
            || context.Request.Cookies["invntrystaffId"] == null
            || context.Request.Cookies["invntrystaffTypeID"] == null
            || context.Request.Cookies["invntrystaffBranchId"] == null
            || context.Request.Cookies["invntrystaffCountryId"] == null
            || !int.TryParse(context.Request.Cookies["invntrystaffId"].Value, out staffId)
            || staffId <= 0)
            throw new HttpException(401, "Please sign in again.");

        var authentication = new LoginAuthentication();
        authentication.userAuthentication();
        authentication.checkPageAcess(pageId);
        staffType = context.Request.Cookies["invntrystaffTypeID"].Value;
    }

    static ItemRemarkResult Fail(string message)
    {
        return new ItemRemarkResult { ok = false, message = message };
    }

    // Sets or clears the remark of one sales order line. Same branch / owner scoping as the order view page; cancelled orders are read-only.
    public static ItemRemarkResult SaveOrderItem(int staffId, string staffType, int smoId, int sioId, string note)
    {
        try
        {
            string clean = Clean(note);
            if (smoId <= 0 || sioId <= 0)
                return Fail("Invalid sales order item.");
            if (TooLong(clean))
                return Fail("A remark can have at most " + MaxLength + " characters.");

            var db = new mySqlConnection();
            string sql = "select smo.smo_delivery_status from tbl_sales_master_order smo inner join tbl_sales_items_order sio on sio.smo_id=smo.smo_id "
                + "where smo.smo_id=@o and sio.sio_id=@s and smo.branch_id in (select branch_id from tbl_user_branches where user_id=@u)";
            var ps = new List<MySqlParameter> { new MySqlParameter("@o", smoId), new MySqlParameter("@s", sioId), new MySqlParameter("@u", staffId) };
            if (staffType == "2")
            {
                sql += " and smo.smo_userid=@owner";
                ps.Add(new MySqlParameter("@owner", staffId));
            }
            DataTable dt = db.SelectQuery(sql, ps.ToArray());
            if (dt == null || dt.Rows.Count == 0)
                return Fail("The sales order item was not found.");
            int status;
            if (int.TryParse(Convert.ToString(dt.Rows[0]["smo_delivery_status"]), out status) && SalesOrderStatus.IsCancelled(status))
                return Fail("A cancelled sales order can no longer be changed.");

            if (!db.ExecuteQuery("update tbl_sales_items_order set sio_item_note=@n where sio_id=@s and smo_id=@o",
                new MySqlParameter[] { new MySqlParameter("@n", (object)clean ?? DBNull.Value), new MySqlParameter("@s", sioId), new MySqlParameter("@o", smoId) }))
                return Fail("Unable to save the remark. Please try again.");
            return new ItemRemarkResult { ok = true };
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            return Fail("Unable to save the remark. Please try again.");
        }
    }

    // Sets or clears the remark of one invoice line (a bill of tbl_sales_master). Same branch scoping as the bill pages; cancelled and rejected bills are read-only.
    public static ItemRemarkResult SaveInvoiceItem(int staffId, string staffType, int smId, int siId, string note)
    {
        try
        {
            string clean = Clean(note);
            if (smId <= 0 || siId <= 0)
                return Fail("Invalid invoice item.");
            if (TooLong(clean))
                return Fail("A remark can have at most " + MaxLength + " characters.");

            var db = new mySqlConnection();
            string sql = "select sm.sm_delivery_status from tbl_sales_master sm inner join tbl_sales_items si on si.sm_id=sm.sm_id "
                + "where sm.sm_id=@m and si.si_id=@s and sm.branch_id in (select branch_id from tbl_user_branches where user_id=@u)";
            var ps = new List<MySqlParameter> { new MySqlParameter("@m", smId), new MySqlParameter("@s", siId), new MySqlParameter("@u", staffId) };
            if (staffType == "2")
            {
                sql += " and sm.sm_userid=@owner";
                ps.Add(new MySqlParameter("@owner", staffId));
            }
            DataTable dt = db.SelectQuery(sql, ps.ToArray());
            if (dt == null || dt.Rows.Count == 0)
                return Fail("The invoice item was not found.");
            int status;
            if (int.TryParse(Convert.ToString(dt.Rows[0]["sm_delivery_status"]), out status) && (status == SalesOrderStatus.InvoiceCancelled || status == SalesOrderStatus.InvoiceRejected))
                return Fail("A cancelled or rejected invoice can no longer be changed.");

            if (!db.ExecuteQuery("update tbl_sales_items set si_item_note=@n where si_id=@s and sm_id=@m",
                new MySqlParameter[] { new MySqlParameter("@n", (object)clean ?? DBNull.Value), new MySqlParameter("@s", siId), new MySqlParameter("@m", smId) }))
                return Fail("Unable to save the remark. Please try again.");
            return new ItemRemarkResult { ok = true };
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            return Fail("Unable to save the remark. Please try again.");
        }
    }
}
