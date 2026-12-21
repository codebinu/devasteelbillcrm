using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Listing and detail of Purchase Returns (list_purchasereturns.aspx, manage_purchasereturns.aspx and the edit mode of purchasereturn.aspx). Read-only.
// A user sees the returns of the warehouses they own (tbl_user_branches).
public static partial class PurchaseReturn
{
    const string DateFmt = "'%Y-%m-%d %H:%i:%s'";
    const string ScopeSql = "prm.branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff)";

    const string ListFrom = " from tbl_purchase_return_master prm left join tbl_vendor v on v.vn_id=prm.vendor_id left join tbl_branch br on br.branch_id=prm.branch_id "
        + "left join tbl_purchase_master pm on pm.pm_id=prm.pm_id ";

    static List<MySqlParameter> Clone(List<MySqlParameter> source)
    {
        return source.Select(p => new MySqlParameter(p.ParameterName, p.Value)).ToList();
    }

    static bool TryDate(string v, out DateTime d)
    {
        return DateTime.TryParseExact((v ?? "").Replace("/", "-"), "dd-MM-yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out d);
    }

    // The number the user sees: the return number, or the id when an old return has none.
    static string NumberOf(object invoice, int prmId)
    {
        string n = S(invoice).Trim();
        return n != "" ? n : "#" + prmId;
    }

    static bool IsZeroDate(string s) { return s == "" || s.StartsWith("0000"); }

    // ---------- filter options ----------
    public static string Options(int staffId)
    {
        var ps = new[] { P("@staff", staffId) };
        string scope = " from tbl_purchase_return_master prm where " + ScopeSql;
        DataTable branches = Q("select b.branch_id,b.branch_name from tbl_branch b where b.branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff) order by b.branch_name", ps);
        DataTable vendors = Q("select v.vn_id,v.vn_name from tbl_vendor v where v.vn_id in (select prm.vendor_id" + scope + ") order by v.vn_name", ps);
        DataTable users = Q("select u.user_id,u.first_name,u.last_name from tbl_user_details u where u.user_id in (select prm.prm_userid" + scope + ") order by u.first_name,u.last_name", ps);
        return JsonConvert.SerializeObject(new
        {
            branches = branches.Rows.Cast<DataRow>().Select(r => new { id = I(r["branch_id"]), name = S(r["branch_name"]) }),
            vendors = vendors.Rows.Cast<DataRow>().Select(r => new { id = I(r["vn_id"]), name = S(r["vn_name"]) }),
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
            // A return number or id (with or without #), a purchase invoice, the vendor, or text found on any of its lines.
            cond += " and (cast(prm.prm_id as char)=@sx or prm.prm_invoice_no like @s or pm.pm_invoice_no like @s or v.vn_name like @s or exists (select 1 from tbl_purchase_return_items si "
                + "left join tbl_item_batch bt on bt.itbh_id=si.itbh_id where si.prm_id=prm.prm_id and (si.itm_name like @s or si.itm_code like @s or bt.itbh_no like @s or bt.itbh_custbatchid like @s)))";
            ps.Add(P("@s", "%" + EscapeLike(v) + "%"));
            ps.Add(P("@sx", v.TrimStart('#')));
        }
        if (filters.TryGetValue("from_date", out v) && TryDate(v, out d))
        {
            cond += " and prm.prm_date >= @from";
            ps.Add(P("@from", d.Date));
        }
        if (filters.TryGetValue("to_date", out v) && TryDate(v, out d))
        {
            cond += " and prm.prm_date < @to";
            ps.Add(P("@to", d.Date.AddDays(1)));
        }
        if (filters.TryGetValue("status", out v) && int.TryParse(v, out n) && n >= Initiated && n <= Cancelled)
        {
            cond += " and prm.prm_status=@status";
            ps.Add(P("@status", n));
        }
        if (filters.TryGetValue("branch", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and prm.branch_id=@branch";
            ps.Add(P("@branch", n));
        }
        if (filters.TryGetValue("vendor", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and prm.vendor_id=@vendor";
            ps.Add(P("@vendor", n));
        }
        if (filters.TryGetValue("user", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and prm.prm_userid=@user";
            ps.Add(P("@user", n));
        }

        // The value of a cancelled return is not counted.
        DataTable summary = Q("select count(*) as c,ifnull(sum(prm.prm_status=1),0) as s1,ifnull(sum(prm.prm_status=2),0) as s2,ifnull(sum(prm.prm_status=3),0) as s3,"
            + "ifnull(sum(prm.prm_status=4),0) as s4,ifnull(sum(case when prm.prm_status<>4 then prm.prm_amount else 0 end),0) as amt" + ListFrom + cond, Clone(ps).ToArray());
        int count = I(summary.Rows[0]["c"]);
        if (count == 0)
            return JsonConvert.SerializeObject(new { count = 0, initiated = 0, received = 0, approved = 0, cancelled = 0, totalAmount = 0m, rows = new object[0] });

        string key;
        switch (sortBy)
        {
            case "id": key = "prm.prm_id"; break;
            case "vendor": key = "v.vn_name"; break;
            case "branch": key = "br.branch_name"; break;
            case "purchase": key = "pm.pm_invoice_no"; break;
            case "status": key = "prm.prm_status"; break;
            case "items": key = "item_count"; break;
            case "amount": key = "prm.prm_amount"; break;
            case "user": key = "user_name"; break;
            default: key = "prm.prm_date"; break;
        }
        string dir = (sortDir ?? "").ToLower() == "asc" ? "asc" : "desc";
        int offset = (page - 1) * perpage;

        DataTable dt = Q("select prm.prm_id,prm.prm_invoice_no,date_format(prm.prm_date," + DateFmt + ") as prm_date,prm.vendor_id,v.vn_name,prm.branch_id,br.branch_name,prm.pm_id,pm.pm_invoice_no,"
            + "prm.prm_status,prm.prm_amount,prm.prm_tax_amount,prm.prm_description,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=prm.prm_userid) as user_name,"
            + "(select count(*) from tbl_purchase_return_items i where i.prm_id=prm.prm_id) as item_count"
            + ListFrom + cond + " order by " + key + " " + dir + ",prm.prm_id desc limit " + offset + "," + perpage, Clone(ps).ToArray());

        int userType;
        using (MySqlConnection con = Open(false))
            userType = UserType(con, staffId);
        var rows = dt.Rows.Cast<DataRow>().Select(r =>
        {
            int status = I(r["prm_status"]);
            return new
            {
                id = I(r["prm_id"]),
                number = NumberOf(r["prm_invoice_no"], I(r["prm_id"])),
                date = S(r["prm_date"]),
                vendorId = I(r["vendor_id"]),
                vendor = S(r["vn_name"]),
                branchId = I(r["branch_id"]),
                branch = S(r["branch_name"]),
                pmId = I(r["pm_id"]),
                purchase = S(r["pm_invoice_no"]),
                status = status,
                amount = D(r["prm_amount"]),
                tax = D(r["prm_tax_amount"]),
                note = S(r["prm_description"]),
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
    sealed class LineLimit
    {
        public decimal purchased, returned, onHand, reserved, batchQty, ledger;
        public decimal free { get { return Math.Max(onHand - reserved, 0m); } }
        // Extra units on top of what the return already holds (those are out of the stock and counted in `returned` already).
        public int extra { get { return MaxReturnable(purchased, returned, free, batchQty, ledger); } }
    }

    static LineLimit ReadLineLimit(MySqlConnection con, MySqlTransaction tx, int branchId, int pmId, int itbsId, int itbhId)
    {
        DataRow r = Q(con, tx, "select ifnull((select sum(pi.pi_qty) from tbl_purchase_items pi where pi.pm_id=@pm and pi.itbs_id=@s and pi.itbh_id=@h),0) as purchased,"
            + "ifnull((select sum(pr.pri_qty) from tbl_purchase_return_items pr where pr.pm_id=@pm and pr.itbs_id=@s and pr.itbh_id=@h),0) as returned,"
            + "ifnull((select bb.ibhb_qty from tbl_item_batchbranch bb where bb.itbh_id=@h and bb.branch_id=@b order by bb.ibhb_id limit 1),0) as onhand,"
            + "ifnull((select sum(rs.itbsr_qty) from tbl_item_batchstock_reserve rs where rs.itbh_id=@h and ifnull(nullif(rs.branch_id,0),(select x.branch_id from tbl_item_batch x where x.itbh_id=@h))=@b),0) as reserved,"
            + "ifnull((select x.itbh_currentqty from tbl_item_batch x where x.itbh_id=@h),0) as batchqty,"
            + "(select ifnull(sum(t.cr_qty-t.dr_qty),0) from tbl_stock_transactions t where t.itbs_id=@s) as ledger",
            P("@pm", pmId), P("@s", itbsId), P("@h", itbhId), P("@b", branchId)).Rows[0];
        return new LineLimit { purchased = D(r["purchased"]), returned = D(r["returned"]), onHand = D(r["onhand"]), reserved = D(r["reserved"]), batchQty = D(r["batchqty"]), ledger = D(r["ledger"]) };
    }

    // ---------- one return in detail ----------
    sealed class ReturnHeader
    {
        public int prmId, pmId, vendorId, branchId, status, userId;
        public string number, description, date;
        public decimal amount, tax;
    }

    sealed class ReturnLine
    {
        public int priId, itbsId, itbhId, pmId, qty, type;
        public decimal price, discountRate, discountAmount, taxRate, cess, taxAmount, total;
        public string code, name;
    }

    static ReturnHeader ReadHeader(MySqlConnection con, MySqlTransaction tx, int prmId, bool forUpdate)
    {
        DataTable dt = Q(con, tx, "select prm_id,pm_id,vendor_id,branch_id,prm_status,prm_userid,prm_invoice_no,prm_description,date_format(prm_date,'%Y-%m-%d %H:%i:%s') as d,prm_amount,prm_tax_amount "
            + "from tbl_purchase_return_master where prm_id=@id" + (forUpdate ? " for update" : ""), P("@id", prmId));
        if (dt.Rows.Count == 0)
            return null;
        DataRow r = dt.Rows[0];
        return new ReturnHeader
        {
            prmId = I(r["prm_id"]), pmId = I(r["pm_id"]), vendorId = I(r["vendor_id"]), branchId = I(r["branch_id"]), status = I(r["prm_status"]), userId = I(r["prm_userid"]),
            number = NumberOf(r["prm_invoice_no"], I(r["prm_id"])), description = S(r["prm_description"]), date = S(r["d"]), amount = D(r["prm_amount"]), tax = D(r["prm_tax_amount"])
        };
    }

    static List<ReturnLine> ReadLines(MySqlConnection con, MySqlTransaction tx, int prmId, bool forUpdate)
    {
        return Q(con, tx, "select pri_id,itbs_id,itbh_id,pm_id,itm_code,itm_name,pi_price,pi_discount_rate,pri_qty,pri_discount_amount,pri_tax_percentage,pri_cess,pri_tax_amount,pri_total,pri_type "
            + "from tbl_purchase_return_items where prm_id=@id order by row_no,pri_id" + (forUpdate ? " for update" : ""), P("@id", prmId)).Rows.Cast<DataRow>().Select(r => new ReturnLine
        {
            priId = I(r["pri_id"]), itbsId = I(r["itbs_id"]), itbhId = I(r["itbh_id"]), pmId = I(r["pm_id"]), code = S(r["itm_code"]), name = S(r["itm_name"]), price = D(r["pi_price"]),
            discountRate = D(r["pi_discount_rate"]), qty = I(r["pri_qty"]), discountAmount = D(r["pri_discount_amount"]), taxRate = D(r["pri_tax_percentage"]), cess = D(r["pri_cess"]),
            taxAmount = D(r["pri_tax_amount"]), total = D(r["pri_total"]), type = I(r["pri_type"])
        }).ToList();
    }

    // Identifies the exact lines, quantities and note a user reviewed: an edit, receipt or cancel changes it, so a stale page is refused.
    static string VersionOf(ReturnHeader h, IEnumerable<ReturnLine> lines)
    {
        string text = h.status + "|" + h.description + "|" + string.Join(";", lines.OrderBy(l => l.priId).Select(l => l.priId + ":" + l.qty + ":" + l.type));
        using (var sha = System.Security.Cryptography.SHA1.Create())
            return BitConverter.ToString(sha.ComputeHash(System.Text.Encoding.UTF8.GetBytes(text))).Replace("-", "").ToLowerInvariant();
    }

    // For the view page, the edit page and the expandable row of the list. withStock adds, per line, the most the line can be raised to.
    public static object Detail(int staffId, int prmId, bool withStock)
    {
        DataTable h = Q("select prm.prm_id,prm.prm_invoice_no,prm.pm_id,pm.pm_invoice_no,date_format(pm.pm_date,'%Y-%m-%d') as pm_date,date_format(prm.prm_date," + DateFmt + ") as d,"
            + "date_format(prm.prm_last_update_date," + DateFmt + ") as updated,prm.vendor_id,v.vn_name,v.vn_address,v.vn_city,v.vn_state,v.vn_country,v.vn_phone1,v.vn_email,v.vn_gst,v.vn_pan,v.vn_balance,prm.branch_id,br.branch_name,prm.prm_status,"
            + "prm.prm_amount,prm.prm_tax_amount,prm.prm_description,(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=prm.prm_userid) as user_name"
            + ListFrom + "where prm.prm_id=@id and " + ScopeSql, P("@id", prmId), P("@staff", staffId));
        if (h.Rows.Count == 0)
            throw new PurchaseReturnException("The purchase return was not found.");
        DataRow r0 = h.Rows[0];
        int branchId = I(r0["branch_id"]), status = I(r0["prm_status"]);

        DataTable lt = Q("select pri.pri_id,pri.itbs_id,pri.itbh_id,pri.pm_id,pri.itm_code,pri.itm_name," + BatchLabel.Sql("b") + " as itbh_no,u.tum_name,pri.pi_price,pri.pi_discount_rate,pri.pri_qty,pri.pri_discount_amount,"
            + "pri.pri_tax_percentage,pri.pri_cess,pri.pri_tax_amount,pri.pri_total,pri.pri_type,"
            + "date_format(pri.pri_recieved_date," + DateFmt + ") as rdate,(select concat_ws(' ',u1.first_name,u1.last_name) from tbl_user_details u1 where u1.user_id=pri.pri_recieved_id) as rname,"
            + "date_format(pri.pri_approved_date," + DateFmt + ") as adate,(select concat_ws(' ',u2.first_name,u2.last_name) from tbl_user_details u2 where u2.user_id=pri.pri_approved_id) as aname,"
                        + ItemDimension.Batch("b", "dimu") + " as dim "
                        + "from tbl_purchase_return_items pri left join tbl_item_batch b on b.itbh_id=pri.itbh_id " + ItemDimension.BatchJoin("b", "dimu") + " left join tbl_itembranch_stock tis on tis.itbs_id=pri.itbs_id "
            + "left join tbl_item_master m on m.itm_id=tis.itm_id left join tbl_item_uom u on u.tum_id=m.itsv_uom_purchase where pri.prm_id=@id order by pri.row_no,pri.pri_id", P("@id", prmId));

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
                int qty = I(r["pri_qty"]), itbhId = I(r["itbh_id"]);
                if (itbhId <= 0)
                    noBatch = true;
                int max = qty;
                decimal? free = null;
                if (withStock && itbhId > 0)
                {
                    LineLimit lim = ReadLineLimit(con, null, branchId, I(r["pm_id"]), I(r["itbs_id"]), itbhId);
                    free = lim.free;
                    max = qty + lim.extra;
                }
                string rdate = S(r["rdate"]), adate = S(r["adate"]);
                stored.Add(new ReturnLine { priId = I(r["pri_id"]), qty = qty, type = I(r["pri_type"]) });
                lines.Add(new
                {
                    priId = I(r["pri_id"]),
                    code = S(r["itm_code"]),
                    item = S(r["itm_name"]),
                    dim = S(r["dim"]),
                    batchId = itbhId,
                    batch = S(r["itbh_no"]),
                    uom = S(r["tum_name"]),
                    qty = qty,
                    price = D(r["pi_price"]),
                    discountRate = D(r["pi_discount_rate"]),
                    discountAmount = D(r["pri_discount_amount"]),
                    taxRate = D(r["pri_tax_percentage"]),
                    cess = D(r["pri_cess"]),
                    taxAmount = D(r["pri_tax_amount"]),
                    total = D(r["pri_total"]),
                    type = I(r["pri_type"]),
                    receivedBy = IsZeroDate(rdate) ? "" : S(r["rname"]),
                    receivedDate = IsZeroDate(rdate) ? "" : rdate,
                    approvedBy = IsZeroDate(adate) ? "" : S(r["aname"]),
                    approvedDate = IsZeroDate(adate) ? "" : adate,
                    free = free,
                    max = max
                });
            }
        }

        var header = new ReturnHeader { status = status, description = S(r0["prm_description"]) };
        string today = "";
        if (ownBranch)
        {
            using (MySqlConnection con = Open(false))
                today = TodayOf(con, branchId);
        }
        return new
        {
            ok = true,
            id = I(r0["prm_id"]),
            number = NumberOf(r0["prm_invoice_no"], I(r0["prm_id"])),
            date = S(r0["d"]),
            updated = S(r0["updated"]),
            user = S(r0["user_name"]),
            note = S(r0["prm_description"]),
            status = status,
            amount = D(r0["prm_amount"]),
            tax = D(r0["prm_tax_amount"]),
            vendor = new
            {
                id = I(r0["vendor_id"]), name = S(r0["vn_name"]), address = PlainText(S(r0["vn_address"])), city = S(r0["vn_city"]).Trim(), state = S(r0["vn_state"]).Trim(), country = S(r0["vn_country"]).Trim(),
                phone = S(r0["vn_phone1"]).Trim(), email = S(r0["vn_email"]).Trim(), gst = S(r0["vn_gst"]).Trim(), pan = S(r0["vn_pan"]).Trim(), balance = D(r0["vn_balance"])
            },
            branch = new { id = branchId, name = S(r0["branch_name"]) },
            purchase = new { id = I(r0["pm_id"]), invoice = S(r0["pm_invoice_no"]), date = S(r0["pm_date"]) },
            legacy = noBatch,
            canEdit = ownBranch && !noBatch && CanEdit(userType, status),
            canReceive = ownBranch && CanReceive(userType, status),
            canApprove = ownBranch && CanApprove(userType, status),
            canCancel = ownBranch && !noBatch && CanCancel(userType, status),
            version = VersionOf(header, stored),
            today = today,
            lines = lines
        };
    }
}
