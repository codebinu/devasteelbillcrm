<%@ Page Language="C#" AutoEventWireup="true" CodeFile="new_stock_transfer.aspx.cs" Inherits="web_sales_new_stock_transfer" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>New Transfer | Invoice Me</title>
    <script src="../js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="../js/jquery-2.0.3.js"></script>
    <script type="text/javascript" src="../js/jquery.cookie.js"></script>

    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <link href="../css/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/mystyle.css" type="text/css" rel="stylesheet" />

    <style>
        .so-section { margin-bottom: 15px; }
        .so-section .x_title h2 { font-size: 16px; font-weight: 600; }
        .so-section .x_title h2 small { margin-left: 10px; font-size: 12px; font-weight: normal; }
        .so-section label { font-size: 12px; font-weight: 600; color: #73879c; text-transform: uppercase; letter-spacing: .3px; }
        .so-section .form-control { height: 34px; }
        .so-totals td { padding: 6px 8px; }
        .so-totals .grand td { font-size: 18px; font-weight: bold; border-top: 2px solid #1e99c7; }
        #transferMessage .alert { margin-bottom: 15px; }
        .busy { color: #777; padding: 8px 0; }

        .type-pill { display: inline-block; padding: 3px 12px; border-radius: 12px; font-size: 12px; font-weight: 600; line-height: 1.4; color: #fff !important; text-shadow: none; background: #1e99c7; vertical-align: middle; }
        .type-pill.inter { background: #c9651a; }
        .type-pill.intra { background: #1c8f77; }

        .wh-card { margin-top: 10px; padding: 12px 14px; border: 1px solid #e6e9ed; border-left: 4px solid #1e99c7; border-radius: 3px; background: #f7fbfd; }
        .wh-card.target { border-left-color: #26b99a; background: #f6fcfa; }
        .wh-head { display: flex; align-items: center; }
        .wh-avatar { width: 38px; height: 38px; border-radius: 50%; background: #1e99c7; color: #fff; font-size: 17px; line-height: 38px; text-align: center; margin-right: 10px; flex: 0 0 38px; }
        .wh-card.target .wh-avatar { background: #26b99a; }
        .wh-name { font-size: 15px; font-weight: 600; color: #2a3f54; line-height: 1.2; }
        .wh-tag { display: inline-block; font-size: 11px; color: #73879c; background: #e8eef3; border-radius: 10px; padding: 1px 8px; margin-top: 2px; }
        .wh-stats { display: flex; flex-wrap: wrap; margin: 8px -2px 0; }
        .wh-stat { flex: 1 1 90px; margin: 2px; padding: 3px 8px; background: #fff; border: 1px solid #e6e9ed; border-radius: 3px; }
        .wh-stat small { display: block; color: #73879c; font-size: 10px; line-height: 1.2; text-transform: uppercase; letter-spacing: .3px; }
        .wh-stat b { font-size: 13px; line-height: 1.3; display: block; word-break: break-word; }

        .items-scroll { overflow: auto; min-height: 300px; max-height: calc(100vh - 330px); }
        .items-scroll table { margin-bottom: 0; }
        .items-scroll thead th { position: sticky; top: 0; z-index: 2; background: #f1eeee; color: #525252; }
        #transferItems td, #transferItems th { padding: 8px; vertical-align: middle; }
        #transferItems .qty-input { width: 90px; text-align: right; }
        #transferItems .price-input { width: 110px; text-align: right; }
        #transferItems .form-control { height: 30px; }
        #transferItems tr.so-head td { background: #e9f3f8; color: #2a3f54; font-weight: 600; border-top: 2px solid #1e99c7; }
        #transferItems tr.so-head .sub { font-weight: normal; color: #73879c; margin-left: 12px; }
        #transferItems tr.row-unselected .qty-input, #transferItems tr.row-unselected .price-input { background: #f5f5f5; }
        #transferItems tr.row-error .qty-input, #transferItems tr.row-error .price-input { border-color: #d9534f; }
        #transferItems .row-note { display: block; font-size: 11px; color: #d9534f; }
        #transferItems .sub-note { display: block; font-size: 11px; color: #73879c; }
        .totals-bar { display: flex; flex-wrap: wrap; justify-content: flex-end; align-items: center; gap: 28px; margin-top: 15px; padding-top: 12px; border-top: 2px solid #1e99c7; }
        .totals-bar .lbl { color: #73879c; }
        .totals-bar b { margin-left: 6px; }
        .totals-bar .grand { font-size: 18px; font-weight: bold; }

        .order-chip { display: inline-block; margin: 0 8px 6px 0; padding: 4px 12px; border: 1px solid #e6e9ed; border-left: 4px solid #1e99c7; border-radius: 3px; background: #f7fbfd; }
        #reviewItems td, #reviewItems th { white-space: nowrap; padding: 8px; }
        #reviewItems .sub-note { display: block; font-size: 11px; color: #73879c; }
    </style>

    <script type="text/javascript">
        $(document).ready(function () {
            if (!$.cookie("invntrystaffBranchId")) {
                location.href = "../dashboard.aspx";
                return false;
            }
            $('.footerDivContent').html("Copyright " + new Date().getFullYear() + " &copy;");
            $('#form1').on('submit', function (e) { e.preventDefault(); });
        });
    </script>
</head>

<body class="nav-md">
    <form id="form1" runat="server" autocomplete="off">
        <div class="container body">
            <div class="main_container">
                <div id="loading" style="background-repeat: no-repeat; margin: auto; height: 100%; display: none">
                    <div align="center" style="margin: auto">
                        <img id="loading-image" src="../images/loader.gif" alt="Loading..." />
                    </div>
                </div>
                <div class="col-md-3 left_col">
                    <div class="left_col scroll-view">
                        <div class="navbar nav_title" style="border: 0;">
                            <a href="#" class="site_title"><span>Invoice</span></a>
                        </div>
                        <div class="clearfix"></div>
                        <div class="profile clearfix"></div>
                        <br />
                        <div id="sidebar-menu" class="main_menu_side hidden-print main_menu"></div>
                        <div class="sidebar-footer hidden-small">
                            <a data-toggle="tooltip" data-placement="top" title="Settings"><span class="glyphicon glyphicon-cog" aria-hidden="true"></span></a>
                            <a data-toggle="tooltip" data-placement="top" title="FullScreen"><span class="glyphicon glyphicon-fullscreen" aria-hidden="true"></span></a>
                            <a data-toggle="tooltip" data-placement="top" title="Lock"><span class="glyphicon glyphicon-eye-close" aria-hidden="true"></span></a>
                            <a data-toggle="tooltip" data-placement="top" title="Logout" href="../login.html"><span class="glyphicon glyphicon-off" aria-hidden="true"></span></a>
                        </div>
                    </div>
                </div>

                <div class="top_nav">
                    <div class="nav_menu">
                        <nav>
                            <div class="navbar-header" style="width: 100%; display: flex; align-items: center">
                                <div class="nav toggle" style="padding: 5px;">
                                    <a id="menu_toggle"><i class="fa fa-bars"></i></a>
                                </div>
                                <div class="col-md-6 col-xs-6">
                                    <label style="font-weight: bold; font-size: 16px;">Interstock Transfer - New Transfer</label>
                                </div>
                            </div>
                        </nav>
                    </div>
                </div>

                <div class="right_col" role="main">
                    <% if (ErrorMessage != "") { %>
                    <div class="x_panel">
                        <div class="x_content" style="text-align: center; padding: 30px 0;">
                            <p style="color: red"><%= Enc(ErrorMessage) %></p>
                            <% if (OrderId > 0) { %>
                            <a href="view_sales_order.aspx?smoId=<%= OrderId %>#tabInterstock" class="btn btn-primary">Back to Sales Order</a>
                            <% } else { %>
                            <a href="../dashboard.aspx" class="btn btn-primary">Back to Dashboard</a>
                            <% } %>
                        </div>
                    </div>
                    <% } else { %>
                    <div id="transferMessage"></div>

                    <% if (Order != null) { %>
                    <div class="x_panel so-section">
                        <div class="x_title">
                            <h2><i class="fa fa-file-text-o"></i> Sales Order <%= Enc(Order.orderNo) %>
                                <small><a href="view_sales_order.aspx?smoId=<%= OrderId %>#tabInterstock"><i class="fa fa-arrow-left"></i> Back to Sales Order</a></small></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="wh-stats">
                                <div class="wh-stat"><small>Customer</small><b><%= Enc(Order.customer) %></b></div>
                                <div class="wh-stat"><small>Order Date</small><b><%= Enc(Order.orderDate) %></b></div>
                                <div class="wh-stat"><small>Status</small><b><%= Enc(Order.status) %></b></div>
                                <div class="wh-stat"><small>Order Warehouse</small><b><%= Enc(Order.warehouse) %></b></div>
                            </div>
                            <p class="text-muted" style="margin: 8px 0 0 0; font-size: 12px;">Only the items reserved for this sales order are listed. The transfer is recorded against the order.</p>
                        </div>
                    </div>
                    <% } %>

                    <div class="x_panel so-section">
                        <div class="x_title">
                            <h2><i class="fa fa-exchange"></i> Transfer Details <span id="typeInfo" style="margin-left: 10px;"></span></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="row">
                                <div class="col-md-4 col-sm-6 col-xs-12">
                                    <div class="form-group">
                                        <label for="sourceBranch">Source Warehouse</label>
                                        <select id="sourceBranch" class="form-control" <%= Warehouses.sources.Count > 0 ? "" : "disabled=\"disabled\"" %>>
                                            <option value="">-- Select source warehouse --</option>
                                            <% foreach (StockTransferWarehouse w in Warehouses.sources) { %>
                                            <option value="<%= w.branchId %>"><%= Enc(w.name) %></option>
                                            <% } %>
                                        </select>
                                        <% if (Warehouses.sources.Count == 0) { %><span class="help-block text-danger">No warehouse is assigned to your user.</span><% } %>
                                    </div>
                                </div>
                                <div class="col-md-5 col-sm-6 col-xs-12">
                                    <div class="form-group">
                                        <label for="targetBranch">Target Customer / Warehouse</label>
                                        <select id="targetBranch" class="form-control" disabled="disabled">
                                            <option value="">-- Select the source warehouse first --</option>
                                        </select>
                                    </div>
                                </div>
                                <div class="col-md-3 col-sm-12 col-xs-12">
                                    <div class="form-group">
                                        <label for="transferDate">Transfer Date</label>
                                        <input type="date" id="transferDate" class="form-control" />
                                    </div>
                                </div>
                            </div>
                            <div id="detailsBox" class="row" style="display: none;">
                                <div class="col-md-6 col-sm-12 col-xs-12"><div id="sourceInfo"></div></div>
                                <div class="col-md-6 col-sm-12 col-xs-12"><div id="targetInfo"></div></div>
                            </div>
                        </div>
                    </div>

                    <div id="selectionPanel">
                        <div class="x_panel so-section">
                            <div class="x_title">
                                <h2><i class="fa fa-list"></i> Reserved Items <span class="badge" id="lblCount">0</span>
                                    <i class="fa fa-info-circle text-muted" title="Each row is one sales order item reserved from one batch of the source warehouse. Select rows from any number of sales orders and batches, then enter a transfer quantity up to the reserved amount and the stock available in the batch and warehouse. Any untransferred reservation remains in the source warehouse."></i>
                                    <small id="selectionSummary" class="text-muted">No items selected.</small></h2>
                                <div class="clearfix"></div>
                            </div>
                            <div class="x_content">
                                <div id="itemsBusy" class="busy" style="display: none;"><i class="fa fa-spinner fa-spin"></i> Loading items...</div>
                                <div class="items-scroll">
                                    <table class="table table-bordered table-hover" id="transferItems">
                                        <thead>
                                            <tr>
                                                <th><input type="checkbox" id="checkAll" title="Select all" /></th>
                                                <th>#</th>
                                                <th>Item</th>
                                                <th>Batch</th>
                                                <th>UOM</th>
                                                <th class="text-right">Reserved</th>
                                                <th class="text-right">Transferable</th>
                                                <th class="text-right">Transfer Qty</th>
                                                <th class="text-right">Unit Price</th>
                                                <th class="text-right">Discount</th>
                                                <th class="text-right">Tax</th>
                                                <th class="text-right">Line Total</th>
                                            </tr>
                                        </thead>
                                        <tbody>
                                            <tr><td colspan="12" class="text-center text-muted">Select the source warehouse to load the reserved items.</td></tr>
                                        </tbody>
                                    </table>
                                </div>
                                <div class="totals-bar">
                                    <span><span class="lbl">Sub Total</span><b id="tSubTotal">0.00</b></span>
                                    <span><span class="lbl">Discount</span><b id="tDiscount">0.00</b></span>
                                    <span><span class="lbl">Tax</span><b id="tTax">0.00</b></span>
                                    <span class="grand"><span class="lbl">Grand Total</span><b id="tGrand">0.00</b></span>
                                    <button type="button" id="btnReview" class="btn btn-primary" disabled="disabled">Proceed to Transfer Details <i class="fa fa-arrow-right"></i></button>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div id="reviewPanel" style="display: none;">
                        <div class="x_panel so-section">
                            <div class="x_title"><h2><i class="fa fa-file-text-o"></i> Sales Orders <span class="badge" id="reviewOrderCount">0</span></h2><div class="clearfix"></div></div>
                            <div class="x_content" id="reviewSummary"></div>
                        </div>
                        <div class="x_panel so-section">
                            <div class="x_title"><h2><i class="fa fa-list-alt"></i> Transfer Invoice Preview</h2><div class="clearfix"></div></div>
                            <div class="x_content" style="overflow-x: auto;">
                                <table class="table table-striped table-bordered" id="reviewItems">
                                    <thead></thead>
                                    <tbody></tbody>
                                </table>
                            </div>
                        </div>
                        <div class="row">
                            <div class="col-md-5 col-md-offset-7 col-sm-12">
                                <div class="x_panel so-section">
                                    <div class="x_content">
                                        <table class="table so-totals" id="reviewTotals"></table>
                                        <button type="button" id="btnSave" class="btn btn-primary pull-right"><i class="fa fa-save"></i> Save Transfer</button>
                                        <button type="button" id="btnBack" class="btn btn-default pull-right" style="margin-right: 6px;"><i class="fa fa-arrow-left"></i> Back to Item Selection</button>
                                        <div class="clearfix"></div>
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>
                    <% } %>
                </div>
                <footer>
                    <div class="pull-right">
                        <div class="footerDiv">
                            <div class="footerDivContent">Copyright 2014 &copy;</div>
                        </div>
                    </div>
                    <div class="clearfix"></div>
                </footer>
            </div>
        </div>
    </form>

    <script src="../js/bootstrap/bootstrap.min.js"></script>
    <script src="../js/bootstrap/fastclick.js"></script>
    <script src="../js/bootstrap/nprogress.js"></script>
    <script src="../js/bootstrap/icheck.min.js"></script>
    <script src="../js/bootstrap/custom.min.js"></script>
    <script src="../js/bootbox.min.js"></script>
    <% if (ErrorMessage == "") { %>
    <script type="text/javascript">
        $(function () {
            var cfg = { token: '<%= SessionToken %>', acc: <%= Accuracy %>, orderId: <%= OrderId %>, sources: <%= SourceIdsJson %> };
            var page = 'new_stock_transfer.aspx/';
            var ctx = null, taxMethod = 0, taxInclusive = 0, rows = [], review = null, warehouses = {};
            (function () {
                var n = new Date(), p = function (x) { return (x < 10 ? '0' : '') + x; };
                $('#transferDate').val(n.getFullYear() + '-' + p(n.getMonth() + 1) + '-' + p(n.getDate()));
            })();
            var warehouseList = <%= WarehousesJson %>;
            $.each(warehouseList, function (i, w) { warehouses[w.branchId] = w; });
            var saving = false, finished = false, itemsSeq = 0, ctxSeq = 0;

            function fmt(n) { return (isFinite(n) ? n : 0).toFixed(2); }
            function trim4(n) { return String(Math.round(n * 10000) / 10000); }
            function qty3(n) { return String(Math.round(n * 1000) / 1000); }

            function showMessage(type, text) {
                $('#transferMessage').html($('<div class="alert"></div>').addClass('alert-' + type).text(text));
                $('html, body').animate({ scrollTop: $('#transferMessage').offset().top - 80 }, 200);
            }

            // Page methods return the serialized result in msg.d.
            function call(method, data, done, fail) {
                $.ajax({
                    type: 'POST', url: page + method, data: JSON.stringify(data),
                    contentType: 'application/json; charset=utf-8', dataType: 'json',
                    success: function (msg) {
                        var r;
                        try { r = JSON.parse(msg.d); } catch (e) { r = { ok: false, message: 'Unexpected response from the server.' }; }
                        done(r);
                    },
                    error: function () { fail(); }
                });
            }

            function sourceId() { return parseInt($('#sourceBranch').val(), 10) || 0; }
            function targetId() { return parseInt($('#targetBranch').val(), 10) || 0; }

            // Every transfer is interstate (the server rejects the same state), so the tax is IGST unless the warehouse charges no GST.
            function noTax() { return taxMethod === 0; }

            // The same line calculation as the invoice page: inclusive prices are converted to the base price, the discount applies before the tax.
            function calcLine(tax, cess, rate, qty, unitPrice) {
                var price = unitPrice;
                if (noTax()) { tax = 0; cess = 0; }
                else if (taxInclusive === 1) {
                    price = cess > 0 ? (10000 * price) / (10000 + 100 * tax + tax * cess) : price / (tax / 100 + 1);
                }
                var real = price * qty, disc = real * rate / 100, net = real - disc;
                var taxAmt = net * tax / 100, cessAmt = taxAmt * cess / 100;
                return { real: real, disc: disc, taxable: net, tax: taxAmt, cess: cessAmt, total: net + taxAmt + cessAmt };
            }

            function resetItems(text) {
                rows = [];
                $('#checkAll').prop('checked', false);
                $('#transferItems tbody').empty().append($('<tr></tr>').append($('<td colspan="12" class="text-center text-muted"></td>').text(text)));
                recalc();
            }

            // Warehouse details come from the page (tbl_branch); the transfer type comes from the server.
            function targetLabel(w) { return w.custName ? w.custName + ' (' + w.name + ')' : w.name; }

            // Only warehouses of a different state are offered: the source warehouse's state (and its customer account) is excluded.
            function fillTargets(s) {
                var sel = $('#targetBranch').empty();
                if (!s) { sel.append($('<option></option>').val('').text('-- Select the source warehouse first --')).prop('disabled', true); return; }
                sel.append($('<option></option>').val('').text('-- Select target warehouse --'));
                var src = warehouses[s];
                $.each(warehouseList, function (i, w) {
                    if (w.branchId === s || (src && src.custId > 0 && w.custId === src.custId)) return;
                    if (!src || !src.stateId || !w.stateId || w.stateId === src.stateId) return;
                    sel.append($('<option></option>').val(w.branchId).text(targetLabel(w)));
                });
                if (sel.children().length < 2) {
                    sel.empty().append($('<option></option>').val('').text(src && src.stateId ? '-- No warehouse in another state --' : '-- Source warehouse state is not set --'));
                }
                sel.prop('disabled', sel.children().length < 2);
            }

            function wsStat(label, value) {
                return $('<div class="wh-stat"></div>').append($('<small></small>').text(label)).append($('<b></b>').text(value || '-'));
            }

            // Essentials only, in the card style of the customer block on the sales order page: who, state, GST registration number and contact.
            function renderWarehouse(box, w, asTarget) {
                box.empty();
                if (!w) return;
                var card = $('<div class="wh-card"></div>').toggleClass('target', !!asTarget);
                var title = $('<div></div>').append($('<div class="wh-name"></div>').text(asTarget && w.custName ? w.custName : w.name))
                    .append($('<span class="wh-tag"></span>').text((asTarget ? 'To' : 'From') + (asTarget && w.custName ? ' | ' + w.name : '')));
                card.append($('<div class="wh-head"></div>').append($('<div class="wh-avatar"></div>').append($('<i class="fa"></i>').addClass(asTarget ? 'fa-truck' : 'fa-sitemap'))).append(title));
                card.append($('<div class="wh-stats"></div>').append(wsStat('State', w.stateName || 'Not set')).append(wsStat('GST Reg. No', w.regId)).append(wsStat('Contact', w.phone)));
                box.append(card);
            }

            function renderType(c) {
                var box = $('#typeInfo').empty();
                if (!c) return;
                if (!c.ok) { showMessage('danger', c.message || 'The transfer type could not be determined.'); return; }
                box.append($('<span class="type-pill"></span>').addClass(c.interState ? 'inter' : 'intra')
                    .text(c.transferType + ' transfer | ' + (c.taxMethod === 2 ? (c.interState ? 'IGST' : 'Tax 0%') : 'No GST')));
                // Transfers cannot be dated after today (branch time); an empty or later date falls back to today.
                $('#transferDate').attr('max', c.today);
                if (!$('#transferDate').val() || $('#transferDate').val() > c.today) $('#transferDate').val(c.today);
                if (c.warnings.length) showMessage('warning', c.warnings.join(' '));
            }

            function taxLabel(r) {
                if (taxMethod === 0) return '-';
                if (noTax()) return '0%';
                return trim4(r.taxPercent) + '%' + (r.cessPercent > 0 ? ' + ' + trim4(r.cessPercent) + '% cess' : '');
            }

            function renderItems(r) {
                rows = r.rows;
                taxMethod = r.taxMethod;
                taxInclusive = r.taxInclusive;
                var body = $('#transferItems tbody').empty();
                if (!rows.length) { resetItems(r.message || 'No stock is reserved in this warehouse.'); rows = []; return; }
                var lastSmo = 0, n = 0;
                $.each(rows, function (i, row) {
                    if (row.smoId !== lastSmo) {
                        lastSmo = row.smoId;
                        var head = $('<td colspan="12"></td>');
                        head.append($('<span></span>').text('Sales Order ' + row.orderNo));
                        head.append($('<span class="sub"></span>').text(row.orderDate + '  |  ' + row.customer + '  |  ' + row.orderStatus + (row.orderWarehouse ? '  |  Order warehouse: ' + row.orderWarehouse : '')));
                        body.append($('<tr class="so-head"></tr>').append(head));
                    }
                    var tr = $('<tr class="tr-row row-unselected"></tr>').data('row', row).attr('data-sio', row.sioId).attr('data-batch', row.itbhId).attr('data-smo', row.smoId);
                    var canMove = row.max > 0;
                    tr.append($('<td></td>').append($('<input type="checkbox" class="row-check" />').prop('disabled', !canMove)));
                    tr.append($('<td></td>').text(++n));
                    var nameCell = $('<td></td>').text(row.itemName);
                    if (row.dim) nameCell.append($('<small class="text-muted item-dim" style="display:block"></small>').text(row.dim));
                    if (row.itemCode) nameCell.append($('<span class="sub-note"></span>').text(row.itemCode));
                    if (!canMove) nameCell.append($('<span class="row-note"></span>').text('Cannot be transferred: the batch or warehouse stock is lower than the reserved quantity.'));
                    tr.append(nameCell);
                    tr.append($('<td></td>').text(row.batchNo));
                    tr.append($('<td></td>').text(row.uom));
                    tr.append($('<td class="text-right"></td>').text(qty3(row.reserved)));
                    tr.append($('<td class="text-right"></td>').text(qty3(row.max)));
                    tr.append($('<td class="text-right"></td>').append($('<input type="number" class="form-control input-sm qty-input" min="0.001" step="0.001" />').attr('max', row.max).val(canMove ? qty3(row.max) : '').prop('disabled', true)));
                    tr.append($('<td class="text-right"></td>').append($('<input type="number" class="form-control input-sm price-input" min="0" step="0.01" />').val(fmt(row.price)).prop('disabled', true)));
                    tr.append($('<td class="text-right"></td>').text(trim4(row.discountRate) + '%'));
                    tr.append($('<td class="text-right tax-cell"></td>').text(taxLabel(row)));
                    tr.append($('<td class="text-right line-total">0.00</td>'));
                    body.append(tr);
                });
                recalc();
            }

            function rowQty(tr) {
                var row = tr.data('row');
                var text = $.trim(tr.find('.qty-input').val()), qty = parseFloat(text);
                var valid = /^\d+(?:\.\d{1,3})?$/.test(text) && isFinite(qty) && qty > 0 && qty <= row.max && qty <= row.reserved;
                return { valid: valid, qty: valid ? qty : 0 };
            }

            function rowPrice(tr) {
                var text = $.trim(tr.find('.price-input').val()), price = parseFloat(text);
                return { valid: /^\d+(?:\.\d{1,2})?$/.test(text) && isFinite(price) && price >= 0, price: price };
            }

            // Returns the checked rows; a row is "invalid" when its quantity or price is wrong, or when the rows of one batch / item together exceed the stock.
            function recalc() {
                var sub = 0, disc = 0, tax = 0, total = 0, selected = 0, invalid = 0, byBatch = {}, byStock = {}, orders = {}, orderCount = 0, picked = [];
                $('#transferItems tr.tr-row').each(function () {
                    var tr = $(this), row = tr.data('row'), on = tr.find('.row-check').prop('checked');
                    tr.removeClass('row-error').toggleClass('row-unselected', !on);
                    tr.find('.tax-cell').text(taxLabel(row));
                    tr.find('.qty-input').prop('disabled', !on);
                    tr.find('.price-input').prop('disabled', !on);
                    if (!on) { tr.find('.line-total').text('0.00'); return; }
                    var q = rowQty(tr), p = rowPrice(tr);
                    if (!q.valid || !p.valid) { invalid++; tr.addClass('row-error'); tr.find('.line-total').text('0.00'); return; }
                    selected++;
                    if (!orders[row.smoId]) { orders[row.smoId] = 1; orderCount++; }
                    byBatch[row.itbhId] = (byBatch[row.itbhId] || 0) + q.qty;
                    byStock[row.itbsId] = (byStock[row.itbsId] || 0) + q.qty;
                    picked.push({ tr: tr, row: row, qty: q.qty });
                    var c = calcLine(row.taxPercent, row.cessPercent, row.discountRate, q.qty, p.price);
                    tr.find('.line-total').text(fmt(c.total));
                    sub += c.real; disc += c.disc; tax += c.tax + c.cess; total += c.total;
                });
                $.each(picked, function (i, x) {
                    if (byBatch[x.row.itbhId] > x.row.physical + 0.0005 || byStock[x.row.itbsId] > x.row.itemStock + 0.0005) { invalid++; x.tr.addClass('row-error'); }
                });
                $('#tSubTotal').text(fmt(sub));
                $('#tDiscount').text(fmt(disc));
                $('#tTax').text(fmt(tax));
                $('#tGrand').text(fmt(parseFloat(total.toFixed(cfg.acc))));
                $('#selectionSummary').text(selected > 0 ? selected + ' selected from ' + orderCount + ' sales order(s)' : 'No items selected');
                $('#lblCount').text(rows.length);
                $('#btnReview').prop('disabled', !(ctx && ctx.ok && !saving && selected > 0));
                return { selected: selected, invalid: invalid };
            }

            function loadContext() {
                var s = sourceId(), t = targetId(), my = ++ctxSeq;
                ctx = null;
                $('#typeInfo').empty();
                recalc();
                if (!s) return;
                if (!t) { $('#typeInfo').html('<span class="text-muted">Select the target to determine the transfer type.</span>'); return; }
                $('#typeInfo').html('<span class="text-muted"><i class="fa fa-spinner fa-spin"></i> Checking the warehouses...</span>');
                call('getContext', { sourceBranchId: s, targetBranchId: t }, function (r) {
                    if (my !== ctxSeq) return;
                    ctx = r;
                    $('#typeInfo').empty();
                    renderType(r);
                    recalc();
                }, function () {
                    if (my !== ctxSeq) return;
                    $('#typeInfo').empty();
                    showMessage('danger', 'The transfer type could not be determined. Please try again.');
                });
            }

            function loadItems() {
                var s = sourceId(), my = ++itemsSeq;
                resetItems('Select the source warehouse to load the reserved items.');
                $('#itemsBusy').hide();
                if (!s) return;
                $('#itemsBusy').show();
                call('getItems', { sourceBranchId: s, smoId: cfg.orderId }, function (r) {
                    if (my !== itemsSeq) return;
                    $('#itemsBusy').hide();
                    if (!r.ok) { resetItems('The items could not be loaded.'); showMessage('danger', r.message || 'The items could not be loaded.'); return; }
                    if (r.message) showMessage('warning', r.message);
                    renderItems(r);
                }, function () {
                    if (my !== itemsSeq) return;
                    $('#itemsBusy').hide();
                    resetItems('The items could not be loaded.');
                    showMessage('danger', 'The items could not be loaded. Please try again.');
                });
            }

            $('#sourceBranch').on('change', function () {
                var s = sourceId();
                $('#transferMessage').empty();
                // The previously chosen target is dropped whenever the source changes.
                fillTargets(s);
                renderWarehouse($('#sourceInfo'), warehouses[s], false);
                renderWarehouse($('#targetInfo'), null, true);
                $('#detailsBox').toggle(!!s);
                loadItems();
                loadContext();
            });

            $('#targetBranch').on('change', function () {
                $('#transferMessage').empty();
                renderWarehouse($('#targetInfo'), warehouses[targetId()], true);
                loadContext();
            });

            $('#transferItems').on('change', '.row-check', recalc);
            $('#transferItems').on('input change', '.qty-input, .price-input', recalc);
            // The unit price takes plain non-negative amounts with at most 2 decimals: block e, +, - and cut anything typed or pasted beyond 2 decimals.
            $('#transferItems').on('keydown', '.price-input', function (e) {
                if (e.key === 'e' || e.key === 'E' || e.key === '+' || e.key === '-') { e.preventDefault(); }
            }).on('paste', '.price-input', function (e) {
                var t = (e.originalEvent.clipboardData || window.clipboardData).getData('text');
                if (!/^\s*\d*\.?\d{0,2}\s*$/.test(t)) { e.preventDefault(); }
            }).on('wheel', '.price-input', function () { $(this).blur(); })
              .on('input', '.price-input', function () {
                var v = this.value, i = v.indexOf('.');
                if (i >= 0 && v.length - i - 1 > 2) { this.value = v.substring(0, i + 3); }
            });
            $('#checkAll').on('change', function () {
                $('#transferItems tr.tr-row .row-check:not(:disabled)').prop('checked', this.checked);
                recalc();
            });

            function requestLines() {
                var lines = [];
                $('#transferItems tr.tr-row').each(function () {
                    var tr = $(this);
                    if (!tr.find('.row-check').prop('checked')) return;
                    lines.push({ smoId: parseInt(tr.attr('data-smo'), 10), sioId: parseInt(tr.attr('data-sio'), 10), itbhId: parseInt(tr.attr('data-batch'), 10), qty: rowQty(tr).qty, price: rowPrice(tr).price });
                });
                return lines;
            }

            function buildRequest() {
                return { sourceBranchId: sourceId(), targetBranchId: targetId(), smoId: cfg.orderId, sessionId: cfg.token, transferDate: $('#transferDate').val(), lines: requestLines() };
            }

            function validateSelection() {
                if (!sourceId()) { showMessage('warning', 'Select the source warehouse.'); return false; }
                if (!targetId()) { showMessage('warning', 'Select the target warehouse.'); return false; }
                if (sourceId() === targetId()) { showMessage('warning', 'The source and target warehouses must be different.'); return false; }
                if (!ctx || !ctx.ok) { showMessage('warning', (ctx && ctx.message) || 'The transfer type could not be determined for the selected warehouses.'); return false; }
                var d = $('#transferDate').val();
                if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) { showMessage('warning', 'Select the transfer date.'); return false; }
                if (d > ctx.today) { showMessage('warning', 'The transfer date cannot be later than today.'); return false; }
                var t = recalc();
                if (t.selected + t.invalid === 0) { showMessage('warning', 'Select at least one item to transfer.'); return false; }
                if (t.invalid > 0) { showMessage('danger', 'Enter a transfer quantity up to the reserved and available stock, and a valid unit price for every selected item.'); return false; }
                return true;
            }

            function money(n) { return fmt(parseFloat(n.toFixed(cfg.acc))); }

            function renderReview(r) {
                review = r;
                var c = r.context, gst = taxMethod === 2, taxed = !noTax();
                // Warehouses, transfer type and date stay visible in the header above; only what is new is listed here.
                var orders = {}, orderList = [];
                $.each(r.lines, function (i, l) {
                    if (!orders[l.smoId]) { orders[l.smoId] = 1; orderList.push(l.orderNo + ' - ' + l.customer); }
                });
                $('#reviewOrderCount').text(orderList.length);
                var sum = $('#reviewSummary').empty();
                $.each(orderList, function (i, t) { sum.append($('<span class="order-chip"></span>').text(t)); });
                sum.append($('<span class="text-muted"></span>').text(r.lines.length + ' item row(s)'));

                var showCess = false;
                $.each(r.lines, function (i, l) { if (taxed && l.cessPercent > 0) showCess = true; });
                var heads = ['#', 'Sales Order', 'Item', 'Batch', 'Qty', 'UOM', 'Unit Price', 'Discount', 'Taxable Value'];
                if (taxed) {
                    heads.push(gst ? 'IGST %' : 'Tax %', gst ? 'IGST' : 'Tax');
                    if (showCess) heads.push('Cess %', 'Cess');
                }
                heads.push('Line Total');
                var htr = $('<tr></tr>');
                $.each(heads, function (i, h) { htr.append($('<th></th>').addClass(i >= 4 && h !== 'UOM' ? 'text-right' : '').text(h)); });
                $('#reviewItems thead').empty().append(htr);

                var body = $('#reviewItems tbody').empty();
                var tot = { real: 0, disc: 0, taxable: 0, tax: 0, cess: 0, total: 0 };
                $.each(r.lines, function (i, l) {
                    var k = calcLine(l.taxPercent, l.cessPercent, l.discountRate, l.qty, l.unitPrice);
                    tot.real += k.real; tot.disc += k.disc; tot.taxable += k.taxable; tot.tax += k.tax; tot.cess += k.cess; tot.total += k.total;
                    var tr = $('<tr></tr>');
                    var itemCell = $('<td></td>').text(l.itemName);
                    if (l.dim) itemCell.append($('<small class="text-muted item-dim" style="display:block"></small>').text(l.dim));
                    if (l.itemCode) itemCell.append($('<span class="sub-note"></span>').text(l.itemCode));
                    tr.append($('<td></td>').text(i + 1)).append($('<td></td>').text(l.orderNo)).append(itemCell).append($('<td></td>').text(l.batchNo));
                    tr.append($('<td class="text-right"></td>').text(l.qty)).append($('<td></td>').text(l.uom));
                    tr.append($('<td class="text-right"></td>').text(fmt(l.unitPrice))).append($('<td class="text-right"></td>').text(trim4(l.discountRate) + '%')).append($('<td class="text-right"></td>').text(fmt(k.taxable)));
                    if (taxed) {
                        tr.append($('<td class="text-right"></td>').text(trim4(l.taxPercent) + '%')).append($('<td class="text-right"></td>').text(fmt(k.tax)));
                        if (showCess) tr.append($('<td class="text-right"></td>').text(trim4(l.cessPercent) + '%')).append($('<td class="text-right"></td>').text(fmt(k.cess)));
                    }
                    tr.append($('<td class="text-right"></td>').text(fmt(k.total)));
                    body.append(tr);
                });

                var t = $('#reviewTotals').empty();
                function trow(label, value, grand) {
                    t.append($('<tr></tr>').toggleClass('grand', !!grand).append($('<td></td>').text(label)).append($('<td class="text-right"></td>').text(value)));
                }
                trow('Sub Total', fmt(tot.real));
                trow('Discount', fmt(tot.disc));
                trow('Taxable Value', fmt(tot.taxable));
                if (taxed) {
                    trow(gst ? 'IGST' : 'Tax', fmt(tot.tax));
                    if (showCess) trow('Cess', fmt(tot.cess));
                } else if (taxMethod !== 0) trow('Tax (intra-state, 0%)', fmt(0));
                trow('Grand Total', money(tot.total), true);

                $('#selectionPanel').hide();
                $('#reviewPanel').show();
                $('#sourceBranch, #targetBranch, #transferDate').prop('disabled', true);
                $('html, body').animate({ scrollTop: 0 }, 200);
            }

            $('#btnReview').on('click', function () {
                if (saving || finished) return;
                $('#transferMessage').empty();
                if (!validateSelection()) return;
                saving = true;
                recalc();
                loading();
                call('reviewTransfer', { request: buildRequest() }, function (r) {
                    Unloading();
                    saving = false;
                    recalc();
                    if (!r.ok) { showMessage('danger', r.message || 'The selection could not be validated.'); return; }
                    renderReview(r);
                }, function () {
                    Unloading();
                    saving = false;
                    recalc();
                    showMessage('danger', 'The selection could not be validated. Please try again.');
                });
            });

            $('#btnBack').on('click', function () {
                if (saving) return;
                if (finished) { location.href = cfg.orderId ? 'view_sales_order.aspx?smoId=' + cfg.orderId + '#tabInterstock' : 'new_stock_transfer.aspx'; return; }
                review = null;
                $('#transferMessage').empty();
                $('#reviewPanel').hide();
                $('#selectionPanel').show();
                $('#sourceBranch').prop('disabled', false);
                $('#targetBranch').prop('disabled', false);
                $('#transferDate').prop('disabled', false);
            });

            // The final save: the server validates the selection again and calls the save procedure (StockTransferSaveGateway).
            $('#btnSave').on('click', function () {
                if (saving || finished || !review) return;
                bootbox.confirm('Save this interstock transfer? The stock moves from ' + review.context.source.name + ' to ' + review.context.target.name + ', valued at the batch cost.', function (ok) {
                    if (!ok || saving || finished) return;
                    saving = true;
                    $('#btnSave').prop('disabled', true);
                    loading();
                    call('saveTransfer', { request: buildRequest() }, function (r) {
                        Unloading();
                        saving = false;
                        if (r.ok) {
                            finished = true;
                            $('#btnSave').prop('disabled', true);
                            $('#btnBack').html(cfg.orderId ? '<i class="fa fa-arrow-left"></i> Back to Sales Order' : '<i class="fa fa-plus"></i> New Transfer');
                            showMessage('success', r.message || 'The interstock transfer was saved.');
                            return;
                        }
                        $('#btnSave').prop('disabled', false);
                        showMessage('danger', r.message || 'The transfer could not be saved.');
                    }, function () {
                        Unloading();
                        saving = false;
                        $('#btnSave').prop('disabled', false);
                        showMessage('danger', 'The transfer could not be saved. Check the interstock transfer report before trying again.');
                    });
                });
            });

            recalc();
            // From a sales order the source is the warehouse holding its reservation; with a single one it is chosen for the user.
            if (cfg.orderId && cfg.sources.length === 1) $('#sourceBranch').val(String(cfg.sources[0])).trigger('change');
        });
    </script>
    <% } %>
</body>
</html>
