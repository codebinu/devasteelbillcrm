using commonfunction;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Globalization;
using System.Linq;

// Sales Returns: goods a customer sends back against one delivered invoice of a warehouse (web_sales/salesreturn.aspx, list_salesreturns.aspx, manage_salesreturns.aspx,
// PrintSalesReturn.aspx).
//  - New        : `sp_save_sales_return_entry1.1` (live DB only, not in the repo) stores the return. It is ALWAYS called with status 1 (Initiated): then it only validates (customer,
//                 warehouse, invoice, batch, quantity not above what was sold and not returned yet) and stores the return and its lines, and moves no stock and no money. A status
//                 of 2 or more would make it post the customer credit with ledger action type 6, which the rest of the application reads as a customer DEPOSIT (sales overview,
//                 credit note and P&L reports) - the sales return credit is type 3 everywhere else. So the stock and the credit are posted here instead (see Receive).
//                 It trusts its caller for prices, tax and numbering and takes whole quantities only (INT), so this class reads every price, tax and batch from the invoice line,
//                 requires the invoice and numbers the return.
//  - Edit       : an Initiated return can have its quantities and reasons changed, lines removed and its note changed. Nothing was posted yet, so only the lines change.
//  - Status     : 1 Initiated, 2 Received, 3 Approved, 4 Cancelled. Receive puts the Good-condition lines back into their batch and warehouse (stock ledger action type 3) and
//                 credits the customer (customer ledger action type 3), in one transaction. Approve only stamps the lines. Cancel of a Received or Approved return takes the stock
//                 out again and debits the customer again, from what the two ledgers hold for this return; cancelling an Initiated return moves nothing.
//  - Quantities : whole units of the invoice line, no more than the line sold minus what every return (cancelled ones too: the procedure counts them) already holds. The stock goes
//                 back in the batch unit, converted with the ratio the invoice used when it took the stock out.
//  - Scope      : only lines of a delivered, batch-tracked invoice can be returned. A return made before batch tracking (the mobile apps) is shown, but not changed here.
//  - Who        : permission page 38 (Sales Return); the user must own the warehouse. Receive, Approve, Edit and Cancel follow the roles of the old pages (see Can*).
public class SalesReturnException : Exception
{
    public SalesReturnException(string message) : base(message) { }
}

public class SrBranch
{
    public int branchId;
    public string name;
}

public class SrCustomer
{
    public int id;
    public string name, city, gst, phone, email, address, state, pin, pan, since;
    public decimal balance, creditLimit;
    public int creditPeriod;
}

public class SrInvoice
{
    public int smId;
    public string invoice, date;
    public decimal amount;
    public int returnable;
}

public class SrInvoiceLine
{
    public int siId, itbsId, itbhId, max;
    public string code, name, batch, uom, dim;
    public decimal sold, returned, price, discountRate, taxRate, cess;
    // Units of the batch (stock) per unit of the invoice line: the invoice sells in the line's unit and takes the stock out in the batch unit.
    public decimal factor;
}

public class SrResult
{
    public bool ok;
    public string message;
    public int id;
}

public class SrSaveLine
{
    public int siId { get; set; }
    public int qty { get; set; }
    public int type { get; set; }
}

public class SrSaveRequest
{
    public int branchId { get; set; }
    public int customerId { get; set; }
    public int smId { get; set; }
    public string sessionId { get; set; }
    public string returnDate { get; set; }
    public string description { get; set; }
    public List<SrSaveLine> lines { get; set; }
}

public class SrEditLine
{
    public int sriId { get; set; }
    public int qty { get; set; }
    public int type { get; set; }
}

// Lines that are not listed are removed from the return.
public class SrEditRequest
{
    public int srmId { get; set; }
    public string version { get; set; }
    public string description { get; set; }
    public List<SrEditLine> lines { get; set; }
}

public class SrStatusRequest
{
    public int srmId { get; set; }
    public string action { get; set; }
}

public static partial class SalesReturn
{
    // The Sales Return permission page.
    public const int PageId = 38;
    const string ErrorLog = "salesreturnerror";
    const string Procedure = "sp_save_sales_return_entry1.1";
    const int Initiated = 1, Received = 2, Approved = 3, Cancelled = 4;
    // Reason of a line: 0 Damaged, 1 Expired, 2 Good condition (goes back to stock).
    const int GoodCondition = 2;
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

    // A MySQL user lock; released when disposed. Numbering and stock changes of a warehouse run under one, so two users cannot post the same return twice or take the same number.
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
                    throw new SalesReturnException("Another change to this " + (suffix.StartsWith("sret_br_") ? "warehouse" : "sales return") + " is in progress. Please try again in a moment.");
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

    static NamedLock BranchLock(MySqlConnection con, int branchId) { return new NamedLock(con, "sret_br_" + branchId); }
    static NamedLock ReturnLock(MySqlConnection con, int srmId) { return new NamedLock(con, "sret_" + srmId); }
    // Return numbers are shared by the warehouses that use the same prefix and suffix, so the numbering has one lock.
    static NamedLock NumberLock(MySqlConnection con) { return new NamedLock(con, "sret_number"); }

    // ---------- access ----------
    // Page methods bypass Page_Load, so the login cookies and the page permission are checked again here.
    public static int Staff()
    {
        int staff = BatchTrace.AuthorizedStaffId(PageId);
        if (staff <= 0)
            throw new SalesReturnException("Your session has expired or you do not have access. Please sign in again.");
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
            throw new SalesReturnException("Select the warehouse.");
        if (!OwnBranches(con, staffId).Contains(branchId))
            throw new SalesReturnException("You do not have access to this warehouse.");
    }

    static int UserType(MySqlConnection con, int staffId)
    {
        DataTable dt = Q(con, null, "select user_type from tbl_user_details where user_id=@u", P("@u", staffId));
        return dt.Rows.Count == 0 ? 0 : I(dt.Rows[0][0]);
    }

    // The roles of the old sales return pages: admin (1) does everything, user type 2 handles Initiated returns, user type 4 (warehouse) receives them.
    public static bool CanEdit(int userType, int status) { return status == Initiated && (userType == 1 || userType == 2); }
    public static bool CanReceive(int userType, int status) { return status == Initiated && (userType == 1 || userType == 4); }
    public static bool CanApprove(int userType, int status) { return status == Received && userType == 1; }
    public static bool CanCancel(int userType, int status)
    {
        return (status == Initiated && (userType == 1 || userType == 2)) || ((status == Received || status == Approved) && userType == 1);
    }

    // Serializes the result for a page method; a message meant for the user (SalesReturnException) is returned as is, anything else is logged.
    public static string Respond(Func<object> action)
    {
        try
        {
            return JsonConvert.SerializeObject(action());
        }
        catch (SalesReturnException ex)
        {
            return JsonConvert.SerializeObject(new SrResult { message = ex.Message });
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            return JsonConvert.SerializeObject(new SrResult { message = "The request could not be completed. Please try again." });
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
        catch (InvalidOperationException ex) { throw new SalesReturnException(ex.Message); }
    }

    static string TodayOf(MySqlConnection con, int branchId)
    {
        return BranchNow(con, branchId).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
    }

    static DateTime ParseDate(string value, string what)
    {
        DateTime d;
        if (string.IsNullOrWhiteSpace(value) || !DateTime.TryParseExact(value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d))
            throw new SalesReturnException("Select a valid " + what + " date.");
        return d;
    }

    // ---------- warehouses and customers ----------
    public static List<SrBranch> LoadBranches(int staffId)
    {
        return Q("select b.branch_id,b.branch_name from tbl_branch b where b.branch_id in (select branch_id from tbl_user_branches where user_id=@u) order by b.branch_name",
            P("@u", staffId)).Rows.Cast<DataRow>().Select(r => new SrBranch { branchId = I(r["branch_id"]), name = S(r["branch_name"]) }).ToList();
    }

    const string CustomerCols = "cust_id,cust_name,cust_city,cust_tax_reg_id,cust_phone,cust_phone1,cust_amount,cust_email,cust_address,cust_pin,cust_pan,max_creditamt,max_creditperiod,"
        + "date_format(cust_joined_date,'%Y-%m-%d') as since,(select s.state_name from tbl_state s where s.state_id=tbl_customer.cust_state) as state_name";

    // Address text may be stored as HTML or with line breaks: shown on one line.
    static string OneLine(string s)
    {
        return string.Join(", ", PlainText(s).Split('\n').Select(x => x.Trim()).Where(x => x != ""));
    }

    static SrCustomer ToCustomer(DataRow r)
    {
        string phone = S(r["cust_phone1"]).Trim() != "" ? S(r["cust_phone1"]).Trim() : S(r["cust_phone"]).Trim();
        string since = S(r["since"]);
        return new SrCustomer
        {
            id = I(r["cust_id"]), name = S(r["cust_name"]), city = S(r["cust_city"]), gst = S(r["cust_tax_reg_id"]).Trim(), phone = phone, balance = D(r["cust_amount"]),
            email = S(r["cust_email"]).Trim(), address = OneLine(S(r["cust_address"])), state = S(r["state_name"]), pin = S(r["cust_pin"]).Trim(), pan = S(r["cust_pan"]).Trim(),
            creditLimit = D(r["max_creditamt"]), creditPeriod = I(r["max_creditperiod"]), since = since.StartsWith("0000") ? "" : since
        };
    }

    public static SrCustomer LoadCustomer(int customerId)
    {
        DataTable dt = Q("select " + CustomerCols + " from tbl_customer where cust_id=@c", P("@c", customerId));
        return dt.Rows.Count == 0 ? null : ToCustomer(dt.Rows[0]);
    }

    // What the customer has bought and returned so far (all warehouses): delivered invoices, and returns that are not cancelled.
    public static object CustomerStats(int customerId)
    {
        DataRow r = Q("select (select count(*) from tbl_sales_master sm where sm.cust_id=@c and " + ReturnableInvoice + ") as invoices,"
            + "(select ifnull(sum(sm.sm_netamount),0) from tbl_sales_master sm where sm.cust_id=@c and " + ReturnableInvoice + ") as invoiced,"
            + "(select date_format(max(sm.sm_date),'%Y-%m-%d') from tbl_sales_master sm where sm.cust_id=@c and " + ReturnableInvoice + ") as last_invoice,"
            + "(select count(*) from tbl_salesreturn_master r where r.cust_id=@c and ifnull(r.srm_status,1)<>4) as returns,"
            + "(select ifnull(sum(r.srm_amount),0) from tbl_salesreturn_master r where r.cust_id=@c and ifnull(r.srm_status,1)<>4) as returned,"
            + "(select date_format(max(r.srm_date),'%Y-%m-%d') from tbl_salesreturn_master r where r.cust_id=@c and ifnull(r.srm_status,1)<>4) as last_return", P("@c", customerId)).Rows[0];
        return new { invoices = I(r["invoices"]), invoiced = D(r["invoiced"]), lastInvoice = S(r["last_invoice"]), returns = I(r["returns"]), returned = D(r["returned"]), lastReturn = S(r["last_return"]) };
    }

    public static List<SrCustomer> SearchCustomers(string term)
    {
        term = (term ?? "").Trim();
        if (term.Length > 60)
            term = term.Substring(0, 60);
        return Q("select " + CustomerCols + " from tbl_customer where cust_name like @t or cust_tax_reg_id like @t or cust_phone like @t or cust_phone1 like @t order by cust_name limit 20",
            P("@t", "%" + EscapeLike(term) + "%")).Rows.Cast<DataRow>().Select(ToCustomer).ToList();
    }

    // ---------- invoices and their returnable lines ----------
    // The ledger of an invoice line's batch: the stock the invoice took out ('Sold ...' rows, in the batch unit) against the quantity of its invoice rows (in the line's unit).
    static readonly string InvoiceLineSql = "select si.si_id,si.itbs_id,si.itbh_id,si.itm_code,si.itm_name," + BatchLabel.Sql("b") + " as itbh_no,u.tum_name,si.si_qty,si.si_price,si.si_total,si.si_discount_rate,si.si_item_tax,si.si_item_cess,"
        + "coalesce(" + ItemDimension.OrderLine("sio", "dlu") + "," + ItemDimension.Batch("b", "dbu") + ") as dim,"
        + "sm.branch_tax_method,sm.branch_tax_inclusive,"
        + "ifnull((select sum(x.si_qty) from tbl_sales_items x where x.sm_id=si.sm_id and x.itbh_id=si.itbh_id),0) as pool_sold,"
        + "ifnull((select sum(r.sri_qty) from tbl_salesreturn_items r where r.sm_id=si.sm_id and r.itbh_id=si.itbh_id),0) as pool_returned,"
        + "ifnull((select sum(t.dr_qty) from tbl_stock_transactions t where t.action_type=1 and t.action_ref_id=si.sm_id and t.itbh_id=si.itbh_id and t.narration like 'Sold %'),0) as ledger_sold "
        + "from tbl_sales_items si inner join tbl_sales_master sm on sm.sm_id=si.sm_id inner join tbl_item_batch b on b.itbh_id=si.itbh_id "
        + "left join tbl_sales_items_order sio on sio.sio_id=si.sio_id " + ItemDimension.OrderLineJoin("sio", "dlu") + ItemDimension.BatchJoin("b", "dbu")
        + "left join tbl_itembranch_stock tis on tis.itbs_id=si.itbs_id left join tbl_item_master m on m.itm_id=tis.itm_id "
        + "left join tbl_item_uom u on u.tum_id=ifnull(nullif(sio.tum_id,0),m.itsv_uom_sales) ";

    // The most one line can give back now: whole units, within the line and within what the whole invoice sold of the batch minus what every return holds.
    static int MaxReturnable(decimal lineSold, decimal poolSold, decimal poolReturned)
    {
        decimal m = Math.Min(lineSold, poolSold - poolReturned);
        if (m < 1m)
            return 0;
        return m > MaxQty ? MaxQty : (int)Math.Floor(m);
    }

    static SrInvoiceLine ToInvoiceLine(DataRow r)
    {
        decimal sold = D(r["si_qty"]), poolSold = D(r["pool_sold"]), poolReturned = D(r["pool_returned"]), ledgerSold = D(r["ledger_sold"]);
        bool taxed = I(r["branch_tax_method"]) != 0;
        // A tax-inclusive invoice stores the price with tax; si_total is always the tax-excluded value before discount, so the unit price comes from it then.
        decimal price = taxed && I(r["branch_tax_inclusive"]) == 1 && sold > 0m ? Math.Round(D(r["si_total"]) / sold, 4, MidpointRounding.AwayFromZero) : D(r["si_price"]);
        decimal factor = poolSold > 0m && ledgerSold > 0m ? Math.Round(ledgerSold / poolSold, 6, MidpointRounding.AwayFromZero) : 0m;
        return new SrInvoiceLine
        {
            siId = I(r["si_id"]), itbsId = I(r["itbs_id"]), itbhId = I(r["itbh_id"]), code = S(r["itm_code"]), name = S(r["itm_name"]), batch = S(r["itbh_no"]), uom = S(r["tum_name"]), dim = S(r["dim"]),
            sold = sold, returned = poolReturned, price = price, discountRate = D(r["si_discount_rate"]), taxRate = taxed ? D(r["si_item_tax"]) : 0m, cess = taxed ? D(r["si_item_cess"]) : 0m,
            factor = factor, max = factor > 0m ? MaxReturnable(sold, poolSold, poolReturned) : 0
        };
    }

    // Delivered, active invoices of the customer in the warehouse. Cancelled, rejected, not yet delivered and inter-stock-transfer invoices are never returned.
    const string ReturnableInvoice = "sm.sm_delivery_status=2 and sm.sm_is_inter_stock_transfer_invoice=0";

    static List<SrInvoiceLine> ReadInvoiceLines(MySqlConnection con, int smId, int customerId, int branchId)
    {
        return Q(con, null, InvoiceLineSql + "where si.sm_id=@sm and sm.cust_id=@c and sm.branch_id=@b and " + ReturnableInvoice + " and si.itbh_id>0 and si.si_qty>0 order by si.row_no,si.si_id",
            P("@sm", smId), P("@c", customerId), P("@b", branchId)).Rows.Cast<DataRow>().Select(ToInvoiceLine).ToList();
    }

    // The delivered invoices of the customer in the warehouse that still have something to give back (newest first).
    public static List<SrInvoice> LoadInvoices(int staffId, int branchId, int customerId)
    {
        using (MySqlConnection con = Open(false))
        {
            RequireOwnBranch(con, staffId, branchId);
            DataTable dt = Q(con, null, "select sm.sm_id,sm.sm_invoice_no,date_format(sm.sm_date,'%Y-%m-%d') as d,sm.sm_netamount,"
                + "(select count(*) from tbl_sales_items si where si.sm_id=sm.sm_id and si.itbh_id>0 and si.si_qty>0 "
                + "and (select ifnull(sum(x.si_qty),0) from tbl_sales_items x where x.sm_id=si.sm_id and x.itbh_id=si.itbh_id)"
                + "-(select ifnull(sum(r.sri_qty),0) from tbl_salesreturn_items r where r.sm_id=si.sm_id and r.itbh_id=si.itbh_id)>=1 "
                + "and exists (select 1 from tbl_stock_transactions t where t.action_type=1 and t.action_ref_id=si.sm_id and t.itbh_id=si.itbh_id and t.narration like 'Sold %')) as line_count "
                + "from tbl_sales_master sm where sm.cust_id=@c and sm.branch_id=@b and " + ReturnableInvoice + " order by sm.sm_date desc,sm.sm_id desc limit 100", P("@c", customerId), P("@b", branchId));
            return dt.Rows.Cast<DataRow>().Where(r => I(r["line_count"]) > 0).Select(r => new SrInvoice
            {
                smId = I(r["sm_id"]), invoice = NumberOfInvoice(r["sm_invoice_no"], I(r["sm_id"])), date = S(r["d"]), amount = D(r["sm_netamount"]), returnable = I(r["line_count"])
            }).ToList();
        }
    }

    static string NumberOfInvoice(object invoice, int smId)
    {
        string n = S(invoice).Trim();
        return n != "" ? n : "#" + smId;
    }

    public static object InvoiceLines(int staffId, int branchId, int customerId, int smId)
    {
        using (MySqlConnection con = Open(false))
        {
            RequireOwnBranch(con, staffId, branchId);
            List<SrInvoiceLine> lines = ReadInvoiceLines(con, smId, customerId, branchId);
            if (lines.Count == 0)
                throw new SalesReturnException("The invoice was not found for this customer and warehouse, is not delivered, or has no batch lines.");
            return new { ok = true, lines = lines };
        }
    }

    // Opens the new return page for one invoice (?orderId=): the warehouse and customer are those of the invoice.
    public static object InvoiceInfo(int staffId, int smId)
    {
        DataTable dt = Q("select sm.sm_id,sm.sm_invoice_no,sm.branch_id,sm.sm_delivery_status,sm.sm_is_inter_stock_transfer_invoice,date_format(sm.sm_date,'%Y-%m-%d') as d,sm.sm_netamount,sm.cust_id from tbl_sales_master sm where sm.sm_id=@s",
            P("@s", smId));
        if (dt.Rows.Count == 0)
            throw new SalesReturnException("The invoice was not found.");
        DataRow r = dt.Rows[0];
        int branchId = I(r["branch_id"]);
        using (MySqlConnection con = Open(false))
            RequireOwnBranch(con, staffId, branchId);
        if (I(r["sm_is_inter_stock_transfer_invoice"]) != 0 || I(r["sm_delivery_status"]) != 2)
            throw new SalesReturnException("Goods can be returned only against a delivered invoice.");
        SrCustomer c = LoadCustomer(I(r["cust_id"]));
        if (c == null)
            throw new SalesReturnException("The customer of the invoice was not found.");
        return new { ok = true, branchId = branchId, customer = c, smId = I(r["sm_id"]) };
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
