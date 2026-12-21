using commonfunction;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Globalization;
using System.Linq;

// Purchase Returns: goods sent back to a vendor against one completed purchase of a warehouse (web_purchase/purchasereturn.aspx, list_purchasereturns.aspx,
// manage_purchasereturns.aspx, printPurchaseReturn.aspx).
//  - New        : `sp_save_purchase_return_entry1.1` (live DB only, not in the repo) stores the return, takes the stock out of the batch and the warehouse at once (stock
//                 ledger action type 4) and debits the vendor ledger (tbl_transactions action type 4). It trusts its caller for prices, tax and numbering, accepts only whole
//                 quantities (INT) and a return without a purchase, so this class reads every price/tax/batch from the purchase line, requires the purchase and numbers the return.
//  - Edit       : the procedure has no edit. A return that is still Initiated can have its quantities changed, lines removed and its note changed; the difference is posted the way
//                 the procedure posts a return (batch, warehouse stock, stock ledger, vendor ledger), in ONE database transaction (PurchaseReturnEdit.cs).
//  - Status     : 1 Initiated, 2 Received (vendor received the goods), 3 Approved, 4 Cancelled. Receive and Approve only stamp the lines. Cancel puts the stock back in the batch and
//                 credits the vendor ledger again, from what the ledgers hold for this return, so it also undoes an edit.
//  - Stock rule : a batch can give back no more than its FREE stock (warehouse batch stock - active reservations), the same rule as the Intra Stock Transfer, and no more than the
//                 purchased quantity not returned yet. The procedure counts cancelled returns as returned too, so the page does the same, otherwise the procedure would refuse.
//  - Who        : the same permission page as the Sales Return page (38); the user must own the warehouse. Receive, Approve, Edit and Cancel follow the roles of the old pages (see Can*).
public class PurchaseReturnException : Exception
{
    public PurchaseReturnException(string message) : base(message) { }
}

public class PrBranch
{
    public int branchId;
    public string name;
}

public class PrVendor
{
    public int id;
    public string name, address, city, state, country, pin, phone, phone2, email, gst, pan;
    public decimal balance;
}

// What the user's own warehouses have bought from and returned to a vendor (completed purchases; cancelled returns are not counted).
public class PrVendorSummary
{
    public int purchases, returns, openReturns;
    public decimal purchased, returned;
    public string lastPurchase, lastReturn;
}

public class PrPurchase
{
    public int pmId;
    public string invoice, date;
    public decimal amount;
    public int returnable;
}

public class PrPurchaseLine
{
    public int piId, itbsId, itbhId, max;
    public string code, name, batch, uom, dim;
    public decimal purchased, returned, onHand, reserved, free, price, discountRate, taxRate, cess;
}

public class PrResult
{
    public bool ok;
    public string message;
    public int id;
}

public class PrSaveLine
{
    public int pmItemId { get; set; }
    public int qty { get; set; }
    public int type { get; set; }
}

public class PrSaveRequest
{
    public int branchId { get; set; }
    public int vendorId { get; set; }
    public int pmId { get; set; }
    public string sessionId { get; set; }
    public string returnDate { get; set; }
    public string description { get; set; }
    public List<PrSaveLine> lines { get; set; }
}

public class PrEditLine
{
    public int priId { get; set; }
    public int qty { get; set; }
    public int type { get; set; }
}

// Lines that are not listed are removed from the return.
public class PrEditRequest
{
    public int prmId { get; set; }
    public string version { get; set; }
    public string description { get; set; }
    public List<PrEditLine> lines { get; set; }
}

public class PrStatusRequest
{
    public int prmId { get; set; }
    public string action { get; set; }
}

public static partial class PurchaseReturn
{
    // Same permission as the Sales Return page, which the old purchase return page used.
    public const int PageId = 38;
    const string ErrorLog = "purchasereturnerror";
    const string Procedure = "sp_save_purchase_return_entry1.1";
    const int Initiated = 1, Received = 2, Approved = 3, Cancelled = 4;
    const int MaxQty = 999999999;

    // The procedure rejects a repeated session id, but only after the work started: a token already submitted by this process is refused first.
    static readonly HashSet<string> SubmittedTokens = new HashSet<string>();

    // ---------- database helpers ----------
    static MySqlConnection Open(bool userVariables)
    {
        var b = new MySqlConnectionStringBuilder(ConfigurationManager.AppSettings["db_connect_mysql"]);
        if (userVariables)
            b.AllowUserVariables = true;
        var con = new MySqlConnection(b.ConnectionString);
        con.Open();
        return con;
    }

    static MySqlParameter P(string n, object v) { return new MySqlParameter(n, v ?? DBNull.Value); }

    static DataTable Q(MySqlConnection con, MySqlTransaction tx, string sql, params MySqlParameter[] ps)
    {
        using (var cmd = new MySqlCommand(sql, con, tx))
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

    static DataTable Q(string sql, params MySqlParameter[] ps)
    {
        using (MySqlConnection con = Open(false))
            return Q(con, null, sql, ps);
    }

    static int X(MySqlConnection con, MySqlTransaction tx, string sql, params MySqlParameter[] ps)
    {
        using (var cmd = new MySqlCommand(sql, con, tx))
        {
            cmd.CommandTimeout = 60;
            if (ps != null && ps.Length > 0)
                cmd.Parameters.AddRange(ps);
            return cmd.ExecuteNonQuery();
        }
    }

    static int I(object o) { return o == null || o == DBNull.Value ? 0 : Convert.ToInt32(o, CultureInfo.InvariantCulture); }
    static decimal D(object o) { return o == null || o == DBNull.Value ? 0m : Convert.ToDecimal(o, CultureInfo.InvariantCulture); }
    static string S(object o) { return o == null || o == DBNull.Value ? "" : Convert.ToString(o, CultureInfo.InvariantCulture); }
    static string Name(object first, object last) { return (S(first) + " " + S(last)).Trim(); }
    static string EscapeLike(string s) { return s.Replace("\\", "\\\\").Replace("%", "\\%").Replace("_", "\\_"); }
    static string Cut(string s, int max) { return s.Length > max ? s.Substring(0, max) : s; }

    public static string Fmt(decimal v)
    {
        return v.ToString("0.###", CultureInfo.InvariantCulture);
    }

    // A MySQL user lock; released when disposed. Numbering and stock changes of a warehouse run under one, so two users cannot spend the same stock or take the same number.
    sealed class NamedLock : IDisposable
    {
        readonly MySqlConnection con;
        readonly string name;

        public NamedLock(MySqlConnection con, string suffix)
        {
            this.con = con;
            string db = con.Database ?? "";
            name = (db.Length > 40 ? db.Substring(0, 40) : db) + ":" + suffix;
            using (var cmd = new MySqlCommand("select get_lock(@n,15)", con))
            {
                cmd.Parameters.Add(P("@n", name));
                if (Convert.ToInt32(cmd.ExecuteScalar() ?? 0, CultureInfo.InvariantCulture) != 1)
                    throw new PurchaseReturnException("Another change to this " + (suffix.StartsWith("pret_br_") ? "warehouse" : "purchase return") + " is in progress. Please try again in a moment.");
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

    static NamedLock BranchLock(MySqlConnection con, int branchId) { return new NamedLock(con, "pret_br_" + branchId); }
    static NamedLock ReturnLock(MySqlConnection con, int prmId) { return new NamedLock(con, "pret_" + prmId); }
    // Return numbers are shared by the warehouses that use the same prefix and suffix, so the numbering has one lock.
    static NamedLock NumberLock(MySqlConnection con) { return new NamedLock(con, "pret_number"); }

    // ---------- access ----------
    // Page methods bypass Page_Load, so the login cookies and the page permission are checked again here.
    public static int Staff()
    {
        int staff = BatchTrace.AuthorizedStaffId(PageId);
        if (staff <= 0)
            throw new PurchaseReturnException("Your session has expired or you do not have access. Please sign in again.");
        return staff;
    }

    static HashSet<int> OwnBranches(MySqlConnection con, int staffId)
    {
        var set = new HashSet<int>();
        foreach (DataRow r in Q(con, null, "select branch_id from tbl_user_branches where user_id=@u", P("@u", staffId)).Rows)
            set.Add(I(r["branch_id"]));
        return set;
    }

    static void RequireOwnBranch(MySqlConnection con, int staffId, int branchId)
    {
        if (branchId <= 0)
            throw new PurchaseReturnException("Select the warehouse.");
        if (!OwnBranches(con, staffId).Contains(branchId))
            throw new PurchaseReturnException("You do not have access to this warehouse.");
    }

    static int UserType(MySqlConnection con, int staffId)
    {
        DataTable dt = Q(con, null, "select user_type from tbl_user_details where user_id=@u", P("@u", staffId));
        return dt.Rows.Count == 0 ? 0 : I(dt.Rows[0][0]);
    }

    // The roles of the old purchase return pages: admin (1) does everything, user type 2 handles Initiated returns, user type 4 receives them.
    public static bool CanEdit(int userType, int status) { return status == Initiated && (userType == 1 || userType == 2); }
    public static bool CanReceive(int userType, int status) { return status == Initiated && (userType == 1 || userType == 4); }
    public static bool CanApprove(int userType, int status) { return status == Received && userType == 1; }
    public static bool CanCancel(int userType, int status)
    {
        return (status == Initiated && (userType == 1 || userType == 2)) || ((status == Received || status == Approved) && userType == 1);
    }

    // Serializes the result for a page method; a message meant for the user (PurchaseReturnException) is returned as is, anything else is logged.
    public static string Respond(Func<object> action)
    {
        try
        {
            return JsonConvert.SerializeObject(action());
        }
        catch (PurchaseReturnException ex)
        {
            return JsonConvert.SerializeObject(new PrResult { message = ex.Message });
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            return JsonConvert.SerializeObject(new PrResult { message = "The request could not be completed. Please try again." });
        }
    }

    // For the listing: "E" tells the page (TB.ajax) that the request failed.
    public static string RespondList(Func<string> action)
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

    // ---------- clock ----------
    static DateTime BranchNow(MySqlConnection con, int branchId)
    {
        string tz = S(Q(con, null, "select branch_timezone from tbl_branch where branch_id=@b", P("@b", branchId)).Rows.Cast<DataRow>().Select(r => r[0]).FirstOrDefault());
        try { return BranchClock.FromBranchTimeZone(tz, branchId); }
        catch (InvalidOperationException ex) { throw new PurchaseReturnException(ex.Message); }
    }

    static string TodayOf(MySqlConnection con, int branchId)
    {
        return BranchNow(con, branchId).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
    }

    static DateTime ParseDate(string value, string what)
    {
        DateTime d;
        if (string.IsNullOrWhiteSpace(value) || !DateTime.TryParseExact(value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d))
            throw new PurchaseReturnException("Select a valid " + what + " date.");
        return d;
    }

    // ---------- warehouses and vendors ----------
    public static List<PrBranch> LoadBranches(int staffId)
    {
        return Q("select b.branch_id,b.branch_name from tbl_branch b where b.branch_id in (select branch_id from tbl_user_branches where user_id=@u) order by b.branch_name",
            P("@u", staffId)).Rows.Cast<DataRow>().Select(r => new PrBranch { branchId = I(r["branch_id"]), name = S(r["branch_name"]) }).ToList();
    }

    const string VendorColumns = "vn_id,vn_name,vn_address,vn_city,vn_state,vn_country,vn_pin,vn_phone1,vn_phone2,vn_email,vn_gst,vn_pan,vn_balance";

    static PrVendor ToVendor(DataRow r)
    {
        return new PrVendor
        {
            id = I(r["vn_id"]), name = S(r["vn_name"]), address = PlainText(S(r["vn_address"])), city = S(r["vn_city"]).Trim(), state = S(r["vn_state"]).Trim(), country = S(r["vn_country"]).Trim(),
            pin = S(r["vn_pin"]).Trim(), phone = S(r["vn_phone1"]).Trim(), phone2 = S(r["vn_phone2"]).Trim(), email = S(r["vn_email"]).Trim(), gst = S(r["vn_gst"]).Trim(), pan = S(r["vn_pan"]).Trim(),
            balance = D(r["vn_balance"])
        };
    }

    public static PrVendor LoadVendor(int vendorId)
    {
        DataTable dt = Q("select " + VendorColumns + " from tbl_vendor where vn_id=@v", P("@v", vendorId));
        return dt.Rows.Count == 0 ? null : ToVendor(dt.Rows[0]);
    }

    public static List<PrVendor> SearchVendors(string term)
    {
        term = (term ?? "").Trim();
        if (term.Length > 60)
            term = term.Substring(0, 60);
        return Q("select " + VendorColumns + " from tbl_vendor where vn_name like @t or vn_gst like @t or vn_phone1 like @t order by vn_name limit 20",
            P("@t", "%" + EscapeLike(term) + "%")).Rows.Cast<DataRow>().Select(ToVendor).ToList();
    }

    // Limited to the user's own warehouses, like everything else on these pages.
    public static PrVendorSummary VendorSummary(int staffId, int vendorId)
    {
        var scope = P("@u", staffId);
        DataRow p = Q("select count(*) as c,ifnull(sum(pm_netamount),0) as amt,date_format(max(pm_date),'%Y-%m-%d') as last from tbl_purchase_master "
            + "where vn_id=@v and pm_status=1 and branch_id in (select branch_id from tbl_user_branches where user_id=@u)", P("@v", vendorId), scope).Rows[0];
        DataRow r = Q("select count(*) as c,ifnull(sum(prm_amount),0) as amt,ifnull(sum(prm_status=1),0) as open,date_format(max(prm_date),'%Y-%m-%d') as last from tbl_purchase_return_master "
            + "where vendor_id=@v and prm_status<>4 and branch_id in (select branch_id from tbl_user_branches where user_id=@u)", P("@v", vendorId), P("@u", staffId)).Rows[0];
        return new PrVendorSummary
        {
            purchases = I(p["c"]), purchased = D(p["amt"]), lastPurchase = S(p["last"]),
            returns = I(r["c"]), returned = D(r["amt"]), openReturns = I(r["open"]), lastReturn = S(r["last"])
        };
    }

    // ---------- purchases and their returnable lines ----------
    // One row per batch line of the purchase, as the procedure sees it. Free stock = stock of the batch in the warehouse - every active reservation of the batch in that warehouse
    // (a reservation without a warehouse belongs to the batch's own); the same rule as the Intra Stock Transfer. The ledger and batch totals are what the procedure checks too.
    static readonly string PurchaseLineSql = "select pi.pi_id,pi.itbs_id,pi.itbh_id,pi.itm_code,pi.itm_name," + BatchLabel.Sql("b") + " as itbh_no,u.tum_name,pi.pi_qty,pi.pi_total,pi.pi_discount_rate,pi.pi_item_tax,pi.pi_item_cess,"
        + "pm.branch_tax_method,"
        + "ifnull((select sum(pr.pri_qty) from tbl_purchase_return_items pr where pr.pm_id=pi.pm_id and pr.itbs_id=pi.itbs_id and pr.itbh_id=pi.itbh_id),0) as returned,"
        + "ifnull(bb.ibhb_qty,0) as onhand,"
        + "ifnull((select sum(r.itbsr_qty) from tbl_item_batchstock_reserve r where r.itbh_id=b.itbh_id and ifnull(nullif(r.branch_id,0),b.branch_id)=pm.branch_id),0) as reserved,"
        + "ifnull(b.itbh_currentqty,0) as batchqty,"
        + "(select ifnull(sum(t.cr_qty-t.dr_qty),0) from tbl_stock_transactions t where t.itbs_id=pi.itbs_id) as ledger," + ItemDimension.Batch("b", "dimu") + " as dim "
        + "from tbl_purchase_items pi inner join tbl_purchase_master pm on pm.pm_id=pi.pm_id "
        + "inner join tbl_item_batch b on b.itbh_id=pi.itbh_id " + ItemDimension.BatchJoin("b", "dimu")
        + "left join tbl_itembranch_stock tis on tis.itbs_id=pi.itbs_id left join tbl_item_master m on m.itm_id=tis.itm_id left join tbl_item_uom u on u.tum_id=m.itsv_uom_purchase "
        + "left join tbl_item_batchbranch bb on bb.itbh_id=b.itbh_id and bb.branch_id=pm.branch_id "
        + "and bb.ibhb_id=(select min(x.ibhb_id) from tbl_item_batchbranch x where x.itbh_id=b.itbh_id and x.branch_id=pm.branch_id) ";

    // The most one line can give back now: whole units only (the procedure stores an INT), within what is left of the purchase, the free stock and the batch and ledger totals.
    static int MaxReturnable(decimal purchased, decimal returned, decimal free, decimal batchQty, decimal ledger)
    {
        decimal m = Math.Min(Math.Min(purchased - returned, free), Math.Min(batchQty, ledger));
        if (m < 1m)
            return 0;
        return m > MaxQty ? MaxQty : (int)Math.Floor(m);
    }

    static PrPurchaseLine ToPurchaseLine(DataRow r)
    {
        decimal purchased = D(r["pi_qty"]), onHand = D(r["onhand"]), reserved = D(r["reserved"]);
        decimal free = Math.Max(onHand - reserved, 0m);
        bool taxed = I(r["branch_tax_method"]) != 0;
        return new PrPurchaseLine
        {
            piId = I(r["pi_id"]), itbsId = I(r["itbs_id"]), itbhId = I(r["itbh_id"]), code = S(r["itm_code"]), name = S(r["itm_name"]),             batch = S(r["itbh_no"]), uom = S(r["tum_name"]), dim = S(r["dim"]),
            purchased = purchased, returned = D(r["returned"]), onHand = onHand, reserved = reserved, free = free,
            // pi_total is the tax-excluded value before discount, so the unit price is exact even when the purchase price included tax.
            price = purchased > 0m ? Math.Round(D(r["pi_total"]) / purchased, 4, MidpointRounding.AwayFromZero) : 0m,
            discountRate = D(r["pi_discount_rate"]), taxRate = taxed ? D(r["pi_item_tax"]) : 0m, cess = taxed ? D(r["pi_item_cess"]) : 0m,
            max = MaxReturnable(purchased, D(r["returned"]), free, D(r["batchqty"]), D(r["ledger"]))
        };
    }

    static List<PrPurchaseLine> ReadPurchaseLines(MySqlConnection con, int pmId, int vendorId, int branchId)
    {
        return Q(con, null, PurchaseLineSql + "where pi.pm_id=@pm and pm.vn_id=@v and pm.branch_id=@b and pm.pm_status=1 and pi.pi_qty>0 order by pi.row_no,pi.pi_id",
            P("@pm", pmId), P("@v", vendorId), P("@b", branchId)).Rows.Cast<DataRow>().Select(ToPurchaseLine).ToList();
    }

    // The completed purchases of the vendor in the warehouse that still have something to give back (newest first).
    public static List<PrPurchase> LoadPurchases(int staffId, int branchId, int vendorId)
    {
        using (MySqlConnection con = Open(false))
        {
            RequireOwnBranch(con, staffId, branchId);
            DataTable dt = Q(con, null, "select pm.pm_id,pm.pm_invoice_no,date_format(pm.pm_date,'%Y-%m-%d') as d,pm.pm_netamount,"
                + "(select count(*) from tbl_purchase_items pi where pi.pm_id=pm.pm_id and pi.itbh_id>0 and pi.pi_qty>0 and pi.pi_qty-ifnull((select sum(pr.pri_qty) from tbl_purchase_return_items pr "
                + "where pr.pm_id=pi.pm_id and pr.itbs_id=pi.itbs_id and pr.itbh_id=pi.itbh_id),0)>=1) as line_count "
                + "from tbl_purchase_master pm where pm.vn_id=@v and pm.branch_id=@b and pm.pm_status=1 order by pm.pm_date desc,pm.pm_id desc limit 100", P("@v", vendorId), P("@b", branchId));
            return dt.Rows.Cast<DataRow>().Where(r => I(r["line_count"]) > 0).Select(r => new PrPurchase
            {
                pmId = I(r["pm_id"]), invoice = S(r["pm_invoice_no"]), date = S(r["d"]), amount = D(r["pm_netamount"]), returnable = I(r["line_count"])
            }).ToList();
        }
    }

    public static object PurchaseLines(int staffId, int branchId, int vendorId, int pmId)
    {
        using (MySqlConnection con = Open(false))
        {
            RequireOwnBranch(con, staffId, branchId);
            List<PrPurchaseLine> lines = ReadPurchaseLines(con, pmId, vendorId, branchId);
            if (lines.Count == 0)
                throw new PurchaseReturnException("The purchase was not found for this vendor and warehouse, or it has no batch lines.");
            return new { ok = true, lines = lines };
        }
    }

    public static object Context(int staffId, int branchId)
    {
        using (MySqlConnection con = Open(false))
        {
            RequireOwnBranch(con, staffId, branchId);
            return new { ok = true, today = TodayOf(con, branchId) };
        }
    }
}
