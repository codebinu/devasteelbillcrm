<%@ Page Language="C#" AutoEventWireup="true" CodeFile="print_sales_order.aspx.cs" Inherits="web_sales_print_sales_order" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title><%= Order != null ? Enc(DocTitle) + " #" + Enc(Order["smo_id"]) : "Sales Order" %></title>
    <style>
        * { box-sizing: border-box; }
        body { margin: 0; background: #eef0f3; font-family: Arial, Helvetica, sans-serif; font-size: 13px; color: #111; }
        .toolbar { max-width: 210mm; margin: 12px auto 0; display: flex; gap: 8px; }
        .toolbar a, .toolbar button { padding: 7px 16px; border: 1px solid #1e7e34; background: #28a745; color: #fff; border-radius: 3px; font-size: 13px; cursor: pointer; text-decoration: none; }
        .toolbar a.secondary { background: #fff; color: #333; border-color: #bbb; }
        .sheet { width: 210mm; min-height: 270mm; margin: 12px auto 24px; background: #fff; padding: 12mm 12mm 10mm; border: 1px solid #d5d9de; }
        .company { text-align: center; margin-bottom: 6px; }
        .company .nm { font-size: 18px; font-weight: bold; }
        .doc-title { text-align: center; font-size: 22px; font-weight: bold; letter-spacing: 2px; text-transform: uppercase; margin: 8px 0 14px; }
        .meta { width: 100%; border-collapse: collapse; margin-bottom: 12px; }
        .meta td { border: 1px solid #333; padding: 5px 8px; width: 25%; }
        .meta td b { display: block; font-size: 10px; text-transform: uppercase; color: #555; font-weight: normal; }
        .parties { display: flex; gap: 12px; margin-bottom: 14px; }
        .party { flex: 1; border: 1px solid #333; padding: 8px 10px; min-height: 80px; }
        .party h4 { margin: 0 0 4px; font-size: 11px; text-transform: uppercase; color: #555; font-weight: normal; }
        .party .nm { font-size: 14px; font-weight: bold; margin-bottom: 3px; }
        table.items { width: 100%; border-collapse: collapse; }
        table.items th, table.items td { border: 1px solid #333; padding: 6px 8px; vertical-align: top; }
        table.items th { background: #f0f0f0; text-align: left; font-size: 12px; }
        table.items .num { text-align: right; white-space: nowrap; }
        table.items .code { display: block; font-size: 11px; color: #555; }
        table.items tr { page-break-inside: avoid; }
        table.totals { margin: 10px 0 0 auto; border-collapse: collapse; min-width: 260px; }
        table.totals td { padding: 3px 8px; }
        table.totals td:last-child { text-align: right; }
        table.totals tr.grand td { border-top: 1px solid #333; font-weight: bold; font-size: 14px; }
        .sign { display: flex; gap: 12px; margin-top: 60px; }
        .sign div { flex: 1; border-top: 1px solid #333; padding-top: 4px; text-align: center; font-size: 12px; }
        .err { max-width: 210mm; margin: 40px auto; padding: 20px; background: #fff; border: 1px solid #d9534f; color: #b52b27; text-align: center; }
        @media print {
            body { background: #fff; }
            .toolbar { display: none; }
            .sheet { margin: 0; border: 0; width: auto; min-height: 0; padding: 0; }
            @page { size: A4; margin: 12mm; }
        }
    </style>
</head>
<body>
    <% if (ErrorMessage != "" || Order == null) { %>
    <div class="err"><%= Enc(ErrorMessage) %><br /><br /><a href="sales_order_list.aspx">Back to Sales Orders</a></div>
    <% } else { %>
    <div class="toolbar">
        <button type="button" onclick="window.print();">Print <%= Enc(DocTitle) %></button>
        <a class="secondary" href="view_sales_order.aspx?smoId=<%= Enc(Order["smo_id"]) %>">Back to order</a>
    </div>
    <div class="sheet">
        <% if (Branch != null) { %>
        <div class="company">
            <div class="nm"><%= Enc(Branch["branch_name"]) %></div>
            <div><%= BranchHtml(Branch["branch_address"]) %></div>
            <% if (Enc(Branch["branch_reg_id"]).Trim() != "") { %><div>GST Reg. No: <%= Enc(Branch["branch_reg_id"]) %></div><% } %>
            <% if (Enc(Branch["branch_email"]).Trim() != "") { %><div>Email: <%= Enc(Branch["branch_email"]) %></div><% } %>
        </div>
        <% } %>
        <h1 class="doc-title"><%= Enc(DocTitle) %></h1>

        <table class="meta">
            <tr>
                <td><b><%= Enc(DocTitle) %> No.</b>#<%= Enc(Order["smo_id"]) %><% if (Enc(Order["smo_invoice_no"]).Trim() != "") { %> (<%= Enc(Order["smo_invoice_no"]) %>)<% } %></td>
                <td><b>Date</b><%= Enc(Order["orderDate"]) %></td>
                <td><b>Prepared by</b><%= Enc(Order["seller_name"]).Trim() != "" ? Enc(Order["seller_name"]) : "-" %></td>
                <td><b>Customer GST No.</b><%= Enc(Order["cust_tax_reg_id"]).Trim() != "" ? Enc(Order["cust_tax_reg_id"]) : "-" %></td>
            </tr>
        </table>

        <div class="parties">
            <div class="party">
                <h4>Customer</h4>
                <div class="nm"><%= Enc(Order["cust_name"]) %></div>
                <% if (Enc(Order["cust_address"]).Trim() != "") { %><div><%= EncLines(Order["cust_address"]) %></div><% } %>
                <% if (Enc(Order["cust_city"]).Trim() != "") { %><div><%= Enc(Order["cust_city"]) %></div><% } %>
                <% if (Enc(Order["cust_phone"]).Trim() != "") { %><div>Phone: <%= Enc(Order["cust_phone"]) %></div><% } %>
                <% if (Enc(Order["cust_email"]).Trim() != "") { %><div>Email: <%= Enc(Order["cust_email"]) %></div><% } %>
            </div>
            <% if (ShipText != "") { %>
            <div class="party">
                <h4>Shipping Address</h4>
                <div><%= EncLines(ShipText) %></div>
            </div>
            <% } %>
        </div>

        <table class="items">
            <thead>
                <tr>
                    <th style="width: 32px;">#</th>
                    <th>Item</th>
                    <th class="num">Qty</th>
                    <th class="num">Unit Price</th>
                    <th class="num">Discount</th>
                    <th class="num">Tax / GST</th>
                    <th class="num">Amount</th>
                </tr>
            </thead>
            <tbody>
                <% int n = 0; foreach (System.Data.DataRow l in Items.Rows) { n++; %>
                <tr>
                    <td><%= n %></td>
                    <td><%= Enc(l["print_item"]) %><% if (Enc(l["itm_code"]) != "") { %><span class="code"><%= Enc(l["itm_code"]) %></span><% } %></td>
                    <td class="num"><%= Qty(l["sio_finalqty"]) %> <%= Enc(l["uom"]) %></td>
                    <td class="num"><%= Enc(l["price_text"]) %><% if (Enc(l["price_note"]) != "") { %><span class="code"><%= Enc(l["price_note"]) %></span><% } %></td>
                    <td class="num"><%= Money(l["sio_discount_amount"]) %> (<%= Pct(l["sio_discount_rate"]) %>%)</td>
                    <td class="num"><%= Money(l["sio_tax_amount"]) %> (<%= Pct(l["sio_item_tax"]) %>%)</td>
                    <td class="num"><b><%= Money(l["sio_net_amount"]) %></b></td>
                </tr>
                <% } %>
                <% if (Items.Rows.Count == 0) { %>
                <tr><td colspan="7" style="text-align: center">No items found for this sales order.</td></tr>
                <% } %>
            </tbody>
        </table>

        <table class="totals">
            <tr><td>Total</td><td><%= Money(Order["smo_total"]) %></td></tr>
            <tr><td>Discount</td><td><%= Money(Order["smo_discount_amount"]) %></td></tr>
            <tr><td>Taxable Value</td><td><%= Money(Order["smo_tax_excluded_amt"]) %></td></tr>
            <tr><td>Tax</td><td><%= Money(Order["smo_tax_amount"]) %></td></tr>
            <% if (Dec(Order["smo_roundoff"]) != 0) { %><tr><td>Round Off</td><td><%= Money(Order["smo_roundoff"]) %></td></tr><% } %>
            <tr class="grand"><td>Grand Total</td><td><%= Money(Order["smo_netamount"]) %></td></tr>
        </table>

        <div class="sign">
            <div>Prepared by</div>
            <div>Authorised signatory</div>
            <% if (DocTitle == "Quotation") { %><div>Customer's acceptance</div><% } else { %><div>Customer's signature</div><% } %>
        </div>
    </div>
    <% } %>
</body>
</html>
