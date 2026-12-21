using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Edit, receive, approve and cancel of a purchase return. The save procedure has no edit or cancel, so this posts the difference the way sp_save_purchase_return_entry1.1 posts a
// return, all in ONE database transaction, under the warehouse lock and the return lock:
//  - a lowered quantity, a removed line or a cancel puts stock back: tbl_item_batchbranch.ibhb_qty and tbl_item_batch.itbh_currentqty are credited (the warehouse row is re-created when
//    the return had emptied it) and a stock ledger row (action type 4, this return, credit) is added;
//  - a raised quantity takes more out of the same batch (it must fit the free stock, the purchase and the batch totals) with a ledger debit;
//  - tbl_itembranch_stock.itbs_stock is set from the ledger total again, the line amounts are calculated by the database with the procedure's formulas, and the vendor ledger
//    (tbl_transactions, action type 4) gets a debit or credit for the difference; tbl_vendor.vn_balance is set from that ledger.
// Ledger rows are added, never changed. A cancel reverses what the two ledgers hold for this return, so it also undoes earlier edits. Only an Initiated return can be edited. A return
// without batch ids (an old one) is not changed here, because its stock rows cannot be told apart from other documents.
public static partial class PurchaseReturn
{
    // The line amounts exactly as the procedure calculates them (DECIMAL arithmetic in the database).
    const string TaxExcluded = "round((pi_price*@q)-((pi_price*@q*pi_discount_rate)/100),4)";

    static void ValidateEditRequest(PrEditRequest rq)
    {
        if (rq == null || rq.prmId <= 0)
            throw new PurchaseReturnException("Select the purchase return to edit.");
        if (rq.lines == null || rq.lines.Count == 0)
            throw new PurchaseReturnException("A return must keep at least one item. To remove it all, cancel the return.");
        if (rq.lines.Any(l => l == null || l.priId <= 0) || rq.lines.Select(l => l.priId).Distinct().Count() != rq.lines.Count)
            throw new PurchaseReturnException("Invalid return lines.");
        if ((rq.description ?? "").Length > 250)
            throw new PurchaseReturnException("The note can have at most 250 characters.");
        foreach (PrEditLine l in rq.lines)
        {
            RequireQuantity(l.qty);
            RequireType(l.type);
        }
    }

    static void RunInTransaction(MySqlConnection con, Action<MySqlTransaction> work)
    {
        MySqlTransaction tx = con.BeginTransaction();
        try
        {
            work(tx);
            tx.Commit();
        }
        catch
        {
            try { tx.Rollback(); }
            catch (Exception rollbackError) { new LogClass(ErrorLog).write(rollbackError); }
            throw;
        }
    }

    // ---------- edit ----------
    public static PrResult EditReturn(PrEditRequest rq)
    {
        var result = new PrResult();
        try
        {
            int staff = Staff();
            ValidateEditRequest(rq);
            using (MySqlConnection con = Open(true))
            {
                ReturnHeader first = ReadHeader(con, null, rq.prmId, false);
                if (first == null)
                    throw new PurchaseReturnException("The purchase return was not found.");
                RequireOwnBranch(con, staff, first.branchId);
                int userType = UserType(con, staff);
                if (first.status == Cancelled)
                    throw new PurchaseReturnException("This purchase return is cancelled and can no longer be changed.");
                if (first.status != Initiated)
                    throw new PurchaseReturnException("Only an Initiated return can be edited. This one is " + StatusName(first.status) + ".");
                if (!CanEdit(userType, first.status))
                    throw new PurchaseReturnException("You are not allowed to edit purchase returns.");

                using (BranchLock(con, first.branchId))
                using (ReturnLock(con, rq.prmId))
                    RunInTransaction(con, tx => ApplyEdit(con, tx, staff, rq));
            }
            result.ok = true;
            result.id = rq.prmId;
            result.message = "Purchase return was updated.";
        }
        catch (PurchaseReturnException ex)
        {
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            result.message = "The return could not be updated and no changes were made. Please try again.";
        }
        return result;
    }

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

    static void RequireBatchLines(List<ReturnLine> lines)
    {
        if (lines.Any(l => l.itbhId <= 0))
            throw new PurchaseReturnException("This return was created before batch tracking, so its stock cannot be changed here. Adjust it manually.");
    }

    static void ApplyEdit(MySqlConnection con, MySqlTransaction tx, int staff, PrEditRequest rq)
    {
        ReturnHeader h = ReadHeader(con, tx, rq.prmId, true);
        if (h == null)
            throw new PurchaseReturnException("The purchase return was not found.");
        if (h.status != Initiated)
            throw new PurchaseReturnException("This purchase return was changed by someone else and can no longer be edited. Reload the page.");
        List<ReturnLine> lines = ReadLines(con, tx, rq.prmId, true);
        RequireBatchLines(lines);
        if (string.IsNullOrEmpty(rq.version) || rq.version != VersionOf(h, lines))
            throw new PurchaseReturnException("The purchase return was changed after you opened it. Reload the page and edit the current return.");

        var wanted = rq.lines.ToDictionary(l => l.priId);
        if (wanted.Keys.Any(id => lines.All(l => l.priId != id)))
            throw new PurchaseReturnException("A line does not belong to this return. Reload the page.");

        DateTime ledgerDate = DateTime.ParseExact(h.date, "yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture);
        string note = (rq.description ?? "").Trim();
        int changed = note != h.description ? 1 : 0;
        foreach (ReturnLine line in lines)
        {
            PrEditLine w;
            int newQty = 0, newType = line.type;
            if (wanted.TryGetValue(line.priId, out w))
            {
                newQty = w.qty;
                newType = w.type;
            }
            int delta = newQty - line.qty;
            if (delta == 0 && newType == line.type)
                continue;
            changed++;
            if (delta != 0)
                MoveStock(con, tx, staff, h, line.itbsId, line.itbhId, line.pmId, line.name, delta, ledgerDate,
                    "PURCHASE RETURN #" + h.number + " edited: stock " + (delta > 0 ? "decrease" : "increase") + " by " + Math.Abs(delta) + " qty " + line.name);
            if (newQty == 0)
            {
                X(con, tx, "delete from tbl_purchase_return_items where pri_id=@i and prm_id=@p", P("@i", line.priId), P("@p", h.prmId));
                continue;
            }
            X(con, tx, "update tbl_purchase_return_items set pri_qty=@q,pri_type=@t,pri_discount_amount=round((pi_price*@q*pi_discount_rate)/100,4),"
                + "pri_tax_amount=round((" + TaxExcluded + "*pri_tax_percentage/100)*(1+(pri_cess/100)),4) where pri_id=@i and prm_id=@p",
                P("@q", newQty), P("@t", newType), P("@i", line.priId), P("@p", h.prmId));
            X(con, tx, "update tbl_purchase_return_items set pri_total=round(" + TaxExcluded + "+pri_tax_amount,4) where pri_id=@i and prm_id=@p",
                P("@q", newQty), P("@i", line.priId), P("@p", h.prmId));
        }
        if (changed == 0)
            throw new PurchaseReturnException("Nothing was changed.");

        DataRow t = Q(con, tx, "select ifnull(sum(pri_tax_amount),0) as tax,ifnull(sum(pri_total),0) as total from tbl_purchase_return_items where prm_id=@p", P("@p", h.prmId)).Rows[0];
        decimal newTax = D(t["tax"]), newTotal = D(t["total"]);
        DateTime now = BranchNow(con, h.branchId);
        X(con, tx, "update tbl_purchase_return_master set prm_description=@d,prm_tax_amount=@x,prm_amount=@a,prm_last_update_date=@n where prm_id=@p",
            P("@d", note), P("@x", newTax), P("@a", newTotal), P("@n", now), P("@p", h.prmId));

        decimal booked = VendorNet(con, tx, h);
        if (newTotal != booked)
            PostVendor(con, tx, staff, h, newTotal - booked, "Purchase return " + h.number + " edited: worth " + newTotal.ToString("0.00", CultureInfo.InvariantCulture), ledgerDate);
    }

    // ---------- receive, approve, cancel ----------
    public static PrResult ChangeStatus(PrStatusRequest rq)
    {
        var result = new PrResult();
        try
        {
            int staff = Staff();
            string action = rq == null ? "" : (rq.action ?? "");
            if (rq == null || rq.prmId <= 0 || (action != "receive" && action != "approve" && action != "cancel"))
                throw new PurchaseReturnException("Invalid request.");
            using (MySqlConnection con = Open(true))
            {
                ReturnHeader first = ReadHeader(con, null, rq.prmId, false);
                if (first == null)
                    throw new PurchaseReturnException("The purchase return was not found.");
                RequireOwnBranch(con, staff, first.branchId);
                int userType = UserType(con, staff);
                RequireAllowed(action, userType, first.status);

                using (BranchLock(con, first.branchId))
                using (ReturnLock(con, rq.prmId))
                    RunInTransaction(con, tx =>
                    {
                        ReturnHeader h = ReadHeader(con, tx, rq.prmId, true);
                        if (h == null || h.status != first.status)
                            throw new PurchaseReturnException("The purchase return was changed by someone else. Reload the page.");
                        DateTime now = BranchNow(con, h.branchId);
                        if (action == "cancel")
                            CancelReturn(con, tx, staff, h, now);
                        else
                            Stamp(con, tx, staff, h, action == "receive", now);
                    });
            }
            result.ok = true;
            result.id = rq.prmId;
            result.message = action == "receive" ? "The return was marked as received." : action == "approve" ? "The return was approved." : "The return was cancelled. The stock is back in the warehouse and the vendor account was credited.";
        }
        catch (PurchaseReturnException ex)
        {
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            result.message = "The status could not be changed and no changes were made. Please try again.";
        }
        return result;
    }

    static void RequireAllowed(string action, int userType, int status)
    {
        if (status == Cancelled)
            throw new PurchaseReturnException("This purchase return is cancelled.");
        bool ok = action == "receive" ? CanReceive(userType, status) : action == "approve" ? CanApprove(userType, status) : CanCancel(userType, status);
        if (ok)
            return;
        if (action == "receive" && status != Initiated)
            throw new PurchaseReturnException("Only an Initiated return can be marked as received.");
        if (action == "approve" && status != Received)
            throw new PurchaseReturnException("Only a Received return can be approved.");
        throw new PurchaseReturnException("You are not allowed to " + action + " this purchase return.");
    }

    // Receive marks the goods as received by the vendor; Approve confirms the return. Neither moves stock or money (the return did at once).
    static void Stamp(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, bool receive, DateTime now)
    {
        X(con, tx, receive ? "update tbl_purchase_return_items set pri_recieved_id=@u,pri_recieved_date=@n where prm_id=@p"
            : "update tbl_purchase_return_items set pri_approved_id=@u,pri_approved_date=@n where prm_id=@p", P("@u", staff), P("@n", now), P("@p", h.prmId));
        if (X(con, tx, "update tbl_purchase_return_master set prm_status=@to,prm_last_update_date=@n where prm_id=@p and prm_status=@from",
            P("@to", receive ? Received : Approved), P("@from", receive ? Initiated : Received), P("@n", now), P("@p", h.prmId)) != 1)
            throw new PurchaseReturnException("The purchase return was changed by someone else. Reload the page.");
    }

    static void CancelReturn(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, DateTime now)
    {
        List<ReturnLine> lines = ReadLines(con, tx, h.prmId, true);
        RequireBatchLines(lines);
        // What the stock ledger holds for this return, per batch: the original return and every edit.
        DataTable net = Q(con, tx, "select itbs_id,itbh_id,sum(ifnull(dr_qty,0)-ifnull(cr_qty,0)) as net from tbl_stock_transactions "
            + "where action_type=@t and action_ref_id=@p and branch_id=@b and itbh_id>0 group by itbs_id,itbh_id", P("@t", (int)Constants.ActionType.PURCHASE_RETURN), P("@p", h.prmId), P("@b", h.branchId));
        foreach (DataRow r in net.Rows)
        {
            decimal back = D(r["net"]);
            if (back <= 0m)
                continue;
            int itbsId = I(r["itbs_id"]), itbhId = I(r["itbh_id"]);
            ReturnLine line = lines.FirstOrDefault(l => l.itbsId == itbsId && l.itbhId == itbhId);
            string name = line == null ? "item" : line.name;
            MoveStock(con, tx, staff, h, itbsId, itbhId, line == null ? 0 : line.pmId, name, -back, now,
                "PURCHASE RETURN #" + h.number + " cancelled: stock increase by " + Fmt(back) + " qty " + name);
        }
        decimal booked = VendorNet(con, tx, h);
        if (booked != 0m)
            PostVendor(con, tx, staff, h, -booked, "Purchase return " + h.number + " cancelled: worth " + booked.ToString("0.00", CultureInfo.InvariantCulture) + " credited back", now);
        if (X(con, tx, "update tbl_purchase_return_master set prm_status=@c,prm_last_update_date=@n where prm_id=@p and prm_status<>@c", P("@c", Cancelled), P("@n", now), P("@p", h.prmId)) != 1)
            throw new PurchaseReturnException("The purchase return was changed by someone else. Reload the page.");
    }

    // ---------- stock ----------
    // delta > 0 takes more out of the warehouse batch, delta < 0 puts stock back.
    static void MoveStock(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, int itbsId, int itbhId, int pmId, string itemName, decimal delta, DateTime when, string narration)
    {
        if (Q(con, tx, "select itbs_id from tbl_itembranch_stock where itbs_id=@i and branch_id=@b for update", P("@i", itbsId), P("@b", h.branchId)).Rows.Count == 0)
            throw new PurchaseReturnException(itemName + " does not exist in the warehouse any more.");
        if (Q(con, tx, "select itbh_id from tbl_item_batch where itbh_id=@h for update", P("@h", itbhId)).Rows.Count == 0)
            throw new PurchaseReturnException("A batch of this return does not exist any more.");
        DataTable bb = Q(con, tx, "select ibhb_id,ibhb_qty from tbl_item_batchbranch where itbh_id=@h and branch_id=@b order by ibhb_id limit 1 for update", P("@h", itbhId), P("@b", h.branchId));
        decimal ledgerTotal = D(Q(con, tx, "select ifnull(sum(cr_qty-dr_qty),0) from tbl_stock_transactions where itbs_id=@i", P("@i", itbsId)).Rows[0][0]);

        if (delta > 0m)
        {
            LineLimit lim = ReadLineLimit(con, tx, h.branchId, pmId, itbsId, itbhId);
            if (delta > lim.extra)
                throw new PurchaseReturnException(itemName + ": the quantity can be raised by no more than " + lim.extra + ", the least of what is left of the purchase (" + Fmt(lim.purchased - lim.returned)
                    + "), the free stock (" + Fmt(lim.onHand) + " in stock - " + Fmt(lim.reserved) + " reserved) and the batch stock.");
            if (bb.Rows.Count == 0
                || X(con, tx, "update tbl_item_batchbranch set ibhb_qty=ibhb_qty-@q where ibhb_id=@r and ibhb_qty>=@q", P("@q", delta), P("@r", I(bb.Rows[0]["ibhb_id"]))) != 1)
                throw new PurchaseReturnException(itemName + ": the batch stock in the warehouse changed. Please try again.");
            X(con, tx, "delete from tbl_item_batchbranch where ibhb_id=@r and ibhb_qty=0", P("@r", I(bb.Rows[0]["ibhb_id"])));
            if (X(con, tx, "update tbl_item_batch set itbh_currentqty=itbh_currentqty-@q where itbh_id=@h and itbh_currentqty>=@q", P("@q", delta), P("@h", itbhId)) != 1)
                throw new PurchaseReturnException(itemName + ": the batch stock changed. Please try again.");
        }
        else
        {
            decimal back = -delta;
            if (bb.Rows.Count > 0)
                X(con, tx, "update tbl_item_batchbranch set ibhb_qty=ibhb_qty+@q where ibhb_id=@r", P("@q", back), P("@r", I(bb.Rows[0]["ibhb_id"])));
            else
                X(con, tx, "insert into tbl_item_batchbranch (itbh_id,branch_id,ibhb_qty) values (@h,@b,@q)", P("@h", itbhId), P("@b", h.branchId), P("@q", back));
            X(con, tx, "update tbl_item_batch set itbh_currentqty=ifnull(itbh_currentqty,0)+@q where itbh_id=@h", P("@q", back), P("@h", itbhId));
        }

        decimal dr = delta > 0m ? delta : 0m, cr = delta < 0m ? -delta : 0m;
        X(con, tx, "insert into tbl_stock_transactions (itbs_id,itbh_id,branch_id,action_type,action_ref_id,user_id,narration,dr_qty,cr_qty,closing_stock,date,is_reconciliation) "
            + "values (@i,@h,@b,@t,@ref,@u,@n,@dr,@cr,@c,@d,0)",
            P("@i", itbsId), P("@h", itbhId), P("@b", h.branchId), P("@t", (int)Constants.ActionType.PURCHASE_RETURN), P("@ref", h.prmId), P("@u", staff), P("@n", Cut(narration, 150)),
            P("@dr", dr), P("@cr", cr), P("@c", ledgerTotal + cr - dr), P("@d", when));

        decimal closing = D(Q(con, tx, "select ifnull(sum(cr_qty-dr_qty),0) from tbl_stock_transactions where itbs_id=@i", P("@i", itbsId)).Rows[0][0]);
        X(con, tx, "update tbl_itembranch_stock set itbs_stock=@s,itm_last_update_date=@d where itbs_id=@i", P("@s", closing), P("@d", when), P("@i", itbsId));
    }

    // ---------- vendor ledger ----------
    // What the vendor ledger holds for this return: debits - credits (the return and every edit).
    static decimal VendorNet(MySqlConnection con, MySqlTransaction tx, ReturnHeader h)
    {
        return D(Q(con, tx, "select ifnull(sum(dr-cr),0) from tbl_transactions where action_type=@t and action_ref_id=@p and partner_id=@v and partner_type=@pt",
            P("@t", (int)Constants.ActionType.PURCHASE_RETURN), P("@p", h.prmId), P("@v", h.vendorId), P("@pt", (int)Constants.PartnerType.VENDOR)).Rows[0][0]);
    }

    // amount > 0 debits the vendor (a bigger return), amount < 0 credits the vendor. vn_balance is set from the ledger, as the procedure does.
    static void PostVendor(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, decimal amount, string narration, DateTime when)
    {
        Q(con, tx, "select vn_id from tbl_vendor where vn_id=@v for update", P("@v", h.vendorId));
        decimal dr = amount > 0m ? amount : 0m, cr = amount < 0m ? -amount : 0m;
        decimal opening = D(Q(con, tx, "select ifnull(sum(dr-cr),0) from tbl_transactions where partner_id=@v and partner_type=@pt", P("@v", h.vendorId), P("@pt", (int)Constants.PartnerType.VENDOR)).Rows[0][0]);
        X(con, tx, "insert into tbl_transactions (action_type,action_ref_id,partner_id,partner_type,branch_id,user_id,narration,dr,cr,date,is_reconciliation,closing_balance,last_updated_date) "
            + "values (@t,@p,@v,@pt,@b,@u,@n,@dr,@cr,@d,0,@c,@d)",
            P("@t", (int)Constants.ActionType.PURCHASE_RETURN), P("@p", h.prmId), P("@v", h.vendorId), P("@pt", (int)Constants.PartnerType.VENDOR), P("@b", h.branchId), P("@u", staff),
            P("@n", Cut(narration, 150)), P("@dr", dr), P("@cr", cr), P("@d", when), P("@c", opening + dr - cr));
        X(con, tx, "update tbl_vendor set vn_balance=ifnull((select sum(cr)-sum(dr) from tbl_transactions where partner_id=@v and partner_type=@pt),0) where vn_id=@v",
            P("@v", h.vendorId), P("@pt", (int)Constants.PartnerType.VENDOR));
    }
}
