using commonfunction;
using MySql.Data.MySqlClient;

// tbl_item_batchbranch (itbh_id, branch_id, ibhb_qty) is the per-warehouse quantity of a batch and the source of truth for reservable stock.
// A batch normally lives in its own warehouse (tbl_item_batch.branch_id), but a stock transfer gives it a row in the target warehouse too, so the
// movement methods that take a branchId work on that warehouse's row; without one they use the batch's own warehouse.
// Every app-side change of tbl_item_batch.itbh_currentqty (the total over all warehouses) is mirrored here.
// All methods run inside the caller's open transaction.
public static class BatchBranchStock
{
    static MySqlParameter[] Args(int batchId, decimal qty)
    {
        return new MySqlParameter[] { new MySqlParameter("@q", qty), new MySqlParameter("@b", batchId) };
    }

    // Adds stock to the batch's warehouse row; the row is created when the batch has none yet.
    public static void Credit(mySqlConnection db, int batchId, decimal qty)
    {
        if (qty <= 0)
            return;
        db.ExecuteQueryForTransaction("update tbl_item_batchbranch bb inner join tbl_item_batch b on b.itbh_id=bb.itbh_id and bb.branch_id=b.branch_id "
            + "set bb.ibhb_qty=ifnull(bb.ibhb_qty,0)+@q where b.itbh_id=@b", Args(batchId, qty));
        db.ExecuteQueryForTransaction("insert into tbl_item_batchbranch (itbh_id,branch_id,ibhb_qty) "
            + "select b.itbh_id,b.branch_id,@q from tbl_item_batch b where b.itbh_id=@b and b.branch_id is not null "
            + "and not exists (select 1 from tbl_item_batchbranch x where x.itbh_id=b.itbh_id and x.branch_id=b.branch_id)", Args(batchId, qty));
    }

    // Removes stock from the batch's warehouse row, never below zero.
    public static void Debit(mySqlConnection db, int batchId, decimal qty)
    {
        if (qty <= 0)
            return;
        db.ExecuteQueryForTransaction("update tbl_item_batchbranch bb inner join tbl_item_batch b on b.itbh_id=bb.itbh_id and bb.branch_id=b.branch_id "
            + "set bb.ibhb_qty=greatest(ifnull(bb.ibhb_qty,0)-@q,0) where b.itbh_id=@b", Args(batchId, qty));
    }

    // A transferred batch also holds stock in other warehouses (a tbl_item_batchbranch row per warehouse), so the movement names the warehouse.
    // branchId <= 0 means the batch's own warehouse.
    public static void Credit(mySqlConnection db, int batchId, int branchId, decimal qty)
    {
        if (branchId <= 0)
        {
            Credit(db, batchId, qty);
            return;
        }
        if (qty <= 0)
            return;
        var ps = new MySqlParameter[] { new MySqlParameter("@q", qty), new MySqlParameter("@b", batchId), new MySqlParameter("@w", branchId) };
        db.ExecuteQueryForTransaction("update tbl_item_batchbranch set ibhb_qty=ifnull(ibhb_qty,0)+@q where itbh_id=@b and branch_id=@w", ps);
        db.ExecuteQueryForTransaction("insert into tbl_item_batchbranch (itbh_id,branch_id,ibhb_qty) select @b,@w,@q from dual "
            + "where not exists (select 1 from tbl_item_batchbranch x where x.itbh_id=@b and x.branch_id=@w)", ps);
    }

    public static void Debit(mySqlConnection db, int batchId, int branchId, decimal qty)
    {
        if (branchId <= 0)
        {
            Debit(db, batchId, qty);
            return;
        }
        if (qty <= 0)
            return;
        db.ExecuteQueryForTransaction("update tbl_item_batchbranch set ibhb_qty=greatest(ifnull(ibhb_qty,0)-@q,0) where itbh_id=@b and branch_id=@w",
            new MySqlParameter[] { new MySqlParameter("@q", qty), new MySqlParameter("@b", batchId), new MySqlParameter("@w", branchId) });
    }

    // The stock row (tbl_itembranch_stock) of the batch's item in a warehouse; fallback when the item has none there.
    public static int ItbsAt(mySqlConnection db, int batchId, int branchId, int fallback)
    {
        if (branchId <= 0)
            return fallback;
        int id;
        string found = db.SelectScalarForTransaction("select tis.itbs_id from tbl_item_batch b inner join tbl_itembranch_stock t0 on t0.itbs_id=b.itbs_id "
            + "inner join tbl_itembranch_stock tis on tis.itm_id=t0.itm_id and tis.branch_id=@w where b.itbh_id=@b order by tis.itbs_id limit 1",
            new MySqlParameter[] { new MySqlParameter("@b", batchId), new MySqlParameter("@w", branchId) });
        return int.TryParse(found, out id) && id > 0 ? id : fallback;
    }

    public static void Clear(mySqlConnection db, int batchId)
    {
        db.ExecuteQueryForTransaction("update tbl_item_batchbranch set ibhb_qty=0 where itbh_id=@b", new MySqlParameter[] { new MySqlParameter("@b", batchId) });
    }

    // For a batch created with its quantity already in tbl_item_batch.itbh_currentqty: records that quantity for its warehouse when no row exists yet.
    public static void EnsureRow(mySqlConnection db, int batchId)
    {
        db.ExecuteQueryForTransaction("insert into tbl_item_batchbranch (itbh_id,branch_id,ibhb_qty) "
            + "select b.itbh_id,b.branch_id,greatest(ifnull(b.itbh_currentqty,0),0) from tbl_item_batch b where b.itbh_id=@b and b.branch_id is not null "
            + "and not exists (select 1 from tbl_item_batchbranch x where x.itbh_id=b.itbh_id and x.branch_id=b.branch_id)",
            new MySqlParameter[] { new MySqlParameter("@b", batchId) });
    }
}
