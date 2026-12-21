using commonfunction;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// The only place that calls sp_save_sales_return_entry1.1. The procedure commits or rolls back on its own and reports through OUT p_result (JSON: success, error_code, message).
// It is always called with status Initiated (see SalesReturn.cs for why): it then stores the return and its lines and posts nothing. Everything it does not check is checked here
// first, under the warehouse lock: the user owns the warehouse, the invoice is a delivered invoice of this customer and warehouse, the date is not in the future nor before the
// invoice, and every quantity is a whole number within what the invoice lines can give back. Prices, tax and batches are never taken from the browser: they are read from the
// invoice line.
public static partial class SalesReturn
{
    // The procedure is called with CALL and read back through user variables.
    static JObject CallProcedure(MySqlConnection con, JObject payload, out int id)
    {
        using (var cmd = new MySqlCommand("CALL `" + Procedure + "`(@pj,@pid,@pres)", con))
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

    // Error codes 32006-32013 carry messages written for users; any other error is a database error that is logged, not shown.
    static string ProcedureMessage(JObject o, string fallback)
    {
        int code = 0;
        JToken c = o == null ? null : o["error_code"];
        if (c != null && c.Type != JTokenType.Null)
            int.TryParse(Convert.ToString((object)c, CultureInfo.InvariantCulture), out code);
        string message = o == null || o["message"] == null ? "" : Convert.ToString((object)o["message"], CultureInfo.InvariantCulture);
        if (code == 32004)
            return "This return was already submitted. Please reload the page. No changes were made.";
        if (code == 32005)
            return "The return number was taken by another return at the same moment. Please try again. No changes were made.";
        if (code >= 32006 && code <= 32013 && message != "")
            return message + ". No changes were made.";
        new LogClass(ErrorLog).write(new Exception(Procedure + " failed: " + (o == null ? "no result" : o.ToString(Formatting.None))));
        return fallback;
    }

    static void ValidateSaveRequest(SrSaveRequest rq)
    {
        if (rq == null)
            throw new SalesReturnException("Invalid sales return request.");
        if (rq.branchId <= 0)
            throw new SalesReturnException("Select the warehouse.");
        if (rq.customerId <= 0)
            throw new SalesReturnException("Select the customer.");
        if (rq.smId <= 0)
            throw new SalesReturnException("Select the invoice the goods are returned against.");
        ParseDate(rq.returnDate, "return");
        if (string.IsNullOrWhiteSpace(rq.sessionId) || rq.sessionId.Length < 10 || rq.sessionId.Length > 18 || !rq.sessionId.All(ch => ch >= '0' && ch <= '9'))
            throw new SalesReturnException("The return session is invalid. Please reload the page.");
        if ((rq.description ?? "").Length > 250)
            throw new SalesReturnException("The note can have at most 250 characters.");
        if (rq.lines == null || rq.lines.Count == 0)
            throw new SalesReturnException("Enter the quantity to return for at least one item.");
        if (rq.lines.Count > 200)
            throw new SalesReturnException("A return can hold at most 200 lines.");
        if (rq.lines.Any(l => l == null || l.siId <= 0))
            throw new SalesReturnException("Invalid item selected.");
        if (rq.lines.Select(l => l.siId).Distinct().Count() != rq.lines.Count)
            throw new SalesReturnException("The same invoice line is selected more than once.");
        foreach (SrSaveLine l in rq.lines)
        {
            RequireQuantity(l.qty);
            RequireType(l.type);
        }
    }

    // The procedure stores quantities as INT; a fraction would be rounded silently, so only whole units are accepted.
    static void RequireQuantity(int qty)
    {
        if (qty <= 0 || qty > MaxQty)
            throw new SalesReturnException("The return quantity must be a whole number greater than zero.");
    }

    // 0 Damaged, 1 Expired, 2 Good condition (ready to use, goes back to stock).
    static void RequireType(int type)
    {
        if (type < 0 || type > 2)
            throw new SalesReturnException("Select the reason of each returned item.");
    }

    // prefix + serial + suffix of the warehouse, like the old page. The serial continues the highest one used with the same prefix and suffix (in any warehouse, because the
    // procedure refuses a repeated return number), starting after the warehouse's configured start number.
    static void NextNumber(MySqlConnection con, int branchId, out string prefix, out string suffix, out int serial)
    {
        DataTable b = Q(con, null, "select branch_returnPrefix,branch_returnSuffix,branch_returnSlNo from tbl_branch where branch_id=@b", P("@b", branchId));
        if (b.Rows.Count == 0)
            throw new SalesReturnException("Select a valid warehouse.");
        prefix = S(b.Rows[0]["branch_returnPrefix"]);
        suffix = S(b.Rows[0]["branch_returnSuffix"]);
        int start = I(b.Rows[0]["branch_returnSlNo"]);
        decimal used = D(Q(con, null, "select ifnull(max(srm_serialNo),0) from tbl_salesreturn_master where binary ifnull(srm_prefix,'')=binary @p and binary ifnull(srm_suffix,'')=binary @s",
            P("@p", prefix), P("@s", suffix)).Rows[0][0]);
        decimal next = Math.Max(start, used) + 1m;
        if (next > 999999999m)
            throw new SalesReturnException("The return numbers of this warehouse are used up. Update the return number settings of the warehouse.");
        serial = (int)next;
    }

    public static SrResult SaveReturn(SrSaveRequest rq)
    {
        var result = new SrResult();
        bool claimed = false;
        try
        {
            int staff = Staff();
            ValidateSaveRequest(rq);
            lock (SubmittedTokens)
                claimed = SubmittedTokens.Add(rq.sessionId);
            if (!claimed)
                throw new SalesReturnException("This return was already submitted. Please reload the page.");

            using (MySqlConnection con = Open(true))
            {
                RequireOwnBranch(con, staff, rq.branchId);
                if (UserType(con, staff) == 0)
                    throw new SalesReturnException("Your session has expired or you do not have access. Please sign in again.");
                if (Q(con, null, "select 1 from tbl_customer where cust_id=@c", P("@c", rq.customerId)).Rows.Count == 0)
                    throw new SalesReturnException("The customer was not found.");
                DataTable sm = Q(con, null, "select date_format(sm.sm_date,'%Y-%m-%d') as d,sm.sm_invoice_no from tbl_sales_master sm where sm.sm_id=@s and sm.cust_id=@c and sm.branch_id=@b and " + ReturnableInvoice,
                    P("@s", rq.smId), P("@c", rq.customerId), P("@b", rq.branchId));
                if (sm.Rows.Count == 0)
                    throw new SalesReturnException("The invoice was not found for this customer and warehouse, or it is not a delivered invoice.");

                DateTime now = BranchNow(con, rq.branchId);
                string today = now.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
                if (string.CompareOrdinal(rq.returnDate, today) > 0)
                    throw new SalesReturnException("The return date cannot be later than today (" + today + ").");
                if (string.CompareOrdinal(rq.returnDate, S(sm.Rows[0]["d"])) < 0)
                    throw new SalesReturnException("The return date cannot be earlier than the invoice date (" + S(sm.Rows[0]["d"]) + ").");
                // The date the user chose with the current time of the warehouse, so the ledgers keep their order.
                DateTime returnAt = ParseDate(rq.returnDate, "return").Date.Add(now.TimeOfDay);
                string invoiceNo = NumberOfInvoice(sm.Rows[0]["sm_invoice_no"], rq.smId);

                using (BranchLock(con, rq.branchId))
                using (NumberLock(con))
                {
                    List<SrInvoiceLine> invoice = ReadInvoiceLines(con, rq.smId, rq.customerId, rq.branchId);
                    var items = new JArray();
                    int row = 1;
                    foreach (SrSaveLine l in rq.lines)
                    {
                        SrInvoiceLine p = invoice.FirstOrDefault(x => x.siId == l.siId);
                        if (p == null)
                            throw new SalesReturnException("A selected item is not a batch line of this invoice. Reload the invoice and select again.");
                        if (p.factor <= 0m)
                            throw new SalesReturnException(Describe(p) + " has no stock record on the invoice, so it cannot be returned here.");
                        if (l.qty > p.max)
                            throw new SalesReturnException(Describe(p) + ": return no more than " + p.max + " " + p.uom + " (sold " + Fmt(p.sold) + ", already returned " + Fmt(p.returned) + ").");
                        // Lines of one invoice that share a batch draw on the same quantity; the procedure checks that total.
                        items.Add(new JObject
                        {
                            { "row_no", row++ },
                            { "itbh_id", p.itbhId },
                            { "itm_code", p.code },
                            { "itm_name", p.name },
                            { "si_price", p.price },
                            { "si_discount_rate", p.discountRate },
                            { "sri_qty", l.qty },
                            { "sri_tax_percentage", p.taxRate },
                            { "sri_cess", p.cess },
                            { "sri_type", l.type }
                        });
                    }

                    string prefix, suffix;
                    int serial;
                    NextNumber(con, rq.branchId, out prefix, out suffix, out serial);
                    var payload = new JObject
                    {
                        { "master", new JObject
                            {
                                { "sm_id", rq.smId },
                                { "cust_id", rq.customerId },
                                { "branch_id", rq.branchId },
                                { "srm_userid", staff },
                                { "srm_description", (rq.description ?? "").Trim() },
                                { "srm_date", returnAt.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture) },
                                { "srm_session_id", decimal.Parse(rq.sessionId, NumberStyles.None, CultureInfo.InvariantCulture) },
                                { "srm_status", Initiated },
                                { "srm_prefix", prefix },
                                { "srm_serialNo", serial },
                                { "srm_suffix", suffix },
                                { "srm_invoice_no", Cut(prefix + serial + suffix, 50) },
                                { "srm_refInvoiceNo", Cut(invoiceNo, 50) }
                            } },
                        { "items", items }
                    };
                    int id;
                    JObject o = CallProcedure(con, payload, out id);
                    if (!Succeeded(o, id))
                        throw new SalesReturnException(ProcedureMessage(o, "The return could not be saved and no changes were made. Please try again."));
                    // The return is saved; a failure here leaves the procedure's own amounts (4 decimals) and does not undo it.
                    try
                    {
                        using (MySqlTransaction tx = con.BeginTransaction())
                        {
                            RoundAmounts(con, tx, id);
                            tx.Commit();
                        }
                    }
                    catch (Exception ex)
                    {
                        new LogClass(ErrorLog).write(ex);
                    }
                    result.ok = true;
                    result.id = id;
                    result.message = "Sales return " + prefix + serial + suffix + " was saved. The stock and the customer account change when the return is received.";
                }
            }
        }
        catch (SalesReturnException ex)
        {
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass(ErrorLog).write(ex);
            result.message = "The return could not be saved and no changes were made. Please try again.";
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

    static string Describe(SrInvoiceLine p) { return p.name + " (batch " + p.batch + ")"; }
}
