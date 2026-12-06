using commonfunction;
using MySql.Data.MySqlClient;

// tbl_item_batchbranch (itbh_id, branch_id, ibhb_qty) is the per-warehouse quantity of a batch and the source of truth for reservable stock.
// Every app-side change of tbl_item_batch.itbh_currentqty is mirrored here, on the batch's own warehouse (tbl_item_batch.branch_id).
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
