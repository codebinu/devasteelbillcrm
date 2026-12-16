using commonfunction;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Final save of a New Transfer (web_sales/new_stock_transfer.aspx): the only place that persists a stock transfer.
//  - Calls `sp_save_stock_transfer_entry1.1`(IN p_transfer_json JSON, OUT p_st_id INT, OUT p_result LONGTEXT), which commits or rolls back on its own.
//  - Payload: { "master": { user_id, from_branch_id, to_branch_id, st_date, st_type }, "items": [ { itm_id, itbh_id, sio_id, smo_id, quantity } ] }
//  - The procedure takes quantities only: it values every line at the batch cost (tbl_item_batch.itbh_cost, else the item's purchase price) and does not
//    store price, discount or GST. It writes tbl_stock_transfer_header/items, the debit and credit rows of tbl_stock_transactions (action type 8),
//    tbl_itembranch_stock and tbl_item_batchbranch. It does not change tbl_item_batch or the reservations (tbl_item_batchstock_reserve); after a successful
//    save ReleaseReservations releases the transferred reservation quantity (deleting a reservation transferred in full), leaving any remainder at the source.
//  - The same item and batch may appear on several lines (one per sales order line); each becomes its own tbl_stock_transfer_items row. This needs
//    sp_save_stock_transfer_entry1.1-repeated-batch.sql: before it, the procedure refused repeats with error 31006.
public class StockTransferDraft
{
    public string sessionId;
    public int staffId;
    public DateTime transferDate;
    public StockTransferContext context;
    public List<StockTransferReviewLine> lines = new List<StockTransferReviewLine>();
}

public class StockTransferSaveResult
{
    public bool ok;
    public string message;
    public int transferId;
}

public static class StockTransferSaveGateway
{
    const string Procedure = "sp_save_stock_transfer_entry1.1";
    const int StockTransferType = 1; // st_type used by the existing Warehouse > Stock Transfer page

    // The procedure has no idempotency key: a page token that was already submitted is refused here (this process, until the application restarts).
    static readonly HashSet<string> SubmittedTokens = new HashSet<string>();

    public static JObject BuildPayload(StockTransferDraft draft, DateTime stDate)
    {
        return new JObject
        {
            { "master", new JObject
                {
                    { "user_id", draft.staffId },
                    { "from_branch_id", draft.context.source.branchId },
                    { "to_branch_id", draft.context.target.branchId },
                    { "st_date", stDate.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture) },
                    { "st_type", StockTransferType }
                } },
            { "items", new JArray(draft.lines.Select(l => new JObject
                {
                    { "itm_id", l.itmId },
                    { "itbh_id", l.itbhId },
                    { "sio_id", l.sioId },
                    { "smo_id", l.smoId },
                    { "quantity", l.qty }
                })) }
        };
    }

    public static StockTransferSaveResult Save(StockTransferDraft draft)
    {
        var result = new StockTransferSaveResult();
        bool claimed = false;
        try
        {
            lock (SubmittedTokens)
                claimed = SubmittedTokens.Add(draft.sessionId);
            if (!claimed)
            {
                result.message = "This transfer was already submitted. Please reload the page.";
                return result;
            }

            // The chosen date with the current time of the source warehouse, so the transactions keep their order within the day.
            DateTime now = BranchClock.FromBranchTimeZone(draft.context.source.timeZone, draft.context.source.branchId);
            JObject payload = BuildPayload(draft, draft.transferDate.Date + now.TimeOfDay);

            // The procedure is called with CALL and read back through user variables, which Connector/NET only allows on request.
            var b = new MySqlConnectionStringBuilder(System.Configuration.ConfigurationManager.AppSettings["db_connect_mysql"]) { AllowUserVariables = true };
            using (var con = new MySqlConnection(b.ConnectionString))
            {
                con.Open();
                using (var cmd = new MySqlCommand("CALL `" + Procedure + "`(@pj,@pid,@pres)", con))
                {
                    cmd.Parameters.Add(new MySqlParameter("@pj", MySqlDbType.JSON) { Value = payload.ToString(Formatting.None) });
                    cmd.ExecuteNonQuery();
                }
                JObject o = null;
                int stId = 0;
                using (var cmd = new MySqlCommand("select @pid,@pres", con))
                using (MySqlDataReader rd = cmd.ExecuteReader())
                {
                    if (rd.Read())
                    {
                        object raw = rd.IsDBNull(1) ? null : rd.GetValue(1);
                        string json = raw == null ? null : (raw is byte[] ? System.Text.Encoding.UTF8.GetString((byte[])raw) : Convert.ToString(raw));
                        if (!string.IsNullOrEmpty(json))
                        {
                            try { o = JObject.Parse(json); }
                            catch (JsonException) { o = null; }
                        }
                        if (!rd.IsDBNull(0))
                            stId = Convert.ToInt32(rd.GetValue(0));
                    }
                }

                if (stId > 0 && o != null && o["success"] != null && (bool)o["success"])
                {
                    result.ok = true;
                    result.transferId = stId;
                    result.message = "Interstock transfer #" + stId + " was saved.";
                    ReleaseReservations(draft, stId);
                    return result;
                }
                result.message = ProcedureMessage(o);
            }
        }
        catch (InvalidOperationException ex)
        {
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            result.message = "The transfer could not be saved and no changes were made. Please try again.";
        }
        finally
        {
            // A failed attempt rolled back completely, so the same page may try again.
            if (claimed && !result.ok)
            {
                lock (SubmittedTokens)
                    SubmittedTokens.Remove(draft.sessionId);
            }
        }
        return result;
    }

    // The procedure moves the stock but leaves reservations where they were. Release the transferred quantity from the source reservation: a reservation that is
    // transferred in full is deleted, a partly transferred one keeps only the remainder. The target reservation is made when the purchase entry is created
    // (SalesOrderStock.ReserveTransferredStock).
    // The transfer itself is already committed, so a failure here is logged and does not fail the save.
    static void ReleaseReservations(StockTransferDraft draft, int stId)
    {
        var db = new mySqlConnection();
        bool started = false;
        try
        {
            db.BeginTransaction();
            started = true;
            foreach (StockTransferReviewLine l in draft.lines.Where(x => x.sioId > 0))
            {
                using (var cmd = new MySqlCommand(
                    "select r.itbsr_id,r.itbsr_qty,r.itbrs_date,r.itbrs_by,r.itbrs_priority "
                    + "from tbl_item_batchstock_reserve r inner join tbl_item_batch b on b.itbh_id=r.itbh_id "
                    + "where r.sio_id=@s and r.itbh_id=@b and ifnull(nullif(r.branch_id,0),b.branch_id)=@from "
                    + "order by r.itbrs_priority,r.itbrs_date,r.itbsr_id for update"))
                {
                    cmd.Parameters.Add(new MySqlParameter("@s", MySqlDbType.Int32) { Value = l.sioId });
                    cmd.Parameters.Add(new MySqlParameter("@b", MySqlDbType.Int32) { Value = l.itbhId });
                    cmd.Parameters.Add(new MySqlParameter("@from", MySqlDbType.Int32) { Value = draft.context.source.branchId });
                    DataTable reservations = db.SelectQueryForTransaction(cmd);
                    decimal remaining = l.qty;
                    foreach (DataRow reservation in reservations.Rows)
                    {
                        decimal reserved = Convert.ToDecimal(reservation["itbsr_qty"], CultureInfo.InvariantCulture);
                        decimal moving = Math.Min(remaining, reserved);
                        if (moving <= 0m)
                            continue;

                        bool fullReservation = moving == reserved;
                        using (var update = new MySqlCommand(fullReservation
                            ? "delete from tbl_item_batchstock_reserve where itbsr_id=@r and itbsr_qty=@old"
                            : "update tbl_item_batchstock_reserve set itbsr_qty=itbsr_qty-@qty where itbsr_id=@r and itbsr_qty=@old"))
                        {
                            update.Parameters.Add(new MySqlParameter("@r", MySqlDbType.Int32) { Value = Convert.ToInt32(reservation["itbsr_id"], CultureInfo.InvariantCulture) });
                            update.Parameters.Add(new MySqlParameter("@old", MySqlDbType.Decimal) { Value = reserved });
                            if (!fullReservation)
                                update.Parameters.Add(new MySqlParameter("@qty", MySqlDbType.Decimal) { Value = moving });
                            db.ExecuteQueryForTransaction(update);
                        }
                        if (db.SelectScalarForTransaction("select row_count()") != "1")
                            throw new InvalidOperationException("The source reservation changed during transfer #" + stId + ".");

                        remaining -= moving;
                        if (remaining == 0m)
                            break;
                    }
                    if (remaining > 0m)
                        throw new InvalidOperationException("The source reservation is smaller than the transferred quantity for transfer #" + stId + ", sales order line " + l.sioId + ", batch " + l.itbhId + ".");
                }
            }
            db.CommitTransaction();
            started = false;
        }
        catch (Exception ex)
        {
            if (started)
            {
                try { db.RollBackTransaction(); }
                catch (Exception rollbackError) { new LogClass("stocktransfererror").write(rollbackError); }
            }
            new LogClass("stocktransfererror").write(new Exception("Transfer #" + stId + " was saved, but its reservations could not be released.", ex));
        }
        finally
        {
            try { db.CloseConnection(); }
            catch (Exception ex) { new LogClass("stocktransfererror").write(ex); }
        }
    }

    // Procedure error codes 31001-31014 carry messages written for users; any other error is a database error that is logged, not shown.
    static string ProcedureMessage(JObject o)
    {
        int code = 0;
        JToken c = o == null ? null : o["error_code"];
        if (c != null && c.Type != JTokenType.Null)
            int.TryParse(Convert.ToString((object)c), out code);
        string message = o == null || o["message"] == null ? "" : Convert.ToString((object)o["message"]);
        if (code >= 31001 && code <= 31014 && message != "")
            return message + ". No changes were made.";
        new LogClass("stocktransfererror").write(new Exception(Procedure + " failed: " + (o == null ? "no result" : o.ToString(Formatting.None))));
        return "The transfer could not be saved and no changes were made. Please try again.";
    }
}
