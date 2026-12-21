using System;
using System.Web;

// Markup for the item size (ItemDimension text) shown under or after an item name in the sales order, invoice and reservation screens.
public static class SalesItemDim
{
    // Invoice line (tbl_sales_items alias si): the size of the order line it was invoiced from (si.sio_id), else of its batch (si.itbh_id).
    // Add InvoiceLineJoin(si, p) to the FROM clause (p = a unique alias prefix), then select InvoiceLine(p).
    public static string InvoiceLineJoin(string si, string p)
    {
        return " left join tbl_sales_items_order " + p + "o on " + p + "o.sio_id=" + si + ".sio_id " + ItemDimension.OrderLineJoin(p + "o", p + "ou")
            + " left join tbl_item_batch " + p + "b on " + p + "b.itbh_id=" + si + ".itbh_id " + ItemDimension.BatchJoin(p + "b", p + "bu");
    }

    public static string InvoiceLine(string p)
    {
        return "coalesce(" + ItemDimension.OrderLine(p + "o", p + "ou") + "," + ItemDimension.Batch(p + "b", p + "bu") + ")";
    }

    // Small muted line under the item name; empty when there is no size.
    public static string Html(object dim)
    {
        string s = dim == null || dim == DBNull.Value ? "" : Convert.ToString(dim).Trim();
        return s == "" ? "" : "<br /><small class=\"text-muted item-dim\">" + HttpUtility.HtmlEncode(s) + "</small>";
    }

    // Same, without the line break, for use after the name in a line of text.
    public static string Inline(object dim)
    {
        string s = dim == null || dim == DBNull.Value ? "" : Convert.ToString(dim).Trim();
        return s == "" ? "" : " <small class=\"text-muted item-dim\">" + HttpUtility.HtmlEncode(s) + "</small>";
    }
}
