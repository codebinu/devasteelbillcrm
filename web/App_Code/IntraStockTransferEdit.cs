using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Edit of a dispatched transfer (Intra Out) until it is received. The save procedures have no edit, so this posts the difference the way sp_save_stock_transfer_intra_out
// posts a dispatch, all in ONE database transaction:
//  - a lowered quantity or a removed line returns the difference to the source warehouse: tbl_item_batchbranch.ibhb_qty is credited (its row is re-created when the
//    dispatch had emptied it) and a correcting stock ledger row (action type 19, same transfer reference, credit) is added;
//  - a raised quantity needs free stock (stock - active reservations) and ledger stock in the source warehouse, then debits them the same way (ledger debit);
//  - tbl_itembranch_stock.itbs_stock is set from the ledger total again, and tbl_stock_transfer_intra_out_items gets the new quantity and amount (rate x quantity).
// Ledger rows are added, never changed, so the closing stock of every later row stays valid. The correcting rows carry the dispatch date.
// The edit runs under the source warehouse lock and the transfer lock, and the receipt takes the transfer lock too, so an edit and a receipt can never overlap. The
// version token proves the user edited the current lines. A received transfer is never changed. At least one line must remain.
public static partial class IntraStockTransfer
{
    const int IntraOutActionType = 19;

    public static IntraResult EditOut(IntraEditRequest rq)
    {
        var result = new IntraResult();
        try
        {
            int staff = Staff();
            if (rq == null || rq.stioId <= 0)
                throw new IntraException("Select the transfer to edit.");
            if (rq.lines == null || rq.lines.Count == 0)
                throw new IntraException("A transfer must keep at least one item. Quantities cannot all be removed.");
            if (rq.lines.Any(l => l == null || l.stioiId <= 0) || rq.lines.Select(l => l.stioiId).Distinct().Count() != rq.lines.Count)
                throw new IntraException("Invalid transfer lines.");
            foreach (IntraEditLine l in rq.lines)
                RequireQuantity(l.qty);

            using (MySqlConnection con = Open(true))
            {
                DispatchHeader first = ReadHeader(con, null, rq.stioId, false);
                if (first == null)
                    throw new IntraException("The transfer was not found.");
                if (!OwnBranches(con, staff).Contains(first.fromBranchId))
                    throw new IntraException("Only a user of the dispatching warehouse can edit this transfer.");

                using (BranchLock(con, first.fromBranchId))
                using (TransferLock(con, rq.stioId))
                {
                    MySqlTransaction tx = con.BeginTransaction();
                    try
                    {
                        ApplyEdit(con, tx, staff, rq);
                        tx.Commit();
                    }
                    catch
                    {
                        try { tx.Rollback(); }
                        catch (Exception rollbackError) { new LogClass(ErrorLog).write(rollbackError); }
                        throw;
                    }
                }
            }
            result.ok = true;
            result.id = rq.stioId;
            result.message = "Intra Out #" + rq.stioId + " was updated.";
        }
        catch (IntraException ex)
        {
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            result.message = "The transfer could not be updated and no changes were made. Please try again.";
        }
        return result;
    }

    static void ApplyEdit(MySqlConnection con, MySqlTransaction tx, int staff, IntraEditRequest rq)
    {
        DispatchHeader h = ReadHeader(con, tx, rq.stioId, true);
        if (h == null)
            throw new IntraException("The transfer was not found.");
        if (h.receivedId > 0)
            throw new IntraException("This transfer has already been received (Intra In #" + h.receivedId + ") and can no longer be changed.");
        List<DispatchItem> items = ReadItems(con, tx, rq.stioId, true);
        if (string.IsNullOrEmpty(rq.version) || rq.version != VersionOf(items))
            throw new IntraException("The transfer was changed after you opened it. Reload the page and edit the current transfer.");

        var wanted = rq.lines.ToDictionary(l => l.stioiId, l => l.qty);
        if (wanted.Keys.Any(id => items.All(i => i.stioiId != id)))
            throw new IntraException("A line does not belong to this transfer. Reload the page.");

        DateTime ledgerDate = DateTime.ParseExact(h.date, "yyyy-MM-dd", CultureInfo.InvariantCulture);
        int changed = 0;
        foreach (DispatchItem item in items)
        {
            decimal newQty;
            if (!wanted.TryGetValue(item.stioiId, out newQty))
                newQty = 0m;
            decimal delta = newQty - item.qty;
            if (delta == 0m)
                continue;
            changed++;
            MoveStock(con, tx, staff, h, item, delta, ledgerDate);
            if (newQty == 0m)
                X(con, tx, "delete from tbl_stock_transfer_intra_out_items where stioi_id=@i and stio_id=@s", P("@i", item.stioiId), P("@s", h.stioId));
            else
                X(con, tx, "update tbl_stock_transfer_intra_out_items set stioi_quantity=@q,stioi_amount=@a where stioi_id=@i and stio_id=@s",
                    P("@q", newQty), P("@a", newQty * item.rate), P("@i", item.stioiId), P("@s", h.stioId));
        }
        if (changed == 0)
            throw new IntraException("Nothing was changed.");
        X(con, tx, "update tbl_stock_transfer_intra_out_header set stio_updated_date=current_timestamp,stio_updated_user=@u where stio_id=@s", P("@u", staff), P("@s", h.stioId));
    }

    // delta > 0 takes more stock out of the source warehouse, delta < 0 returns stock to it.
    static void MoveStock(MySqlConnection con, MySqlTransaction tx, int staff, DispatchHeader h, DispatchItem item, decimal delta, DateTime ledgerDate)
    {
        DataTable stock = Q(con, tx, "select itbs_id,itm_name from tbl_itembranch_stock where branch_id=@b and itm_id=@i limit 1 for update", P("@b", h.fromBranchId), P("@i", item.itmId));
        if (stock.Rows.Count == 0)
            throw new IntraException("The item does not exist in the source warehouse any more.");
        int itbsId = I(stock.Rows[0]["itbs_id"]);
        string itemName = S(stock.Rows[0]["itm_name"]);

        DataTable bb = item.itbhId > 0
            ? Q(con, tx, "select ibhb_id,ibhb_qty from tbl_item_batchbranch where itbh_id=@b and branch_id=@w order by ibhb_id limit 1 for update", P("@b", item.itbhId), P("@w", h.fromBranchId))
            : new DataTable();
        decimal ledgerTotal = D(Q(con, tx, "select ifnull(sum(cr_qty-dr_qty),0) from tbl_stock_transactions where itbs_id=@i", P("@i", itbsId)).Rows[0][0]);

        if (delta > 0m)
        {
            if (item.itbhId > 0)
            {
                BatchStock s = ReadBatchStock(con, tx, h.fromBranchId, item.itmId, item.itbhId);
                if (s == null)
                    throw new IntraException("A batch of this transfer is not available in the source warehouse any more.");
                if (delta > s.free)
                    throw new IntraException(Describe(s) + ": the quantity can be raised by no more than " + Fmt(s.free) + " " + s.uom + ", the free stock (" + Fmt(s.onHand) + " in stock - " + Fmt(s.reserved) + " reserved).");
            }
            if (ledgerTotal < delta)
                throw new IntraException(itemName + ": insufficient stock in the source warehouse.");
            if (item.itbhId > 0)
            {
                if (X(con, tx, "update tbl_item_batchbranch set ibhb_qty=ibhb_qty-@q where ibhb_id=@r and ibhb_qty>=@q", P("@q", delta), P("@r", I(bb.Rows[0]["ibhb_id"]))) != 1)
                    throw new IntraException("The batch stock in the source warehouse changed. Please try again.");
                X(con, tx, "delete from tbl_item_batchbranch where ibhb_id=@r and ibhb_qty=0", P("@r", I(bb.Rows[0]["ibhb_id"])));
            }
        }
        else if (item.itbhId > 0)
        {
            decimal back = -delta;
            if (bb.Rows.Count > 0)
                X(con, tx, "update tbl_item_batchbranch set ibhb_qty=ibhb_qty+@q where ibhb_id=@r", P("@q", back), P("@r", I(bb.Rows[0]["ibhb_id"])));
            else
                X(con, tx, "insert into tbl_item_batchbranch (itbh_id,branch_id,ibhb_qty) values (@b,@w,@q)", P("@b", item.itbhId), P("@w", h.fromBranchId), P("@q", back));
        }

        decimal dr = delta > 0m ? delta : 0m, cr = delta < 0m ? -delta : 0m;
        string narration = "Intra-out transfer #" + h.stioId + " edited: " + (delta > 0m ? "+" : "-") + Fmt(Math.Abs(delta)) + " " + itemName;
        X(con, tx, "insert into tbl_stock_transactions (itbs_id,action_type,action_ref_id,user_id,narration,dr_qty,cr_qty,closing_stock,date,is_reconciliation,Cost,itbh_id,branch_id) "
            + "values (@i,@t,@ref,@u,@n,@dr,@cr,@c,@d,0,@cost,@b,@w)",
            P("@i", itbsId), P("@t", IntraOutActionType), P("@ref", h.stioId), P("@u", staff), P("@n", narration.Length > 150 ? narration.Substring(0, 150) : narration),
            P("@dr", dr), P("@cr", cr), P("@c", ledgerTotal + cr - dr), P("@d", ledgerDate), P("@cost", item.rate), P("@b", item.itbhId), P("@w", h.fromBranchId));

        decimal closing = D(Q(con, tx, "select ifnull(sum(cr_qty-dr_qty),0) from tbl_stock_transactions where itbs_id=@i", P("@i", itbsId)).Rows[0][0]);
        X(con, tx, "update tbl_itembranch_stock set itbs_stock=@s,itm_last_update_date=@d where itbs_id=@i", P("@s", closing), P("@d", ledgerDate), P("@i", itbsId));
    }
}
