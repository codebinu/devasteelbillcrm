using commonfunction;
using MySql.Data.MySqlClient;
using System;

// Interstock transfers move stock only between warehouses of different states. Every transfer page and save routine checks this one rule.
public static class InterstockTransferRule
{
    public const string SameStateMessage = "Interstock transfers are allowed only between warehouses in different states. The source and destination warehouses are in the same state.";

    // True only when both warehouses exist, both have a state, and the states differ.
    public static bool IsInterState(mySqlConnection db, int fromBranchId, int toBranchId)
    {
        if (fromBranchId <= 0 || toBranchId <= 0)
            return false;
        string n = db.SelectScalar("select count(*) from tbl_branch f join tbl_branch t on t.branch_id=@t "
            + "where f.branch_id=@f and ifnull(f.branch_state_id,0)>0 and ifnull(t.branch_state_id,0)>0 and f.branch_state_id<>t.branch_state_id",
            new MySqlParameter[] { new MySqlParameter("@f", fromBranchId), new MySqlParameter("@t", toBranchId) });
        return n != null && n != "0";
    }

    // Throws InvalidOperationException (message safe to show) when the pair is not an interstate pair.
    public static void Require(mySqlConnection db, string fromBranchId, string toBranchId)
    {
        int f, t;
        if (!int.TryParse(fromBranchId, out f) || !int.TryParse(toBranchId, out t) || !IsInterState(db, f, t))
            throw new InvalidOperationException(SameStateMessage);
    }
}
