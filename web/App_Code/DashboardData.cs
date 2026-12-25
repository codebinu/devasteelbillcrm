using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using System.Web;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;

// Read-only data of the dashboard (dashboard.aspx). Nothing here writes to the database.
//
// The page renders without touching the database; the browser then asks for three independent pieces, so nothing blocks the login:
//  - Init:    who is logged in, the warehouses of the user and the page permissions (tbl_user_permissions.page_id) the user may read.
//  - Summary: figures of one warehouse that come from indexed, aggregate queries (run in parallel); one failing query only hides its card.
//  - Extras:  figures that scan more rows (outstanding receivable, QR codes); requested after the summary is on screen.
// Every call re-checks the login cookies against the database and the warehouse against tbl_user_branches, like the other page methods.
public static class DashboardData
{
    // Page permissions that guard the figures shown (same ids as the pages the cards link to).
    const int PurchasePage = 4, TransferPage = 7, QrPage = 12, StockPage = 13;

    const int InvoiceNotDelivered0 = 0, InvoiceDispatched = 1;
    const int RecentOrders = 8;
    const string InvoiceWhere = "sm.sm_delivery_status not in (4,5) and ifnull(sm.sm_is_inter_stock_transfer_invoice,0)=0 and ifnull(sm.sm_invoice_no,'')<>''";

    sealed class Caller
    {
        public int UserId, TypeId;
        public string Name = "";
        public HashSet<int> Pages = new HashSet<int>();
        public string Timezone = "";
        public bool BranchAllowed = true;
        public bool Has(int page) { return Pages.Contains(page); }
        // Sales staff (user type 2) only see their own orders and invoices.
        public bool OwnOnly { get { return TypeId == 2; } }
    }

    // ---------- helpers ----------
    static MySqlParameter P(string n, object v) { return new MySqlParameter(n, v ?? DBNull.Value); }

    static DataTable Q(string sql, params MySqlParameter[] ps)
    {
        using (var con = new MySqlConnection(ConfigurationManager.AppSettings["db_connect_mysql"]))
        using (var cmd = new MySqlCommand(sql, con))
        {
            cmd.CommandTimeout = 30;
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
    static long L(object o) { return o == null || o == DBNull.Value ? 0L : Convert.ToInt64(o, CultureInfo.InvariantCulture); }
    static decimal D(object o) { return o == null || o == DBNull.Value ? 0m : Convert.ToDecimal(o, CultureInfo.InvariantCulture); }
    static string S(object o) { return o == null || o == DBNull.Value ? "" : Convert.ToString(o, CultureInfo.InvariantCulture); }

    // A failing query (for example a table of a script that has not been run) hides its card instead of the whole dashboard.
    static object Safe(Func<object> read)
    {
        try { return read(); }
        catch (Exception) { return null; }
    }

    static string Fail(string message) { return JsonConvert.SerializeObject(new { ok = false, error = message }); }

    static string Cookie(string name)
    {
        HttpContext ctx = HttpContext.Current;
        HttpCookie c = ctx == null ? null : ctx.Request.Cookies[name];
        return c == null ? "" : HttpUtility.UrlDecode(c.Value) ?? "";
    }

    // Checks the login cookies and, when branchId > 0, whether the user may use the warehouse (BranchAllowed). Returns null when the login is not valid.
    static Caller Authenticate(int branchId)
    {
        string user = Cookie("invntrystaffName"), pass = Cookie("invntrystaffPassword");
        if (user == "" || pass == "")
            return null;
        DataTable u = Q("select user_id,user_type,first_name,last_name from tbl_user_details where user_name=@n and password=@p limit 1", P("@n", user), P("@p", pass));
        if (u.Rows.Count == 0)
            return null;
        var c = new Caller
        {
            UserId = I(u.Rows[0]["user_id"]),
            TypeId = I(u.Rows[0]["user_type"]),
            Name = (S(u.Rows[0]["first_name"]) + " " + S(u.Rows[0]["last_name"])).Trim()
        };
        foreach (DataRow r in Q("select page_id from tbl_user_permissions where user_type=@t and read_action='1'", P("@t", c.TypeId)).Rows)
            c.Pages.Add(I(r["page_id"]));
        if (branchId > 0)
        {
            DataTable b = Q("select b.branch_timezone from tbl_branch b inner join tbl_user_branches ub on ub.branch_id=b.branch_id where ub.user_id=@u and b.branch_id=@b limit 1",
                P("@u", c.UserId), P("@b", branchId));
            if (b.Rows.Count == 0)
            {
                c.BranchAllowed = false;
                return c;
            }
            c.Timezone = S(b.Rows[0]["branch_timezone"]);
        }
        return c;
    }

    // "Now" in the warehouse's time zone; the server time when the zone is missing or unknown.
    static DateTime LocalNow(string timezone)
    {
        try { return TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, TimeZoneInfo.FindSystemTimeZoneById(timezone)); }
        catch (Exception) { return DateTime.Now; }
    }

    // ---------- Init ----------
    public static string Init()
    {
        try
        {
            Caller c = Authenticate(0);
            if (c == null)
                return Fail("login");
            DataTable b = Q("select tb.branch_id,tb.branch_name,tb.branch_timezone,tb.branch_countryid from tbl_branch tb inner join tbl_user_branches ub on ub.branch_id=tb.branch_id "
                + "where ub.user_id=@u order by tb.branch_name,tb.branch_id", P("@u", c.UserId));
            return JsonConvert.SerializeObject(new
            {
                ok = true,
                name = c.Name,
                typeId = c.TypeId,
                pages = c.Pages.OrderBy(x => x),
                branches = b.Rows.Cast<DataRow>().Select(r => new { id = I(r["branch_id"]), name = S(r["branch_name"]), tz = S(r["branch_timezone"]), country = S(r["branch_countryid"]) })
            });
        }
        catch (Exception)
        {
            return Fail("error");
        }
    }

    // ---------- Summary ----------
    public static string Summary(int branchId)
    {
        try
        {
            Caller c = Authenticate(branchId);
            if (c == null)
                return Fail("login");
            if (!c.BranchAllowed)
                return Fail("branch");

            DateTime now = LocalNow(c.Timezone), today = now.Date, tomorrow = today.AddDays(1);
            DateTime month = new DateTime(today.Year, today.Month, 1), nextMonth = month.AddMonths(1);
            string ownOrder = c.OwnOnly ? " and smo.smo_userid=@u" : "";
            string ownInvoice = c.OwnOnly ? " and sm.sm_userid=@u" : "";

            Func<MySqlParameter[]> dates = () => new[] { P("@b", branchId), P("@u", c.UserId), P("@m", month), P("@nm", nextMonth), P("@t", today), P("@t2", tomorrow) };

            var orders = Task.Run(() => Safe(() =>
            {
                DataTable dt = Q("select smo.smo_delivery_status as s,count(*) as n,"
                    + "ifnull(sum(case when smo.smo_date>=@m and smo.smo_date<@nm then 1 else 0 end),0) as mc,"
                    + "ifnull(sum(case when smo.smo_date>=@m and smo.smo_date<@nm then ifnull(smo.smo_netamount,0) else 0 end),0) as mv "
                    + "from tbl_sales_master_order smo where smo.branch_id=@b" + ownOrder + " group by smo.smo_delivery_status", dates());
                var byStatus = new Dictionary<string, long>();
                long monthCount = 0;
                decimal monthValue = 0;
                foreach (DataRow r in dt.Rows)
                {
                    int s = I(r["s"]);
                    byStatus[s.ToString(CultureInfo.InvariantCulture)] = L(r["n"]);
                    // Drafts and cancelled orders are not business done in the month.
                    if (s != SalesOrderStatus.Draft && !SalesOrderStatus.IsCancelled(s))
                    {
                        monthCount += L(r["mc"]);
                        monthValue += D(r["mv"]);
                    }
                }
                return new { byStatus, monthCount, monthValue };
            }));

            var invoices = Task.Run(() => Safe(() =>
            {
                DataRow r = Q("select ifnull(sum(case when sm.sm_date>=@t and sm.sm_date<@t2 then 1 else 0 end),0) as tc,"
                    + "ifnull(sum(case when sm.sm_date>=@t and sm.sm_date<@t2 then ifnull(sm.sm_netamount,0) else 0 end),0) as tv,"
                    + "ifnull(sum(case when sm.sm_date>=@m and sm.sm_date<@nm then 1 else 0 end),0) as mc,"
                    + "ifnull(sum(case when sm.sm_date>=@m and sm.sm_date<@nm then ifnull(sm.sm_netamount,0) else 0 end),0) as mv,"
                    + "ifnull(sum(case when sm.sm_delivery_status in (" + InvoiceNotDelivered0 + "," + InvoiceDispatched + ") then 1 else 0 end),0) as aw "
                    + "from tbl_sales_master sm where sm.branch_id=@b and " + InvoiceWhere + ownInvoice
                    + " and (sm.sm_date>=@m or sm.sm_delivery_status in (" + InvoiceNotDelivered0 + "," + InvoiceDispatched + "))", dates()).Rows[0];
                return new { todayCount = L(r["tc"]), todayValue = D(r["tv"]), monthCount = L(r["mc"]), monthValue = D(r["mv"]), awaitingDelivery = L(r["aw"]) };
            }));

            var recent = Task.Run(() => Safe(() =>
                Q("select smo.smo_id,ifnull(nullif(smo.smo_invoice_no,''),concat('#',smo.smo_id)) as no,date_format(smo.smo_date,'%d-%m-%Y') as d,smo.smo_delivery_status as s,"
                    + "ifnull(smo.smo_netamount,0) as amt,c.cust_name from tbl_sales_master_order smo left join tbl_customer c on c.cust_id=smo.cust_id "
                    + "where smo.branch_id=@b" + ownOrder + " order by smo.smo_id desc limit " + RecentOrders, dates())
                .Rows.Cast<DataRow>().Select(r => new
                {
                    id = I(r["smo_id"]),
                    no = S(r["no"]),
                    date = S(r["d"]),
                    customer = S(r["cust_name"]),
                    status = I(r["s"]),
                    statusName = SalesOrderStatus.Name(I(r["s"])),
                    statusCss = SalesOrderStatus.Css(I(r["s"])),
                    amount = D(r["amt"])
                }).ToList()));

            Task<object> purchases = !c.Has(PurchasePage) ? Task.FromResult<object>(null) : Task.Run(() => Safe(() =>
            {
                DataRow r = Q("select count(*) as n,ifnull(sum(pm.pm_netamount),0) as amt from tbl_purchase_master pm where pm.branch_id=@b and pm.pm_status=1 "
                    + "and ifnull(pm.pm_is_inter_stock_transfer_invoice,0)=0 and pm.pm_date>=@m and pm.pm_date<@nm", dates()).Rows[0];
                return new { monthCount = L(r["n"]), monthValue = D(r["amt"]) };
            }));

            Task<object> lowStock = !c.Has(StockPage) ? Task.FromResult<object>(null) : Task.Run(() => Safe(() =>
                (object)L(Q("select count(*) from tbl_itembranch_stock where branch_id=@b and itbs_stock<itbs_reorder", dates()).Rows[0][0])));

            Task<object> intraPending = !c.Has(TransferPage) ? Task.FromResult<object>(null) : Task.Run(() => Safe(() =>
                (object)L(Q("select count(*) from tbl_stock_transfer_intra_out_header h where h.stio_to_branchid_id=@b "
                    + "and not exists (select 1 from tbl_stock_transfer_intra_in_header i where i.stio_id=h.stio_id)", dates()).Rows[0][0])));

            Task.WaitAll(orders, invoices, recent, purchases, lowStock, intraPending);

            return JsonConvert.SerializeObject(new
            {
                ok = true,
                branchId,
                asOf = now.ToString("dd-MM-yyyy HH:mm", CultureInfo.InvariantCulture),
                monthName = month.ToString("MMMM yyyy", CultureInfo.InvariantCulture),
                orders = orders.Result,
                invoices = invoices.Result,
                recent = recent.Result,
                purchases = purchases.Result,
                lowStock = lowStock.Result,
                intraPending = intraPending.Result
            });
        }
        catch (Exception)
        {
            return Fail("error");
        }
    }

    // ---------- Extras ----------
    public static string Extras(int branchId)
    {
        try
        {
            Caller c = Authenticate(branchId);
            if (c == null)
                return Fail("login");
            if (!c.BranchAllowed)
                return Fail("branch");
            string ownInvoice = c.OwnOnly ? " and sm.sm_userid=@u" : "";
            Func<MySqlParameter[]> ps = () => new[] { P("@b", branchId), P("@u", c.UserId) };

            // Invoices of the warehouse that still have a balance to collect (debits - credits of their ledger rows, action type 1).
            var outstanding = Task.Run(() => Safe(() =>
            {
                DataRow r = Q("select count(*) as n,ifnull(sum(x.bal),0) as amt from (select sum(tr.dr)-sum(tr.cr) as bal from tbl_sales_master sm "
                    + "inner join tbl_transactions tr on tr.action_ref_id=sm.sm_id and tr.action_type=1 where sm.branch_id=@b and sm.sm_delivery_status not in (4,5)" + ownInvoice
                    + " group by sm.sm_id having sum(tr.dr)-sum(tr.cr)>0) x", ps()).Rows[0];
                return new { count = L(r["n"]), amount = D(r["amt"]) };
            }));

            Task<object> qr = !c.Has(QrPage) ? Task.FromResult<object>(null) : Task.Run(() => Safe(() =>
            {
                DataRow r = Q("select count(*) as batches,ifnull(sum(end_series-start_series+1),0) as total,ifnull(sum(mapped_count),0) as mapped,"
                    + "ifnull(sum(case when is_printed=1 then 0 else 1 end),0) as unprinted from tbl_qr_code_header").Rows[0];
                return new { batches = L(r["batches"]), total = L(r["total"]), mapped = L(r["mapped"]), unprintedBatches = L(r["unprinted"]) };
            }));

            Task.WaitAll(outstanding, qr);
            return JsonConvert.SerializeObject(new { ok = true, branchId, outstanding = outstanding.Result, qr = qr.Result });
        }
        catch (Exception)
        {
            return Fail("error");
        }
    }
}
