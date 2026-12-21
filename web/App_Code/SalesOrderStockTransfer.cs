using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// New Transfer (web_sales/new_stock_transfer.aspx): an interstock transfer between two warehouses of different states, built from the reserved stock of many sales orders and batches.
//  - Eligible rows are produced by ReadTransferLines (SalesOrderInterStock.cs) for every open sales order that has stock reserved in the source warehouse, so the
//    reservation, batch, UOM, price and tax rules are the ones of the single-order inter stock transfer. One row = one sales order line x one batch.
//  - Only interstate transfers are allowed (BuildStockTransferContext rejects warehouses of the same state): the tax is always IGST. IGST percentages come from the item tax profile and the
//    calculation is the one of the invoice page; the amounts are shown by the page, nothing is persisted here.
//  - Nothing in this file writes to the database. The final save is isolated in StockTransferSaveGateway (StockTransferSave.cs).
public class StockTransferWarehouse
{
    public int branchId;
    public string name;
    public int stateId;
    public string stateName;
    public string regId, phone, email, address, custName, custTaxRegId, timeZone;
    public int custId;
    public int taxMethod, taxInclusive;
}

public class StockTransferWarehouseList
{
    public List<StockTransferWarehouse> sources = new List<StockTransferWarehouse>();
    public List<StockTransferWarehouse> targets = new List<StockTransferWarehouse>();
}

public class StockTransferContext
{
    public bool ok;
    public string message;
    public bool interState;
    public string transferType, taxStructure, today;
    public int taxMethod, taxInclusive;
    public StockTransferWarehouse source, target;
    public List<string> warnings = new List<string>();
}

public class StockTransferRow
{
    public int smoId, sioId, itmId, itbhId, itbsId;
    public string orderNo, orderDate, customer, orderWarehouse, orderStatus;
    public string itemCode, itemName, uom, batchNo, dim;
    public decimal reserved, physical, max, itemStock;
    public decimal price, orgPrice, discountRate, taxPercent, cessPercent;
}

public class StockTransferRowsResult
{
    public bool ok;
    public string message;
    public int taxMethod, taxInclusive;
    public List<StockTransferRow> rows = new List<StockTransferRow>();
}

public class StockTransferRequest
{
    public int sourceBranchId { get; set; }
    public int targetBranchId { get; set; }
    // > 0 when the transfer is made from a sales order: only the items reserved for that order may be transferred.
    public int smoId { get; set; }
    public string sessionId { get; set; }
    public string transferDate { get; set; }
    public List<StockTransferRequestLine> lines { get; set; }
}

public class StockTransferRequestLine
{
    public int smoId { get; set; }
    public int sioId { get; set; }
    public int itbhId { get; set; }
    public decimal qty { get; set; }
    public decimal? price { get; set; }
}

public class StockTransferReviewLine : StockTransferRow
{
    public decimal qty;
    public decimal unitPrice;
}

public class StockTransferReview
{
    public bool ok;
    public string message;
    public StockTransferContext context;
    public string transferDate;
    public List<StockTransferReviewLine> lines = new List<StockTransferReviewLine>();
}

public static partial class SalesOrderStock
{
    const string TransferWarehouseSql = "select b.branch_id,b.branch_name,b.branch_state_id,s.state_name,b.branch_reg_id,b.branch_tax_method,b.branch_tax_inclusive,b.branch_timezone,"
        + "b.branch_phone1,b.branch_email,b.branch_address,b.cust_id,c.cust_name,c.cust_tax_reg_id "
        + "from tbl_branch b left join tbl_state s on s.state_id=b.branch_state_id left join tbl_customer c on c.cust_id=b.cust_id";

    // Warehouse addresses are stored as HTML from the warehouse form: shown as plain text with the line breaks kept.
    static string PlainText(string html)
    {
        if (string.IsNullOrWhiteSpace(html))
            return "";
        string t = System.Text.RegularExpressions.Regex.Replace(html, @"<\s*(br\s*/?|/p|/div|/li|/tr|/h[1-6])\s*>", "\n", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
        t = System.Text.RegularExpressions.Regex.Replace(t, "<[^>]*>", "");
        t = System.Net.WebUtility.HtmlDecode(t).Replace('\u00A0', ' ');
        var lines = t.Replace("\r", "").Split('\n').Select(x => System.Text.RegularExpressions.Regex.Replace(x, @"\s+", " ").Trim()).Where(x => x != "");
        return string.Join("\n", lines);
    }

    static StockTransferWarehouse ToTransferWarehouse(DataRow r)
    {
        return new StockTransferWarehouse
        {
            branchId = I(r["branch_id"]), name = S(r["branch_name"]), stateId = I(r["branch_state_id"]), stateName = S(r["state_name"]), regId = S(r["branch_reg_id"]).Trim(),
                phone = S(r["branch_phone1"]).Trim(), email = S(r["branch_email"]).Trim(), address = PlainText(S(r["branch_address"])),
                custId = I(r["cust_id"]), custName = S(r["cust_name"]).Trim(), custTaxRegId = S(r["cust_tax_reg_id"]).Trim(), timeZone = S(r["branch_timezone"]),
            taxMethod = I(r["branch_tax_method"]), taxInclusive = I(r["branch_tax_inclusive"])
        };
    }

    // Source warehouses are the staff member's own warehouses (as for the single-order transfer); the page offers only warehouses of another state as targets.
    public static StockTransferWarehouseList LoadStockTransferWarehouses()
    {
        int staffId;
        string staffType;
        RequireInvoiceStaff(out staffId, out staffType);
        var list = new StockTransferWarehouseList();
        var db = new mySqlConnection();
        try
        {
            foreach (DataRow r in db.SelectQuery(TransferWarehouseSql + " order by ifnull(c.cust_name,b.branch_name),b.branch_name").Rows)
                list.targets.Add(ToTransferWarehouse(r));
            foreach (DataRow r in db.SelectQuery(TransferWarehouseSql + " where b.branch_id in (select branch_id from tbl_user_branches where user_id=@u) order by b.branch_name",
                new MySqlParameter[] { new MySqlParameter("@u", staffId) }).Rows)
                list.sources.Add(ToTransferWarehouse(r));
        }
        finally { Close(db); }
        return list;
    }

    static StockTransferWarehouse LoadStockTransferWarehouse(mySqlConnection db, int branchId, int staffId, bool ownOnly)
    {
        var ps = new List<MySqlParameter> { new MySqlParameter("@b", branchId) };
        string sql = TransferWarehouseSql + " where b.branch_id=@b";
        if (ownOnly)
        {
            sql += " and b.branch_id in (select branch_id from tbl_user_branches where user_id=@u)";
            ps.Add(new MySqlParameter("@u", staffId));
        }
        DataTable dt = db.SelectQuery(sql, ps.ToArray());
        if (dt == null || dt.Rows.Count == 0)
            throw new StockException(ownOnly ? "Select a valid source warehouse." : "Select a valid target warehouse.");
        return ToTransferWarehouse(dt.Rows[0]);
    }

    static StockTransferContext BuildStockTransferContext(mySqlConnection db, int sourceId, int targetId, int staffId)
    {
        if (sourceId <= 0)
            throw new StockException("Select the source warehouse.");
        if (targetId <= 0)
            throw new StockException("Select the target warehouse.");
        if (sourceId == targetId)
            throw new StockException("The source and target warehouses must be different.");
        StockTransferWarehouse source = LoadStockTransferWarehouse(db, sourceId, staffId, true);
        StockTransferWarehouse target = LoadStockTransferWarehouse(db, targetId, staffId, false);
        if (source.custId > 0 && source.custId == target.custId)
            throw new StockException("The source and target warehouses must be different.");
        foreach (StockTransferWarehouse w in new[] { source, target })
        {
            if (w.stateId <= 0 || w.stateName == "")
                throw new StockException("The state of the warehouse " + w.name + " is not set, so the transfer type cannot be determined. Update the warehouse first.");
        }
        if (source.stateId == target.stateId)
            throw new StockException("Interstock transfers are allowed only between warehouses in different states. " + source.name + " and " + target.name + " are both in " + source.stateName + ".");
        var c = new StockTransferContext { source = source, target = target, taxMethod = source.taxMethod, taxInclusive = source.taxInclusive };
        c.interState = true;
        c.transferType = c.interState ? "Inter-state" : "Intra-state";
        c.taxStructure = c.interState ? "IGST" : "No tax (0%)";
        try { c.today = BranchClock.FromBranchTimeZone(source.timeZone, source.branchId).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture); }
        catch (InvalidOperationException ex) { throw new StockException(ex.Message); }
        if (source.taxMethod == 2)
        {
            foreach (StockTransferWarehouse w in new[] { source, target })
            {
                if (w.regId == "")
                    c.warnings.Add("The warehouse " + w.name + " has no GST registration number.");
            }
        }
        c.ok = true;
        return c;
    }

    public static StockTransferContext LoadStockTransferContext(int sourceBranchId, int targetBranchId)
    {
        int staffId;
        string staffType;
        RequireInvoiceStaff(out staffId, out staffType);
        var db = new mySqlConnection();
        try { return BuildStockTransferContext(db, sourceBranchId, targetBranchId, staffId); }
        catch (StockException ex) { return new StockTransferContext { message = ex.Message }; }
        finally { Close(db); }
    }

    // Every reserved batch row of the source warehouse that can be transferred, across all open sales orders the staff member may see (only onlySmoId when it is > 0).
    static List<StockTransferRow> ReadStockTransferRows(mySqlConnection db, int staffId, string staffType, int sourceBranchId, int onlySmoId = 0)
    {
        var ps = new List<MySqlParameter> { new MySqlParameter("@s", sourceBranchId) };
        string scope = OrderScope(staffId, staffType, ps);
        if (onlySmoId > 0)
        {
            scope += " and smo.smo_id=@only";
            ps.Add(new MySqlParameter("@only", onlySmoId));
        }
        DataTable orders = db.SelectQuery("select smo.smo_id,smo.smo_invoice_no,smo.smo_delivery_status,DATE_FORMAT(smo.smo_date,'%d-%b-%Y %H:%i') as orderDate,tc.cust_name,tb.branch_name "
            + "from tbl_sales_master_order smo inner join tbl_customer tc on tc.cust_id=smo.cust_id left join tbl_branch tb on tb.branch_id=smo.branch_id "
            + "where smo.smo_id in (select sio.smo_id from tbl_sales_items_order sio inner join tbl_item_batchstock_reserve r on r.sio_id=sio.sio_id "
            + "inner join tbl_item_batch b on b.itbh_id=r.itbh_id where ifnull(nullif(r.branch_id,0),b.branch_id)=@s)" + scope + " order by smo.smo_id", ps.ToArray());

        var stock = new Dictionary<int, decimal>();
        foreach (DataRow r in db.SelectQuery("select itbs_id,itbs_stock from tbl_itembranch_stock where branch_id=@s", new MySqlParameter[] { new MySqlParameter("@s", sourceBranchId) }).Rows)
            stock[I(r["itbs_id"])] = D(r["itbs_stock"]);

        var rows = new List<StockTransferRow>();
        foreach (DataRow o in orders.Rows)
        {
            int status = I(o["smo_delivery_status"]);
            if (!IsOpenStatus(status))
                continue;
            int smoId = I(o["smo_id"]);
            string orderNo = "#" + smoId + (S(o["smo_invoice_no"]) != "" ? " (" + S(o["smo_invoice_no"]) + ")" : "");
            foreach (InterStockLine line in ReadTransferLines(db, smoId, sourceBranchId, true))
            {
                foreach (InterStockBatch b in line.batches)
                {
                    if (b.reserved <= 0)
                        continue;
                    decimal itemStock;
                    stock.TryGetValue(b.itbsId, out itemStock);
                    rows.Add(new StockTransferRow
                    {
                        smoId = smoId, orderNo = orderNo, orderDate = S(o["orderDate"]), customer = S(o["cust_name"]), orderWarehouse = S(o["branch_name"]), orderStatus = SalesOrderStatus.Name(status),
                        sioId = line.sioId, itmId = line.itmId, itbhId = b.itbhId, itbsId = b.itbsId, itemCode = line.code, itemName = line.name, uom = line.uom, batchNo = b.batchNo, dim = !string.IsNullOrEmpty(b.dim) ? b.dim : line.dim,
                        reserved = b.reserved, physical = b.physical, max = b.max, itemStock = itemStock,
                        price = b.cost, orgPrice = line.orgPrice, discountRate = line.discountRate, taxPercent = line.taxPercent, cessPercent = line.cessPercent
                    });
                }
            }
        }
        return rows;
    }

    public static StockTransferRowsResult LoadStockTransferRows(int sourceBranchId, int smoId = 0)
    {
        var result = new StockTransferRowsResult();
        int staffId;
        string staffType;
        RequireInvoiceStaff(out staffId, out staffType);
        var db = new mySqlConnection();
        try
        {
            if (sourceBranchId <= 0)
                throw new StockException("Select the source warehouse.");
            StockTransferWarehouse source = LoadStockTransferWarehouse(db, sourceBranchId, staffId, true);
            result.taxMethod = source.taxMethod;
            result.taxInclusive = source.taxInclusive;
            result.rows = ReadStockTransferRows(db, staffId, staffType, source.branchId, smoId);
            result.ok = true;
            if (result.rows.Count == 0)
                result.message = smoId > 0 ? "No stock is reserved for sales order #" + smoId + " in " + source.name + "."
                    : "No stock is reserved for open sales orders in " + source.name + ".";
        }
        catch (StockException ex) { result.message = ex.Message; }
        finally { Close(db); }
        return result;
    }

    static void ValidateStockTransferRequest(StockTransferRequest rq, bool needSession)
    {
        if (rq == null)
            throw new StockException("Invalid transfer request.");
        if (rq.sourceBranchId <= 0)
            throw new StockException("Select the source warehouse.");
        if (rq.targetBranchId <= 0)
            throw new StockException("Select the target warehouse.");
        if (rq.sourceBranchId == rq.targetBranchId)
            throw new StockException("The source and target warehouses must be different.");
        DateTime date;
        if (string.IsNullOrWhiteSpace(rq.transferDate) || !DateTime.TryParseExact(rq.transferDate, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out date))
            throw new StockException("Select a valid transfer date.");
        if (needSession)
        {
            decimal token;
            if (string.IsNullOrWhiteSpace(rq.sessionId) || rq.sessionId.Length < 10 || rq.sessionId.Length > 20
                || !rq.sessionId.All(c => c >= '0' && c <= '9') || !decimal.TryParse(rq.sessionId, NumberStyles.None, CultureInfo.InvariantCulture, out token))
                throw new StockException("The transfer session is invalid. Please reload the page.");
        }
        if (rq.lines == null || rq.lines.Count == 0)
            throw new StockException("Select at least one item to transfer.");
        if (rq.lines.Any(x => x == null || x.smoId <= 0 || x.sioId <= 0 || x.itbhId <= 0))
            throw new StockException("Invalid item selected.");
        if (rq.smoId > 0 && rq.lines.Any(x => x.smoId != rq.smoId))
            throw new StockException("Only the items reserved for sales order #" + rq.smoId + " can be transferred here.");
        if (rq.lines.Select(x => x.sioId + ":" + x.itbhId).Distinct().Count() != rq.lines.Count)
            throw new StockException("The same batch reservation is selected more than once.");
        if (rq.lines.Any(x => x.qty <= 0 || x.qty > 999999999m || Math.Round(x.qty, 3) != x.qty))
            throw new StockException("The transfer quantity must be greater than zero and have no more than three decimal places.");
        if (rq.lines.Any(x => x.price.HasValue && (x.price.Value < 0m || x.price.Value > 999999999m || Math.Round(x.price.Value, 2) != x.price.Value)))
            throw new StockException("The unit price must be zero or more and have no more than two decimal places.");
    }

    // Re-reads the eligible rows of the source warehouse and matches every requested line against them, so a stale or tampered selection is rejected.
    static StockTransferReview PrepareStockTransfer(mySqlConnection db, StockTransferRequest rq, int staffId, string staffType, bool needSession)
    {
        ValidateStockTransferRequest(rq, needSession);
        StockTransferContext context = BuildStockTransferContext(db, rq.sourceBranchId, rq.targetBranchId, staffId);
        List<StockTransferRow> available = ReadStockTransferRows(db, staffId, staffType, rq.sourceBranchId, rq.smoId);

        var review = new StockTransferReview { context = context, transferDate = rq.transferDate };
        // yyyy-MM-dd strings compare in date order.
        if (string.CompareOrdinal(rq.transferDate, context.today) > 0)
            throw new StockException("The transfer date cannot be later than today (" + context.today + ").");
        foreach (StockTransferRequestLine q in rq.lines)
        {
            StockTransferRow row = available.FirstOrDefault(x => x.sioId == q.sioId && x.itbhId == q.itbhId);
            if (row == null || row.smoId != q.smoId)
                throw new StockException("A selected batch is no longer reserved for its sales order in the source warehouse. Reload the items and select again.");
            string what = row.itemName + " (batch " + row.batchNo + ", order " + row.orderNo + ")";
            if (row.max <= 0)
                throw new StockException(what + ": no batch or warehouse stock is available to transfer.");
            if (q.qty > row.max)
                throw new StockException(what + ": transfer no more than " + Fmt(row.max) + " " + row.uom + ", the available quantity.");
            review.lines.Add(new StockTransferReviewLine
            {
                smoId = row.smoId, sioId = row.sioId, itmId = row.itmId, itbhId = row.itbhId, itbsId = row.itbsId,
                orderNo = row.orderNo, orderDate = row.orderDate, customer = row.customer, orderWarehouse = row.orderWarehouse, orderStatus = row.orderStatus,
                itemCode = row.itemCode, itemName = row.itemName, uom = row.uom, batchNo = row.batchNo, dim = row.dim,
                reserved = row.reserved, physical = row.physical, max = row.max, itemStock = row.itemStock,
                price = row.price, orgPrice = row.orgPrice, discountRate = row.discountRate, taxPercent = row.taxPercent, cessPercent = row.cessPercent,
                qty = q.qty, unitPrice = q.price.HasValue ? Math.Round(q.price.Value, 2, MidpointRounding.AwayFromZero) : row.price
            });
        }

        // Several sales orders can reserve the same batch, so the combined quantity must fit the batch and the item stock of the warehouse.
        foreach (var g in review.lines.GroupBy(x => x.itbhId))
        {
            StockTransferReviewLine f = g.First();
            if (g.Sum(x => x.qty) > f.physical + 0.0005m)
                throw new StockException(f.itemName + " (batch " + f.batchNo + "): the selected quantity exceeds the " + Fmt(f.physical) + " " + f.uom + " available in the batch.");
        }
        foreach (var g in review.lines.GroupBy(x => x.itbsId))
        {
            StockTransferReviewLine f = g.First();
            if (g.Sum(x => x.qty) > f.itemStock + 0.0005m)
                throw new StockException(f.itemName + ": the selected quantity exceeds the " + Fmt(f.itemStock) + " " + f.uom + " in stock in the source warehouse.");
        }
        review.ok = true;
        return review;
    }

    // Validates the selection and returns the lines the invoice is built from. Nothing is saved.
    public static StockTransferReview ReviewStockTransfer(StockTransferRequest rq)
    {
        int staffId;
        string staffType;
        RequireInvoiceStaff(out staffId, out staffType);
        var db = new mySqlConnection();
        try { return PrepareStockTransfer(db, rq, staffId, staffType, false); }
        catch (StockException ex) { return new StockTransferReview { message = ex.Message }; }
        finally { Close(db); }
    }

    // Validates the selection again and hands the validated draft to StockTransferSaveGateway, the only place that will persist a transfer.
    public static StockTransferSaveResult SaveStockTransfer(StockTransferRequest rq)
    {
        int staffId;
        string staffType;
        RequireInvoiceStaff(out staffId, out staffType);
        var db = new mySqlConnection();
        try
        {
            StockTransferReview review = PrepareStockTransfer(db, rq, staffId, staffType, true);
            var draft = new StockTransferDraft
            {
                sessionId = rq.sessionId, staffId = staffId, transferDate = DateTime.ParseExact(rq.transferDate, "yyyy-MM-dd", CultureInfo.InvariantCulture), context = review.context, lines = review.lines
            };
            return StockTransferSaveGateway.Save(draft);
        }
        catch (StockException ex) { return new StockTransferSaveResult { message = ex.Message }; }
        finally { Close(db); }
    }
}
