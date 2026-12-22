using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Globalization;
using System.Linq;
using System.Text;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;

// Shared engine of the operational reports (web/web_reports/report_view.aspx + report_export.aspx). Read-only: nothing here writes to the database.
//
// A report is a declarative ReportDef (ReportDefs.cs): a SELECT list, a FROM clause, a fixed WHERE, and the expressions the engine uses for the mandatory
// filters. The engine adds the filters, wraps the result as a derived table "x" and runs
//   - one summary query (row count + the cards, aggregated over ALL rows that match the filters, never just the current page),
//   - one page query (ORDER BY a whitelisted column + LIMIT), or all rows for the Excel export.
// Mandatory filters on every report: warehouse (limited to the user's tbl_user_branches; "all" = every accessible warehouse) and a date range.
// Every select list must expose the columns "id" (unique per row) and "oid" (the id of the document that the reference links to).

public class ReportCol
{
    public string Key;
    public string Title;
    // text, date (yyyy-MM-dd), int, qty (3 decimals), money (2 decimals), pct (2 decimals), hidden
    public string Type;
    public bool Total;
    public bool Sort = true;
    // Link template; {column key} placeholders are replaced with the row's values, for example "../web_sales/manageorders.aspx?orderId={oid}".
    public string Link;
    public string Tip;

    public static ReportCol Text(string key, string title) { return new ReportCol { Key = key, Title = title, Type = "text" }; }
    public static ReportCol Ref(string key, string title, string link) { return new ReportCol { Key = key, Title = title, Type = "text", Link = link }; }
    public static ReportCol Date(string key, string title) { return new ReportCol { Key = key, Title = title, Type = "date" }; }
    public static ReportCol Int(string key, string title, bool total = false) { return new ReportCol { Key = key, Title = title, Type = "int", Total = total }; }
    public static ReportCol Qty(string key, string title, bool total = false) { return new ReportCol { Key = key, Title = title, Type = "qty", Total = total }; }
    public static ReportCol Money(string key, string title, bool total = false) { return new ReportCol { Key = key, Title = title, Type = "money", Total = total }; }
    public static ReportCol Pct(string key, string title) { return new ReportCol { Key = key, Title = title, Type = "pct" }; }
    public static ReportCol Hidden(string key) { return new ReportCol { Key = key, Title = key, Type = "hidden", Sort = false }; }
    public ReportCol Hint(string tip) { Tip = tip; return this; }
}

public class ReportChoice
{
    public string Value;
    public string Label;
    // Condition applied when this choice is selected (a choice list without OptionsSql).
    public string Cond;
}

public class ReportFilter
{
    public string Key;
    public string Label;
    // Options from the database (select id, name ...) with Cond containing @v, or fixed Choices that carry their own condition.
    public string OptionsSql;
    public string Cond;
    public List<ReportChoice> Choices;
}

public class ReportCard
{
    public string Label;
    // Aggregate over the derived table x, for example "sum(x.net)".
    public string Expr;
    // int, qty, money, pct
    public string Fmt;
    public string Hint;
    public ReportCard(string label, string expr, string fmt, string hint)
    {
        Label = label; Expr = expr; Fmt = fmt; Hint = hint;
    }
}

public class ReportDef
{
    public string Key;
    public string Title;
    public string Description;
    // Permission checked on the page and on every page method (tbl_user_permissions.page_id).
    public int PageId;
    public string DateLabel;
    public string WhExpr;
    public string DateExpr;
    public string Select;
    public string From;
    public string Where;
    // Optional second level: select list over the filtered rows (alias b) for figures that are calculated from other calculated columns.
    public string Outer;
    public string[] SearchExprs;
    public string SearchHint;
    public List<ReportFilter> Filters = new List<ReportFilter>();
    public List<ReportCol> Cols = new List<ReportCol>();
    public List<ReportCard> Cards = new List<ReportCard>();
    public string DefaultSort;
    public string DefaultDir = "asc";
}

public class ReportException : Exception
{
    public ReportException(string message) : base(message) { }
}

public static class ReportEngine
{
    public const int MaxDays = 366;
    public const int MaxExportRows = 100000;

    static readonly object Gate = new object();
    static List<ReportDef> defs;

    public static List<ReportDef> All()
    {
        if (defs == null)
        {
            lock (Gate)
            {
                if (defs == null)
                    defs = ReportDefs.Build();
            }
        }
        return defs;
    }

    public static ReportDef Find(string key)
    {
        if (string.IsNullOrEmpty(key))
            return null;
        return All().FirstOrDefault(d => d.Key == key);
    }

    // ---------- helpers ----------
    sealed class Bag
    {
        readonly List<KeyValuePair<string, object>> items = new List<KeyValuePair<string, object>>();

        public string Add(string name, object value)
        {
            items.Add(new KeyValuePair<string, object>(name, value));
            return "@" + name;
        }

        public MySqlParameter[] Ps()
        {
            return items.Select(kv => new MySqlParameter(kv.Key, kv.Value ?? DBNull.Value)).ToArray();
        }
    }

    // Unlike mySqlConnection.SelectQuery this throws, so the page can show an error instead of an empty result.
    static DataTable Q(string sql, params MySqlParameter[] ps)
    {
        using (var con = new MySqlConnection(ConfigurationManager.AppSettings["db_connect_mysql"]))
        using (var cmd = new MySqlCommand(sql, con))
        {
            cmd.CommandTimeout = 120;
            if (ps != null && ps.Length > 0)
                cmd.Parameters.AddRange(ps);
            con.Open();
            var dt = new DataTable();
            using (var da = new MySqlDataAdapter(cmd))
                da.Fill(dt);
            return dt;
        }
    }

    static int I(object o) { return o == null || o == DBNull.Value ? 0 : Convert.ToInt32(o, CultureInfo.InvariantCulture); }
    static decimal D(object o) { return o == null || o == DBNull.Value ? 0m : Convert.ToDecimal(o, CultureInfo.InvariantCulture); }
    static string S(object o) { return o == null || o == DBNull.Value ? "" : Convert.ToString(o, CultureInfo.InvariantCulture); }

    static string EscapeLike(string s)
    {
        return s.Replace("\\", "\\\\").Replace("%", "\\%").Replace("_", "\\_");
    }

    sealed class Warehouse { public int Id; public string Name; }

    static List<Warehouse> Accessible(int staffId)
    {
        DataTable dt = Q("select tb.branch_id,tb.branch_name from tbl_branch tb where tb.branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff) "
            + "order by tb.branch_name,tb.branch_id", new MySqlParameter("@staff", staffId));
        return dt.Rows.Cast<DataRow>().Select(r => new Warehouse { Id = I(r["branch_id"]), Name = S(r["branch_name"]) }).ToList();
    }

    // ---------- request ----------
    sealed class Request
    {
        public List<Warehouse> Whs;
        public bool AllWarehouses;
        public DateTime From;
        public DateTime To;
        public string Search;
        public Dictionary<string, string> Extra = new Dictionary<string, string>();
        public string WarehouseName
        {
            get { return AllWarehouses ? "All Warehouses" : string.Join(", ", Whs.Select(w => w.Name).ToArray()); }
        }
    }

    static Request Parse(int staffId, ReportDef d, Dictionary<string, string> filters)
    {
        if (filters == null)
            filters = new Dictionary<string, string>();
        var r = new Request();
        List<Warehouse> accessible = Accessible(staffId);
        string wh = Get(filters, "wh");
        int id;
        if (wh == "" || wh == "all")
        {
            r.Whs = accessible;
            r.AllWarehouses = true;
        }
        else if (int.TryParse(wh, out id))
            r.Whs = accessible.Where(w => w.Id == id).ToList();
        else
            r.Whs = new List<Warehouse>();
        if (r.Whs.Count == 0)
            throw new ReportException("Select a warehouse you have access to.");

        string from = Get(filters, "from"), to = Get(filters, "to");
        if (from == "" || to == "")
            throw new ReportException("The From and To dates are required.");
        if (!DateTime.TryParseExact(from, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out r.From)
            || !DateTime.TryParseExact(to, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out r.To))
            throw new ReportException("The dates are not valid.");
        if (r.From > r.To)
            throw new ReportException("The From date cannot be after the To date.");
        if ((r.To - r.From).TotalDays >= MaxDays)
            throw new ReportException("The date range cannot be longer than " + MaxDays + " days.");

        r.Search = Get(filters, "search");
        foreach (ReportFilter f in d.Filters)
        {
            string v = Get(filters, f.Key);
            if (v != "")
                r.Extra[f.Key] = v;
        }
        return r;
    }

    static string Get(Dictionary<string, string> filters, string key)
    {
        string v;
        return filters.TryGetValue(key, out v) && v != null ? v.Trim() : "";
    }

    static string BaseSql(ReportDef d, Request r, Bag bag)
    {
        var w = new List<string>();
        if (!string.IsNullOrEmpty(d.Where))
            w.Add("(" + d.Where + ")");
        w.Add(d.WhExpr + " in (" + string.Join(",", r.Whs.Select(x => x.Id.ToString(CultureInfo.InvariantCulture)).ToArray()) + ")");
        w.Add(d.DateExpr + " >= " + bag.Add("dfrom", r.From) + " and " + d.DateExpr + " < " + bag.Add("dto", r.To.AddDays(1)));

        if (r.Search != "" && d.SearchExprs != null && d.SearchExprs.Length > 0)
        {
            string p = bag.Add("srch", "%" + EscapeLike(r.Search) + "%");
            w.Add("(" + string.Join(" or ", d.SearchExprs.Select(e => e + " like " + p).ToArray()) + ")");
        }

        int n = 0;
        foreach (ReportFilter f in d.Filters)
        {
            string v;
            if (!r.Extra.TryGetValue(f.Key, out v))
                continue;
            if (f.Choices != null)
            {
                ReportChoice c = f.Choices.FirstOrDefault(x => x.Value == v);
                if (c == null)
                    throw new ReportException("The " + f.Label + " filter is not valid.");
                w.Add("(" + c.Cond + ")");
            }
            else
                w.Add("(" + f.Cond.Replace("@v", bag.Add("f" + n++, v)) + ")");
        }

        string sql = "select " + d.Select + " from " + d.From + " where " + string.Join(" and ", w.ToArray());
        if (!string.IsNullOrEmpty(d.Outer))
            sql = "select " + d.Outer + " from (" + sql + ") b";
        return sql;
    }

    static object Cell(ReportCol c, object v)
    {
        if (v == null || v == DBNull.Value)
            return null;
        switch (c.Type)
        {
            case "int": return Math.Round(D(v), 0);
            case "qty": return Math.Round(D(v), 3);
            case "money": return Math.Round(D(v), 2);
            case "pct": return Math.Round(D(v), 2);
            case "hidden":
                return S(v);
            default: return S(v);
        }
    }

    static string Order(ReportDef d, string sortBy, string sortDir)
    {
        ReportCol col = d.Cols.FirstOrDefault(c => c.Key == sortBy && c.Sort);
        string key = col != null ? col.Key : d.DefaultSort;
        string dir = col != null ? (sortDir == "desc" ? "desc" : "asc") : d.DefaultDir;
        return "x.`" + key + "` " + dir + ",x.`id` " + dir;
    }

    // ---------- options ----------
    public static string Options(int staffId, ReportDef d)
    {
        var warehouses = Accessible(staffId).Select(w => new { id = w.Id, name = w.Name }).ToList();
        var filters = new List<object>();
        foreach (ReportFilter f in d.Filters)
        {
            List<object> options;
            if (f.Choices != null)
                options = f.Choices.Select(c => (object)new { id = c.Value, name = c.Label }).ToList();
            else
                options = Q(f.OptionsSql).Rows.Cast<DataRow>().Select(r => (object)new { id = S(r[0]), name = S(r[1]) }).ToList();
            filters.Add(new { key = f.Key, label = f.Label, options = options });
        }
        var cols = d.Cols.Select(c => new { key = c.Key, title = c.Title, type = c.Type, sort = c.Sort, link = c.Link, tip = c.Tip, total = c.Total }).ToList();
        var cards = d.Cards.Select(c => new { label = c.Label, fmt = c.Fmt, hint = c.Hint }).ToList();
        return JsonConvert.SerializeObject(new
        {
            key = d.Key, title = d.Title, description = d.Description, dateLabel = d.DateLabel, searchHint = d.SearchHint,
            warehouses = warehouses, filters = filters, cols = cols, cards = cards, defaultSort = d.DefaultSort, defaultDir = d.DefaultDir,
            maxDays = MaxDays
        });
    }

    // ---------- search ----------
    public static string Search(int staffId, ReportDef d, int page, int perpage, Dictionary<string, string> filters, string sortBy, string sortDir)
    {
        Request r;
        try
        {
            r = Parse(staffId, d, filters);
        }
        catch (ReportException ex)
        {
            return JsonConvert.SerializeObject(new { error = ex.Message });
        }

        if (perpage < 10 || perpage > 200)
            perpage = 25;
        var bag = new Bag();
        string baseSql = BaseSql(d, r, bag);

        var sel = new List<string> { "count(*) as cnt" };
        for (int i = 0; i < d.Cards.Count; i++)
            sel.Add("ifnull(" + d.Cards[i].Expr + ",0) as c" + i);
        DataRow s = Q("select " + string.Join(",", sel.ToArray()) + " from (" + baseSql + ") x", bag.Ps()).Rows[0];
        int count = I(s["cnt"]);
        var summary = new List<object>();
        for (int i = 0; i < d.Cards.Count; i++)
            summary.Add(new { label = d.Cards[i].Label, value = D(s["c" + i]), fmt = d.Cards[i].Fmt, hint = d.Cards[i].Hint });

        int pages = Math.Max(1, (count + perpage - 1) / perpage);
        if (page < 1) page = 1;
        if (page > pages) page = pages;

        var rows = new List<object[]>();
        if (count > 0)
        {
            DataTable dt = Q("select x.* from (" + baseSql + ") x order by " + Order(d, sortBy, sortDir) + " limit " + ((page - 1) * perpage) + "," + perpage, bag.Ps());
            foreach (DataRow row in dt.Rows)
                rows.Add(d.Cols.Select(c => Cell(c, row[c.Key])).ToArray());
        }

        return JsonConvert.SerializeObject(new
        {
            count = count, page = page, perpage = perpage, rows = rows, summary = summary, warehouse = r.WarehouseName,
            from = r.From.ToString("yyyy-MM-dd"), to = r.To.ToString("yyyy-MM-dd"), asOf = DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss")
        });
    }

    // ---------- export ----------
    // Every row that matches the filters (not just the screen's page), in the screen's sort order, capped at MaxExportRows.
    public static DataTable Export(int staffId, ReportDef d, Dictionary<string, string> filters, string sortBy, string sortDir, out string warehouse, out DateTime from, out DateTime to)
    {
        Request r = Parse(staffId, d, filters);
        warehouse = r.WarehouseName;
        from = r.From;
        to = r.To;
        var bag = new Bag();
        string baseSql = BaseSql(d, r, bag);
        DataTable dt = Q("select x.* from (" + baseSql + ") x order by " + Order(d, sortBy, sortDir) + " limit " + MaxExportRows, bag.Ps());
        return dt;
    }
}
