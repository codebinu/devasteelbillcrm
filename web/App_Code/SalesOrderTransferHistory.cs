using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;

// Interstock transfers of one sales order, for the Inter Stock Transfer tab of view_sales_order.aspx and for the New Transfer page opened from it.
//  - A transfer made by New Transfer (new_stock_transfer.aspx) belongs to the order through its lines: tbl_stock_transfer_items.smo_id, or the order of its
//    sales order line (sio_id) when smo_id is 0. One transfer can carry the lines of several orders; only the lines of this order are listed here.
//  - The transfer status follows the documents created from it (tbl_stock_transfer_header.sm_id / pm_id): Transferred = stock moved only, Invoiced = invoice
//    created, Completed = purchase entry created (which reserves the stock for the order in the target warehouse).
//  - Nothing in this file writes to the database.
public class OrderTransferLine
{
    public string code, name, batchNo, uom, dim;
    public decimal qty;
}

public class OrderTransfer
{
    public int stId, invoiceId, purchaseId;
    public string date, source, target, user, status, statusText, statusCss;
    public decimal totalQty;
    public List<OrderTransferLine> lines = new List<OrderTransferLine>();
}

public class OrderTransferPage
{
    public bool ok;
    public string message;
    public int total, page, pages, pageSize;
    public List<OrderTransfer> rows = new List<OrderTransfer>();
}

// The sales order a New Transfer is opened for (new_stock_transfer.aspx?smoId=).
public class StockTransferOrder
{
    public bool ok;
    public string message;
    public int smoId;
    public string orderNo, orderDate, customer, status, warehouse;
    // Warehouses of the staff member that hold stock reserved for the order.
    public List<int> sourceBranchIds = new List<int>();
}

public static partial class SalesOrderStock
{
    public const int OrderTransferPageSize = 10;

    // The lines of a transfer that belong to the order @o (items saved without smo_id fall back to the order of their sales order line).
    const string TransferItemsFrom = "from tbl_stock_transfer_items si left join tbl_sales_items_order sio on sio.sio_id=si.sio_id";
    const string TransferLineOfOrder = " where ifnull(nullif(si.smo_id,0),sio.smo_id)=@o";

    static OrderTransfer ToOrderTransfer(DataRow r)
    {
        int smId = I(r["sm_id"]), pmId = I(r["pm_id"]);
        var t = new OrderTransfer
        {
            stId = I(r["st_id"]), date = S(r["d"]), source = S(r["src"]) != "" ? S(r["src"]) : "Central Warehouse", target = S(r["dst"]) != "" ? S(r["dst"]) : "Central Warehouse",
            user = S(r["user_name"]).Trim(), invoiceId = smId, purchaseId = pmId
        };
        if (pmId > 0) { t.status = "completed"; t.statusText = "Completed"; t.statusCss = "label label-success"; }
        else if (smId > 0) { t.status = "invoiced"; t.statusText = "Invoiced"; t.statusCss = "label label-info"; }
        else { t.status = "transferred"; t.statusText = "Transferred"; t.statusCss = "label label-primary"; }
        return t;
    }

    static void RequireVisibleOrder(mySqlConnection db, int smoId, int staffId, string staffType)
    {
        var ps = new List<MySqlParameter> { new MySqlParameter("@id", smoId) };
        string scope = OrderScope(staffId, staffType, ps);
        if (db.SelectQuery("select smo.smo_id from tbl_sales_master_order smo where smo.smo_id=@id" + scope, ps.ToArray()).Rows.Count == 0)
            throw new StockException("Sales order not found.");
    }

    // One page of the transfers of the order, newest first, each with the order's lines.
    public static OrderTransferPage LoadOrderStockTransfers(int smoId, int page)
    {
        var result = new OrderTransferPage { pageSize = OrderTransferPageSize };
        int staffId;
        string staffType;
        RequireInvoiceStaff(out staffId, out staffType);
        var db = new mySqlConnection();
        try
        {
            RequireVisibleOrder(db, smoId, staffId, staffType);
            var o = new MySqlParameter[] { new MySqlParameter("@o", smoId) };
            string inOrder = "h.st_id in (select si.st_id " + TransferItemsFrom + TransferLineOfOrder + ")";
            result.total = I(db.SelectScalar("select count(*) from tbl_stock_transfer_header h where " + inOrder, o));
            result.pages = Math.Max(1, (result.total + OrderTransferPageSize - 1) / OrderTransferPageSize);
            result.page = Math.Min(Math.Max(1, page), result.pages);
            if (result.total > 0)
            {
                DataTable dt = db.SelectQuery("select h.st_id,date_format(h.st_date,'%d-%b-%Y %H:%i') as d,fb.branch_name as src,tb.branch_name as dst,"
                    + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.user_id) as user_name," + StockTransferList.DocCols()
                    + " from tbl_stock_transfer_header h left join tbl_branch fb on fb.branch_id=h.st_from_branch_id left join tbl_branch tb on tb.branch_id=h.st_to_branch_id "
                    + "where " + inOrder + " order by h.st_date desc,h.st_id desc limit " + ((result.page - 1) * OrderTransferPageSize) + "," + OrderTransferPageSize, o);
                var byId = new Dictionary<int, OrderTransfer>();
                foreach (DataRow r in dt.Rows)
                {
                    OrderTransfer t = ToOrderTransfer(r);
                    byId[t.stId] = t;
                    result.rows.Add(t);
                }
                // The ids come from the database as integers.
                string ids = string.Join(",", byId.Keys.Select(x => x.ToString(CultureInfo.InvariantCulture)));
                foreach (DataRow r in db.SelectQuery("select si.st_id,im.itm_code,im.itm_name," + BatchLabel.Sql("bt") +                 " as itbh_no," + ItemDimension.Batch("bt", "bdu") + " as dim,si.sti_quantity,u.tum_name " + TransferItemsFrom
                                    + " left join tbl_item_master im on im.itm_id=si.itm_id left join tbl_item_batch bt on bt.itbh_id=si.itbh_id " + ItemDimension.BatchJoin("bt", "bdu")
                    + "left join tbl_item_uom u on u.tum_id=coalesce(nullif(bt.tum_id,0),im.itsv_uom_purchase)" + TransferLineOfOrder
                    + " and si.st_id in (" + ids + ") order by si.st_id,si.sti_id", o).Rows)
                {
                    OrderTransfer t = byId[I(r["st_id"])];
                    var l = new OrderTransferLine { code = S(r["itm_code"]), name = S(r["itm_name"]), batchNo = S(r["itbh_no"]), dim = S(r["dim"]), uom = S(r["tum_name"]), qty = D(r["sti_quantity"]) };
                    t.lines.Add(l);
                    t.totalQty += l.qty;
                }
            }
            result.ok = true;
        }
        catch (StockException ex) { result.message = ex.Message; }
        finally { Close(db); }
        return result;
    }

    // Counts of the order's New Transfer transfers for the overview: total and completed (purchase entry created).
    public static void CountOrderStockTransfers(mySqlConnection db, int smoId, out int total, out int completed)
    {
        total = 0;
        completed = 0;
        var o = new MySqlParameter[] { new MySqlParameter("@o", smoId) };
        DataTable dt = db.SelectQuery("select count(*) as c,ifnull(sum(x.pm_id>0),0) as done from (select h.st_id," + StockTransferList.DocCols()
            + " from tbl_stock_transfer_header h where h.st_id in (select si.st_id " + TransferItemsFrom + TransferLineOfOrder + ")) x", o);
        if (dt != null && dt.Rows.Count > 0)
        {
            total = I(dt.Rows[0]["c"]);
            completed = I(dt.Rows[0]["done"]);
        }
    }

    // The order a New Transfer is made for: it must be visible to the staff member, open for stock movement, and hold stock reserved in one of their warehouses.
    public static StockTransferOrder LoadStockTransferOrder(int smoId)
    {
        var result = new StockTransferOrder { smoId = smoId };
        int staffId;
        string staffType;
        RequireInvoiceStaff(out staffId, out staffType);
        var db = new mySqlConnection();
        try
        {
            var ps = new List<MySqlParameter> { new MySqlParameter("@id", smoId) };
            string scope = OrderScope(staffId, staffType, ps);
            DataTable dt = db.SelectQuery("select smo.smo_id,smo.smo_invoice_no,smo.smo_delivery_status,DATE_FORMAT(smo.smo_date,'%d-%b-%Y %H:%i') as orderDate,tc.cust_name,tb.branch_name "
                + "from tbl_sales_master_order smo inner join tbl_customer tc on tc.cust_id=smo.cust_id left join tbl_branch tb on tb.branch_id=smo.branch_id "
                + "where smo.smo_id=@id" + scope, ps.ToArray());
            if (dt.Rows.Count == 0)
                throw new StockException("Sales order not found.");
            DataRow r = dt.Rows[0];
            int status = I(r["smo_delivery_status"]);
            if (!IsOpenStatus(status))
                throw new StockException("Stock can be transferred only for an Approved, Processed or Partially Delivered sales order.");
            result.orderNo = "#" + smoId + (S(r["smo_invoice_no"]) != "" ? " (" + S(r["smo_invoice_no"]) + ")" : "");
            result.orderDate = S(r["orderDate"]);
            result.customer = S(r["cust_name"]);
            result.status = SalesOrderStatus.Name(status);
            result.warehouse = S(r["branch_name"]);
            foreach (DataRow w in db.SelectQuery("select distinct ifnull(nullif(r.branch_id,0),b.branch_id) as wh from tbl_sales_items_order sio "
                + "inner join tbl_item_batchstock_reserve r on r.sio_id=sio.sio_id inner join tbl_item_batch b on b.itbh_id=r.itbh_id where sio.smo_id=@o "
                + "and ifnull(nullif(r.branch_id,0),b.branch_id) in (select branch_id from tbl_user_branches where user_id=@u)",
                new MySqlParameter[] { new MySqlParameter("@o", smoId), new MySqlParameter("@u", staffId) }).Rows)
                result.sourceBranchIds.Add(I(w["wh"]));
            if (result.sourceBranchIds.Count == 0)
                throw new StockException("No stock is reserved for sales order " + result.orderNo + " in your warehouses, so there is nothing to transfer.");
            result.ok = true;
        }
        catch (StockException ex) { result.message = ex.Message; }
        finally { Close(db); }
        return result;
    }
}
