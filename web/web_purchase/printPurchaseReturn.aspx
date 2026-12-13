<%@ Page Language="C#" AutoEventWireup="true" CodeFile="printPurchaseReturn.aspx.cs" Inherits="web_purchase_printPurchaseReturn" %>
<%@ Import Namespace="System.Linq" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title><%= Doc != null ? "Purchase Return " + Doc.number : "Purchase Return" %></title>
    <style>
        * { box-sizing: border-box; }
        body { margin: 0; background: #eef0f3; font-family: Arial, Helvetica, sans-serif; font-size: 13px; color: #111; }
        .toolbar { max-width: 210mm; margin: 12px auto 0; display: flex; gap: 8px; }
        .toolbar a, .toolbar button { padding: 7px 16px; border: 1px solid #1e7e34; background: #28a745; color: #fff; border-radius: 3px; font-size: 13px; cursor: pointer; text-decoration: none; }
        .toolbar a.secondary { background: #fff; color: #333; border-color: #bbb; }
        .sheet { position: relative; width: 210mm; min-height: 270mm; margin: 12px auto 24px; background: #fff; padding: 12mm 12mm 10mm; border: 1px solid #d5d9de; }
        .doc-title { text-align: center; font-size: 24px; font-weight: bold; letter-spacing: 2px; text-transform: uppercase; margin: 0 0 4px; }
        .doc-sub { text-align: center; color: #555; margin-bottom: 14px; font-size: 12px; }
        .meta { width: 100%; border-collapse: collapse; margin-bottom: 12px; }
        .meta td { border: 1px solid #333; padding: 5px 8px; width: 25%; }
        .meta td b { display: block; font-size: 10px; text-transform: uppercase; color: #555; font-weight: normal; }
        .parties { display: flex; gap: 12px; margin-bottom: 14px; }
        .party { flex: 1; border: 1px solid #333; padding: 8px 10px; min-height: 90px; }
        .party h4 { margin: 0 0 4px; font-size: 11px; text-transform: uppercase; color: #555; font-weight: normal; }
        .party .nm { font-size: 14px; font-weight: bold; margin-bottom: 3px; }
        table.items { width: 100%; border-collapse: collapse; }
        table.items th, table.items td { border: 1px solid #333; padding: 5px 6px; vertical-align: top; }
        table.items th { background: #f0f0f0; text-align: left; font-size: 11px; }
        table.items .num { text-align: right; white-space: nowrap; }
        table.items .code { display: block; font-size: 11px; color: #555; }
        table.items tfoot td { font-weight: bold; background: #fafafa; }
        .totals { width: 70mm; margin: 12px 0 0 auto; border-collapse: collapse; }
        .totals td { border: 1px solid #333; padding: 5px 8px; }
        .totals td.num { text-align: right; white-space: nowrap; }
        .totals tr.grand td { font-weight: bold; font-size: 14px; background: #f0f0f0; }
        .note { margin: 12px 0; font-size: 12px; color: #333; }
        .sign { display: flex; gap: 12px; margin-top: 60px; }
        .sign div { flex: 1; border-top: 1px solid #333; padding-top: 4px; text-align: center; font-size: 12px; }
        .stamp { position: absolute; top: 90mm; left: 50%; transform: translateX(-50%) rotate(-20deg); font-size: 70px; font-weight: bold; letter-spacing: 6px; color: rgba(200, 0, 0, .18); border: 6px solid rgba(200, 0, 0, .18); padding: 0 24px; pointer-events: none; }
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
    <% if (ErrorMessage != "") { %>
    <div class="err"><%= Enc(ErrorMessage) %><br /><br /><a href="list_purchasereturns.aspx">Back to Purchase Returns</a></div>
    <% } else { %>
    <div class="toolbar">
        <button type="button" onclick="window.print();">Print Purchase Return</button>
        <a class="secondary" href="manage_purchasereturns.aspx?returnId=<%= Enc(Request.QueryString["id"]) %>">Back to the return</a>
        <a class="secondary" href="list_purchasereturns.aspx">Purchase returns</a>
    </div>
    <div class="sheet">
        <% if (Doc.cancelled) { %><div class="stamp">CANCELLED</div><% } %>
        <h1 class="doc-title">Purchase Return</h1>
        <div class="doc-sub">Debit note: goods returned to the vendor</div>

        <table class="meta">
            <tr>
                <td><b>Return No.</b><%= Enc(Doc.number) %></td>
                <td><b>Return Date</b><%= Enc(Doc.date) %></td>
                <td><b>Against Purchase</b><%= Doc.purchaseInvoice != "" ? Enc(Doc.purchaseInvoice) : "-" %></td>
                <td><b>Purchase Date</b><%= Doc.purchaseDate != "" ? Enc(Doc.purchaseDate) : "-" %></td>
            </tr>
            <tr>
                <td><b>Status</b><%= Enc(Doc.status) %></td>
                <td colspan="3"><b>Note</b><%= Doc.note != "" ? Enc(Doc.note) : "-" %></td>
            </tr>
        </table>

        <div class="parties">
            <div class="party">
                <h4>Returned By</h4>
                <div class="nm"><%= Enc(Doc.from.name) %></div>
                <%= EncLines(Doc.from.address) %>
                <% if (Doc.from.state != "") { %><div>State: <%= Enc(Doc.from.state) %></div><% } %>
                <% if (Doc.from.regId != "") { %><div>GST / Reg. No: <%= Enc(Doc.from.regId) %></div><% } %>
                <% if (Doc.from.phone != "" || Doc.from.email != "") { %><div><%= Enc((Doc.from.phone + " " + Doc.from.email).Trim()) %></div><% } %>
            </div>
            <div class="party">
                <h4>Returned To (Vendor)</h4>
                <div class="nm"><%= Enc(Doc.vendor.name) %></div>
                <%= EncLines(Doc.vendor.address) %>
                <% string place = string.Join(", ", new[] { Doc.vendor.city, Doc.vendor.state, Doc.vendor.country }.Where(x => !string.IsNullOrWhiteSpace(x))); %>
                <% if (place != "") { %><div><%= Enc(place) %></div><% } %>
                <% if (Doc.vendor.regId != "") { %><div>GST / Reg. No: <%= Enc(Doc.vendor.regId) %></div><% } %>
                <% if (Doc.vendor.pan != "") { %><div>PAN: <%= Enc(Doc.vendor.pan) %></div><% } %>
                <% if (Doc.vendor.phone != "" || Doc.vendor.email != "") { %><div><%= Enc((Doc.vendor.phone + " " + Doc.vendor.email).Trim()) %></div><% } %>
            </div>
        </div>

        <table class="items">
            <thead>
                <tr>
                    <th style="width: 28px;">#</th>
                    <th>Item</th>
                    <th>Batch</th>
                    <th>Reason</th>
                    <th class="num">Qty</th>
                    <th class="num">Rate</th>
                    <th class="num">Discount</th>
                    <th class="num">Taxable</th>
                    <th class="num">Tax</th>
                    <th class="num">Amount</th>
                </tr>
            </thead>
            <tbody>
                <% int n = 0; foreach (PrPrintLine l in Doc.lines) { n++; %>
                <tr>
                    <td><%= n %></td>
                    <td><%= Enc(l.item) %><% if (l.code != "") { %><span class="code"><%= Enc(l.code) %></span><% } %></td>
                    <td><%= Enc(l.batch) %></td>
                    <td><%= Enc(l.reason) %></td>
                    <td class="num"><%= Qty(l.qty) %> <%= Enc(l.uom) %></td>
                    <td class="num"><%= Money(l.price) %></td>
                    <td class="num"><%= Money(l.discountAmount) %></td>
                    <td class="num"><%= Money(l.taxable) %></td>
                    <td class="num"><%= Money(l.taxAmount) %><span class="code"><%= Enc(Rate(l)) %></span></td>
                    <td class="num"><%= Money(l.total) %></td>
                </tr>
                <% } %>
            </tbody>
            <tfoot>
                <tr>
                    <td colspan="4">Total</td>
                    <td class="num"><%= Qty(Doc.totalQty) %></td>
                    <td></td>
                    <td class="num"><%= Money(Doc.totalDiscount) %></td>
                    <td class="num"><%= Money(Doc.totalTaxable) %></td>
                    <td class="num"><%= Money(Doc.totalTax) %></td>
                    <td class="num"><%= Money(Doc.total) %></td>
                </tr>
            </tfoot>
        </table>

        <table class="totals">
            <tr><td>Taxable value</td><td class="num"><%= Money(Doc.totalTaxable) %></td></tr>
            <tr><td>Tax</td><td class="num"><%= Money(Doc.totalTax) %></td></tr>
            <tr class="grand"><td>Return total</td><td class="num"><%= Money(Doc.total) %></td></tr>
        </table>

        <div class="note">Total item lines: <b><%= Doc.lines.Count %></b></div>

        <div class="sign">
            <div>Prepared by<br /><%= Enc(Doc.preparedBy) %></div>
            <div>Authorised signatory</div>
            <div>Vendor's signature &amp; seal</div>
        </div>
    </div>
    <% } %>
</body>
</html>
