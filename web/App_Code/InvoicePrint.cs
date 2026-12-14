using System;
using System.Data;

// Shared rules of the printed sales invoice (gstBillreceipt, normalBillreceipt, billreceipt, wifiBillPrint, printwaybilling).
// An ordinary invoice prints the item's Print Name (tbl_item_master.itsv_printing_name) as the item name; an inter-stock
// transfer invoice keeps the item name stored on the invoice and is headed "Stock Transfer Invoice".
public static class InvoicePrint
{
    public const string TransferTitle = "Stock Transfer Invoice";

    // Added to the select list of the order query, which must read tbl_sales_master as sm.
    public const string OrderTransferColumn = ",ifnull(sm.sm_is_inter_stock_transfer_invoice,0) as is_transfer";

    // Joined to the item query, which must read tbl_itembranch_stock as tis.
    public const string ItemMasterJoin = " left join tbl_item_master pim on pim.itm_id=tis.itm_id";

    public static bool IsTransfer(DataTable order)
    {
        return order.Rows.Count > 0 && order.Rows[0]["is_transfer"] != DBNull.Value && Convert.ToInt32(order.Rows[0]["is_transfer"]) == 1;
    }

    // Select expression for the item name column of the item query (tsi = tbl_sales_items, pim = ItemMasterJoin).
    public static string ItemNameColumn(bool transfer)
    {
        return (transfer ? "tsi.itm_name" : "ifnull(nullif(trim(pim.itsv_printing_name),''),tsi.itm_name)") + " as itm_name";
    }
}
