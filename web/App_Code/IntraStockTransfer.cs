using commonfunction;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Globalization;
using System.Linq;

// Intra Stock Transfer: a two-stage movement of stock between two warehouses of the SAME state. It is independent of sales orders, reservations and tax.
//  - Intra Out  (web_sales/intra_stock_transfer.aspx)  : dispatch. `sp_save_stock_transfer_intra_out` debits the source warehouse at once (stock ledger action type 19,
//    tbl_itembranch_stock and the source tbl_item_batchbranch row) and stores tbl_stock_transfer_intra_out_header / _items. The stock is then "in transit".
//  - Intra In   (web_sales/intra_stock_receive.aspx)   : receipt. `sp_save_stock_transfer_intra_in` credits the target warehouse (action type 20, tbl_item_batchbranch) and
//    stores tbl_stock_transfer_intra_in_header (stio_id = the dispatch) / _items. A dispatch can be received once, and only with all its items and quantities.
//  - Listing    (web_sales/intra_stock_transfer_list.aspx): one row per dispatch; the receipt, when there is one, is linked by tbl_stock_transfer_intra_in_header.stio_id.
//  - The procedures check neither reservations nor the state of the warehouses, so this class does: free stock = tbl_item_batchbranch.ibhb_qty - SUM(active reservations in
//    that warehouse), the same rule as the sales order reservations, and the two warehouses must share a state. Only batches of the source warehouse's own stock row can be
//    dispatched (the procedure rejects any other batch).
//  - Until the receipt exists the dispatch can be edited (quantities lowered, raised or an item removed); see IntraStockTransferEdit.cs. The procedures have no edit, so the
//    change is posted as a correcting stock ledger row in the same way the procedure posts it.
//  - Quantities are in the item's purchase UOM, which is the unit of tbl_item_batchbranch.ibhb_qty.
public class IntraException : Exception
{
    public IntraException(string message) : base(message) { }
}

public class IntraWarehouse
{
    public int branchId;
    public string name;
    public int stateId;
    public string stateName;
}

public class IntraWarehouseList
{
    public List<IntraWarehouse> sources = new List<IntraWarehouse>();
    public List<IntraWarehouse> targets = new List<IntraWarehouse>();
}

public class IntraItemOption
{
    public int itmId;
    public string code, name, uom;
    public decimal free;
    public int batches;
}

public class IntraBatchOption
{
    public int itbhId;
    public string batchNo, created, dim;
    public decimal onHand, reserved, free, rate;
}

public class IntraResult
{
    public bool ok;
    public string message;
    public int id;
}

public class IntraOutLine
{
    public int itmId { get; set; }
    public int itbhId { get; set; }
    public decimal qty { get; set; }
}

public class IntraOutRequest
{
    public int sourceBranchId { get; set; }
    public int targetBranchId { get; set; }
    public string sessionId { get; set; }
    public string transferDate { get; set; }
    public List<IntraOutLine> lines { get; set; }
}

public class IntraEditLine
{
    public int stioiId { get; set; }
    public decimal qty { get; set; }
}

// Lines that are not listed are removed from the dispatch.
public class IntraEditRequest
{
    public int stioId { get; set; }
    public string version { get; set; }
    public List<IntraEditLine> lines { get; set; }
}

public class IntraReceiveRequest
{
    public int stioId { get; set; }
    public string version { get; set; }
    public string receiptDate { get; set; }
}

public static partial class IntraStockTransfer
{
    // Same permission as New Transfer; ownership of the warehouses decides who may dispatch, edit or receive.
    public const int PageId = 7;
    const string ErrorLog = "stocktransfererror";
    const decimal MaxQty = 999999999m;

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

    public static string Fmt(decimal v)
    {
        return v.ToString("0.###", CultureInfo.InvariantCulture);
    }

    // A MySQL user lock (the procedures use the same mechanism to number their rows). Released when disposed.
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
                    throw new IntraException("Another change to this " + (suffix.StartsWith("intra_br_") ? "warehouse" : "transfer") + " is in progress. Please try again in a moment.");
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

    static NamedLock BranchLock(MySqlConnection con, int branchId) { return new NamedLock(con, "intra_br_" + branchId); }
    static NamedLock TransferLock(MySqlConnection con, int stioId) { return new NamedLock(con, "intra_st_" + stioId); }

    // ---------- access ----------
    // Page methods bypass Page_Load, so the login cookies and the page permission are checked again here.
    public static int Staff()
    {
        int staff = BatchTrace.AuthorizedStaffId(PageId);
        if (staff <= 0)
            throw new IntraException("Your session has expired or you do not have access. Please sign in again.");
        return staff;
    }

    static HashSet<int> OwnBranches(MySqlConnection con, int staffId)
    {
        var set = new HashSet<int>();
        foreach (DataRow r in Q(con, null, "select branch_id from tbl_user_branches where user_id=@u", P("@u", staffId)).Rows)
            set.Add(I(r["branch_id"]));
        return set;
    }

    // Serializes the result for a page method; a message meant for the user (IntraException) is returned as is, anything else is logged.
    public static string Respond(Func<object> action)
    {
        try
        {
            return JsonConvert.SerializeObject(action());
        }
        catch (IntraException ex)
        {
            return JsonConvert.SerializeObject(new IntraResult { message = ex.Message });
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            return JsonConvert.SerializeObject(new IntraResult { message = "The request could not be completed. Please try again." });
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

    // ---------- warehouses ----------
    const string WarehouseSql = "select b.branch_id,b.branch_name,ifnull(b.branch_state_id,0) as state_id,s.state_name,b.branch_timezone "
        + "from tbl_branch b left join tbl_state s on s.state_id=b.branch_state_id";

    static IntraWarehouse ToWarehouse(DataRow r)
    {
        return new IntraWarehouse { branchId = I(r["branch_id"]), name = S(r["branch_name"]), stateId = I(r["state_id"]), stateName = S(r["state_name"]) };
    }

    // The source is one of the user's own warehouses. Every warehouse is offered as a target; the page narrows them to the source's state and the server checks it again.
    public static IntraWarehouseList LoadWarehouses(int staffId)
    {
        var list = new IntraWarehouseList();
        using (MySqlConnection con = Open(false))
        {
            foreach (DataRow r in Q(con, null, WarehouseSql + " order by b.branch_name").Rows)
                list.targets.Add(ToWarehouse(r));
            foreach (DataRow r in Q(con, null, WarehouseSql + " where b.branch_id in (select branch_id from tbl_user_branches where user_id=@u) order by b.branch_name", P("@u", staffId)).Rows)
                list.sources.Add(ToWarehouse(r));
        }
        return list;
    }

    // Both warehouses exist, are different, have a state and share it.
    static void RequireSameState(MySqlConnection con, int fromBranchId, int toBranchId)
    {
        if (fromBranchId <= 0)
            throw new IntraException("Select the source warehouse.");
        if (toBranchId <= 0)
            throw new IntraException("Select the target warehouse.");
        if (fromBranchId == toBranchId)
            throw new IntraException("The source and target warehouses must be different.");
        DataTable dt = Q(con, null, WarehouseSql + " where b.branch_id in (@f,@t)", P("@f", fromBranchId), P("@t", toBranchId));
        IntraWarehouse from = null, to = null;
        foreach (DataRow r in dt.Rows)
        {
            IntraWarehouse w = ToWarehouse(r);
            if (w.branchId == fromBranchId) from = w;
            if (w.branchId == toBranchId) to = w;
        }
        if (from == null)
            throw new IntraException("Select a valid source warehouse.");
        if (to == null)
            throw new IntraException("Select a valid target warehouse.");
        foreach (IntraWarehouse w in new[] { from, to })
        {
            if (w.stateId <= 0)
                throw new IntraException("The state of the warehouse " + w.name + " is not set, so the transfer cannot be checked. Update the warehouse first.");
        }
        if (from.stateId != to.stateId)
            throw new IntraException("Intra stock transfers are allowed only between warehouses in the same state. " + from.name + " is in " + from.stateName + " and " + to.name + " is in " + to.stateName + ".");
    }

    static string TodayOf(MySqlConnection con, int branchId)
    {
        string tz = S(Q(con, null, "select branch_timezone from tbl_branch where branch_id=@b", P("@b", branchId)).Rows.Cast<DataRow>().Select(r => r[0]).FirstOrDefault());
        try { return BranchClock.FromBranchTimeZone(tz, branchId).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture); }
        catch (InvalidOperationException ex) { throw new IntraException(ex.Message); }
    }

    static DateTime ParseDate(string value, string what)
    {
        DateTime d;
        if (string.IsNullOrWhiteSpace(value) || !DateTime.TryParseExact(value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out d))
            throw new IntraException("Select a valid " + what + " date.");
        return d;
    }

    // ---------- batches and free stock ----------
    // One row per batch of the item's own stock row in the warehouse (the procedure accepts no other batch). bb is the batch row the procedure uses: the first of the warehouse.
    // Free stock = stock of the batch in the warehouse - every active reservation of the batch in that warehouse (a reservation without a warehouse belongs to the batch's own).
    const string BatchFrom = " from tbl_itembranch_stock tis inner join tbl_item_master m on m.itm_id=tis.itm_id "
        + "left join tbl_item_uom u on u.tum_id=m.itsv_uom_purchase "
        + "inner join tbl_item_batch b on b.itbs_id=tis.itbs_id and b.itm_id=tis.itm_id and ifnull(b.itbh_status,1)=1 "
        + "left join tbl_item_batchbranch bb on bb.itbh_id=b.itbh_id and bb.branch_id=tis.branch_id "
        + "and bb.ibhb_id=(select min(x.ibhb_id) from tbl_item_batchbranch x where x.itbh_id=b.itbh_id and x.branch_id=tis.branch_id) ";

    const string ReservedSql = "ifnull((select sum(r.itbsr_qty) from tbl_item_batchstock_reserve r where r.itbh_id=b.itbh_id and ifnull(nullif(r.branch_id,0),b.branch_id)=tis.branch_id),0)";

    static decimal FreeOf(decimal onHand, decimal reserved)
    {
        decimal f = onHand - reserved;
        return f > 0m ? f : 0m;
    }

    sealed class BatchStock
    {
        public int itbsId;
        public string itemName, batchNo, uom;
        public decimal onHand, reserved, free, rate;
    }

    // Null when the batch is not a batch of the item's stock in the warehouse. Locks nothing: callers hold the warehouse lock.
    static BatchStock ReadBatchStock(MySqlConnection con, MySqlTransaction tx, int branchId, int itmId, int itbhId)
    {
        DataTable dt = Q(con, tx, "select tis.itbs_id,tis.itm_name," + BatchLabel.Sql("b") + " as itbh_no,u.tum_name,ifnull(bb.ibhb_qty,0) as onhand," + ReservedSql + " as reserved,"
            + "coalesce(b.itbh_cost,tis.itbs_purchase_price,0) as rate" + BatchFrom
            + "where tis.branch_id=@s and tis.itm_id=@i and b.itbh_id=@b", P("@s", branchId), P("@i", itmId), P("@b", itbhId));
        if (dt.Rows.Count == 0)
            return null;
        DataRow r = dt.Rows[0];
        decimal onHand = D(r["onhand"]), reserved = D(r["reserved"]);
        return new BatchStock
        {
            itbsId = I(r["itbs_id"]), itemName = S(r["itm_name"]), batchNo = S(r["itbh_no"]), uom = S(r["tum_name"]),
            onHand = onHand, reserved = reserved, free = FreeOf(onHand, reserved), rate = D(r["rate"])
        };
    }

    static string Describe(BatchStock s) { return s.itemName + " (batch " + s.batchNo + ")"; }

    // Items of the warehouse that have free stock in at least one batch, for the item picker.
    public static List<IntraItemOption> SearchItems(int staffId, int sourceBranchId, string term)
    {
        term = (term ?? "").Trim();
        if (term.Length > 60)
            term = term.Substring(0, 60);
        using (MySqlConnection con = Open(false))
        {
            RequireOwnSource(con, staffId, sourceBranchId);
            DataTable dt = Q(con, null, "select x.itm_id,x.itm_code,x.itm_name,x.uom,sum(x.free) as free,count(*) as batches from ("
                + "select tis.itm_id,tis.itm_code,tis.itm_name,u.tum_name as uom,greatest(ifnull(bb.ibhb_qty,0)-" + ReservedSql + ",0) as free" + BatchFrom
                + "where tis.branch_id=@s and ifnull(bb.ibhb_qty,0)>0 and (tis.itm_name like @t or tis.itm_code like @t)) x "
                + "where x.free>0 group by x.itm_id,x.itm_code,x.itm_name,x.uom order by x.itm_name limit 20",
                P("@s", sourceBranchId), P("@t", "%" + EscapeLike(term) + "%"));
            return dt.Rows.Cast<DataRow>().Select(r => new IntraItemOption
            {
                itmId = I(r["itm_id"]), code = S(r["itm_code"]), name = S(r["itm_name"]), uom = S(r["uom"]), free = D(r["free"]), batches = I(r["batches"])
            }).ToList();
        }
    }

    // The batches of one item in the warehouse with their stock, the active reservations and what is left to transfer.
    public static List<IntraBatchOption> LoadBatches(int staffId, int sourceBranchId, int itmId)
    {
        using (MySqlConnection con = Open(false))
        {
            RequireOwnSource(con, staffId, sourceBranchId);
            DataTable dt = Q(con, null, "select b.itbh_id," + BatchLabel.Sql("b") + " as itbh_no,date_format(b.itbh_createddate,'%Y-%m-%d') as created,ifnull(bb.ibhb_qty,0) as onhand," + ReservedSql + " as reserved,"
                + "coalesce(b.itbh_cost,tis.itbs_purchase_price,0) as rate," + ItemDimension.Batch("b", "bdu") + " as dim" + BatchFrom + ItemDimension.BatchJoin("b", "bdu")
                + "where tis.branch_id=@s and tis.itm_id=@i and ifnull(bb.ibhb_qty,0)>0 "
                + "order by (b.itbh_createddate is null),b.itbh_createddate,b.itbh_id", P("@s", sourceBranchId), P("@i", itmId));
            return dt.Rows.Cast<DataRow>().Select(r =>
            {
                string created = S(r["created"]);
                decimal onHand = D(r["onhand"]), reserved = D(r["reserved"]);
                return new IntraBatchOption
                {
                    itbhId = I(r["itbh_id"]), batchNo = S(r["itbh_no"]), dim = S(r["dim"]), created = created.StartsWith("0000") ? "" : created,
                    onHand = onHand, reserved = reserved, free = FreeOf(onHand, reserved), rate = D(r["rate"])
                };
            }).ToList();
        }
    }

    static void RequireOwnSource(MySqlConnection con, int staffId, int sourceBranchId)
    {
        if (sourceBranchId <= 0)
            throw new IntraException("Select the source warehouse.");
        if (!OwnBranches(con, staffId).Contains(sourceBranchId))
            throw new IntraException("You do not have access to the source warehouse.");
    }

    // A quantity must be positive and have at most three decimals (the procedures store batch quantities with three).
    static void RequireQuantity(decimal qty)
    {
        if (qty <= 0m || qty > MaxQty || Math.Round(qty, 3) != qty)
            throw new IntraException("The transfer quantity must be greater than zero and have no more than three decimal places.");
    }
}
