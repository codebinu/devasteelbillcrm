using commonfunction;
using System;
using System.Collections.Generic;
using System.Configuration;
using System.Data;
using System.Globalization;
using System.Linq;
using MySql.Data.MySqlClient;
using Newtonsoft.Json;
using Newtonsoft.Json.Linq;

public class StockTransferDocResult
{
    public bool ok;
    public string message;
    public int id;
}

// Invoice and purchase entry of a saved stock transfer (web_sales/stock_transfer_details.aspx).
//  - sp_save_stock_transfer_entry1.1 has already moved the stock and created no document. The documents are created afterwards by two procedures that
//    write records only and never move stock: sp_save_transfer_sales_doc1.0 (invoice: source warehouse -> the customer account mapped to the target
//    warehouse) and sp_save_transfer_purchase_doc1.0 (purchase: target warehouse, vendor account of the source warehouse; needs the invoice).
//  - Both lock the transfer header and store sm_id / pm_id on it in their own transaction, so a document cannot be created twice.
//  - Lines are valued at the rate the transfer stored (batch cost) and taxed by the item tax profile of the warehouse: CGST + SGST for the same state, IGST otherwise
//    (decided by the procedures from the customer / vendor and warehouse states). The rate is taken as tax-exclusive, so GST is added on top.
//  - After the purchase entry is saved, the transferred quantity of every line that belongs to a sales order line is reserved again in the target warehouse
//    (SalesOrderStock.ReserveTransferredStock), because saving the transfer released the reservation at the source.
public static partial class StockTransferList
{
    const string SalesProcedure = "sp_save_transfer_sales_doc1.0";
    const string PurchaseProcedure = "sp_save_transfer_purchase_doc1.0";

    sealed class Party
    {
        public int BranchId, CustId, VnId, TaxMethod;
        public string Name, TimeZone;
    }

    sealed class TransferInfo
    {
        public int Id, SmId, PmId;
        public DateTime Date;
        public bool OwnsSource;
        public Party Source, Target;
    }

    static StockTransferDocResult Fail(string message) { return new StockTransferDocResult { message = message }; }

    static TransferInfo LoadTransfer(int staffId, int stId)
    {
        if (DocCols().StartsWith("0"))
            throw new InvalidOperationException("Run stock-transfer-documents.sql on the database first.");
        DataTable dt = Q("select h.st_id,h.sm_id,h.pm_id,h.st_date,"
            + "(select count(*) from tbl_user_branches ub where ub.user_id=@staff and ub.branch_id=h.st_from_branch_id) as owns_source,"
            + "fb.branch_id as f_id,fb.branch_name as f_name,ifnull(fb.cust_id,0) as f_cust,ifnull(fb.vn_id,0) as f_vn,ifnull(fb.branch_tax_method,0) as f_tax,fb.branch_timezone as f_tz,"
            + "tb.branch_id as t_id,tb.branch_name as t_name,ifnull(tb.cust_id,0) as t_cust,ifnull(tb.vn_id,0) as t_vn,ifnull(tb.branch_tax_method,0) as t_tax,tb.branch_timezone as t_tz "
            + FromSql + "where h.st_id=@id and " + ScopeSql, P("@id", stId), P("@staff", staffId));
        if (dt.Rows.Count == 0)
            return null;
        DataRow r = dt.Rows[0];
        return new TransferInfo
        {
            Id = I(r["st_id"]), SmId = I(r["sm_id"]), PmId = I(r["pm_id"]), Date = Convert.ToDateTime(r["st_date"], CultureInfo.InvariantCulture), OwnsSource = I(r["owns_source"]) > 0,
            Source = new Party { BranchId = I(r["f_id"]), Name = S(r["f_name"]), CustId = I(r["f_cust"]), VnId = I(r["f_vn"]), TaxMethod = I(r["f_tax"]), TimeZone = S(r["f_tz"]) },
            Target = new Party { BranchId = I(r["t_id"]), Name = S(r["t_name"]), CustId = I(r["t_cust"]), VnId = I(r["t_vn"]), TaxMethod = I(r["t_tax"]), TimeZone = S(r["t_tz"]) }
        };
    }

    // Both documents need the accounts that tie the two warehouses together, so they are checked before the invoice is created.
    static string CheckAccounts(TransferInfo t)
    {
        if (t.Target.CustId <= 0)
            return "The target warehouse " + t.Target.Name + " has no customer account, so the invoice cannot be issued to it. Update the warehouse first.";
        if (I(Q("select count(*) from tbl_branch where cust_id=@c", P("@c", t.Target.CustId)).Rows[0][0]) != 1)
            return "The customer account of the target warehouse " + t.Target.Name + " must belong to exactly one warehouse.";
        if (t.Source.VnId <= 0)
            return "The source warehouse " + t.Source.Name + " has no vendor account, so the purchase entry could not be created later. Update the warehouse first.";
        return null;
    }

    // One row per transfer line with the warehouse's own stock row (itbs_id) of the item.
    static DataTable LoadLines(int stId, int branchId)
    {
        return Q("select si.sti_id,si.itm_id,si.itbh_id,si.sti_quantity,si.sti_rate,im.itm_name,tis.itbs_id,tp.tp_tax_percentage "
            + "from tbl_stock_transfer_items si left join tbl_item_master im on im.itm_id=si.itm_id "
            + "left join tbl_itembranch_stock tis on tis.itm_id=si.itm_id and tis.branch_id=@b "
            + "left join tbl_tax_profile tp on tp.tp_tax_code=tis.tp_tax_code where si.st_id=@id order by si.sti_id", P("@id", stId), P("@b", branchId));
    }

    static string CheckLines(DataTable lines, string warehouse)
    {
        if (lines.Rows.Count == 0)
            return "The interstock transfer has no items.";
        foreach (DataRow r in lines.Rows)
        {
            if (I(r["itbs_id"]) <= 0)
                return S(r["itm_name"]) + " has no stock record in " + warehouse + ".";
            if (r["tp_tax_percentage"] == DBNull.Value)
                return S(r["itm_name"]) + " has no tax profile in " + warehouse + ".";
        }
        return null;
    }

    static JArray BuildItems(DataTable lines, bool invoice)
    {
        var items = new JArray();
        int row = 0;
        foreach (DataRow r in lines.Rows)
        {
            decimal rate = D(r["sti_rate"]);
            var o = new JObject { { "row_no", row++ }, { "itbs_id", I(r["itbs_id"]) }, { "itbh_id", I(r["itbh_id"]) } };
            if (invoice)
            {
                o["sio_id"] = 0;
                o["si_qty"] = D(r["sti_quantity"]);
                o["si_foc"] = 0;
                o["si_org_price"] = rate;
                o["si_price"] = rate;
                o["si_discount_rate"] = 0;
                o["si_approval_status"] = 0;
                o["si_itm_type"] = 0;
            }
            else
            {
                o["itm_id"] = I(r["itm_id"]);
                o["pi_qty"] = D(r["sti_quantity"]);
                o["pi_org_price"] = rate;
                o["pi_price"] = rate;
                o["pi_discount_rate"] = 0;
            }
            items.Add(o);
        }
        return items;
    }

    static string NewSessionToken()
    {
        return DateTime.Now.ToString("yyyyMMddHHmmss", CultureInfo.InvariantCulture) + new Random(Guid.NewGuid().GetHashCode()).Next(0, 1000000).ToString("000000", CultureInfo.InvariantCulture);
    }

    // Procedure error codes 30001-32099 carry messages written for users; any other error is a database error that is logged, not shown.
    static string DocMessage(JObject o, string procedure)
    {
        int code = 0;
        JToken c = o == null ? null : o["error_code"];
        if (c != null && c.Type != JTokenType.Null)
            int.TryParse(Convert.ToString((object)c), out code);
        string message = o == null || o["message"] == null ? "" : Convert.ToString((object)o["message"]);
        if (code >= 30001 && code <= 32099 && message != "")
            return message + ". No changes were made.";
        new LogClass("stocktransfererror").write(new Exception(procedure + " failed: " + (o == null ? "no result" : o.ToString(Formatting.None))));
        return "The document could not be saved and no changes were made. Please try again.";
    }

    // Calls a document procedure (filters, items, date, OUT id, OUT result) and returns the new document id, or 0 with a message.
    static int CallDocProcedure(string procedure, JObject filters, JArray items, DateTime date, out string message)
    {
        message = null;
        // The procedures are called with CALL and read back through user variables, which Connector/NET only allows on request.
        var b = new MySqlConnectionStringBuilder(ConfigurationManager.AppSettings["db_connect_mysql"]) { AllowUserVariables = true };
        using (var con = new MySqlConnection(b.ConnectionString))
        {
            con.Open();
            using (var cmd = new MySqlCommand("CALL `" + procedure + "`(@pf,@pi,@pd,@pid,@pres)", con))
            {
                cmd.Parameters.Add(new MySqlParameter("@pf", MySqlDbType.LongText) { Value = filters.ToString(Formatting.None) });
                cmd.Parameters.Add(new MySqlParameter("@pi", MySqlDbType.LongText) { Value = items.ToString(Formatting.None) });
                cmd.Parameters.Add(new MySqlParameter("@pd", MySqlDbType.DateTime) { Value = date });
                cmd.ExecuteNonQuery();
            }
            JObject o = null;
            int id = 0;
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
                    id = rd.IsDBNull(0) ? 0 : Convert.ToInt32(rd.GetValue(0));
                }
            }
            if (id > 0 && o != null && o["success"] != null && (bool)o["success"])
                return id;
            message = DocMessage(o, procedure);
            return 0;
        }
    }

    static StockTransferDocResult RunDoc(Func<StockTransferDocResult> work)
    {
        try { return work(); }
        catch (InvalidOperationException ex) { return Fail(ex.Message); }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            return Fail("The document could not be saved and no changes were made. Please try again.");
        }
    }

    // Invoice of the transfer: issued by the source warehouse to the customer account of the target warehouse.
    public static StockTransferDocResult CreateInvoice(int staffId, int stId)
    {
        return RunDoc(delegate
        {
            TransferInfo t = LoadTransfer(staffId, stId);
            if (t == null)
                return Fail("The interstock transfer was not found.");
            if (!t.OwnsSource)
                return Fail("Only a user of the source warehouse " + t.Source.Name + " can create the invoice.");
            if (t.SmId > 0)
                return Fail("An invoice was already created for this interstock transfer.");
            string problem = CheckAccounts(t);
            if (problem != null)
                return Fail(problem);
            DataTable lines = LoadLines(t.Id, t.Source.BranchId);
            problem = CheckLines(lines, t.Source.Name);
            if (problem != null)
                return Fail(problem);

            var filters = new JObject
            {
                { "st_id", t.Id },
                { "cust_id", t.Target.CustId },
                { "branch", t.Source.BranchId },
                { "sm_userid", staffId },
                { "sessionId", NewSessionToken() },
                { "sm_delivery_status", 0 },
                { "sm_order_type", 1 },
                { "sm_payment_type", 2 },
                { "sm_is_inter_stock_transfer_invoice", 1 },
                { "sm_latitude", 0 },
                { "sm_longitude", 0 },
                { "sm_specialnote", "Interstock transfer #" + t.Id },
                { "branch_tax_method", t.Source.TaxMethod },
                { "branch_tax_inclusive", 0 },
                { "acknowledgement", new JObject { { "salesTick", 1 }, { "accountTick", 0 }, { "deliveryTick", 0 } } }
            };
            string message;
            int smId = CallDocProcedure(SalesProcedure, filters, BuildItems(lines, true), t.Date, out message);
            if (smId <= 0)
                return Fail(message);
            return new StockTransferDocResult { ok = true, id = smId, message = "Invoice #" + smId + " was created for interstock transfer #" + t.Id + "." };
        });
    }

    // The purchase is already saved, so a problem here is only reported (the user can reserve from the sales order).
    static string ReserveForOrders(TransferInfo t, int staffId)
    {
        try { return SalesOrderStock.ReserveTransferredStock(t.Id, t.Target.BranchId, staffId); }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            return "The items could not be reserved for their sales orders. Reserve them from the sales order.";
        }
    }

    // Purchase entry of the transfer: created in the target warehouse against the vendor account of the source warehouse.
    public static StockTransferDocResult CreatePurchase(int staffId, int stId)
    {
        return RunDoc(delegate
        {
            TransferInfo t = LoadTransfer(staffId, stId);
            if (t == null)
                return Fail("The interstock transfer was not found.");
            if (t.SmId <= 0)
                return Fail("Create the invoice of this interstock transfer first.");
            if (t.PmId > 0)
                return Fail("A purchase entry was already created for this interstock transfer.");
            if (t.Source.VnId <= 0)
                return Fail("The source warehouse " + t.Source.Name + " has no vendor account. Update the warehouse first.");
            DataTable lines = LoadLines(t.Id, t.Target.BranchId);
            string problem = CheckLines(lines, t.Target.Name);
            if (problem != null)
                return Fail(problem);

            var filters = new JObject
            {
                { "st_id", t.Id },
                { "pm_ref_no", t.SmId },
                { "invoiceno", t.SmId.ToString(CultureInfo.InvariantCulture) },
                { "vendorId", t.Source.VnId },
                { "userid", staffId },
                { "purchasedate", t.Date.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture) },
                { "note", "Created from interstock transfer #" + t.Id + " (invoice #" + t.SmId + ")" },
                { "warehouse", t.Target.BranchId },
                { "branch_tax_method", t.Target.TaxMethod },
                { "branch_tax_inclusive", 0 },
                { "pm_status", 1 }
            };
            string message;
            int pmId = CallDocProcedure(PurchaseProcedure, filters, BuildItems(lines, false), t.Date, out message);
            if (pmId <= 0)
                return Fail(message);
            string reserved = ReserveForOrders(t, staffId);
            return new StockTransferDocResult { ok = true, id = pmId, message = "Purchase entry #" + pmId + " was created for interstock transfer #" + t.Id + " in " + t.Target.Name + "."
                + (reserved == "" ? "" : " " + reserved) };
        });
    }
}
