using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Globalization;
using System.Linq;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;

// Stock Transfer List (web_sales/stock_transfer_list.aspx): read-only list of the transfers saved by New Transfer (sp_save_stock_transfer_entry1.1)
// and by the older Warehouse > Stock Transfer page. Nothing here writes to the database.
//  - One transfer = tbl_stock_transfer_header; its lines are tbl_stock_transfer_items (quantity in the batch UOM, rate and amount per line).
//  - Inter-state / intra-state is not stored: it follows the warehouse states (tbl_branch.branch_state_id) of the source and target, as New Transfer decides it.
//    A transfer whose warehouse has no state set is "unknown".
//  - A user sees the transfers whose source or target warehouse is one of their own warehouses (tbl_user_branches).
public static partial class StockTransferList
{
    // Same permission as New Transfer.
    public const int PageId = 7;

    const string DateFmt = "'%Y-%m-%d %H:%i:%s'";

    // tbl_stock_transfer_header.sm_id / pm_id (stock-transfer-documents.sql): the invoice and purchase created from the transfer, 0 = none.
    // Until that script has run, the pages keep working and report no documents.
    static bool docColumns;
    internal static string DocCols()
    {
        if (!docColumns)
            docColumns = I(Q("select count(*) from information_schema.columns where table_schema=database() and table_name='tbl_stock_transfer_header' and column_name in ('sm_id','pm_id')").Rows[0][0]) == 2;
        return docColumns ? "h.sm_id,h.pm_id" : "0 as sm_id,0 as pm_id";
    }

    // Both warehouses have a state and the states differ / match.
    const string InterSql = "(ifnull(fb.branch_state_id,0)>0 and ifnull(tb.branch_state_id,0)>0 and fb.branch_state_id<>tb.branch_state_id)";
    const string IntraSql = "(ifnull(fb.branch_state_id,0)>0 and ifnull(tb.branch_state_id,0)>0 and fb.branch_state_id=tb.branch_state_id)";

    const string ScopeSql = "(h.st_from_branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff) "
        + "or h.st_to_branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff))";

    const string FromSql = " from tbl_stock_transfer_header h "
        + "left join tbl_branch fb on fb.branch_id=h.st_from_branch_id "
        + "left join tbl_branch tb on tb.branch_id=h.st_to_branch_id ";

    static MySqlParameter P(string n, object v) { return new MySqlParameter(n, v ?? DBNull.Value); }

    // Unlike mySqlConnection.SelectQuery this throws, so the page can show an error instead of an empty result.
    static DataTable Q(string sql, params MySqlParameter[] ps)
    {
        using (var con = new MySqlConnection(ConfigurationManager.AppSettings["db_connect_mysql"]))
        using (var cmd = new MySqlCommand(sql, con))
        {
            cmd.CommandTimeout = 60;
            if (ps != null && ps.Length > 0)
                cmd.Parameters.AddRange(ps);
            con.Open();
            var dt = new DataTable();
            using (var da = new MySqlDataAdapter(cmd))
                da.Fill(dt);
            return dt;
        }
    }

    static MySqlParameter[] Clone(List<MySqlParameter> source)
    {
        return source.Select(p => new MySqlParameter(p.ParameterName, p.Value)).ToArray();
    }

    static int I(object o) { return o == null || o == DBNull.Value ? 0 : Convert.ToInt32(o, CultureInfo.InvariantCulture); }
    static decimal D(object o) { return o == null || o == DBNull.Value ? 0m : Convert.ToDecimal(o, CultureInfo.InvariantCulture); }
    static string S(object o) { return o == null || o == DBNull.Value ? "" : Convert.ToString(o, CultureInfo.InvariantCulture); }
    static string Name(object first, object last) { return (S(first) + " " + S(last)).Trim(); }
    static string EscapeLike(string s) { return s.Replace("\\", "\\\\").Replace("%", "\\%").Replace("_", "\\_"); }

    static bool TryDate(string v, out DateTime d)
    {
        return DateTime.TryParseExact((v ?? "").Replace("/", "-"), "dd-MM-yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out d);
    }

    static string TypeOf(object fromState, object toState)
    {
        int f = I(fromState), t = I(toState);
        if (f <= 0 || t <= 0)
            return "unknown";
        return f == t ? "intra" : "inter";
    }

    // ---------- filter options ----------
    public static string Options(int staffId)
    {
        var ps = new[] { P("@staff", staffId) };
        string scope = " from tbl_stock_transfer_header h where " + ScopeSql;
        DataTable branches = Q("select tb.branch_id,tb.branch_name from tbl_branch tb where tb.branch_id in "
            + "(select h.st_from_branch_id" + scope + " union select h.st_to_branch_id" + scope + ") order by tb.branch_name,tb.branch_id", ps);
        DataTable users = Q("select u.user_id,u.first_name,u.last_name from tbl_user_details u where u.user_id in (select h.user_id" + scope + ") order by u.first_name,u.last_name", ps);
        return JsonConvert.SerializeObject(new
        {
            branches = branches.Rows.Cast<DataRow>().Select(r => new { id = I(r["branch_id"]), name = S(r["branch_name"]) }),
            users = users.Rows.Cast<DataRow>().Select(r => new { id = I(r["user_id"]), name = Name(r["first_name"], r["last_name"]) })
        });
    }

    // ---------- list ----------
    public static string Search(int staffId, int page, int perpage, Dictionary<string, string> filters, string sortBy, string sortDir)
    {
        if (filters == null) filters = new Dictionary<string, string>();
        if (page < 1) page = 1;
        if (perpage != 25 && perpage != 50 && perpage != 100) perpage = 25;

        var ps = new List<MySqlParameter> { P("@staff", staffId) };
        string cond = " where " + ScopeSql;
        string v;
        int n;
        DateTime d;
        if (filters.TryGetValue("search", out v) && v.Trim() != "")
        {
            v = v.Trim();
            // A transfer number (with or without #), or text found on any of its lines.
            cond += " and (cast(h.st_id as char)=@sx or exists (select 1 from tbl_stock_transfer_items si "
                + "left join tbl_item_master im on im.itm_id=si.itm_id left join tbl_item_batch bt on bt.itbh_id=si.itbh_id "
                + "left join tbl_sales_master_order so on so.smo_id=si.smo_id where si.st_id=h.st_id and "
                + "(im.itm_name like @s or im.itm_code like @s or bt.itbh_no like @s or bt.itbh_custbatchid like @s or so.smo_invoice_no like @s or cast(si.smo_id as char)=@sx)))";
            ps.Add(P("@s", "%" + EscapeLike(v) + "%"));
            ps.Add(P("@sx", v.TrimStart('#')));
        }
        if (filters.TryGetValue("from_date", out v) && TryDate(v, out d))
        {
            cond += " and h.st_date >= @from";
            ps.Add(P("@from", d.Date));
        }
        if (filters.TryGetValue("to_date", out v) && TryDate(v, out d))
        {
            cond += " and h.st_date < @to";
            ps.Add(P("@to", d.Date.AddDays(1)));
        }
        if (filters.TryGetValue("type", out v))
        {
            if (v == "inter") cond += " and " + InterSql;
            else if (v == "intra") cond += " and " + IntraSql;
        }
        if (filters.TryGetValue("source", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and h.st_from_branch_id=@source";
            ps.Add(P("@source", n));
        }
        if (filters.TryGetValue("target", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and h.st_to_branch_id=@target";
            ps.Add(P("@target", n));
        }
        if (filters.TryGetValue("user", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and h.user_id=@user";
            ps.Add(P("@user", n));
        }
        const string amountSql = "(select ifnull(sum(si.sti_amount),0) from tbl_stock_transfer_items si where si.st_id=h.st_id)";
        DataTable summary = Q("select count(*) as c,ifnull(sum(" + amountSql + "),0) as amt" + FromSql + cond, Clone(ps));
        int count = I(summary.Rows[0]["c"]);
        decimal totalAmount = D(summary.Rows[0]["amt"]);
        if (count == 0)
            return JsonConvert.SerializeObject(new { count = 0, totalAmount = 0m, rows = new object[0] });

        string key;
        switch (sortBy)
        {
            case "id": key = "h.st_id"; break;
            case "source": key = "fb.branch_name"; break;
            case "target": key = "tb.branch_name"; break;
            case "type": key = "(case when " + InterSql + " then 2 when " + IntraSql + " then 1 else 0 end)"; break;
            case "items": key = "item_count"; break;
            case "amount": key = "amount"; break;
            case "user": key = "user_name"; break;
            default: key = "h.st_date"; break;
        }
        string dir = (sortDir ?? "").ToLower() == "asc" ? "asc" : "desc";
        int offset = (page - 1) * perpage;

        DataTable dt = Q("select h.st_id,date_format(h.st_date," + DateFmt + ") as st_date,h.st_from_branch_id,h.st_to_branch_id,fb.branch_name as from_name,tb.branch_name as to_name,"
            + "fb.branch_state_id as from_state,tb.branch_state_id as to_state,fs.state_name as from_state_name,ts.state_name as to_state_name,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.user_id) as user_name,"
            + "(select count(*) from tbl_stock_transfer_items si where si.st_id=h.st_id) as item_count,"
            + "(select count(distinct si.smo_id) from tbl_stock_transfer_items si where si.st_id=h.st_id and si.smo_id>0) as order_count,"
            + DocCols() + ","
            + amountSql + " as amount"
            + FromSql + "left join tbl_state fs on fs.state_id=fb.branch_state_id left join tbl_state ts on ts.state_id=tb.branch_state_id"
            + cond + " order by " + key + " " + dir + ",h.st_id desc limit " + offset + "," + perpage, Clone(ps));

        var rows = dt.Rows.Cast<DataRow>().Select(r => new
        {
            id = I(r["st_id"]),
            date = S(r["st_date"]),
            fromId = I(r["st_from_branch_id"]),
            from = S(r["from_name"]) != "" ? S(r["from_name"]) : "Central Warehouse",
            fromState = S(r["from_state_name"]),
            toId = I(r["st_to_branch_id"]),
            to = S(r["to_name"]) != "" ? S(r["to_name"]) : "Central Warehouse",
            toState = S(r["to_state_name"]),
            type = TypeOf(r["from_state"], r["to_state"]),
            user = S(r["user_name"]),
            items = I(r["item_count"]),
            orders = I(r["order_count"]),
            invoiceId = I(r["sm_id"]),
            purchaseId = I(r["pm_id"]),
            amount = D(r["amount"])
        }).ToList();
        return JsonConvert.SerializeObject(new { count = count, totalAmount = totalAmount, rows = rows });
    }

    // ---------- one transfer in detail ----------
    // Warehouse addresses are stored as HTML from the warehouse form: shown as plain text with the line breaks kept.
    static string PlainText(string html)
    {
        if (string.IsNullOrWhiteSpace(html))
            return "";
        string t = System.Text.RegularExpressions.Regex.Replace(html, @"<\s*(br\s*/?|/p|/div|/li|/tr|/h[1-6])\s*>", "\n", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
        t = System.Text.RegularExpressions.Regex.Replace(t, "<[^>]*>", "");
        t = System.Net.WebUtility.HtmlDecode(t).Replace('\u00A0', ' ');
        return string.Join("\n", t.Replace("\r", "").Split('\n').Select(x => System.Text.RegularExpressions.Regex.Replace(x, @"\s+", " ").Trim()).Where(x => x != ""));
    }

    static object Warehouse(DataRow r, string p)
    {
        return new
        {
            id = I(r[p + "_id"]),
            name = S(r[p + "_name"]) != "" ? S(r[p + "_name"]) : "Central Warehouse",
            state = S(r[p + "_state"]),
            regId = S(r[p + "_reg"]).Trim(),
            phone = S(r[p + "_phone"]).Trim(),
            email = S(r[p + "_email"]).Trim(),
            address = PlainText(S(r[p + "_addr"]))
        };
    }

    // Null when the transfer does not exist or is not visible to the user.
    public static string Details(int staffId, int stId)
    {
        DataTable h = Q("select h.st_id,date_format(h.st_date," + DateFmt + ") as st_date,date_format(h.st_updated_date," + DateFmt + ") as st_updated,h.st_type,"
            + "fb.branch_id as f_id,fb.branch_name as f_name,fb.branch_state_id as f_stateid,fs.state_name as f_state,fb.branch_reg_id as f_reg,fb.branch_phone1 as f_phone,fb.branch_email as f_email,fb.branch_address as f_addr,"
            + "tb.branch_id as t_id,tb.branch_name as t_name,tb.branch_state_id as t_stateid,ts.state_name as t_state,tb.branch_reg_id as t_reg,tb.branch_phone1 as t_phone,tb.branch_email as t_email,tb.branch_address as t_addr,"
            + DocCols() + ","
            + "(select count(*) from tbl_user_branches ub where ub.user_id=@staff and ub.branch_id=h.st_from_branch_id) as owns_source,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.user_id) as user_name,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.st_updated_user) as updated_name"
            + FromSql + "left join tbl_state fs on fs.state_id=fb.branch_state_id left join tbl_state ts on ts.state_id=tb.branch_state_id "
            + "where h.st_id=@id and " + ScopeSql, P("@id", stId), P("@staff", staffId));
        if (h.Rows.Count == 0)
            return null;
        DataRow r0 = h.Rows[0];

        DataTable lt = Q("select si.sti_id,si.itm_id,im.itm_code,im.itm_name,si.itbh_id," + BatchLabel.Sql("bt") + " as itbh_no," + ItemDimension.Batch("bt", "bdu") + " as dim,si.smo_id,so.smo_invoice_no,c.cust_name,si.sti_quantity,si.sti_rate,si.sti_amount,u.tum_name "
            + "from tbl_stock_transfer_items si left join tbl_item_master im on im.itm_id=si.itm_id left join tbl_item_batch bt on bt.itbh_id=si.itbh_id " + ItemDimension.BatchJoin("bt", "bdu")
            + "left join tbl_sales_master_order so on so.smo_id=si.smo_id left join tbl_customer c on c.cust_id=so.cust_id "
            + "left join tbl_item_uom u on u.tum_id=coalesce(nullif(bt.tum_id,0),im.itsv_uom_purchase) "
            + "where si.st_id=@id order by si.sti_id", P("@id", stId));
        var lines = lt.Rows.Cast<DataRow>().Select(r => new
        {
            itemId = I(r["itm_id"]),
            code = S(r["itm_code"]),
            item = S(r["itm_name"]),
            dim = S(r["dim"]),
            batchId = I(r["itbh_id"]),
            batch = S(r["itbh_no"]),
            orderId = I(r["smo_id"]),
            orderNo = S(r["smo_invoice_no"]),
            customer = S(r["cust_name"]),
            qty = D(r["sti_quantity"]),
            uom = S(r["tum_name"]),
            rate = D(r["sti_rate"]),
            amount = D(r["sti_amount"])
        }).ToList();

        var orders = lines.Where(l => l.orderId > 0).GroupBy(l => l.orderId).Select(g => new
        {
            id = g.Key,
            orderNo = g.First().orderNo,
            customer = g.First().customer,
            lines = g.Count(),
            amount = g.Sum(x => x.amount)
        }).OrderBy(o => o.id).ToList();

        var quantities = lines.GroupBy(l => l.uom).Select(g => new { uom = g.Key, qty = g.Sum(x => x.qty) }).ToList();

        // The documents created from the transfer (stock-transfer-documents.sql); they record it and move no stock.
        int smId = I(r0["sm_id"]), pmId = I(r0["pm_id"]);
        object invoice = null, purchase = null;
        if (smId > 0)
        {
            DataTable sm = Q("select sm.sm_id,sm.sm_invoice_no,date_format(sm.sm_date," + DateFmt + ") as d,sm.sm_total,sm.sm_tax_amount,sm.sm_netamount,c.cust_name "
                + "from tbl_sales_master sm left join tbl_customer c on c.cust_id=sm.cust_id where sm.sm_id=@s", P("@s", smId));
            if (sm.Rows.Count > 0)
                invoice = new { id = smId, no = S(sm.Rows[0]["sm_invoice_no"]), date = S(sm.Rows[0]["d"]), customer = S(sm.Rows[0]["cust_name"]),
                    total = D(sm.Rows[0]["sm_total"]), tax = D(sm.Rows[0]["sm_tax_amount"]), net = D(sm.Rows[0]["sm_netamount"]) };
        }
        if (pmId > 0)
        {
            DataTable pm = Q("select pm.pm_id,pm.pm_invoice_no,date_format(pm.pm_date," + DateFmt + ") as d,pm.pm_total,pm.pm_tax_amount,pm.pm_netamount,v.vn_name "
                + "from tbl_purchase_master pm left join tbl_vendor v on v.vn_id=pm.vn_id where pm.pm_id=@p", P("@p", pmId));
            if (pm.Rows.Count > 0)
                purchase = new { id = pmId, no = S(pm.Rows[0]["pm_invoice_no"]), date = S(pm.Rows[0]["d"]), vendor = S(pm.Rows[0]["vn_name"]),
                    total = D(pm.Rows[0]["pm_total"]), tax = D(pm.Rows[0]["pm_tax_amount"]), net = D(pm.Rows[0]["pm_netamount"]) };
        }

        // Stock ledger rows written by the transfer (action type 8): debit in the source warehouse, credit in the target.
        DataTable st = Q("select st.dr_qty,st.cr_qty,st.closing_stock,st.Cost,st.itbh_id,st.branch_id," + BatchLabel.Sql("bt") + " as itbh_no,        tbr.branch_name,tis.itm_code,tis.itm_name," + ItemDimension.Batch("bt", "bdu") + " as dim,date_format(st.date," + DateFmt + ") as d "
                    + "from tbl_stock_transactions st left join tbl_itembranch_stock tis on tis.itbs_id=st.itbs_id left join tbl_item_batch bt on bt.itbh_id=st.itbh_id " + ItemDimension.BatchJoin("bt", "bdu")
            + "left join tbl_branch tbr on tbr.branch_id=st.branch_id where st.action_type=8 and st.action_ref_id=@id order by st.dr_qty desc,st.itbh_id", P("@id", stId));
        var ledger = st.Rows.Cast<DataRow>().Select(r => new
        {
            date = S(r["d"]),
            warehouse = S(r["branch_name"]),
            code = S(r["itm_code"]),
            item = S(r["itm_name"]),
            dim = S(r["dim"]),
            batchId = I(r["itbh_id"]),
            batch = S(r["itbh_no"]),
            debit = D(r["dr_qty"]),
            credit = D(r["cr_qty"]),
            closing = D(r["closing_stock"]),
            cost = D(r["Cost"])
        }).ToList();

        return JsonConvert.SerializeObject(new
        {
            id = I(r0["st_id"]),
            date = S(r0["st_date"]),
            updated = S(r0["st_updated"]),
            updatedBy = S(r0["updated_name"]),
            user = S(r0["user_name"]),
            type = TypeOf(r0["f_stateid"], r0["t_stateid"]),
            from = Warehouse(r0, "f"),
            to = Warehouse(r0, "t"),
            totalAmount = lines.Sum(l => l.amount),
            quantities = quantities,
            orders = orders,
            lines = lines,
            ledger = ledger,
            invoice = invoice,
            purchase = purchase,
            canCreateInvoice = smId == 0 && I(r0["owns_source"]) > 0,
            canCreatePurchase = smId > 0 && pmId == 0
        });
    }

    // ---------- lines of one transfer ----------
    public static string Lines(int staffId, int stId)
    {
        // The same visibility rule as the list: the caller must own the source or the target warehouse.
        DataTable ok = Q("select count(*) from tbl_stock_transfer_header h where h.st_id=@id and " + ScopeSql, P("@id", stId), P("@staff", staffId));
        if (I(ok.Rows[0][0]) == 0)
            return JsonConvert.SerializeObject(new object[0]);

        DataTable dt = Q("select si.sti_id,si.itm_id,im.itm_code,im.itm_name," + BatchLabel.Sql("bt") + " as itbh_no," + ItemDimension.Batch("bt", "bdu") + " as dim,si.smo_id,so.smo_invoice_no,si.sti_quantity,si.sti_rate,si.sti_amount,"
            + "u.tum_name from tbl_stock_transfer_items si left join tbl_item_master im on im.itm_id=si.itm_id left join tbl_item_batch bt on bt.itbh_id=si.itbh_id " + ItemDimension.BatchJoin("bt", "bdu")
            + "left join tbl_sales_master_order so on so.smo_id=si.smo_id "
            + "left join tbl_item_uom u on u.tum_id=coalesce(nullif(bt.tum_id,0),im.itsv_uom_purchase) "
            + "where si.st_id=@id order by si.sti_id", P("@id", stId));
        return JsonConvert.SerializeObject(dt.Rows.Cast<DataRow>().Select(r => new
        {
            code = S(r["itm_code"]),
            item = S(r["itm_name"]),
            dim = S(r["dim"]),
            batch = S(r["itbh_no"]),
            orderId = I(r["smo_id"]),
            orderNo = S(r["smo_invoice_no"]),
            qty = D(r["sti_quantity"]),
            uom = S(r["tum_name"]),
            rate = D(r["sti_rate"]),
            amount = D(r["sti_amount"])
        }));
    }
}
