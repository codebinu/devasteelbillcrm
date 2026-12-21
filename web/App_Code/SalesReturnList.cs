using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Listing and detail of Sales Returns (list_salesreturns.aspx, manage_salesreturns.aspx and the edit mode of salesreturn.aspx). Read-only.
// A user sees the returns of the warehouses they own (tbl_user_branches).
public static partial class SalesReturn
{
    const string DateFmt = "'%Y-%m-%d %H:%i:%s'";
    const string ScopeSql = "srm.branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff)";

    const string ListFrom = " from tbl_salesreturn_master srm left join tbl_customer c on c.cust_id=srm.cust_id left join tbl_branch br on br.branch_id=srm.branch_id "
        + "left join tbl_sales_master sm on sm.sm_id=srm.sm_id ";

    static List<MySqlParameter> Clone(List<MySqlParameter> source)
    {
        return source.Select(p => new MySqlParameter(p.ParameterName, p.Value)).ToList();
    }

    static bool TryDate(string v, out DateTime d)
    {
        return DateTime.TryParseExact((v ?? "").Replace("/", "-"), "dd-MM-yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out d);
    }

    // The number the user sees: the return number, or the id when an old return has none.
    static string NumberOf(object invoice, int srmId)
    {
        string n = S(invoice).Trim();
        return n != "" ? n : "#" + srmId;
    }

    static bool IsZeroDate(string s) { return s == "" || s.StartsWith("0000"); }

    public static string StatusName(int status)
    {
        switch (status)
        {
            case Initiated: return "Initiated";
            case Received: return "Received";
            case Approved: return "Approved";
            case Cancelled: return "Cancelled";
            default: return "unknown";
        }
    }

    // ---------- filter options ----------
    public static string Options(int staffId)
    {
        var ps = new[] { P("@staff", staffId) };
        string scope = " from tbl_salesreturn_master srm where " + ScopeSql;
        DataTable branches = Q("select b.branch_id,b.branch_name from tbl_branch b where b.branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff) order by b.branch_name", ps);
        DataTable customers = Q("select c.cust_id,c.cust_name from tbl_customer c where c.cust_id in (select srm.cust_id" + scope + ") order by c.cust_name", ps);
        DataTable users = Q("select u.user_id,u.first_name,u.last_name from tbl_user_details u where u.user_id in (select srm.srm_userid" + scope + ") order by u.first_name,u.last_name", ps);
        return JsonConvert.SerializeObject(new
        {
            branches = branches.Rows.Cast<DataRow>().Select(r => new { id = I(r["branch_id"]), name = S(r["branch_name"]) }),
            customers = customers.Rows.Cast<DataRow>().Select(r => new { id = I(r["cust_id"]), name = S(r["cust_name"]) }),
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
            // A return number or id (with or without #), an invoice number, the customer, or text found on any of its lines.
            cond += " and (cast(srm.srm_id as char)=@sx or srm.srm_invoice_no like @s or sm.sm_invoice_no like @s or srm.srm_refInvoiceNo like @s or c.cust_name like @s or exists (select 1 from tbl_salesreturn_items si "
                + "left join tbl_item_batch bt on bt.itbh_id=si.itbh_id where si.srm_id=srm.srm_id and (si.itm_name like @s or si.itm_code like @s or bt.itbh_no like @s or bt.itbh_custbatchid like @s)))";
            ps.Add(P("@s", "%" + EscapeLike(v) + "%"));
            ps.Add(P("@sx", v.TrimStart('#')));
        }
        if (filters.TryGetValue("from_date", out v) && TryDate(v, out d))
        {
            cond += " and srm.srm_date >= @from";
            ps.Add(P("@from", d.Date));
        }
        if (filters.TryGetValue("to_date", out v) && TryDate(v, out d))
        {
            cond += " and srm.srm_date < @to";
            ps.Add(P("@to", d.Date.AddDays(1)));
        }
        if (filters.TryGetValue("status", out v) && int.TryParse(v, out n) && n >= Initiated && n <= Cancelled)
        {
            cond += " and srm.srm_status=@status";
            ps.Add(P("@status", n));
        }
        if (filters.TryGetValue("branch", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and srm.branch_id=@branch";
            ps.Add(P("@branch", n));
        }
        if (filters.TryGetValue("customer", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and srm.cust_id=@customer";
            ps.Add(P("@customer", n));
        }
        if (filters.TryGetValue("user", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and srm.srm_userid=@user";
            ps.Add(P("@user", n));
        }

        // The value of a cancelled return is not counted. A return of the old pages without a status counts as Initiated.
        DataTable summary = Q("select count(*) as c,ifnull(sum(ifnull(srm.srm_status,1)=1),0) as s1,ifnull(sum(srm.srm_status=2),0) as s2,ifnull(sum(srm.srm_status=3),0) as s3,"
            + "ifnull(sum(srm.srm_status=4),0) as s4,ifnull(sum(case when ifnull(srm.srm_status,1)<>4 then srm.srm_amount else 0 end),0) as amt" + ListFrom + cond, Clone(ps).ToArray());
        int count = I(summary.Rows[0]["c"]);
        if (count == 0)
            return JsonConvert.SerializeObject(new { count = 0, initiated = 0, received = 0, approved = 0, cancelled = 0, totalAmount = 0m, rows = new object[0] });

        string key;
        switch (sortBy)
        {
            case "id": key = "srm.srm_id"; break;
            case "customer": key = "c.cust_name"; break;
            case "branch": key = "br.branch_name"; break;
            case "invoice": key = "sm.sm_invoice_no"; break;
            case "status": key = "srm.srm_status"; break;
            case "items": key = "item_count"; break;
            case "amount": key = "srm.srm_amount"; break;
            case "user": key = "user_name"; break;
            default: key = "srm.srm_date"; break;
        }
        string dir = (sortDir ?? "").ToLower() == "asc" ? "asc" : "desc";
        int offset = (page - 1) * perpage;

        DataTable dt = Q("select srm.srm_id,srm.srm_invoice_no,date_format(srm.srm_date," + DateFmt + ") as srm_date,srm.cust_id,c.cust_name,srm.branch_id,br.branch_name,srm.sm_id,"
            + "ifnull(sm.sm_invoice_no,srm.srm_refInvoiceNo) as ref_invoice,ifnull(srm.srm_status,1) as srm_status,srm.srm_amount,srm.srm_tax_amount,srm.srm_description,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=srm.srm_userid) as user_name,"
            + "(select count(*) from tbl_salesreturn_items i where i.srm_id=srm.srm_id) as item_count"
            + ListFrom + cond + " order by " + key + " " + dir + ",srm.srm_id desc limit " + offset + "," + perpage, Clone(ps).ToArray());

        int userType;
        using (MySqlConnection con = Open(false))
            userType = UserType(con, staffId);
        var rows = dt.Rows.Cast<DataRow>().Select(r =>
        {
            int status = I(r["srm_status"]);
            return new
            {
                id = I(r["srm_id"]),
                number = NumberOf(r["srm_invoice_no"], I(r["srm_id"])),
                date = S(r["srm_date"]),
                customerId = I(r["cust_id"]),
                customer = S(r["cust_name"]),
                branchId = I(r["branch_id"]),
                branch = S(r["branch_name"]),
                smId = I(r["sm_id"]),
                invoice = S(r["ref_invoice"]),
                status = status,
                amount = D(r["srm_amount"]),
                tax = D(r["srm_tax_amount"]),
                note = S(r["srm_description"]),
                user = S(r["user_name"]),
                items = I(r["item_count"]),
                canEdit = CanEdit(userType, status)
            };
        }).ToList();
        return JsonConvert.SerializeObject(new
        {
            count = count, initiated = I(summary.Rows[0]["s1"]), received = I(summary.Rows[0]["s2"]), approved = I(summary.Rows[0]["s3"]), cancelled = I(summary.Rows[0]["s4"]),
            totalAmount = D(summary.Rows[0]["amt"]), rows = rows
        });
    }

    // ---------- what a line can still give back ----------
    // Whole units on top of what the return already holds: what the invoice sold of the batch minus what every return holds (the procedure counts cancelled returns too).
    static int ReadExtra(MySqlConnection con, MySqlTransaction tx, int smId, int itbhId)
    {
        DataRow r = Q(con, tx, "select ifnull((select sum(si.si_qty) from tbl_sales_items si where si.sm_id=@sm and si.itbh_id=@h),0) as sold,"
            + "ifnull((select sum(sr.sri_qty) from tbl_salesreturn_items sr where sr.sm_id=@sm and sr.itbh_id=@h),0) as returned", P("@sm", smId), P("@h", itbhId)).Rows[0];
        decimal free = D(r["sold"]) - D(r["returned"]);
        if (free < 1m)
            return 0;
        return free > MaxQty ? MaxQty : (int)Math.Floor(free);
    }

    // ---------- one return in detail ----------
    sealed class ReturnHeader
    {
        public int srmId, smId, customerId, branchId, status, userId;
        public string number, description, date, session;
        public decimal amount, tax;
    }

    sealed class ReturnLine
    {
        public int sriId, itbsId, itbhId, smId, qty, type;
        public decimal price, discountRate, discountAmount, taxRate, cess, taxAmount, total;
        public string code, name;
    }

    static ReturnHeader ReadHeader(MySqlConnection con, MySqlTransaction tx, int srmId, bool forUpdate)
    {
        DataTable dt = Q(con, tx, "select srm_id,sm_id,cust_id,branch_id,ifnull(srm_status,1) as srm_status,srm_userid,srm_invoice_no,srm_description,date_format(srm_date,'%Y-%m-%d %H:%i:%s') as d,srm_amount,srm_tax_amount,srm_session_id "
            + "from tbl_salesreturn_master where srm_id=@id" + (forUpdate ? " for update" : ""), P("@id", srmId));
        if (dt.Rows.Count == 0)
            return null;
        DataRow r = dt.Rows[0];
        return new ReturnHeader
        {
            srmId = I(r["srm_id"]), smId = I(r["sm_id"]), customerId = I(r["cust_id"]), branchId = I(r["branch_id"]), status = I(r["srm_status"]), userId = I(r["srm_userid"]),
            number = NumberOf(r["srm_invoice_no"], I(r["srm_id"])), description = S(r["srm_description"]), date = S(r["d"]), amount = D(r["srm_amount"]), tax = D(r["srm_tax_amount"]),
            session = r["srm_session_id"] == DBNull.Value ? null : Convert.ToDecimal(r["srm_session_id"], CultureInfo.InvariantCulture).ToString("0", CultureInfo.InvariantCulture)
        };
    }

    static List<ReturnLine> ReadLines(MySqlConnection con, MySqlTransaction tx, int srmId, bool forUpdate)
    {
        return Q(con, tx, "select sri_id,sm_id,itbs_id,itbh_id,itm_code,itm_name,si_price,si_discount_rate,sri_qty,sri_discount_amount,sri_tax_percentage,sri_cess,sri_tax_amount,sri_total,sri_type "
            + "from tbl_salesreturn_items where srm_id=@id order by row_no,sri_id" + (forUpdate ? " for update" : ""), P("@id", srmId)).Rows.Cast<DataRow>().Select(r => new ReturnLine
        {
            sriId = I(r["sri_id"]), smId = I(r["sm_id"]), itbsId = I(r["itbs_id"]), itbhId = I(r["itbh_id"]), code = S(r["itm_code"]), name = S(r["itm_name"]), price = D(r["si_price"]),
            discountRate = D(r["si_discount_rate"]), qty = I(r["sri_qty"]), discountAmount = D(r["sri_discount_amount"]), taxRate = D(r["sri_tax_percentage"]), cess = D(r["sri_cess"]),
            taxAmount = D(r["sri_tax_amount"]), total = D(r["sri_total"]), type = I(r["sri_type"])
        }).ToList();
    }

    // Identifies the exact lines, quantities and note a user reviewed: an edit, receipt or cancel changes it, so a stale page is refused.
    static string VersionOf(ReturnHeader h, IEnumerable<ReturnLine> lines)
    {
        string text = h.status + "|" + h.description + "|" + string.Join(";", lines.OrderBy(l => l.sriId).Select(l => l.sriId + ":" + l.qty + ":" + l.type));
        using (var sha = System.Security.Cryptography.SHA1.Create())
            return BitConverter.ToString(sha.ComputeHash(System.Text.Encoding.UTF8.GetBytes(text))).Replace("-", "").ToLowerInvariant();
    }

    // The unit of a return line: the unit of the invoice row it was returned against (the order line's), else the item's sales unit.
    const string LineUomJoin = "left join tbl_sales_items si0 on si0.si_id=(select min(x.si_id) from tbl_sales_items x where x.sm_id=sri.sm_id and x.itbh_id=sri.itbh_id and x.itbh_id>0) "
        + "left join tbl_sales_items_order sio on sio.sio_id=si0.sio_id left join tbl_itembranch_stock tis on tis.itbs_id=sri.itbs_id left join tbl_item_master m on m.itm_id=tis.itm_id "
        + "left join tbl_item_uom u on u.tum_id=ifnull(nullif(sio.tum_id,0),m.itsv_uom_sales) ";

    // For the view page, the edit page and the expandable row of the list. withStock adds, per line, the most the line can be raised to.
    public static object Detail(int staffId, int srmId, bool withStock)
    {
        DataTable h = Q("select srm.srm_id,srm.srm_invoice_no,srm.sm_id,ifnull(sm.sm_invoice_no,srm.srm_refInvoiceNo) as ref_invoice,date_format(sm.sm_date,'%Y-%m-%d') as sm_date,"
            + "date_format(srm.srm_date," + DateFmt + ") as d,date_format(srm.srm_last_update_date," + DateFmt + ") as updated,srm.cust_id,c.cust_name,c.cust_city,c.cust_tax_reg_id,c.cust_amount,"
            + "srm.branch_id,br.branch_name,ifnull(srm.srm_status,1) as srm_status,srm.srm_amount,srm.srm_tax_amount,srm.srm_description,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=srm.srm_userid) as user_name"
            + ListFrom + "where srm.srm_id=@id and " + ScopeSql, P("@id", srmId), P("@staff", staffId));
        if (h.Rows.Count == 0)
            throw new SalesReturnException("The sales return was not found.");
        DataRow r0 = h.Rows[0];
        int branchId = I(r0["branch_id"]), status = I(r0["srm_status"]);

        DataTable lt = Q("select sri.sri_id,sri.sm_id,sri.itbs_id,sri.itbh_id,sri.itm_code,sri.itm_name," + BatchLabel.Sql("b") + " as itbh_no,u.tum_name,sri.si_price,sri.si_discount_rate,sri.sri_qty,sri.sri_discount_amount,"
            + "sri.sri_tax_percentage,sri.sri_cess,sri.sri_tax_amount,sri.sri_total,sri.sri_type,"
            + "date_format(sri.sri_recieved_date," + DateFmt + ") as rdate,(select concat_ws(' ',u1.first_name,u1.last_name) from tbl_user_details u1 where u1.user_id=sri.sri_recieved_id) as rname,"
            + "date_format(sri.sri_approved_date," + DateFmt + ") as adate,(select concat_ws(' ',u2.first_name,u2.last_name) from tbl_user_details u2 where u2.user_id=sri.sri_approved_id) as aname,"
            + "coalesce(" + ItemDimension.OrderLine("sio", "dlu") + "," + ItemDimension.Batch("b", "dbu") + ") as dim "
            + "from tbl_salesreturn_items sri left join tbl_item_batch b on b.itbh_id=sri.itbh_id " + LineUomJoin + ItemDimension.OrderLineJoin("sio", "dlu") + ItemDimension.BatchJoin("b", "dbu") + "where sri.srm_id=@id order by sri.row_no,sri.sri_id", P("@id", srmId));

        int userType;
        bool ownBranch;
        var lines = new List<object>();
        var stored = new List<ReturnLine>();
        bool noBatch = false;
        using (MySqlConnection con = Open(false))
        {
            userType = UserType(con, staffId);
            ownBranch = OwnBranches(con, staffId).Contains(branchId);
            foreach (DataRow r in lt.Rows)
            {
                int qty = I(r["sri_qty"]), itbhId = I(r["itbh_id"]);
                if (itbhId <= 0)
                    noBatch = true;
                int max = qty;
                if (withStock && itbhId > 0)
                    max = qty + ReadExtra(con, null, I(r["sm_id"]), itbhId);
                string rdate = S(r["rdate"]), adate = S(r["adate"]);
                stored.Add(new ReturnLine { sriId = I(r["sri_id"]), qty = qty, type = I(r["sri_type"]) });
                lines.Add(new
                {
                    sriId = I(r["sri_id"]),
                    code = S(r["itm_code"]),
                    item = S(r["itm_name"]),
                    dim = S(r["dim"]),
                    batchId = itbhId,
                    batch = S(r["itbh_no"]),
                    uom = S(r["tum_name"]),
                    qty = qty,
                    price = D(r["si_price"]),
                    discountRate = D(r["si_discount_rate"]),
                    discountAmount = D(r["sri_discount_amount"]),
                    taxRate = D(r["sri_tax_percentage"]),
                    cess = D(r["sri_cess"]),
                    taxAmount = D(r["sri_tax_amount"]),
                    total = D(r["sri_total"]),
                    type = I(r["sri_type"]),
                    receivedBy = IsZeroDate(rdate) ? "" : S(r["rname"]),
                    receivedDate = IsZeroDate(rdate) ? "" : rdate,
                    approvedBy = IsZeroDate(adate) ? "" : S(r["aname"]),
                    approvedDate = IsZeroDate(adate) ? "" : adate,
                    max = max
                });
            }
        }

        // A return without batches, or without an invoice, was made by the mobile apps or the old pages, which post its stock and credit their own way: it is shown, not changed.
        bool legacy = noBatch || I(r0["sm_id"]) <= 0;
        var header = new ReturnHeader { status = status, description = S(r0["srm_description"]) };
        string today = "";
        if (ownBranch)
        {
            using (MySqlConnection con = Open(false))
                today = TodayOf(con, branchId);
        }
        return new
        {
            ok = true,
            id = I(r0["srm_id"]),
            number = NumberOf(r0["srm_invoice_no"], I(r0["srm_id"])),
            date = S(r0["d"]),
            updated = S(r0["updated"]),
            user = S(r0["user_name"]),
            note = S(r0["srm_description"]),
            status = status,
            amount = D(r0["srm_amount"]),
            tax = D(r0["srm_tax_amount"]),
            customer = new { id = I(r0["cust_id"]), name = S(r0["cust_name"]), city = S(r0["cust_city"]), gst = S(r0["cust_tax_reg_id"]).Trim(), balance = D(r0["cust_amount"]) },
            branch = new { id = branchId, name = S(r0["branch_name"]) },
            invoice = new { id = I(r0["sm_id"]), number = S(r0["ref_invoice"]), date = S(r0["sm_date"]) },
            legacy = legacy,
            canEdit = ownBranch && !legacy && CanEdit(userType, status),
            canReceive = ownBranch && !legacy && CanReceive(userType, status),
            canApprove = ownBranch && !legacy && CanApprove(userType, status),
            canCancel = ownBranch && !legacy && CanCancel(userType, status),
            version = VersionOf(header, stored),
            today = today,
            lines = lines
        };
    }
}
