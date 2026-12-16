using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Web;

// Print Name of a sales order line (tbl_sales_items_order.sio_print_name) and of the invoice line created from it (tbl_sales_items.si_print_name).
// The column holds only a Print Name that differs from the item master's (tbl_item_master.itsv_printing_name); NULL means "use the item master's",
// so old orders keep working and the item master is never written.
public sealed class PrintNameResult
{
    public bool ok;
    public string message = "";
}

public static class PrintName
{
    public const int MaxLength = 255;

    // Single-line trimmed text, or null when empty.
    public static string Clean(string name)
    {
        if (name == null) return null;
        string s = name.Replace("\r\n", " ").Replace("\n", " ").Replace("\r", " ").Trim();
        return s.Length == 0 ? null : s;
    }

    public static bool TooLong(string cleaned)
    {
        return cleaned != null && cleaned.Length > MaxLength;
    }

    static string Text(object o)
    {
        return o == null || o == DBNull.Value ? "" : Convert.ToString(o).Trim();
    }

    // The value to store for a typed name: null (use the item master's) when it is empty or the same as the item master's.
    public static string Stored(string typed, object master)
    {
        string c = Clean(typed);
        return c == null || string.Equals(c, Text(master), StringComparison.Ordinal) ? null : c;
    }

    // The Print Name a line shows and prints: its own, else the item master's ("" when neither exists).
    public static string Effective(object saved, object master)
    {
        string s = Clean(Text(saved));
        return s ?? Text(master);
    }

    // The saved value of a row read with "select sio.*" (null when the database has no such column yet).
    public static object SavedOf(DataRow r, string column)
    {
        return r.Table.Columns.Contains(column) ? r[column] : null;
    }

    // Tooltip attribute of an item name cell (starts with a space; "" when there is no Print Name).
    public static string TitleAttr(object saved, object master)
    {
        string n = Effective(saved, master);
        return n == "" ? "" : " title=\"Print Name: " + HttpUtility.HtmlAttributeEncode(n) + "\"";
    }

    // Placeholder for a server-rendered row; print-name.js turns it into the edit button. A read-only row shows nothing (the tooltip still shows the name).
    public static string Slot(object saved, object master, bool readOnly)
    {
        if (readOnly) return "";
        return "<span class=\"print-name-slot\" data-custom=\"" + HttpUtility.HtmlAttributeEncode(Clean(Text(saved)) ?? "")
            + "\" data-default=\"" + HttpUtility.HtmlAttributeEncode(Text(master)) + "\"></span>";
    }

    // For the shared invoice saver, which builds its INSERT as text.
    public static string SqlValue(string name)
    {
        string c = Clean(name);
        return c == null ? "NULL" : "'" + MySqlHelper.EscapeString(c.Length > MaxLength ? c.Substring(0, MaxLength) : c) + "'";
    }

    public static string MasterOfStock(mySqlConnection db, int itbsId)
    {
        return Text(db.SelectScalar("select m.itsv_printing_name from tbl_itembranch_stock tis inner join tbl_item_master m on m.itm_id=tis.itm_id where tis.itbs_id=@i limit 1",
            new MySqlParameter[] { new MySqlParameter("@i", itbsId) }));
    }

    static PrintNameResult Fail(string message)
    {
        return new PrintNameResult { ok = false, message = message };
    }

    // Sets or resets (empty text) the Print Name of one sales order line. Same branch / owner scoping as the item remarks; cancelled orders are read-only.
    // Only this column is written; amounts, stock and status of the order are untouched.
    public static PrintNameResult SaveOrderItem(int staffId, string staffType, int smoId, int sioId, string name)
    {
        try
        {
            string clean = Clean(name);
            if (smoId <= 0 || sioId <= 0)
                return Fail("Invalid sales order item.");
            if (TooLong(clean))
                return Fail("A Print Name can have at most " + MaxLength + " characters.");

            var db = new mySqlConnection();
            string sql = "select smo.smo_delivery_status,m.itsv_printing_name from tbl_sales_master_order smo inner join tbl_sales_items_order sio on sio.smo_id=smo.smo_id "
                + "left join tbl_item_master m on m.itm_id=sio.itm_id "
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

            string stored = Stored(clean, dt.Rows[0]["itsv_printing_name"]);
            if (!db.ExecuteQuery("update tbl_sales_items_order set sio_print_name=@n where sio_id=@s and smo_id=@o",
                new MySqlParameter[] { new MySqlParameter("@n", (object)stored ?? DBNull.Value), new MySqlParameter("@s", sioId), new MySqlParameter("@o", smoId) }))
                return Fail("Unable to save the Print Name. Please try again.");
            return new PrintNameResult { ok = true };
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            return Fail("Unable to save the Print Name. Please try again.");
        }
    }
}
