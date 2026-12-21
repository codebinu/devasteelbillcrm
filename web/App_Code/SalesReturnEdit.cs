using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Edit, receive, approve and cancel of a sales return. The save procedure stores an Initiated return and posts nothing, so everything that follows is done here, each change in ONE
// database transaction, under the warehouse lock and the return lock:
//  - edit (Initiated only): quantities, reasons, removed lines and the note. Nothing was posted yet, so only the lines and the totals of the return change. A raised quantity must fit
//    what the invoice sold of the batch minus what every return holds; the line amounts are calculated by the database with the procedure's formulas.
//  - receive: the lines in Good condition go back into their batch and warehouse (tbl_item_batchbranch.ibhb_qty and tbl_item_batch.itbh_currentqty are credited, a stock ledger row of
//    action type 3 is added and tbl_itembranch_stock.itbs_stock is set from the ledger total). The quantity is converted from the invoice unit to the batch unit with the ratio the invoice
//    used when it took the stock out. The customer ledger (tbl_transactions, action type 3, credit) gets the return total and tbl_customer.cust_amount is set from that ledger.
//    Damaged and Expired lines are credited to the customer but do not come back into stock.
//  - approve: stamps the lines.
//  - cancel: an Initiated return only changes its status. A Received or Approved one takes back what the two ledgers hold for this return (so it also undoes earlier postings): the stock
//    leaves the batch again (refused when the batch no longer holds it) and the customer is debited again.
// Ledger rows are added, never changed. A return without batch ids (made by the mobile apps or the old pages) is not changed here.
public static partial class SalesReturn
{
    // The line amounts as the procedure calculates them (DECIMAL arithmetic in the database), but kept to 2 decimals like every other amount.
    const string TaxExcluded = "round((si_price*@q)-((si_price*@q*si_discount_rate)/100),2)";
    const string TaxExcludedStored = "round((si_price*sri_qty)-((si_price*sri_qty*si_discount_rate)/100),2)";

    // The procedure stores the amounts of a new return with 4 decimals: round every line and the totals of the return to 2 decimals, as ApplyEdit does.
    static void RoundAmounts(MySqlConnection con, MySqlTransaction tx, int srmId)
    {
        X(con, tx, "update tbl_salesreturn_items set sri_discount_amount=round((si_price*sri_qty*si_discount_rate)/100,2),"
            + "sri_tax_amount=round((" + TaxExcludedStored + "*sri_tax_percentage/100)*(1+(sri_cess/100)),2) where srm_id=@p", P("@p", srmId));
        X(con, tx, "update tbl_salesreturn_items set sri_total=round(" + TaxExcludedStored + "+sri_tax_amount,2) where srm_id=@p", P("@p", srmId));
        DataRow t = Q(con, tx, "select ifnull(sum(sri_tax_amount),0) as tax,ifnull(sum(sri_total),0) as total from tbl_salesreturn_items where srm_id=@p", P("@p", srmId)).Rows[0];
        X(con, tx, "update tbl_salesreturn_master set srm_tax_amount=@x,srm_amount=@a where srm_id=@p", P("@x", D(t["tax"])), P("@a", D(t["total"])), P("@p", srmId));
    }

    static void ValidateEditRequest(SrEditRequest rq)
    {
        if (rq == null || rq.srmId <= 0)
            throw new SalesReturnException("Select the sales return to edit.");
        if (rq.lines == null || rq.lines.Count == 0)
            throw new SalesReturnException("A return must keep at least one item. To remove it all, cancel the return.");
        if (rq.lines.Any(l => l == null || l.sriId <= 0) || rq.lines.Select(l => l.sriId).Distinct().Count() != rq.lines.Count)
            throw new SalesReturnException("Invalid return lines.");
        if ((rq.description ?? "").Length > 250)
            throw new SalesReturnException("The note can have at most 250 characters.");
        foreach (SrEditLine l in rq.lines)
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

    static void RequireBatchLines(ReturnHeader h, List<ReturnLine> lines)
    {
        if (h.smId <= 0 || lines.Any(l => l.itbhId <= 0))
            throw new SalesReturnException("This return was created before batch tracking, so it cannot be changed here. Use the application it was made in.");
    }

    // ---------- edit ----------
    public static SrResult EditReturn(SrEditRequest rq)
    {
        var result = new SrResult();
        try
        {
            int staff = Staff();
            ValidateEditRequest(rq);
            using (MySqlConnection con = Open(true))
            {
                ReturnHeader first = ReadHeader(con, null, rq.srmId, false);
                if (first == null)
                    throw new SalesReturnException("The sales return was not found.");
                RequireOwnBranch(con, staff, first.branchId);
                int userType = UserType(con, staff);
                if (first.status == Cancelled)
                    throw new SalesReturnException("This sales return is cancelled and can no longer be changed.");
                if (first.status != Initiated)
                    throw new SalesReturnException("Only an Initiated return can be edited. This one is " + StatusName(first.status) + ".");
                if (!CanEdit(userType, first.status))
                    throw new SalesReturnException("You are not allowed to edit sales returns.");

                using (BranchLock(con, first.branchId))
                using (ReturnLock(con, rq.srmId))
                    RunInTransaction(con, tx => ApplyEdit(con, tx, staff, rq));
            }
            result.ok = true;
            result.id = rq.srmId;
            result.message = "Sales return was updated.";
        }
        catch (SalesReturnException ex)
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

    static void ApplyEdit(MySqlConnection con, MySqlTransaction tx, int staff, SrEditRequest rq)
    {
        ReturnHeader h = ReadHeader(con, tx, rq.srmId, true);
        if (h == null)
            throw new SalesReturnException("The sales return was not found.");
        if (h.status != Initiated)
            throw new SalesReturnException("This sales return was changed by someone else and can no longer be edited. Reload the page.");
        List<ReturnLine> lines = ReadLines(con, tx, rq.srmId, true);
        RequireBatchLines(h, lines);
        if (string.IsNullOrEmpty(rq.version) || rq.version != VersionOf(h, lines))
            throw new SalesReturnException("The sales return was changed after you opened it. Reload the page and edit the current return.");

        var wanted = rq.lines.ToDictionary(l => l.sriId);
        if (wanted.Keys.Any(id => lines.All(l => l.sriId != id)))
            throw new SalesReturnException("A line does not belong to this return. Reload the page.");

        string note = (rq.description ?? "").Trim();
        int changed = note != h.description ? 1 : 0;
        // Lowered and removed lines first, so a raised line of the same batch sees the quantity they free.
        foreach (ReturnLine line in lines.OrderBy(l => wanted.ContainsKey(l.sriId) ? wanted[l.sriId].qty - l.qty : -l.qty))
        {
            SrEditLine w;
            int newQty = 0, newType = line.type;
            if (wanted.TryGetValue(line.sriId, out w))
            {
                newQty = w.qty;
                newType = w.type;
            }
            int delta = newQty - line.qty;
            if (delta == 0 && newType == line.type)
                continue;
            changed++;
            if (newQty == 0)
            {
                X(con, tx, "delete from tbl_salesreturn_items where sri_id=@i and srm_id=@p", P("@i", line.sriId), P("@p", h.srmId));
                continue;
            }
            if (delta > 0)
            {
                int extra = ReadExtra(con, tx, line.smId, line.itbhId);
                if (delta > extra)
                    throw new SalesReturnException(line.name + ": the quantity can be raised by no more than " + extra + ", what the invoice sold of this batch minus what the returns (cancelled ones too) already hold.");
            }
            X(con, tx, "update tbl_salesreturn_items set sri_qty=@q,sri_type=@t,sri_discount_amount=round((si_price*@q*si_discount_rate)/100,2),"
                + "sri_tax_amount=round((" + TaxExcluded + "*sri_tax_percentage/100)*(1+(sri_cess/100)),2) where sri_id=@i and srm_id=@p",
                P("@q", newQty), P("@t", newType), P("@i", line.sriId), P("@p", h.srmId));
            X(con, tx, "update tbl_salesreturn_items set sri_total=round(" + TaxExcluded + "+sri_tax_amount,2) where sri_id=@i and srm_id=@p",
                P("@q", newQty), P("@i", line.sriId), P("@p", h.srmId));
        }
        if (changed == 0)
            throw new SalesReturnException("Nothing was changed.");

        DataRow t = Q(con, tx, "select ifnull(sum(sri_tax_amount),0) as tax,ifnull(sum(sri_total),0) as total from tbl_salesreturn_items where srm_id=@p", P("@p", h.srmId)).Rows[0];
        X(con, tx, "update tbl_salesreturn_master set srm_description=@d,srm_tax_amount=@x,srm_amount=@a,srm_last_update_date=@n where srm_id=@p",
            P("@d", note), P("@x", D(t["tax"])), P("@a", D(t["total"])), P("@n", BranchNow(con, h.branchId)), P("@p", h.srmId));
    }

    // ---------- receive, approve, cancel ----------
    public static SrResult ChangeStatus(SrStatusRequest rq)
    {
        var result = new SrResult();
        try
        {
            int staff = Staff();
            string action = rq == null ? "" : (rq.action ?? "");
            if (rq == null || rq.srmId <= 0 || (action != "receive" && action != "approve" && action != "cancel"))
                throw new SalesReturnException("Invalid request.");
            using (MySqlConnection con = Open(true))
            {
                ReturnHeader first = ReadHeader(con, null, rq.srmId, false);
                if (first == null)
                    throw new SalesReturnException("The sales return was not found.");
                RequireOwnBranch(con, staff, first.branchId);
                int userType = UserType(con, staff);
                RequireAllowed(action, userType, first.status);

                using (BranchLock(con, first.branchId))
                using (ReturnLock(con, rq.srmId))
                    RunInTransaction(con, tx =>
                    {
                        ReturnHeader h = ReadHeader(con, tx, rq.srmId, true);
                        if (h == null || h.status != first.status)
                            throw new SalesReturnException("The sales return was changed by someone else. Reload the page.");
                        RequireBatchLines(h, ReadLines(con, tx, h.srmId, true));
                        DateTime now = BranchNow(con, h.branchId);
                        if (action == "cancel")
                            CancelReturn(con, tx, staff, h, now);
                        else if (action == "receive")
                            ReceiveReturn(con, tx, staff, h, now);
                        else
                            Approve(con, tx, staff, h, now);
                    });
            }
            result.ok = true;
            result.id = rq.srmId;
            result.message = action == "receive" ? "The return was received. The good items are back in stock and the customer account was credited."
                : action == "approve" ? "The return was approved." : "The return was cancelled.";
        }
        catch (SalesReturnException ex)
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
            throw new SalesReturnException("This sales return is cancelled.");
        bool ok = action == "receive" ? CanReceive(userType, status) : action == "approve" ? CanApprove(userType, status) : CanCancel(userType, status);
        if (ok)
            return;
        if (action == "receive" && status != Initiated)
            throw new SalesReturnException("Only an Initiated return can be marked as received.");
        if (action == "approve" && status != Received)
            throw new SalesReturnException("Only a Received return can be approved.");
        throw new SalesReturnException("You are not allowed to " + action + " this sales return.");
    }

    // What the invoice took out of the batch: stock units (batch unit) per invoice unit, and the cost the stock ledger kept. Both come from the invoice's own ledger rows.
    static void ReadSold(MySqlConnection con, MySqlTransaction tx, int smId, int itbhId, out decimal factor, out decimal cost)
    {
        DataRow r = Q(con, tx, "select ifnull((select sum(t.dr_qty) from tbl_stock_transactions t where t.action_type=1 and t.action_ref_id=@sm and t.itbh_id=@h and t.narration like 'Sold %'),0) as ledger_sold,"
            + "ifnull((select max(t.Cost) from tbl_stock_transactions t where t.action_type=1 and t.action_ref_id=@sm and t.itbh_id=@h),0) as cost,"
            + "ifnull((select sum(si.si_qty) from tbl_sales_items si where si.sm_id=@sm and si.itbh_id=@h),0) as pool_sold", P("@sm", smId), P("@h", itbhId)).Rows[0];
        decimal ledger = D(r["ledger_sold"]), pool = D(r["pool_sold"]);
        factor = ledger > 0m && pool > 0m ? Math.Round(ledger / pool, 6, MidpointRounding.AwayFromZero) : 0m;
        cost = D(r["cost"]);
    }

    static void ReceiveReturn(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, DateTime now)
    {
        List<ReturnLine> lines = ReadLines(con, tx, h.srmId, true);
        foreach (ReturnLine l in lines.Where(x => x.type == GoodCondition))
        {
            decimal factor, cost;
            ReadSold(con, tx, l.smId, l.itbhId, out factor, out cost);
            if (factor <= 0m)
                throw new SalesReturnException(l.name + ": the invoice has no stock record for this batch, so the stock cannot be put back.");
            decimal back = Math.Round(l.qty * factor, 6, MidpointRounding.AwayFromZero);
            MoveStock(con, tx, staff, h, l.itbsId, l.itbhId, l.name, back, cost, now, "SALES RETURN #" + h.number + " received: stock increase by " + Fmt(back) + " qty " + l.name);
        }
        decimal total = D(Q(con, tx, "select ifnull(sum(sri_total),0) from tbl_salesreturn_items where srm_id=@p", P("@p", h.srmId)).Rows[0][0]);
        // What the ledger already holds for this return is not posted twice.
        decimal due = total + CustomerNet(con, tx, h);
        if (due != 0m)
            PostCustomer(con, tx, staff, h, -due, "Sales return " + h.number + " credited with amount " + total.ToString("0.00", CultureInfo.InvariantCulture), now);
        X(con, tx, "update tbl_salesreturn_items set sri_recieved_id=@u,sri_recieved_date=@n where srm_id=@p", P("@u", staff), P("@n", now), P("@p", h.srmId));
        SetStatus(con, tx, h, Received, now);
    }

    static void Approve(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, DateTime now)
    {
        X(con, tx, "update tbl_salesreturn_items set sri_approved_id=@u,sri_approved_date=@n where srm_id=@p", P("@u", staff), P("@n", now), P("@p", h.srmId));
        SetStatus(con, tx, h, Approved, now);
    }

    static void SetStatus(MySqlConnection con, MySqlTransaction tx, ReturnHeader h, int to, DateTime now)
    {
        if (X(con, tx, "update tbl_salesreturn_master set srm_status=@to,srm_last_update_date=@n where srm_id=@p and ifnull(srm_status,1)=@from",
            P("@to", to), P("@n", now), P("@p", h.srmId), P("@from", h.status)) != 1)
            throw new SalesReturnException("The sales return was changed by someone else. Reload the page.");
    }

    static void CancelReturn(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, DateTime now)
    {
        if (h.status != Initiated)
        {
            List<ReturnLine> lines = ReadLines(con, tx, h.srmId, true);
            // What the stock ledger holds for this return, per batch.
            DataTable net = Q(con, tx, "select itbs_id,itbh_id,sum(ifnull(cr_qty,0)-ifnull(dr_qty,0)) as net from tbl_stock_transactions "
                + "where action_type=@t and action_ref_id=@p and branch_id=@b and itbh_id>0 group by itbs_id,itbh_id", P("@t", (int)Constants.ActionType.SALES_RETURN), P("@p", h.srmId), P("@b", h.branchId));
            foreach (DataRow r in net.Rows)
            {
                decimal leaving = Math.Round(D(r["net"]), 6, MidpointRounding.AwayFromZero);
                if (leaving <= 0m)
                    continue;
                int itbsId = I(r["itbs_id"]), itbhId = I(r["itbh_id"]);
                ReturnLine line = lines.FirstOrDefault(l => l.itbsId == itbsId && l.itbhId == itbhId);
                string name = line == null ? "item" : line.name;
                MoveStock(con, tx, staff, h, itbsId, itbhId, name, -leaving, 0m, now, "SALES RETURN #" + h.number + " cancelled: stock decrease by " + Fmt(leaving) + " qty " + name);
            }
            decimal booked = CustomerNet(con, tx, h);
            if (booked < 0m)
                PostCustomer(con, tx, staff, h, -booked, "Sales return " + h.number + " cancelled: worth " + (-booked).ToString("0.00", CultureInfo.InvariantCulture) + " debited back", now);
        }
        SetStatus(con, tx, h, Cancelled, now);
    }

    // ---------- stock ----------
    // delta > 0 puts stock into the warehouse batch, delta < 0 takes it out again (refused when the batch no longer holds it). Quantities are in the batch unit.
    static void MoveStock(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, int itbsId, int itbhId, string itemName, decimal delta, decimal cost, DateTime when, string narration)
    {
        if (Q(con, tx, "select itbs_id from tbl_itembranch_stock where itbs_id=@i and branch_id=@b for update", P("@i", itbsId), P("@b", h.branchId)).Rows.Count == 0)
            throw new SalesReturnException(itemName + " does not exist in the warehouse any more.");
        if (Q(con, tx, "select itbh_id from tbl_item_batch where itbh_id=@h for update", P("@h", itbhId)).Rows.Count == 0)
            throw new SalesReturnException("A batch of this return does not exist any more.");
        DataTable bb = Q(con, tx, "select ibhb_id,ibhb_qty from tbl_item_batchbranch where itbh_id=@h and branch_id=@b order by ibhb_id limit 1 for update", P("@h", itbhId), P("@b", h.branchId));
        decimal ledgerTotal = D(Q(con, tx, "select ifnull(sum(cr_qty-dr_qty),0) from tbl_stock_transactions where itbs_id=@i", P("@i", itbsId)).Rows[0][0]);

        if (delta > 0m)
        {
            if (bb.Rows.Count > 0)
                X(con, tx, "update tbl_item_batchbranch set ibhb_qty=ifnull(ibhb_qty,0)+@q where ibhb_id=@r", P("@q", delta), P("@r", I(bb.Rows[0]["ibhb_id"])));
            else
                X(con, tx, "insert into tbl_item_batchbranch (itbh_id,branch_id,ibhb_qty) values (@h,@b,@q)", P("@h", itbhId), P("@b", h.branchId), P("@q", delta));
            X(con, tx, "update tbl_item_batch set itbh_currentqty=ifnull(itbh_currentqty,0)+@q where itbh_id=@h", P("@q", delta), P("@h", itbhId));
        }
        else
        {
            decimal take = -delta;
            if (bb.Rows.Count == 0
                || X(con, tx, "update tbl_item_batchbranch set ibhb_qty=ibhb_qty-@q where ibhb_id=@r and ibhb_qty>=@q", P("@q", take), P("@r", I(bb.Rows[0]["ibhb_id"]))) != 1)
                throw new SalesReturnException(itemName + ": the warehouse no longer holds the " + Fmt(take) + " returned in this batch (it was sold or moved), so the return cannot be cancelled.");
            X(con, tx, "delete from tbl_item_batchbranch where ibhb_id=@r and ibhb_qty=0", P("@r", I(bb.Rows[0]["ibhb_id"])));
            if (X(con, tx, "update tbl_item_batch set itbh_currentqty=itbh_currentqty-@q where itbh_id=@h and itbh_currentqty>=@q", P("@q", take), P("@h", itbhId)) != 1)
                throw new SalesReturnException(itemName + ": the batch stock changed, so the return cannot be cancelled.");
        }

        decimal dr = delta < 0m ? -delta : 0m, cr = delta > 0m ? delta : 0m;
        X(con, tx, "insert into tbl_stock_transactions (itbs_id,itbh_id,branch_id,action_type,action_ref_id,user_id,narration,dr_qty,cr_qty,closing_stock,date,is_reconciliation,Cost) "
            + "values (@i,@h,@b,@t,@ref,@u,@n,@dr,@cr,@c,@d,0,@cost)",
            P("@i", itbsId), P("@h", itbhId), P("@b", h.branchId), P("@t", (int)Constants.ActionType.SALES_RETURN), P("@ref", h.srmId), P("@u", staff), P("@n", Cut(narration, 150)),
            P("@dr", dr), P("@cr", cr), P("@c", ledgerTotal + cr - dr), P("@d", when), P("@cost", cost));

        decimal closing = D(Q(con, tx, "select ifnull(sum(cr_qty-dr_qty),0) from tbl_stock_transactions where itbs_id=@i", P("@i", itbsId)).Rows[0][0]);
        X(con, tx, "update tbl_itembranch_stock set itbs_stock=@s,itm_last_update_date=@d where itbs_id=@i", P("@s", closing), P("@d", when), P("@i", itbsId));
    }

    // ---------- customer ledger ----------
    // What the customer ledger holds for this return: debits - credits (a credit makes it negative).
    static decimal CustomerNet(MySqlConnection con, MySqlTransaction tx, ReturnHeader h)
    {
        return D(Q(con, tx, "select ifnull(sum(dr-cr),0) from tbl_transactions where action_type=@t and action_ref_id=@p and partner_id=@c and partner_type=@pt",
            P("@t", (int)Constants.ActionType.SALES_RETURN), P("@p", h.srmId), P("@c", h.customerId), P("@pt", (int)Constants.PartnerType.CUSTOMER)).Rows[0][0]);
    }

    // amount > 0 debits the customer (the credit is taken back), amount < 0 credits the customer (the return). cust_amount is set from the ledger, as the procedure does.
    static void PostCustomer(MySqlConnection con, MySqlTransaction tx, int staff, ReturnHeader h, decimal amount, string narration, DateTime when)
    {
        Q(con, tx, "select cust_id from tbl_customer where cust_id=@c for update", P("@c", h.customerId));
        decimal dr = amount > 0m ? amount : 0m, cr = amount < 0m ? -amount : 0m;
        decimal opening = D(Q(con, tx, "select ifnull(sum(dr-cr),0) from tbl_transactions where partner_id=@c and partner_type=@pt and branch_id=@b",
            P("@c", h.customerId), P("@pt", (int)Constants.PartnerType.CUSTOMER), P("@b", h.branchId)).Rows[0][0]);
        X(con, tx, "insert into tbl_transactions (session_id,action_type,action_ref_id,partner_id,partner_type,branch_id,user_id,narration,dr,cr,date,is_reconciliation,closing_balance,last_updated_date) "
            + "values (@s,@t,@p,@c,@pt,@b,@u,@n,@dr,@cr,@d,0,@cb,@d)",
            P("@s", h.session), P("@t", (int)Constants.ActionType.SALES_RETURN), P("@p", h.srmId), P("@c", h.customerId), P("@pt", (int)Constants.PartnerType.CUSTOMER), P("@b", h.branchId), P("@u", staff),
            P("@n", Cut(narration, 150)), P("@dr", dr), P("@cr", cr), P("@d", when), P("@cb", opening + dr - cr));
        X(con, tx, "update tbl_customer set cust_last_updated_date=@d,cust_amount=ifnull((select sum(dr)-sum(cr) from tbl_transactions where partner_id=@c and partner_type=@pt),0) where cust_id=@c",
            P("@d", when), P("@c", h.customerId), P("@pt", (int)Constants.PartnerType.CUSTOMER));
    }
}
