using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Listing and detail of Intra Stock Transfers (web_sales/intra_stock_transfer_list.aspx, intra_stock_receive.aspx and the edit mode of intra_stock_transfer.aspx). Read-only.
//  - One row = one Intra Out (tbl_stock_transfer_intra_out_header). Its Intra In, if received, is tbl_stock_transfer_intra_in_header.stio_id = stio_id, so both
//    entries show under the same row. Intra Out numbers and Intra In numbers are separate sequences.
//  - Status: "pending" = dispatched and not yet received (stock in transit); "received" = an Intra In exists (completed, no longer editable).
//  - A user sees the transfers whose source or target warehouse is one of their own (tbl_user_branches). The source warehouse's users may edit a pending transfer,
//    the target warehouse's users may receive it.
public static partial class IntraStockTransfer
{
    const string DateFmt = "'%Y-%m-%d %H:%i:%s'";

    const string ScopeSql = "(h.branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff) "
        + "or h.stio_to_branchid_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff))";

    const string ListFrom = " from tbl_stock_transfer_intra_out_header h "
        + "left join (select stio_id,min(stii_id) as stii_id from tbl_stock_transfer_intra_in_header group by stio_id) ri on ri.stio_id=h.stio_id "
        + "left join tbl_stock_transfer_intra_in_header i on i.stii_id=ri.stii_id "
        + "left join tbl_branch fb on fb.branch_id=h.branch_id "
        + "left join tbl_branch tb on tb.branch_id=h.stio_to_branchid_id ";

    const string AmountSql = "(select ifnull(sum(oi.stioi_amount),0) from tbl_stock_transfer_intra_out_items oi where oi.stio_id=h.stio_id)";

    static List<MySqlParameter> Clone(List<MySqlParameter> source)
    {
        return source.Select(p => new MySqlParameter(p.ParameterName, p.Value)).ToList();
    }

    static bool TryDate(string v, out DateTime d)
    {
        return DateTime.TryParseExact((v ?? "").Replace("/", "-"), "dd-MM-yyyy", CultureInfo.InvariantCulture, DateTimeStyles.None, out d);
    }

    // ---------- filter options ----------
    public static string Options(int staffId)
    {
        var ps = new[] { P("@staff", staffId) };
        string scope = " from tbl_stock_transfer_intra_out_header h where " + ScopeSql;
        DataTable branches = Q("select tb.branch_id,tb.branch_name from tbl_branch tb where tb.branch_id in "
            + "(select h.branch_id" + scope + " union select h.stio_to_branchid_id" + scope + ") order by tb.branch_name,tb.branch_id", ps);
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
            // An Intra Out or Intra In number (with or without #), or text found on any of its lines.
            cond += " and (cast(h.stio_id as char)=@sx or cast(i.stii_id as char)=@sx or exists (select 1 from tbl_stock_transfer_intra_out_items si "
                + "left join tbl_item_master im on im.itm_id=si.itm_id left join tbl_item_batch bt on bt.itbh_id=si.itbh_id where si.stio_id=h.stio_id and "
                + "(im.itm_name like @s or im.itm_code like @s or bt.itbh_no like @s or bt.itbh_custbatchid like @s)))";
            ps.Add(P("@s", "%" + EscapeLike(v) + "%"));
            ps.Add(P("@sx", v.TrimStart('#')));
        }
        if (filters.TryGetValue("from_date", out v) && TryDate(v, out d))
        {
            cond += " and h.stio_date >= @from";
            ps.Add(P("@from", d.Date));
        }
        if (filters.TryGetValue("to_date", out v) && TryDate(v, out d))
        {
            cond += " and h.stio_date < @to";
            ps.Add(P("@to", d.Date.AddDays(1)));
        }
        if (filters.TryGetValue("status", out v))
        {
            if (v == "pending") cond += " and i.stii_id is null";
            else if (v == "received") cond += " and i.stii_id is not null";
        }
        if (filters.TryGetValue("direction", out v))
        {
            if (v == "out") cond += " and h.branch_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff)";
            else if (v == "in") cond += " and h.stio_to_branchid_id in (select ub.branch_id from tbl_user_branches ub where ub.user_id=@staff)";
        }
        if (filters.TryGetValue("source", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and h.branch_id=@source";
            ps.Add(P("@source", n));
        }
        if (filters.TryGetValue("target", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and h.stio_to_branchid_id=@target";
            ps.Add(P("@target", n));
        }
        if (filters.TryGetValue("user", out v) && int.TryParse(v, out n) && n > 0)
        {
            cond += " and h.user_id=@user";
            ps.Add(P("@user", n));
        }

        DataTable summary = Q("select count(*) as c,ifnull(sum(i.stii_id is null),0) as p,ifnull(sum(i.stii_id is not null),0) as r,ifnull(sum(" + AmountSql + "),0) as amt" + ListFrom + cond, Clone(ps).ToArray());
        int count = I(summary.Rows[0]["c"]);
        if (count == 0)
            return JsonConvert.SerializeObject(new { count = 0, pending = 0, received = 0, totalAmount = 0m, rows = new object[0] });

        string key;
        switch (sortBy)
        {
            case "id": key = "h.stio_id"; break;
            case "source": key = "fb.branch_name"; break;
            case "target": key = "tb.branch_name"; break;
            case "status": key = "(i.stii_id is not null)"; break;
            case "items": key = "item_count"; break;
            case "amount": key = "amount"; break;
            case "user": key = "user_name"; break;
            default: key = "h.stio_date"; break;
        }
        string dir = (sortDir ?? "").ToLower() == "asc" ? "asc" : "desc";
        int offset = (page - 1) * perpage;

        DataTable dt = Q("select h.stio_id,date_format(h.stio_date," + DateFmt + ") as stio_date,h.branch_id,h.stio_to_branchid_id,fb.branch_name as from_name,tb.branch_name as to_name,"
            + "(select s.state_name from tbl_state s where s.state_id=fb.branch_state_id) as from_state,(select s.state_name from tbl_state s where s.state_id=tb.branch_state_id) as to_state,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.user_id) as user_name,"
            + "(select count(*) from tbl_stock_transfer_intra_out_items oi where oi.stio_id=h.stio_id) as item_count,"
            + AmountSql + " as amount,i.stii_id,date_format(i.stii_date," + DateFmt + ") as stii_date,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=i.user_id) as in_user,"
            + "(select count(*) from tbl_user_branches ub where ub.user_id=@staff and ub.branch_id=h.branch_id) as owns_source,"
            + "(select count(*) from tbl_user_branches ub where ub.user_id=@staff and ub.branch_id=h.stio_to_branchid_id) as owns_target"
            + ListFrom + cond + " order by " + key + " " + dir + ",h.stio_id desc limit " + offset + "," + perpage, Clone(ps).ToArray());

        var rows = dt.Rows.Cast<DataRow>().Select(r =>
        {
            bool received = I(r["stii_id"]) > 0;
            return new
            {
                id = I(r["stio_id"]),
                date = S(r["stio_date"]),
                fromId = I(r["branch_id"]),
                from = S(r["from_name"]),
                fromState = S(r["from_state"]),
                toId = I(r["stio_to_branchid_id"]),
                to = S(r["to_name"]),
                toState = S(r["to_state"]),
                user = S(r["user_name"]),
                items = I(r["item_count"]),
                amount = D(r["amount"]),
                status = received ? "received" : "pending",
                inId = I(r["stii_id"]),
                inDate = S(r["stii_date"]),
                inUser = S(r["in_user"]),
                canEdit = !received && I(r["owns_source"]) > 0,
                canReceive = !received && I(r["owns_target"]) > 0
            };
        }).ToList();
        return JsonConvert.SerializeObject(new { count = count, pending = I(summary.Rows[0]["p"]), received = I(summary.Rows[0]["r"]), totalAmount = D(summary.Rows[0]["amt"]), rows = rows });
    }

    // ---------- one transfer in detail ----------
    // For the receipt and edit pages and the expandable row of the list. withStock adds, per line, the most the line can be raised to (its quantity + the free stock of its batch).
    public static object Detail(int staffId, int stioId, bool withStock)
    {
        DataTable h = Q("select h.stio_id,date_format(h.stio_date,'%Y-%m-%d') as d,date_format(h.stio_updated_date," + DateFmt + ") as updated,h.branch_id,h.stio_to_branchid_id,"
            + "fb.branch_name as from_name,tb.branch_name as to_name,(select s.state_name from tbl_state s where s.state_id=fb.branch_state_id) as from_state,"
            + "(select s.state_name from tbl_state s where s.state_id=tb.branch_state_id) as to_state,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.user_id) as user_name,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.stio_updated_user) as updated_name,"
            + "i.stii_id,date_format(i.stii_date,'%Y-%m-%d') as stii_date,date_format(i.stii_created_date," + DateFmt + ") as stii_created,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=i.user_id) as in_user,"
            + "(select count(*) from tbl_user_branches ub where ub.user_id=@staff and ub.branch_id=h.branch_id) as owns_source,"
            + "(select count(*) from tbl_user_branches ub where ub.user_id=@staff and ub.branch_id=h.stio_to_branchid_id) as owns_target"
            + ListFrom + "where h.stio_id=@id and " + ScopeSql, P("@id", stioId), P("@staff", staffId));
        if (h.Rows.Count == 0)
            throw new IntraException("The transfer was not found.");
        DataRow r0 = h.Rows[0];
        int fromId = I(r0["branch_id"]);
        bool received = I(r0["stii_id"]) > 0;
        bool canEdit = !received && I(r0["owns_source"]) > 0, canReceive = !received && I(r0["owns_target"]) > 0;

        DataTable lt = Q("select oi.stioi_id,oi.itm_id,im.itm_code,im.itm_name,oi.itbh_id," + BatchLabel.Sql("bt") + " as itbh_no," + ItemDimension.Batch("bt", "bdu") + " as dim,u.tum_name,oi.stioi_quantity,oi.stioi_rate,oi.stioi_amount,ii.stiii_quantity "
            + "from tbl_stock_transfer_intra_out_items oi left join tbl_item_master im on im.itm_id=oi.itm_id left join tbl_item_batch bt on bt.itbh_id=oi.itbh_id " + ItemDimension.BatchJoin("bt", "bdu")
            + "left join tbl_item_uom u on u.tum_id=im.itsv_uom_purchase "
            + "left join tbl_stock_transfer_intra_in_items ii on ii.stioi_id=oi.stioi_id and ii.stii_id=@in "
            + "where oi.stio_id=@id order by oi.stioi_id", P("@id", stioId), P("@in", I(r0["stii_id"])));
        var lines = new List<object>();
        var items = new List<DispatchItem>();
        decimal totalAmount = 0m;
        using (MySqlConnection con = withStock && canEdit ? Open(false) : null)
        {
            foreach (DataRow r in lt.Rows)
            {
                decimal qty = D(r["stioi_quantity"]);
                decimal max = qty;
                decimal? free = null;
                if (con != null && I(r["itbh_id"]) > 0)
                {
                    BatchStock s = ReadBatchStock(con, null, fromId, I(r["itm_id"]), I(r["itbh_id"]));
                    if (s != null)
                    {
                        free = s.free;
                        max = qty + s.free;
                    }
                }
                items.Add(new DispatchItem { stioiId = I(r["stioi_id"]), itbhId = I(r["itbh_id"]), qty = qty });
                totalAmount += D(r["stioi_amount"]);
                lines.Add(new
                {
                    stioiId = I(r["stioi_id"]),
                    itemId = I(r["itm_id"]),
                    code = S(r["itm_code"]),
                    item = S(r["itm_name"]),
                    dim = S(r["dim"]),
                    batchId = I(r["itbh_id"]),
                    batch = S(r["itbh_no"]),
                    uom = S(r["tum_name"]),
                    qty = qty,
                    receivedQty = received ? (decimal?)D(r["stiii_quantity"]) : null,
                    rate = D(r["stioi_rate"]),
                    amount = D(r["stioi_amount"]),
                    free = free,
                    max = max
                });
            }
        }

        string today = "";
        if (canReceive || canEdit)
        {
            using (MySqlConnection con = Open(false))
                today = TodayOf(con, canReceive ? I(r0["stio_to_branchid_id"]) : fromId);
        }
        return new
        {
            ok = true,
            id = I(r0["stio_id"]),
            date = S(r0["d"]),
            updated = S(r0["updated"]),
            updatedBy = S(r0["updated_name"]),
            user = S(r0["user_name"]),
            from = new { id = fromId, name = S(r0["from_name"]), state = S(r0["from_state"]) },
            to = new { id = I(r0["stio_to_branchid_id"]), name = S(r0["to_name"]), state = S(r0["to_state"]) },
            status = received ? "received" : "pending",
            inId = I(r0["stii_id"]),
            inDate = S(r0["stii_date"]),
            inCreated = S(r0["stii_created"]),
            inUser = S(r0["in_user"]),
            canEdit = canEdit,
            canReceive = canReceive,
            version = VersionOf(items),
            today = today,
            totalAmount = totalAmount,
            lines = lines
        };
    }
}
