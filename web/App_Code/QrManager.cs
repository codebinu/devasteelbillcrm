using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Globalization;
using System.Linq;
using System.Text;
using System.Web;

// QR Manager (web_inventory/qr_manager.aspx): lists the QR code batches and generates new ones. Read the batch listing and the generator together:
//  - One generation = one tbl_qr_code_header (start_series..end_series, created_by, is_printed = 0) + one tbl_qr_code_details row per serial (header_id, series_number;
//    batch_id, item_master_id, mapped_by and mapped_at stay NULL until the QR is mapped to a batch).
//  - The serial series continues from tbl_qr_code_details.series_number (NOT its id, which is a surrogate key), starting at 100001. series_number is UNIQUE, so a duplicate can never be stored.
//  - The number of mapped QR codes of a batch is tbl_qr_code_header.mapped_count, maintained by triggers on tbl_qr_code_details (qr-header-mapped-count.sql), so the list never counts details.
//  - Generation takes a MySQL user lock around "read the last serial + insert" so concurrent requests are queued instead of racing, and writes header and details in ONE transaction.
public class QrException : Exception
{
    public QrException(string message) : base(message) { }
}

public static partial class QrManager
{
    // Same permission as the other Inventory pages (Item Master / Batch Master).
    public const int PageId = 12;
    public const long FirstSerial = 100001;
    public const int MaxPerRun = 10000;
    const int InsertChunk = 500;
    const string ErrorLog = "qrmanagererror";
    const string DateFmt = "'%Y-%m-%d %H:%i:%s'";

    const string TotalSql = "(h.end_series-h.start_series+1)";
    // Kept by the triggers of qr-header-mapped-count.sql; never counted from tbl_qr_code_details.
    const string MappedSql = "h.mapped_count";
    const string ListFrom = " from tbl_qr_code_header h ";

    // ---------- database helpers ----------
    static MySqlConnection Open()
    {
        var con = new MySqlConnection(ConfigurationManager.AppSettings["db_connect_mysql"]);
        con.Open();
        return con;
    }

    static MySqlParameter P(string n, object v) { return new MySqlParameter(n, v ?? DBNull.Value); }

    static DataTable Q(string sql, params MySqlParameter[] ps)
    {
        using (MySqlConnection con = Open())
        using (var cmd = new MySqlCommand(sql, con))
        {
            cmd.CommandTimeout = 60;
            if (ps != null && ps.Length > 0)
                cmd.Parameters.AddRange(ps);
            var dt = new DataTable();
            using (var da = new MySqlDataAdapter(cmd))
                da.Fill(dt);
            return dt;
        }
    }

    static List<MySqlParameter> Clone(List<MySqlParameter> source)
    {
        return source.Select(p => new MySqlParameter(p.ParameterName, p.Value)).ToList();
    }

    static int I(object o) { return o == null || o == DBNull.Value ? 0 : Convert.ToInt32(o, CultureInfo.InvariantCulture); }
    static long L(object o) { return o == null || o == DBNull.Value ? 0L : Convert.ToInt64(o, CultureInfo.InvariantCulture); }
    static decimal D(object o) { return o == null || o == DBNull.Value ? 0m : Convert.ToDecimal(o, CultureInfo.InvariantCulture); }
    static string S(object o) { return o == null || o == DBNull.Value ? "" : Convert.ToString(o, CultureInfo.InvariantCulture); }
    static string EscapeLike(string s) { return s.Replace("\\", "\\\\").Replace("%", "\\%").Replace("_", "\\_"); }

    static bool TryDate(string v, out DateTime d)
    {
        return DateTime.TryParseExact((v ?? "").Replace("/", "-"), "dd-MM-yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out d);
    }

    // A MySQL user lock; released when disposed. Generations queue on it so two requests can never read the same last serial.
    sealed class NamedLock : IDisposable
    {
        readonly MySqlConnection con;
        readonly string name;

        public NamedLock(MySqlConnection con, string suffix)
        {
            this.con = con;
            string db = con.Database ?? "";
            name = (db.Length > 40 ? db.Substring(0, 40) : db) + ":" + suffix;
            using (var cmd = new MySqlCommand("select get_lock(@n,20)", con))
            {
                cmd.Parameters.Add(P("@n", name));
                if (Convert.ToInt32(cmd.ExecuteScalar() ?? 0, CultureInfo.InvariantCulture) != 1)
                    throw new QrException("Another QR generation is in progress. Please try again in a moment.");
            }
        }

        public void Dispose()
        {
            try
            {
                using (var cmd = new MySqlCommand("select release_lock(@n)", con))
                {
                    cmd.Parameters.Add(P("@n", name));
                    cmd.ExecuteScalar();
                }
            }
            catch (Exception ex) { new LogClass(ErrorLog).write(ex); }
        }
    }

    // ---------- access ----------
    // The application stores branch-local times (tbl_branch.branch_timezone, see BranchClock), never the database clock, so every QR timestamp is the current time of the
    // user's branch (the one selected at login, which must be one of the user's warehouses).
    static DateTime BranchNow(MySqlConnection con, int staffId)
    {
        HttpCookie c = HttpContext.Current == null ? null : HttpContext.Current.Request.Cookies["invntrystaffBranchId"];
        int branchId;
        if (c == null || !int.TryParse(HttpUtility.UrlDecode(c.Value), out branchId) || branchId <= 0)
            throw new QrException("Your warehouse is not selected. Please sign in again.");
        string tz;
        using (var cmd = new MySqlCommand("select b.branch_timezone from tbl_branch b inner join tbl_user_branches ub on ub.branch_id=b.branch_id where ub.user_id=@u and b.branch_id=@b", con))
        {
            cmd.Parameters.Add(P("@u", staffId));
            cmd.Parameters.Add(P("@b", branchId));
            tz = S(cmd.ExecuteScalar());
        }
        try { return BranchClock.FromBranchTimeZone(tz, branchId); }
        catch (InvalidOperationException ex) { throw new QrException(ex.Message); }
    }

    // Page methods bypass Page_Load, so the login cookies and the page permission are checked again here.
    public static int Staff()
    {
        int staff = BatchTrace.AuthorizedStaffId(PageId);
        if (staff <= 0)
            throw new QrException("Your session has expired or you do not have access. Please sign in again.");
        return staff;
    }

    // A message meant for the user (QrException) is returned as is; anything else is logged.
    static string Respond(Func<object> action)
    {
        try
        {
            return JsonConvert.SerializeObject(action());
        }
        catch (QrException ex)
        {
            return JsonConvert.SerializeObject(new { ok = false, message = ex.Message });
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            return JsonConvert.SerializeObject(new { ok = false, message = "The request could not be completed. Please try again." });
        }
    }

    // For the listing: "E" tells the page (TB.ajax) that the request failed.
    static string RespondList(Func<string> action)
    {
        try
        {
            return action();
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            return "E";
        }
    }

    public static string ApiOptions() { return RespondList(() => Options(Staff())); }

    public static string ApiSearch(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return RespondList(() => Search(Staff(), page, perpage, filters, sortBy, sortDir));
    }

    // What the modal shows before generating; the real range is decided again, under the lock, by Generate.
    public static string ApiNextSerial() { return Respond(() => { Staff(); return new { ok = true, start = NextSerial(null, null), max = MaxPerRun }; }); }

    public static string ApiGenerate(int count) { return Respond(() => Generate(Staff(), count)); }

    public static string ApiBatch(int headerId) { return Respond(() => Batch(Staff(), headerId)); }

    public static string ApiSearchQrs(int headerId, int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return RespondList(() => SearchQrs(Staff(), headerId, page, perpage, filters, sortBy, sortDir));
    }

    // ---------- serials ----------
    // The last serial in use + 1: the greater of the details' series_number and the headers' end_series (a header whose details were removed still owns its range).
    static long NextSerial(MySqlConnection con, MySqlTransaction tx)
    {
        const string sql = "select greatest(ifnull((select max(series_number) from tbl_qr_code_details),0),"
            + "ifnull((select max(end_series) from tbl_qr_code_header),0)," + "100000)+1";
        if (con == null)
            return L(Q(sql).Rows[0][0]);
        using (var cmd = new MySqlCommand(sql, con, tx))
            return L(cmd.ExecuteScalar());
    }

    public static object Generate(int staffId, int count)
    {
        if (count < 1)
            throw new QrException("Enter the number of QR codes to generate.");
        if (count > MaxPerRun)
            throw new QrException("At most " + MaxPerRun + " QR codes can be generated at a time.");

        using (MySqlConnection con = Open())
        using (new NamedLock(con, "qr_generate"))
        {
            DateTime now = BranchNow(con, staffId);
            MySqlTransaction tx = con.BeginTransaction();
            try
            {
                long start = NextSerial(con, tx);
                long end = start + count - 1;

                long headerId;
                using (var cmd = new MySqlCommand("insert into tbl_qr_code_header (start_series,end_series,is_printed,created_by,created_at) values (@s,@e,0,@u,@t)", con, tx))
                {
                    cmd.Parameters.Add(P("@s", start));
                    cmd.Parameters.Add(P("@e", end));
                    cmd.Parameters.Add(P("@u", staffId));
                    cmd.Parameters.Add(P("@t", now));
                    cmd.ExecuteNonQuery();
                    headerId = cmd.LastInsertedId;
                }

                // The serials are numbers generated here, so they are written as literals; the header id is a parameter.
                for (long from = start; from <= end; from += InsertChunk)
                {
                    long to = Math.Min(from + InsertChunk - 1, end);
                    var sql = new StringBuilder("insert into tbl_qr_code_details (header_id,series_number,batch_id,item_master_id,mapped_by,mapped_at) values ");
                    for (long s = from; s <= to; s++)
                        sql.Append(s == from ? "" : ",").Append("(@h,").Append(s.ToString(CultureInfo.InvariantCulture)).Append(",null,null,null,null)");
                    using (var cmd = new MySqlCommand(sql.ToString(), con, tx))
                    {
                        cmd.CommandTimeout = 120;
                        cmd.Parameters.Add(P("@h", headerId));
                        cmd.ExecuteNonQuery();
                    }
                }

                tx.Commit();
                return new { ok = true, id = headerId, start = start, end = end, count = count };
            }
            catch (MySqlException ex)
            {
                Rollback(tx);
                if (ex.Number == 1062)
                    throw new QrException("These serial numbers were just taken by another generation. Please try again.");
                throw;
            }
            catch
            {
                Rollback(tx);
                throw;
            }
            finally
            {
                tx.Dispose();
            }
        }
    }

    static void Rollback(MySqlTransaction tx)
    {
        try { tx.Rollback(); }
        catch (Exception ex) { new LogClass(ErrorLog).write(ex); }
    }

    // ---------- filter options ----------
    static string Options(int staffId)
    {
        DataTable users = Q("select u.user_id,u.first_name,u.last_name from tbl_user_details u where u.user_id in (select h.created_by from tbl_qr_code_header h) order by u.first_name,u.last_name");
        return JsonConvert.SerializeObject(new
        {
            users = users.Rows.Cast<DataRow>().Select(r => new { id = I(r["user_id"]), name = (S(r["first_name"]) + " " + S(r["last_name"])).Trim() })
        });
    }

    // ---------- list ----------
    // One row per generation (header).
    static string Search(int staffId, int page, int perpage, Dictionary<string, string> filters, string sortBy, string sortDir)
    {
        if (filters == null) filters = new Dictionary<string, string>();
        if (page < 1) page = 1;
        if (perpage != 25 && perpage != 50 && perpage != 100) perpage = 25;

        var ps = new List<MySqlParameter>();
        string cond = " where 1=1";
        string v;
        int n;
        long serial;
        DateTime d;
        if (filters.TryGetValue("search", out v) && v.Trim() != "")
        {
            v = v.Trim();
            // A batch number, a QR serial inside the batch's range, or the name of the user who generated it.
            cond += " and (cast(h.id as char)=@sx or (@sn is not null and h.start_series<=@sn and h.end_series>=@sn) or exists (select 1 from tbl_user_details u "
                + "where u.user_id=h.created_by and concat_ws(' ',u.first_name,u.last_name) like @s))";
            ps.Add(P("@s", "%" + EscapeLike(v) + "%"));
            ps.Add(P("@sx", v.TrimStart('#')));
            ps.Add(P("@sn", long.TryParse(v.TrimStart('#'), NumberStyles.None, CultureInfo.InvariantCulture, out serial) ? (object)serial : null));
        }
        if (filters.TryGetValue("from_date", out v) && TryDate(v, out d))
        {
            cond += " and h.created_at >= @from";
            ps.Add(P("@from", d.Date));
        }
        if (filters.TryGetValue("to_date", out v) && TryDate(v, out d))
        {
            cond += " and h.created_at < @to";
            ps.Add(P("@to", d.Date.AddDays(1)));
        }
        if (filters.TryGetValue("printed", out v))
        {
            if (v == "1") cond += " and ifnull(h.is_printed,0)=1";
            else if (v == "0") cond += " and ifnull(h.is_printed,0)=0";
        }
        if (filters.TryGetValue("mapping", out v))
        {
            if (v == "none") cond += " and " + MappedSql + "=0";
            else if (v == "partial") cond += " and " + MappedSql + ">0 and " + MappedSql + "<" + TotalSql;
            else if (v == "full") cond += " and " + MappedSql + ">=" + TotalSql;
        }
        if (filters.TryGetValue("user", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and h.created_by=@user";
            ps.Add(P("@user", n));
        }

        DataTable summary = Q("select count(*) as c,ifnull(sum(" + TotalSql + "),0) as qr,ifnull(sum(ifnull(h.is_printed,0)=1),0) as pr,ifnull(sum(" + MappedSql + "),0) as mp" + ListFrom + cond, Clone(ps).ToArray());
        int count = I(summary.Rows[0]["c"]);
        if (count == 0)
            return JsonConvert.SerializeObject(new { count = 0, qr = 0, printed = 0, mapped = 0, rows = new object[0] });

        string key;
        switch (sortBy)
        {
            case "id": key = "h.id"; break;
            case "start": key = "h.start_series"; break;
            case "qty": key = TotalSql; break;
            case "mapped": key = "mapped"; break;
            case "printed": key = "ifnull(h.is_printed,0)"; break;
            case "user": key = "user_name"; break;
            default: key = "h.created_at"; break;
        }
        string dir = (sortDir ?? "").ToLower() == "asc" ? "asc" : "desc";
        int offset = (page - 1) * perpage;

        DataTable dt = Q("select h.id,h.start_series,h.end_series," + TotalSql + " as qty," + MappedSql + " as mapped,ifnull(h.is_printed,0) as is_printed,"
            + "date_format(h.created_at," + DateFmt + ") as created_at,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.created_by) as user_name"
            + ListFrom + cond + " order by " + key + " " + dir + ",h.id desc limit " + offset + "," + perpage, Clone(ps).ToArray());

        var rows = dt.Rows.Cast<DataRow>().Select(r => new
        {
            id = I(r["id"]),
            start = L(r["start_series"]),
            end = L(r["end_series"]),
            qty = L(r["qty"]),
            mapped = L(r["mapped"]),
            printed = I(r["is_printed"]) == 1,
            created = S(r["created_at"]),
            user = S(r["user_name"])
        }).ToList();
        return JsonConvert.SerializeObject(new { count = count, qr = L(summary.Rows[0]["qr"]), printed = I(summary.Rows[0]["pr"]), mapped = L(summary.Rows[0]["mp"]), rows = rows });
    }

    // ---------- one batch and its QR codes (web_inventory/qr_batch.aspx) ----------
    static object Batch(int staffId, int headerId)
    {
        DataTable dt = Q("select h.id,h.start_series,h.end_series," + TotalSql + " as qty," + MappedSql + " as mapped,ifnull(h.is_printed,0) as is_printed,"
            + "date_format(h.created_at," + DateFmt + ") as created_at,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.created_by) as user_name"
            + ListFrom + "where h.id=@id", P("@id", headerId));
        if (dt.Rows.Count == 0)
            throw new QrException("The QR batch was not found.");
        DataRow r = dt.Rows[0];
        return new { ok = true, id = I(r["id"]), start = L(r["start_series"]), end = L(r["end_series"]), qty = L(r["qty"]), mapped = L(r["mapped"]), printed = I(r["is_printed"]) == 1, created = S(r["created_at"]), user = S(r["user_name"]) };
    }

    // One row per QR code of the batch; the item, batch and user are only filled once the QR is mapped.
    static string SearchQrs(int staffId, int headerId, int page, int perpage, Dictionary<string, string> filters, string sortBy, string sortDir)
    {
        if (filters == null) filters = new Dictionary<string, string>();
        if (page < 1) page = 1;
        if (perpage != 25 && perpage != 50 && perpage != 100 && perpage != 200) perpage = 50;

        const string from = " from tbl_qr_code_details d left join tbl_item_master im on im.itm_id=d.item_master_id left join tbl_item_batch bt on bt.itbh_id=d.batch_id "
            + "left join tbl_user_details u on u.user_id=d.mapped_by ";
        var ps = new List<MySqlParameter> { P("@h", headerId) };
        string cond = " where d.header_id=@h";
        string v;
        DateTime dt;
        if (filters.TryGetValue("search", out v) && v.Trim() != "")
        {
            // A serial number (or part of it), or text of the mapped item / batch.
            cond += " and (cast(d.series_number as char) like @s or im.itm_name like @s or im.itm_code like @s or bt.itbh_no like @s or bt.itbh_custbatchid like @s)";
            ps.Add(P("@s", "%" + EscapeLike(v.Trim()) + "%"));
        }
        if (filters.TryGetValue("status", out v))
        {
            if (v == "mapped") cond += " and d.mapped_at is not null";
            else if (v == "unmapped") cond += " and d.mapped_at is null";
        }
        if (filters.TryGetValue("from_date", out v) && TryDate(v, out dt))
        {
            cond += " and d.mapped_at >= @from";
            ps.Add(P("@from", dt.Date));
        }
        if (filters.TryGetValue("to_date", out v) && TryDate(v, out dt))
        {
            cond += " and d.mapped_at < @to";
            ps.Add(P("@to", dt.Date.AddDays(1)));
        }

        DataTable summary = Q("select count(*) as c,ifnull(sum(d.mapped_at is not null),0) as mp" + from + cond, Clone(ps).ToArray());
        int count = I(summary.Rows[0]["c"]);
        if (count == 0)
            return JsonConvert.SerializeObject(new { count = 0, mapped = 0, rows = new object[0] });

        string key;
        switch (sortBy)
        {
            case "status": key = "(d.mapped_at is not null)"; break;
            case "item": key = "im.itm_name"; break;
            case "batch": key = "bt.itbh_no"; break;
            case "user": key = "user_name"; break;
            case "mapped_at": key = "d.mapped_at"; break;
            default: key = "d.series_number"; break;
        }
        string dir = (sortDir ?? "").ToLower() == "asc" ? "asc" : "desc";
        int offset = (page - 1) * perpage;

        DataTable rowsDt = Q("select d.id,d.series_number,d.item_master_id,im.itm_name,im.itm_code,d.batch_id," + BatchLabel.Sql("bt") + " as batch_no,"
            + "concat_ws(' ',u.first_name,u.last_name) as user_name,date_format(d.mapped_at," + DateFmt + ") as mapped_at"
            + from + cond + " order by " + key + " " + dir + ",d.series_number asc limit " + offset + "," + perpage, Clone(ps).ToArray());

        var rows = rowsDt.Rows.Cast<DataRow>().Select(r => new
        {
            id = I(r["id"]),
            serial = L(r["series_number"]),
            mapped = S(r["mapped_at"]) != "",
            itemId = I(r["item_master_id"]),
            item = S(r["itm_name"]),
            code = S(r["itm_code"]),
            batchId = I(r["batch_id"]),
            batch = S(r["batch_no"]),
            user = S(r["user_name"]),
            mappedAt = S(r["mapped_at"])
        }).ToList();
        return JsonConvert.SerializeObject(new { count = count, mapped = I(summary.Rows[0]["mp"]), rows = rows });
    }
}
