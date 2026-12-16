using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Reservation of the stock that an interstock transfer (New Transfer) delivered for sales order lines.
//  - sp_save_stock_transfer_entry1.1 moves the stock and StockTransferSaveGateway.ReleaseReservations releases the reservation at the source warehouse, so
//    the order line is left unreserved. When the purchase entry of the transfer is created (StockTransferList.CreatePurchase), this puts the transferred
//    quantity back as a reservation of the same order line and batch, in the target warehouse.
//  - Only transfer lines with a sales order line (sio_id > 0) are reserved. The batch is the one that was transferred and the quantity is in the batch UOM,
//    like every row of tbl_item_batchstock_reserve.
//  - The purchase procedure has already committed, so a failure here never undoes it: the order is skipped and reported in the returned note.
public static partial class SalesOrderStock
{
    sealed class TransferredLine
    {
        public int SmoId, SioId, BatchId;
        public decimal Qty;
    }

    // Returns a short note for the user ("" when no line belongs to a sales order). One transaction per sales order.
    public static string ReserveTransferredStock(int stId, int targetBranchId, int staffId)
    {
        var lines = new List<TransferredLine>();
        var db = new mySqlConnection();
        try
        {
            foreach (DataRow r in db.SelectQuery("select ifnull(nullif(si.smo_id,0),sio.smo_id) as smo_id,si.sio_id,si.itbh_id,si.sti_quantity "
                + "from tbl_stock_transfer_items si inner join tbl_sales_items_order sio on sio.sio_id=si.sio_id "
                + "where si.st_id=@t and si.sio_id>0 and si.itbh_id>0 order by si.sti_id",
                new MySqlParameter[] { new MySqlParameter("@t", stId) }).Rows)
                lines.Add(new TransferredLine { SmoId = I(r["smo_id"]), SioId = I(r["sio_id"]), BatchId = I(r["itbh_id"]), Qty = D(r["sti_quantity"]) });
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            return "The items could not be reserved for their sales orders.";
        }
        finally { Close(db); }
        if (lines.Count == 0)
            return "";

        var reserved = new List<int>();
        var notes = new List<string>();
        foreach (var order in lines.GroupBy(l => l.SmoId).OrderBy(g => g.Key))
        {
            int smoId = order.Key;
            List<TransferredLine> orderLines = order.ToList();
            StockActionResult r = Run(smoId, delegate(mySqlConnection tx, DateTime now)
            {
                RequireOpenLocked(tx, smoId);
                int count = 0;
                foreach (TransferredLine l in orderLines)
                {
                    LockLine(tx, smoId, l.SioId);
                    // The stock the transfer put in the target warehouse, less what is already reserved there for any order.
                    string held = tx.SelectScalarForTransaction("select bb.ibhb_qty from tbl_item_batchbranch bb where bb.itbh_id=@b and bb.branch_id=@w for update",
                        new MySqlParameter[] { new MySqlParameter("@b", l.BatchId), new MySqlParameter("@w", targetBranchId) });
                    string taken = tx.SelectScalarForTransaction("select ifnull(sum(r.itbsr_qty),0) from tbl_item_batchstock_reserve r "
                        + "inner join tbl_item_batch b on b.itbh_id=r.itbh_id where r.itbh_id=@b and ifnull(nullif(r.branch_id,0),b.branch_id)=@w",
                        new MySqlParameter[] { new MySqlParameter("@b", l.BatchId), new MySqlParameter("@w", targetBranchId) });
                    decimal free = Math.Max(0m, Dec(held) - Dec(taken));
                    decimal take = Math.Min(l.Qty, free);
                    if (take <= 0)
                        continue;
                    InsertReservation(tx, l.BatchId, targetBranchId, take, l.SioId, now, staffId);
                    count++;
                }
                SalesOrderStatus.TryUpdateSalesOrderStatus(tx, smoId, staffId);
                return count.ToString(CultureInfo.InvariantCulture);
            });
            int done;
            if (r.ok && int.TryParse(r.message, out done) && done == orderLines.Count)
                reserved.Add(smoId);
            else if (r.ok)
                notes.Add("sales order #" + smoId + " (only part of the stock was free to reserve)");
            else
                notes.Add("sales order #" + smoId + " (" + r.message.TrimEnd('.') + ")");
        }

        string note = "";
        if (reserved.Count > 0)
            note = "The transferred items were reserved in the target warehouse for sales order " + string.Join(", ", reserved.Select(x => "#" + x)) + ".";
        if (notes.Count > 0)
            note += (note == "" ? "" : " ") + "Not fully reserved: " + string.Join("; ", notes) + ". Reserve them from the sales order.";
        return note;
    }

    static decimal Dec(string s)
    {
        decimal d;
        return decimal.TryParse(s, NumberStyles.Number, CultureInfo.InvariantCulture, out d) ? d : 0m;
    }
}
