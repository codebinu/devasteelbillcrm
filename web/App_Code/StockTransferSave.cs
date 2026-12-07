using commonfunction;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;

// Final save of a New Transfer (web_sales/new_stock_transfer.aspx): the only place that persists a stock transfer.
//  - Calls `sp_save_stock_transfer_entry1.1`(IN p_transfer_json JSON, OUT p_st_id INT, OUT p_result LONGTEXT), which commits or rolls back on its own.
//  - Payload: { "master": { user_id, from_branch_id, to_branch_id, st_date, st_type }, "items": [ { itm_id, itbh_id, sio_id, smo_id, quantity } ] }
//  - The procedure takes quantities only: it values every line at the batch cost (tbl_item_batch.itbh_cost, else the item's purchase price) and does not
//    store price, discount or GST. It writes tbl_stock_transfer_header/items, the debit and credit rows of tbl_stock_transactions (action type 8),
//    tbl_itembranch_stock and tbl_item_batchbranch. It does not change tbl_item_batch or the reservations (tbl_item_batchstock_reserve); after a successful
//    save MoveReservations sets the branch_id of the transferred reservations to the target warehouse.
//  - An item and batch may appear only once per call (error 31006), so the same batch cannot be sent for two sales order lines.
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
                    result.message = "Stock transfer #" + stId + " was saved.";
                    MoveReservations(draft, stId);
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

    // The procedure moves the stock but leaves the reservation where it was, so the transferred row would be offered again. The whole reservation of the
    // order line on the batch (that is the quantity transferred) now sits in the target warehouse: its branch_id says so, and the transfer list reads the
    // warehouse of a reservation from that column. The transfer itself is already committed, so a failure here is logged and does not fail the save.
    static void MoveReservations(StockTransferDraft draft, int stId)
    {
        var db = new mySqlConnection();
        foreach (StockTransferReviewLine l in draft.lines.Where(x => x.sioId > 0))
        {
            bool done = false;
            for (int attempt = 0; attempt < 2 && !done; attempt++)
                done = db.ExecuteQuery("update tbl_item_batchstock_reserve set branch_id=@to where sio_id=@s and itbh_id=@b",
                    new MySqlParameter[] { new MySqlParameter("@to", draft.context.target.branchId), new MySqlParameter("@s", l.sioId), new MySqlParameter("@b", l.itbhId) });
            if (!done)
                new LogClass("stocktransfererror").write(new Exception("Transfer #" + stId + ": the reservation of sales order line " + l.sioId + " on batch " + l.itbhId + " could not be moved to warehouse " + draft.context.target.branchId));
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
