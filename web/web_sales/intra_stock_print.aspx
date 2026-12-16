<%@ Page Language="C#" AutoEventWireup="true" CodeFile="intra_stock_print.aspx.cs" Inherits="web_sales_intra_stock_print" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title><%= Doc != null ? Doc.title + " " + Doc.number : "Intra Stock Transfer" %></title>
    <style>
        * { box-sizing: border-box; }
        body { margin: 0; background: #eef0f3; font-family: Arial, Helvetica, sans-serif; font-size: 13px; color: #111; }
        .toolbar { max-width: 210mm; margin: 12px auto 0; display: flex; gap: 8px; }
        .toolbar a, .toolbar button { padding: 7px 16px; border: 1px solid #1e7e34; background: #28a745; color: #fff; border-radius: 3px; font-size: 13px; cursor: pointer; text-decoration: none; }
        .toolbar a.secondary { background: #fff; color: #333; border-color: #bbb; }
        .sheet { width: 210mm; min-height: 270mm; margin: 12px auto 24px; background: #fff; padding: 12mm 12mm 10mm; border: 1px solid #d5d9de; }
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
        table.items th, table.items td { border: 1px solid #333; padding: 6px 8px; vertical-align: top; }
        table.items th { background: #f0f0f0; text-align: left; font-size: 12px; }
        table.items .num { text-align: right; white-space: nowrap; }
        table.items .code { display: block; font-size: 11px; color: #555; }
        .note { margin: 12px 0; font-size: 12px; color: #333; }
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
    <% if (ErrorMessage != "") { %>
    <div class="err"><%= Enc(ErrorMessage) %><br /><br /><a href="intra_stock_transfer_list.aspx">Back to Intra Stock Transfers</a></div>
    <% } else { %>
    <div class="toolbar">
        <button type="button" onclick="window.print();">Print <%= Enc(Doc.title) %></button>
        <a class="secondary" href="intra_stock_transfer_list.aspx">Back to transfers</a>
    </div>
    <div class="sheet">
        <h1 class="doc-title"><%= Enc(Doc.title) %></h1>
        <div class="doc-sub"><%= Doc.isReceipt ? "Stock received between warehouses of the same state - not a sale, no tax" : "Stock transfer between warehouses of the same state - not a sale, no tax" %></div>

        <table class="meta">
            <tr>
                <td><b><%= Doc.isReceipt ? "Receipt No." : "Challan No." %></b><%= Enc(Doc.number) %></td>
                <td><b><%= Doc.isReceipt ? "Receipt Date" : "Dispatch Date" %></b><%= Enc(Doc.date) %></td>
                <% if (Doc.isReceipt) { %>
                <td><b>Against Challan No.</b><%= Enc(Doc.challanNo) %></td>
                <td><b>Dispatch Date</b><%= Enc(Doc.dispatchDate) %></td>
                <% } else { %>
                <td><b>Status</b><%= Enc(Doc.status) %></td>
                <td><b>Receipt No.</b><%= Doc.receiptNo != "" ? Enc(Doc.receiptNo) : "-" %></td>
                <% } %>
            </tr>
        </table>

        <div class="parties">
            <div class="party">
                <h4>Dispatched From</h4>
                <div class="nm"><%= Enc(Doc.from.name) %></div>
                <%= EncLines(Doc.from.address) %>
                <% if (Doc.from.state != "") { %><div>State: <%= Enc(Doc.from.state) %></div><% } %>
                <% if (Doc.from.regId != "") { %><div>GST Reg. No: <%= Enc(Doc.from.regId) %></div><% } %>
                <% if (Doc.from.phone != "" || Doc.from.email != "") { %><div><%= Enc((Doc.from.phone + " " + Doc.from.email).Trim()) %></div><% } %>
            </div>
            <div class="party">
                <h4>Delivered To</h4>
                <div class="nm"><%= Enc(Doc.to.name) %></div>
                <%= EncLines(Doc.to.address) %>
                <% if (Doc.to.state != "") { %><div>State: <%= Enc(Doc.to.state) %></div><% } %>
                <% if (Doc.to.regId != "") { %><div>GST Reg. No: <%= Enc(Doc.to.regId) %></div><% } %>
                <% if (Doc.to.phone != "" || Doc.to.email != "") { %><div><%= Enc((Doc.to.phone + " " + Doc.to.email).Trim()) %></div><% } %>
            </div>
        </div>

        <table class="items">
            <thead>
                <tr>
                    <th style="width: 32px;">#</th>
                    <th>Item</th>
                    <th>Batch</th>
                    <th>UOM</th>
                    <th class="num"><%= Doc.isReceipt ? "Qty Dispatched" : "Quantity" %></th>
                    <% if (Doc.isReceipt) { %><th class="num">Qty Received</th><% } %>
                                        <th class="num">Rate</th>
                                        <th class="num">Amount</th>
                </tr>
            </thead>
            <tbody>
                <% int n = 0; foreach (IntraPrintLine l in Doc.lines) { n++; %>
                <tr>
                    <td><%= n %></td>
                    <td><%= Enc(l.item) %><% if (l.code != "") { %><span class="code"><%= Enc(l.code) %></span><% } %></td>
                    <td><%= Enc(l.batch) %></td>
                    <td><%= Enc(l.uom) %></td>
                    <td class="num"><%= Qty(l.qty) %></td>
                    <% if (Doc.isReceipt) { %><td class="num"><%= Qty(l.receivedQty) %></td><% } %>
                                        <td class="num"><%= Money(l.rate) %></td>
                                        <td class="num"><%= Money(l.amount) %></td>
                </tr>
                <% } %>
            </tbody>
                                <tfoot>
                                    <tr>
                                        <td colspan="<%= Doc.isReceipt ? 7 : 6 %>" class="num"><b>Total</b></td>
                                        <td class="num"><b><%= Money(Doc.totalAmount) %></b></td>
                                    </tr>
                                </tfoot>
        </table>

        <div class="note">Total item lines: <b><%= Doc.lines.Count %></b></div>

        <div class="sign">
            <% if (Doc.isReceipt) { %>
            <div>Dispatched by<br /><%= Enc(Doc.dispatchedBy) %></div>
            <div>Received by<br /><%= Enc(Doc.receivedBy) %></div>
            <div>Receiver's signature &amp; seal</div>
            <% } else { %>
            <div>Prepared by<br /><%= Enc(Doc.dispatchedBy) %></div>
            <div>Authorised signatory</div>
            <div>Receiver's signature &amp; seal</div>
            <% } %>
        </div>
    </div>
    <% } %>
</body>
</html>
