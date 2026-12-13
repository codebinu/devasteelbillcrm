using commonfunction;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// The only place that calls sp_save_stock_transfer_intra_out and sp_save_stock_transfer_intra_in. Both procedures commit or roll back on their own and report through
// OUT p_result (JSON: success, error_code, message). Everything the procedures do not check is checked here first:
//  - Intra Out: the user owns the source warehouse, both warehouses share a state, and every quantity fits the FREE stock of its batch (stock - active reservations).
//    The checks and the call run under a lock of the source warehouse, so two dispatches or edits cannot spend the same free stock.
//  - Intra In : the user owns the target warehouse, the dispatch is still open, and the lines sent are read from the database (never from the browser), because the
//    procedure takes the received quantity from its caller. The page's version token proves the user reviewed the current lines.
public static partial class IntraStockTransfer
{
    const string OutProcedure = "sp_save_stock_transfer_intra_out";
    const string InProcedure = "sp_save_stock_transfer_intra_in";

    // The procedures have no idempotency key: a page token that was already submitted is refused (this process, until the application restarts).
    static readonly HashSet<string> SubmittedTokens = new HashSet<string>();

    // The procedure is called with CALL and read back through user variables.
    static JObject CallProcedure(MySqlConnection con, string procedure, JObject payload, out int id)
    {
        using (var cmd = new MySqlCommand("CALL `" + procedure + "`(@pj,@pid,@pres)", con))
        {
            cmd.Parameters.Add(new MySqlParameter("@pj", MySqlDbType.LongText) { Value = payload.ToString(Formatting.None) });
            cmd.ExecuteNonQuery();
        }
        id = 0;
        using (var cmd = new MySqlCommand("select @pid,@pres", con))
        using (MySqlDataReader rd = cmd.ExecuteReader())
        {
            if (!rd.Read())
                return null;
            if (!rd.IsDBNull(0))
                id = Convert.ToInt32(rd.GetValue(0), CultureInfo.InvariantCulture);
            object raw = rd.IsDBNull(1) ? null : rd.GetValue(1);
            string json = raw == null ? null : (raw is byte[] ? System.Text.Encoding.UTF8.GetString((byte[])raw) : Convert.ToString(raw, CultureInfo.InvariantCulture));
            if (string.IsNullOrEmpty(json))
                return null;
            try { return JObject.Parse(json); }
            catch (JsonException) { return null; }
        }
    }

    static bool Succeeded(JObject o, int id)
    {
        return id > 0 && o != null && o["success"] != null && o["success"].Type == JTokenType.Boolean && (bool)o["success"];
    }

    // Procedure error codes 31101-31299 carry messages written for users; any other error is a database error that is logged, not shown.
    static string ProcedureMessage(string procedure, JObject o, string fallback)
    {
        int code = 0;
        JToken c = o == null ? null : o["error_code"];
        if (c != null && c.Type != JTokenType.Null)
            int.TryParse(Convert.ToString((object)c, CultureInfo.InvariantCulture), out code);
        string message = o == null || o["message"] == null ? "" : Convert.ToString((object)o["message"], CultureInfo.InvariantCulture);
        if (code >= 31101 && code <= 31299 && message != "")
            return message + ". No changes were made.";
        new LogClass(ErrorLog).write(new Exception(procedure + " failed: " + (o == null ? "no result" : o.ToString(Formatting.None))));
        return fallback;
    }

    // ---------- Intra Out ----------
    static void ValidateOutRequest(IntraOutRequest rq)
    {
        if (rq == null)
            throw new IntraException("Invalid transfer request.");
        if (rq.sourceBranchId <= 0)
            throw new IntraException("Select the source warehouse.");
        if (rq.targetBranchId <= 0)
            throw new IntraException("Select the target warehouse.");
        if (rq.sourceBranchId == rq.targetBranchId)
            throw new IntraException("The source and target warehouses must be different.");
        ParseDate(rq.transferDate, "transfer");
        decimal token;
        if (string.IsNullOrWhiteSpace(rq.sessionId) || rq.sessionId.Length < 10 || rq.sessionId.Length > 20
            || !rq.sessionId.All(ch => ch >= '0' && ch <= '9') || !decimal.TryParse(rq.sessionId, NumberStyles.None, CultureInfo.InvariantCulture, out token))
            throw new IntraException("The transfer session is invalid. Please reload the page.");
        if (rq.lines == null || rq.lines.Count == 0)
            throw new IntraException("Select at least one item to transfer.");
        if (rq.lines.Count > 500)
            throw new IntraException("A transfer can hold at most 500 batch lines.");
        if (rq.lines.Any(l => l == null || l.itmId <= 0 || l.itbhId <= 0))
            throw new IntraException("Invalid item selected.");
        if (rq.lines.Select(l => l.itmId + ":" + l.itbhId).Distinct().Count() != rq.lines.Count)
            throw new IntraException("The same batch is selected more than once.");
        foreach (IntraOutLine l in rq.lines)
            RequireQuantity(l.qty);
    }

    public static IntraResult SaveOut(IntraOutRequest rq)
    {
        var result = new IntraResult();
        bool claimed = false;
        try
        {
            int staff = Staff();
            ValidateOutRequest(rq);
            lock (SubmittedTokens)
                claimed = SubmittedTokens.Add(rq.sessionId);
            if (!claimed)
                throw new IntraException("This transfer was already submitted. Please reload the page.");

            using (MySqlConnection con = Open(true))
            {
                RequireOwnSource(con, staff, rq.sourceBranchId);
                RequireSameState(con, rq.sourceBranchId, rq.targetBranchId);
                string today = TodayOf(con, rq.sourceBranchId);
                if (string.CompareOrdinal(rq.transferDate, today) > 0)
                    throw new IntraException("The transfer date cannot be later than today (" + today + ").");

                using (BranchLock(con, rq.sourceBranchId))
                {
                    foreach (IntraOutLine l in rq.lines)
                    {
                        BatchStock s = ReadBatchStock(con, null, rq.sourceBranchId, l.itmId, l.itbhId);
                        if (s == null)
                            throw new IntraException("A selected batch is not available in the source warehouse. Reload the items and select again.");
                        if (s.free <= 0m)
                            throw new IntraException(Describe(s) + ": no free stock is available (" + Fmt(s.onHand) + " in stock, " + Fmt(s.reserved) + " reserved).");
                        if (l.qty > s.free)
                            throw new IntraException(Describe(s) + ": transfer no more than " + Fmt(s.free) + " " + s.uom + ", the free stock (" + Fmt(s.onHand) + " in stock - " + Fmt(s.reserved) + " reserved).");
                    }

                    var payload = new JObject
                    {
                        { "master", new JObject
                            {
                                { "user_id", staff },
                                { "from_branch_id", rq.sourceBranchId },
                                { "to_branch_id", rq.targetBranchId },
                                { "st_date", rq.transferDate }
                            } },
                        { "items", new JArray(rq.lines.Select(l => new JObject
                            {
                                { "itm_id", l.itmId },
                                { "itbh_id", l.itbhId },
                                { "sio_id", 0 },
                                { "smo_id", 0 },
                                { "quantity", l.qty }
                            })) }
                    };
                    int id;
                    JObject o = CallProcedure(con, OutProcedure, payload, out id);
                    if (!Succeeded(o, id))
                        throw new IntraException(ProcedureMessage(OutProcedure, o, "The transfer could not be saved and no changes were made. Please try again."));
                    result.ok = true;
                    result.id = id;
                    result.message = "Intra Out #" + id + " was saved. The stock has left the source warehouse and is awaiting receipt.";
                }
            }
        }
        catch (IntraException ex)
        {
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            result.message = "The transfer could not be saved and no changes were made. Please try again.";
        }
        finally
        {
            // A failed attempt rolled back completely, so the same page may try again.
            if (claimed && !result.ok)
            {
                lock (SubmittedTokens)
                    SubmittedTokens.Remove(rq.sessionId);
            }
        }
        return result;
    }

    // ---------- Intra In ----------
    public static IntraResult Receive(IntraReceiveRequest rq)
    {
        var result = new IntraResult();
        try
        {
            int staff = Staff();
            if (rq == null || rq.stioId <= 0)
                throw new IntraException("Select the transfer to receive.");
            DateTime receiptDate = ParseDate(rq.receiptDate, "receipt");

            using (MySqlConnection con = Open(true))
            using (TransferLock(con, rq.stioId))
            {
                DispatchHeader h = ReadHeader(con, null, rq.stioId, false);
                if (h == null)
                    throw new IntraException("The transfer was not found.");
                if (!OwnBranches(con, staff).Contains(h.toBranchId))
                    throw new IntraException("Only a user of the receiving warehouse can receive this transfer.");
                if (h.receivedId > 0)
                    throw new IntraException("This transfer has already been received (Intra In #" + h.receivedId + ").");
                List<DispatchItem> items = ReadItems(con, null, rq.stioId, false);
                if (items.Count == 0)
                    throw new IntraException("The transfer has no items.");
                if (string.IsNullOrEmpty(rq.version) || rq.version != VersionOf(items))
                    throw new IntraException("The transfer was changed after you opened it. Reload the page and review it again before receiving.");
                if (receiptDate.Date < DateTime.ParseExact(h.date, "yyyy-MM-dd", CultureInfo.InvariantCulture))
                    throw new IntraException("The receipt date cannot be earlier than the dispatch date (" + h.date + ").");
                string today = TodayOf(con, h.toBranchId);
                if (string.CompareOrdinal(rq.receiptDate, today) > 0)
                    throw new IntraException("The receipt date cannot be later than today (" + today + ").");

                var payload = new JObject
                {
                    { "master", new JObject
                        {
                            { "stio_id", h.stioId },
                            { "user_id", staff },
                            { "from_branch_id", h.fromBranchId },
                            { "to_branch_id", h.toBranchId },
                            { "st_date", rq.receiptDate }
                        } },
                    { "items", new JArray(items.Select(i => new JObject
                        {
                            { "stioi_id", i.stioiId },
                            { "itm_id", i.itmId },
                            { "itbh_id", i.itbhId },
                            { "sio_id", i.sioId },
                            { "smo_id", i.smoId },
                            { "quantity", i.qty },
                            { "rate", i.rate },
                            { "amount", i.amount }
                        })) }
                };
                int id;
                JObject o = CallProcedure(con, InProcedure, payload, out id);
                if (!Succeeded(o, id))
                    throw new IntraException(ProcedureMessage(InProcedure, o, "The transfer could not be received and no changes were made. Please try again."));
                result.ok = true;
                result.id = id;
                result.message = "Intra In #" + id + " was saved for Intra Out #" + h.stioId + ". The stock is now in the receiving warehouse.";
            }
        }
        catch (IntraException ex)
        {
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            result.message = "The transfer could not be received and no changes were made. Please try again.";
        }
        return result;
    }

    // ---------- the dispatch as stored ----------
    sealed class DispatchHeader
    {
        public int stioId, fromBranchId, toBranchId, userId, receivedId;
        public string date;
    }

    sealed class DispatchItem
    {
        public int stioiId, itmId, itbhId, sioId, smoId;
        public decimal qty, rate, amount;
    }

    static DispatchHeader ReadHeader(MySqlConnection con, MySqlTransaction tx, int stioId, bool forUpdate)
    {
        DataTable dt = Q(con, tx, "select h.stio_id,h.branch_id,h.stio_to_branchid_id,h.user_id,date_format(h.stio_date,'%Y-%m-%d') as d,"
            + "(select min(i.stii_id) from tbl_stock_transfer_intra_in_header i where i.stio_id=h.stio_id) as stii "
            + "from tbl_stock_transfer_intra_out_header h where h.stio_id=@id" + (forUpdate ? " for update" : ""), P("@id", stioId));
        if (dt.Rows.Count == 0)
            return null;
        DataRow r = dt.Rows[0];
        return new DispatchHeader { stioId = I(r["stio_id"]), fromBranchId = I(r["branch_id"]), toBranchId = I(r["stio_to_branchid_id"]), userId = I(r["user_id"]), date = S(r["d"]), receivedId = I(r["stii"]) };
    }

    static List<DispatchItem> ReadItems(MySqlConnection con, MySqlTransaction tx, int stioId, bool forUpdate)
    {
        DataTable dt = Q(con, tx, "select stioi_id,itm_id,itbh_id,sio_id,smo_id,stioi_quantity,stioi_rate,stioi_amount from tbl_stock_transfer_intra_out_items "
            + "where stio_id=@id order by stioi_id" + (forUpdate ? " for update" : ""), P("@id", stioId));
        return dt.Rows.Cast<DataRow>().Select(r => new DispatchItem
        {
            stioiId = I(r["stioi_id"]), itmId = I(r["itm_id"]), itbhId = I(r["itbh_id"]), sioId = I(r["sio_id"]), smoId = I(r["smo_id"]),
            qty = D(r["stioi_quantity"]), rate = D(r["stioi_rate"]), amount = D(r["stioi_amount"])
        }).ToList();
    }

    // Identifies the exact lines and quantities a user reviewed: an edit changes it, so a receipt of stale lines is refused.
    static string VersionOf(IEnumerable<DispatchItem> items)
    {
        string text = string.Join(";", items.OrderBy(i => i.stioiId).Select(i => i.stioiId + ":" + i.itbhId + ":" + i.qty.ToString("0.######", CultureInfo.InvariantCulture)));
        using (var sha = System.Security.Cryptography.SHA1.Create())
            return BitConverter.ToString(sha.ComputeHash(System.Text.Encoding.UTF8.GetBytes(text))).Replace("-", "").ToLowerInvariant();
    }
}
