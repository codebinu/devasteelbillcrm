<%@ Page Language="C#" AutoEventWireup="true" CodeFile="salesreturn.aspx.cs" Inherits="web_sales_salesreturn" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Sales Return | Invoice Me</title>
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
        .so-section textarea.form-control { height: 34px; resize: vertical; }
        #returnMessage .alert { margin-bottom: 15px; }
        .busy { color: #777; padding: 8px 0; }

        .fixed-box { padding: 7px 10px; background: #f7fbfd; border: 1px solid #e6e9ed; border-radius: 3px; min-height: 34px; }
        .fixed-box small { color: #73879c; margin-left: 6px; }

        .customer-search { position: relative; }
        #customerResults { position: absolute; z-index: 20; left: 0; right: 0; top: 100%; max-height: 300px; overflow-y: auto; box-shadow: 0 4px 10px rgba(0,0,0,.15); display: none; background: #fff; }
        #customerResults .list-group-item { cursor: pointer; padding: 8px 12px; }
        #customerResults .list-group-item:hover { background: #eef6fb; }
        #customerResults .sub { display: block; font-size: 11px; color: #73879c; }
        .cust-card { margin: 0 0 12px; padding: 10px 14px 0; background: #f7fbfd; border: 1px solid #e6e9ed; border-radius: 3px; }
        .cust-card .kv { margin: 0 0 6px; }
        .cust-card .kv dt { font-size: 11px; text-transform: uppercase; letter-spacing: .4px; color: #8a8f98; font-weight: 600; }
        .cust-card .kv dd { margin: 0 0 8px; font-size: 13px; color: #1f2937; word-break: break-word; }
        .cust-card .over { color: #d9534f; font-weight: 600; }

        .items-scroll { overflow: auto; min-height: 200px; max-height: calc(100vh - 380px); }
        .items-scroll table { margin-bottom: 0; }
        .items-scroll thead th { position: sticky; top: 0; z-index: 2; background: #f1eeee; color: #525252; white-space: nowrap; }
        #returnItems td, #returnItems th, #editItems td, #editItems th { padding: 8px; vertical-align: middle; }
        #returnItems .qty-input, #editItems .qty-input { width: 90px; text-align: right; }
        #returnItems .form-control, #editItems .form-control { height: 30px; }
        #returnItems select.reason, #editItems select.reason { width: 150px; }
        tr.row-error .qty-input { border-color: #d9534f; }
        tr.row-removed td { background: #f5f5f5; color: #999; text-decoration: line-through; }
        tr.row-removed td:last-child { text-decoration: none; }
        .row-note { display: block; font-size: 11px; color: #d9534f; }
        .sub-note { display: block; font-size: 11px; color: #73879c; }
        .totals-bar { display: flex; flex-wrap: wrap; justify-content: flex-end; align-items: center; gap: 28px; margin-top: 15px; padding-top: 12px; border-top: 2px solid #1e99c7; }
        .totals-bar .lbl { color: #73879c; }
        .totals-bar b { margin-left: 6px; }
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
                        <div class="sidebar-footer hidden-small"></div>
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
                                    <label style="font-weight: bold; font-size: 16px;"><%= EditId > 0 ? "Sales - Edit Sales Return" : "Sales - New Sales Return" %></label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <a href="list_salesreturns.aspx" class="btn btn-default btn-sm" style="margin: 0;"><i class="fa fa-list"></i> Sales Returns</a>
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
                            <a href="../dashboard.aspx" class="btn btn-primary">Back to Dashboard</a>
                        </div>
                    </div>
                    <% } else { %>
                    <div id="returnMessage"></div>

                    <% if (EditId == 0) { %>
                    <div class="x_panel so-section">
                        <div class="x_title">
                            <h2><i class="fa fa-undo"></i> Return Details</h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="row">
                                <div class="col-md-4 col-sm-6 col-xs-12">
                                    <div class="form-group">
                                        <label for="branch">Warehouse</label>
                                        <select id="branch" class="form-control" <%= Branches.Count > 0 ? "" : "disabled=\"disabled\"" %>>
                                            <% if (Branches.Count != 1) { %><option value="">-- Select warehouse --</option><% } %>
                                            <% foreach (SrBranch b in Branches) { %>
                                            <option value="<%= b.branchId %>"><%= Enc(b.name) %></option>
                                            <% } %>
                                        </select>
                                        <% if (Branches.Count == 0) { %><span class="help-block text-danger">No warehouse is assigned to your user.</span><% } %>
                                    </div>
                                </div>
                                <div class="col-md-4 col-sm-6 col-xs-12">
                                    <div class="form-group customer-search">
                                        <label for="customerSearch">Customer</label>
                                        <div class="input-group">
                                            <span class="input-group-addon"><i class="fa fa-search"></i></span>
                                            <input type="text" id="customerSearch" class="form-control" placeholder="Search a customer by name, GST or phone" autocomplete="off" />
                                        </div>
                                        <div id="customerResults" class="list-group"></div>
                                    </div>
                                </div>
                                <div class="col-md-4 col-sm-12 col-xs-12">
                                    <div class="form-group">
                                        <label for="invoice">Against Invoice</label>
                                        <select id="invoice" class="form-control" disabled="disabled">
                                            <option value="">-- Select the warehouse and customer first --</option>
                                        </select>
                                    </div>
                                </div>
                                <div class="col-md-12 col-sm-12 col-xs-12" id="customerCard" style="display: none;">
                                    <div class="cust-card">
                                        <div class="row">
                                            <div class="col-md-4 col-sm-6 col-xs-12">
                                                <dl class="kv">
                                                    <dt>Customer</dt><dd id="ccName"></dd>
                                                    <dt>Address</dt><dd id="ccAddress"></dd>
                                                </dl>
                                            </div>
                                            <div class="col-md-3 col-sm-6 col-xs-12">
                                                <dl class="kv">
                                                    <dt>Contact</dt><dd id="ccContact"></dd>
                                                    <dt>GST / PAN</dt><dd id="ccTax"></dd>
                                                </dl>
                                            </div>
                                            <div class="col-md-2 col-sm-6 col-xs-12">
                                                <dl class="kv">
                                                    <dt>Balance receivable</dt><dd id="ccBalance"></dd>
                                                    <dt>Credit limit</dt><dd id="ccCredit"></dd>
                                                </dl>
                                            </div>
                                            <div class="col-md-3 col-sm-6 col-xs-12">
                                                <dl class="kv">
                                                    <dt>Delivered invoices</dt><dd id="ccInvoices"><span class="text-muted">Loading...</span></dd>
                                                    <dt>Returns (not cancelled)</dt><dd id="ccReturns"><span class="text-muted">Loading...</span></dd>
                                                </dl>
                                            </div>
                                        </div>
                                    </div>
                                </div>
                                <div class="col-md-3 col-sm-6 col-xs-12">
                                    <div class="form-group">
                                        <label for="returnDate">Return Date</label>
                                        <input type="date" id="returnDate" class="form-control" />
                                    </div>
                                </div>
                                <div class="col-md-9 col-sm-6 col-xs-12">
                                    <div class="form-group">
                                        <label for="note">Note (optional)</label>
                                        <textarea id="note" class="form-control" rows="1" maxlength="250" placeholder="Reason or remarks of the customer"></textarea>
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div class="x_panel so-section" id="itemsPanel">
                        <div class="x_title">
                            <h2><i class="fa fa-list"></i> Items <span class="badge" id="lblCount">0</span>
                                <i class="fa fa-info-circle text-muted" title="The batch lines of the selected delivered invoice. Enter a whole quantity to return. A line can give back no more than what the invoice sold of its batch minus what earlier returns hold. Rate, discount and tax are those of the invoice. Good condition items go back to stock when the return is received."></i>
                                <small id="selectionSummary" class="text-muted">No items selected.</small></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div id="itemsBusy" class="busy" style="display: none;"><i class="fa fa-spinner fa-spin"></i> Loading the invoice...</div>
                            <div class="items-scroll">
                                <table class="table table-bordered table-hover" id="returnItems">
                                    <thead>
                                        <tr>
                                            <th>#</th>
                                            <th>Item</th>
                                            <th>Batch</th>
                                            <th>UOM</th>
                                            <th class="text-right">Sold</th>
                                            <th class="text-right" title="Returned on this invoice so far, cancelled returns included (the save procedure counts them too)">Returned*</th>
                                            <th class="text-right">Max Return</th>
                                            <th class="text-right">Rate</th>
                                            <th class="text-right">Disc %</th>
                                            <th class="text-right">Tax %</th>
                                            <th class="text-right">Return Qty</th>
                                            <th>Reason</th>
                                            <th class="text-right">Amount</th>
                                        </tr>
                                    </thead>
                                    <tbody>
                                        <tr class="empty-row"><td colspan="13" class="text-center text-muted">Select the warehouse, the customer and the invoice to return goods against.</td></tr>
                                    </tbody>
                                </table>
                            </div>
                            <div class="totals-bar">
                                <span><span class="lbl">Lines</span><b id="tLines">0</b></span>
                                <span><span class="lbl">Taxable value</span><b id="tTaxable">0.00</b></span>
                                <span><span class="lbl">Tax</span><b id="tTax">0.00</b></span>
                                <span><span class="lbl">Return total</span><b id="tTotal">0.00</b></span>
                                <button type="button" id="btnSave" class="btn btn-primary" disabled="disabled"><i class="fa fa-save"></i> Save Sales Return</button>
                            </div>
                        </div>
                    </div>
                    <% } else { %>
                    <div class="x_panel so-section">
                        <div class="x_title">
                            <h2><i class="fa fa-pencil"></i> Return Details <span id="statusInfo" style="margin-left: 10px;"></span></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="row">
                                <div class="col-md-3 col-sm-6 col-xs-12"><div class="form-group"><label>Return No.</label><div class="fixed-box" id="editNumber">-</div></div></div>
                                <div class="col-md-3 col-sm-6 col-xs-12"><div class="form-group"><label>Warehouse</label><div class="fixed-box" id="editBranch">-</div></div></div>
                                <div class="col-md-3 col-sm-6 col-xs-12"><div class="form-group"><label>Customer</label><div class="fixed-box" id="editCustomer">-</div></div></div>
                                <div class="col-md-3 col-sm-6 col-xs-12"><div class="form-group"><label>Against Invoice</label><div class="fixed-box" id="editInvoice">-</div></div></div>
                                <div class="col-md-3 col-sm-6 col-xs-12"><div class="form-group"><label>Return Date</label><div class="fixed-box" id="editDate">-</div></div></div>
                                <div class="col-md-9 col-sm-6 col-xs-12">
                                    <div class="form-group">
                                        <label for="note">Note</label>
                                        <textarea id="note" class="form-control" rows="1" maxlength="250"></textarea>
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div class="x_panel so-section" id="editPanel" style="display: none;">
                        <div class="x_title">
                            <h2><i class="fa fa-list"></i> Items <span class="badge" id="lblCount">0</span>
                                <i class="fa fa-info-circle text-muted" title="Change a quantity, the reason, or remove an item until the return is received. Nothing is posted before that. A raised quantity needs sold quantity left on the invoice."></i>
                                <small id="selectionSummary" class="text-muted"></small></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="items-scroll">
                                <table class="table table-bordered table-hover" id="editItems">
                                    <thead>
                                        <tr>
                                            <th>#</th>
                                            <th>Item</th>
                                            <th>Batch</th>
                                            <th>UOM</th>
                                            <th class="text-right">Returned</th>
                                            <th class="text-right">Max Qty</th>
                                            <th class="text-right">New Qty</th>
                                            <th>Reason</th>
                                            <th class="text-right">Rate</th>
                                            <th class="text-right">Tax %</th>
                                            <th class="text-right">Amount</th>
                                            <th></th>
                                        </tr>
                                    </thead>
                                    <tbody></tbody>
                                </table>
                            </div>
                            <div class="totals-bar">
                                <span><span class="lbl">Lines kept</span><b id="tLines">0</b></span>
                                <span><span class="lbl">Taxable value</span><b id="tTaxable">0.00</b></span>
                                <span><span class="lbl">Tax</span><b id="tTax">0.00</b></span>
                                <span><span class="lbl">Return total</span><b id="tTotal">0.00</b></span>
                                <a href="list_salesreturns.aspx" class="btn btn-default">Cancel</a>
                                <button type="button" id="btnSave" class="btn btn-primary" disabled="disabled"><i class="fa fa-save"></i> Save Changes</button>
                            </div>
                        </div>
                    </div>
                    <% } %>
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
            var cfg = { token: '<%= SessionToken %>', editId: <%= EditId %>, customerId: <%= CustomerId %>, invoiceId: <%= InvoiceId %> };
            var page = 'salesreturn.aspx/';
            var saving = false, finished = false, ctxSeq = 0, invSeq = 0;
            var REASONS = [[0, 'Damaged'], [1, 'Expired'], [2, 'Good condition']];

            function money(n) { return (isFinite(n) ? n : 0).toFixed(2); }
            function num(n) { return String(Math.round(n * 1000) / 1000); }

            function showMessage(type, text) {
                $('#returnMessage').html($('<div class="alert"></div>').addClass('alert-' + type).text(text));
                $('html, body').animate({ scrollTop: $('#returnMessage').offset().top - 80 }, 200);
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

            // A whole quantity greater than zero.
            function parseQty(text) {
                text = $.trim(text);
                var q = parseInt(text, 10);
                return { empty: text === '', valid: /^\d+$/.test(text) && isFinite(q) && q > 0, qty: q };
            }

            // The line amounts as the server stores them: discount, taxable value, tax and total each rounded to 2 decimals.
            function r2(n) { return Math.round((n + 1e-9) * 100) / 100; }
            function lineAmounts(qty, price, disc, taxRate, cess) {
                var gross = price * qty, taxable = r2(gross - gross * disc / 100);
                var tax = r2(taxable * taxRate / 100 * (1 + cess / 100));
                return { taxable: taxable, tax: tax, total: r2(taxable + tax) };
            }

            function reasonSelect(value) {
                var s = $('<select class="form-control input-sm reason"></select>');
                $.each(REASONS, function (i, r) { s.append($('<option></option>').val(r[0]).text(r[1])); });
                return s.val(value);
            }

            function afterSave(r, okText) {
                saving = false;
                $('#btnSave').prop('disabled', false);
                Unloading();
                if (r.ok) {
                    finished = true;
                    $('#btnSave').prop('disabled', true);
                    showMessage('success', r.message || okText);
                    $('#returnMessage .alert').append(' <a href="manage_salesreturns.aspx?returnId=' + r.id + '"><i class="fa fa-eye"></i> View</a> | <a href="PrintSalesReturn.aspx?id=' + r.id
                        + '" target="_blank"><i class="fa fa-print"></i> Print</a> | <a href="list_salesreturns.aspx">Sales returns</a>' + (cfg.editId ? '' : ' | <a href="salesreturn.aspx">New sales return</a>'));
                    return true;
                }
                showMessage('danger', r.message || 'The return could not be saved.');
                return false;
            }

            if (cfg.editId > 0) { initEdit(); } else { initNew(); }

            // ---------- new return ----------
            function initNew() {
                var ctx = null, customer = null, invoices = [], inv = null, lines = [], wantInvoice = 0;
                (function () {
                    var n = new Date(), p = function (x) { return (x < 10 ? '0' : '') + x; };
                    $('#returnDate').val(n.getFullYear() + '-' + p(n.getMonth() + 1) + '-' + p(n.getDate()));
                })();

                function branchId() { return parseInt($('#branch').val(), 10) || 0; }

                function resetItems(text) {
                    lines = []; inv = null;
                    $('#returnItems tbody').empty().append($('<tr class="empty-row"></tr>').append($('<td colspan="13" class="text-center text-muted"></td>')
                        .text(text || 'Select the warehouse, the customer and the invoice to return goods against.')));
                    recalc();
                }

                function loadContext() {
                    var b = branchId(), my = ++ctxSeq;
                    ctx = null;
                    recalc();
                    if (!b) return;
                    call('getContext', { branchId: b }, function (r) {
                        if (my !== ctxSeq) return;
                        ctx = r;
                        if (!r.ok) { showMessage('danger', r.message || 'The warehouse could not be checked.'); recalc(); return; }
                        $('#returnDate').attr('max', r.today);
                        if (!$('#returnDate').val() || $('#returnDate').val() > r.today) $('#returnDate').val(r.today);
                        recalc();
                    }, function () { if (my === ctxSeq) showMessage('danger', 'The warehouse could not be checked. Please try again.'); });
                }

                function loadInvoices() {
                    var b = branchId(), sel = $('#invoice').empty();
                    invoices = [];
                    resetItems();
                    if (!b || !customer) {
                        sel.append($('<option></option>').val('').text('-- Select the warehouse and customer first --')).prop('disabled', true);
                        return;
                    }
                    sel.append($('<option></option>').val('').text('Loading invoices...')).prop('disabled', true);
                    var my = ++invSeq;
                    call('getInvoices', { branchId: b, customerId: customer.id }, function (r) {
                        if (my !== invSeq) return;
                        sel.empty();
                        if (!r.ok) { sel.append($('<option></option>').val('').text('-- Invoices could not be loaded --')); showMessage('danger', r.message || 'The invoices could not be loaded.'); return; }
                        invoices = r.invoices;
                        if (!invoices.length) { sel.append($('<option></option>').val('').text('-- No delivered invoice of this customer in this warehouse has anything left to return --')); return; }
                        sel.append($('<option></option>').val('').text('-- Select the invoice --'));
                        $.each(invoices, function (i, p) {
                            sel.append($('<option></option>').val(p.smId).text('#' + p.invoice + ' | ' + p.date + ' | ' + money(p.amount) + ' | ' + p.returnable + ' line(s) returnable'));
                        });
                        sel.prop('disabled', false);
                        if (wantInvoice) {
                            var w = wantInvoice;
                            wantInvoice = 0;
                            if (sel.find('option[value="' + w + '"]').length) { sel.val(w).trigger('change'); }
                            else { showMessage('warning', 'That invoice has nothing left to return.'); }
                        }
                    }, function () { sel.empty().append($('<option></option>').val('').text('-- Invoices could not be loaded --')); });
                }

                var custSeq = 0;
                function dash(s) { return s ? $('<span></span>').text(s) : $('<span class="text-muted">-</span>'); }

                // The card shows what the search returned at once, then the purchase/return history and credit once loaded.
                function renderCustomer(c, stats) {
                    $('#ccName').empty().append($('<a target="_blank"></a>').attr('href', '../Web_Customer/managecustomers.aspx?cusId=' + encodeURIComponent(c.id)).text(c.name))
                        .append($('<span class="sub-note"></span>').text('#' + c.id + (c.since ? ' | customer since ' + c.since : '')));
                    var addr = $.trim(c.address), place = $.grep([c.city, c.state, c.pin], function (x) { return $.trim(x) !== ''; }).join(', ');
                    $('#ccAddress').empty().append(dash(addr)).append(place && addr.indexOf(place) < 0 ? $('<span class="sub-note"></span>').text(place) : null);
                    $('#ccContact').empty().append(dash(c.phone)).append(c.email ? $('<span class="sub-note"></span>').text(c.email) : null);
                    $('#ccTax').empty().append(dash((c.gst ? 'GST ' + c.gst : '') + (c.gst && c.pan ? ' | ' : '') + (c.pan ? 'PAN ' + c.pan : '')));
                    $('#ccBalance').text(money(c.balance));
                    var cr = $('#ccCredit').empty();
                    if (c.creditLimit > 0) {
                        cr.text(money(c.creditLimit) + (c.creditPeriod ? ' for ' + c.creditPeriod + ' days' : ''));
                        if (c.balance > c.creditLimit) cr.append($('<span class="sub-note over"></span>').text('Over the limit by ' + money(c.balance - c.creditLimit)));
                        else cr.append($('<span class="sub-note"></span>').text('Available ' + money(c.creditLimit - c.balance)));
                    } else { cr.append(dash('')); }
                    if (stats) {
                        $('#ccInvoices').empty().append(document.createTextNode(stats.invoices + (stats.invoices ? ' worth ' + money(stats.invoiced) : '')))
                            .append(stats.lastInvoice ? $('<span class="sub-note"></span>').text('last on ' + stats.lastInvoice) : null);
                        $('#ccReturns').empty().append(document.createTextNode(stats.returns + (stats.returns ? ' worth ' + money(stats.returned) : '')))
                            .append(stats.lastReturn ? $('<span class="sub-note"></span>').text('last on ' + stats.lastReturn) : null);
                    } else {
                        $('#ccInvoices, #ccReturns').html('<span class="text-muted">Loading...</span>');
                    }
                    $('#customerCard').show();
                }

                function selectCustomer(c) {
                    customer = c;
                    $('#customerSearch').val(c.name);
                    $('#customerResults').hide();
                    renderCustomer(c, null);
                    var my = ++custSeq;
                    call('getCustomer', { customerId: c.id }, function (r) {
                        if (my !== custSeq || !customer || customer.id !== c.id || !r.ok) return;
                        customer = r.customer;
                        renderCustomer(r.customer, r.stats);
                    }, function () { if (my === custSeq) $('#ccInvoices, #ccReturns').html('<span class="text-muted">-</span>'); });
                    $('#returnMessage').empty();
                    loadInvoices();
                }

                $('#branch').on('change', function () {
                    $('#returnMessage').empty();
                    loadContext();
                    loadInvoices();
                });

                var searchTimer = null, searchSeq = 0;
                $('#customerSearch').on('input focus', function () {
                    if (customer && $(this).val() !== customer.name) { customer = null; ++custSeq; $('#customerCard').hide(); loadInvoices(); }
                    clearTimeout(searchTimer);
                    var term = $.trim($(this).val());
                    searchTimer = setTimeout(function () {
                        var my = ++searchSeq;
                        call('searchCustomers', { term: term }, function (r) {
                            if (my !== searchSeq) return;
                            var box = $('#customerResults').empty();
                            if (!r.ok) { box.append($('<div class="list-group-item text-danger"></div>').text(r.message || 'The search failed.')).show(); return; }
                            if (!r.customers.length) { box.append($('<div class="list-group-item text-muted"></div>').text('No customer found.')).show(); return; }
                            $.each(r.customers, function (i, c) {
                                var a = $('<a class="list-group-item"></a>').data('customer', c);
                                a.append($('<span></span>').text(c.name)).append($('<span class="sub"></span>').text((c.city || '') + (c.gst ? ' | GST ' + c.gst : '') + (c.phone ? ' | ' + c.phone : '')));
                                box.append(a);
                            });
                            box.show();
                        }, function () { $('#customerResults').hide(); });
                    }, 250);
                });
                $(document).on('click', function (e) { if (!$(e.target).closest('.customer-search').length) $('#customerResults').hide(); });
                $('#customerResults').on('click', '.list-group-item', function () {
                    var c = $(this).data('customer');
                    if (c) selectCustomer(c);
                });

                $('#invoice').on('change', function () {
                    $('#returnMessage').empty();
                    var id = parseInt($(this).val(), 10) || 0;
                    resetItems();
                    if (!id) return;
                    inv = null;
                    $.each(invoices, function (i, p) { if (p.smId === id) inv = p; });
                    if (inv) $('#returnDate').attr('min', inv.date);
                    $('#itemsBusy').show();
                    call('getInvoiceLines', { branchId: branchId(), customerId: customer.id, smId: id }, function (r) {
                        $('#itemsBusy').hide();
                        if (!r.ok) { showMessage('danger', r.message || 'The invoice could not be loaded.'); return; }
                        lines = r.lines;
                        var body = $('#returnItems tbody').empty();
                        $.each(lines, function (i, l) {
                            var tr = $('<tr class="tr-row"></tr>').data('row', l);
                            var name = $('<td></td>').text(l.name).append(l.dim ? $('<span class="sub-note item-dim"></span>').text(l.dim) : null).append($('<span class="sub-note"></span>').text(l.code));
                            var maxCell = $('<td class="text-right"></td>').append($('<b></b>').text(l.max));
                            if (l.max < 1) maxCell.append($('<span class="row-note"></span>').text(l.factor <= 0 ? 'No stock record' : 'Already returned'));
                            tr.append($('<td class="line-no"></td>').text(i + 1)).append(name).append($('<td></td>').text(l.batch)).append($('<td></td>').text(l.uom))
                                .append($('<td class="text-right"></td>').text(num(l.sold))).append($('<td class="text-right"></td>').text(num(l.returned)))
                                .append(maxCell)
                                .append($('<td class="text-right"></td>').text(money(l.price))).append($('<td class="text-right"></td>').text(num(l.discountRate)))
                                .append($('<td class="text-right"></td>').text(num(l.taxRate) + (l.cess ? ' +' + num(l.cess) + '% cess' : '')))
                                .append($('<td class="text-right"></td>').append($('<input type="number" class="form-control input-sm qty-input" min="1" step="1" />').attr('max', l.max).prop('disabled', l.max < 1)))
                                .append($('<td></td>').append(reasonSelect(0).prop('disabled', l.max < 1)))
                                .append($('<td class="text-right line-value">0.00</td>'));
                            body.append(tr);
                        });
                        recalc();
                    }, function () { $('#itemsBusy').hide(); showMessage('danger', 'The invoice could not be loaded. Please try again.'); });
                });

                $('#returnItems').on('input change', '.qty-input, .reason', recalc);

                // Rows with a quantity are the return; a quantity above the line's maximum is an error.
                function recalc() {
                    var selected = 0, invalid = 0, taxable = 0, tax = 0, total = 0, n = 0;
                    $('#returnItems tr.tr-row').each(function () {
                        var tr = $(this), l = tr.data('row'), q = parseQty(tr.find('.qty-input').val());
                        tr.removeClass('row-error').find('.line-no').text(++n);
                        if (q.empty) { tr.find('.line-value').text('0.00'); return; }
                        if (!q.valid || q.qty > l.max) { invalid++; tr.addClass('row-error'); tr.find('.line-value').text('0.00'); return; }
                        selected++;
                        var a = lineAmounts(q.qty, l.price, l.discountRate, l.taxRate, l.cess);
                        taxable += a.taxable; tax += a.tax; total += a.total;
                        tr.find('.line-value').text(money(a.total));
                    });
                    $('#lblCount').text(n);
                    $('#tLines').text(selected);
                    $('#tTaxable').text(money(taxable));
                    $('#tTax').text(money(tax));
                    $('#tTotal').text(money(total));
                    $('#selectionSummary').text(invalid ? 'Fix the highlighted quantities.' : (selected > 0 ? selected + ' line(s) selected' : 'No items selected.'));
                    $('#btnSave').prop('disabled', !(ctx && ctx.ok && customer && inv && !saving && !finished && selected > 0 && invalid === 0));
                    return { selected: selected, invalid: invalid };
                }

                function readLines() {
                    var out = [];
                    $('#returnItems tr.tr-row').each(function () {
                        var tr = $(this), l = tr.data('row'), q = parseQty(tr.find('.qty-input').val());
                        if (q.valid) out.push({ siId: l.siId, qty: q.qty, type: parseInt(tr.find('.reason').val(), 10) });
                    });
                    return out;
                }

                $('#btnSave').on('click', function () {
                    if (saving || finished) return;
                    $('#returnMessage').empty();
                    if (!ctx || !ctx.ok) { showMessage('warning', (ctx && ctx.message) || 'Select the warehouse.'); return; }
                    if (!customer) { showMessage('warning', 'Select the customer.'); return; }
                    if (!inv) { showMessage('warning', 'Select the invoice to return goods against.'); return; }
                    var d = $('#returnDate').val();
                    if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) { showMessage('warning', 'Select the return date.'); return; }
                    if (d > ctx.today) { showMessage('warning', 'The return date cannot be later than today.'); return; }
                    if (d < inv.date) { showMessage('warning', 'The return date cannot be earlier than the invoice date (' + inv.date + ').'); return; }
                    var t = recalc();
                    if (t.invalid > 0) { showMessage('danger', 'Enter a whole quantity greater than zero, not above the maximum of its line.'); return; }
                    if (t.selected === 0) { showMessage('warning', 'Enter the return quantity of at least one item.'); return; }
                    var req = { branchId: branchId(), customerId: customer.id, smId: inv.smId, sessionId: cfg.token, returnDate: d, description: $.trim($('#note').val()), lines: readLines() };
                    bootbox.confirm('Save a return of ' + req.lines.length + ' line(s) worth ' + $('#tTotal').text() + ' from ' + customer.name + '? It is saved as Initiated: the stock and the customer account change when the return is received.', function (ok) {
                        if (!ok || saving || finished) return;
                        saving = true;
                        $('#btnSave').prop('disabled', true);
                        loading();
                        call('saveReturn', { request: req }, function (r) {
                            if (afterSave(r, 'The sales return was saved.')) {
                                $('#branch, #customerSearch, #invoice, #returnDate, #note').prop('disabled', true);
                                $('#returnItems .qty-input, #returnItems .reason').prop('disabled', true);
                            }
                        }, function () {
                            saving = false; Unloading();
                            $('#btnSave').prop('disabled', false);
                            showMessage('danger', 'The return could not be saved. Check the Sales Returns list before trying again.');
                        });
                    });
                });

                resetItems();
                if ($('#branch').val()) { loadContext(); }
                if (cfg.invoiceId > 0) {
                    // Opened for one invoice: its warehouse and customer are selected, then the invoice.
                    call('getInvoiceInfo', { smId: cfg.invoiceId }, function (r) {
                        if (!r.ok) { showMessage('danger', r.message || 'The invoice cannot be returned.'); return; }
                        $('#branch').val(r.branchId);
                        wantInvoice = r.smId;
                        loadContext();
                        selectCustomer(r.customer);
                    }, function () { showMessage('danger', 'The invoice could not be loaded. Please try again.'); });
                } else if (cfg.customerId > 0) {
                    call('getCustomer', { customerId: cfg.customerId }, function (r) { if (r.ok) selectCustomer(r.customer); }, function () { });
                }
            }

            // ---------- edit a return that is still Initiated ----------
            function initEdit() {
                var r0 = null;
                $('#editPanel').hide();
                loading();
                call('getReturn', { srmId: cfg.editId }, function (r) {
                    Unloading();
                    if (!r.ok) { showMessage('danger', r.message || 'The return could not be loaded.'); return; }
                    $('#editNumber').text(r.number);
                    $('#editBranch').text(r.branch.name);
                    $('#editCustomer').text(r.customer.name);
                    $('#editInvoice').text(r.invoice.id > 0 ? '#' + r.invoice.number + (r.invoice.date ? ' (' + r.invoice.date + ')' : '') : '-');
                    $('#editDate').text(r.date.substring(0, 10));
                    $('#note').val(r.note);
                    if (!r.canEdit) {
                        $('#note').prop('disabled', true);
                        showMessage('warning', r.legacy ? 'This return was made before batch tracking (or without an invoice) and cannot be edited here.'
                            : (r.status === 1 ? 'You are not allowed to edit this sales return.' : 'Only an Initiated return can be edited. This one is ' + ['', 'Initiated', 'Received', 'Approved', 'Cancelled'][r.status] + '.'));
                        return;
                    }
                    r0 = r;
                    var body = $('#editItems tbody').empty();
                    $.each(r.lines, function (i, l) {
                        var tr = $('<tr class="tr-row"></tr>').data('row', l).attr('data-id', l.sriId);
                        var name = $('<td></td>').text(l.item).append(l.dim ? $('<span class="sub-note item-dim"></span>').text(l.dim) : null).append($('<span class="sub-note"></span>').text(l.code));
                        tr.append($('<td class="line-no"></td>').text(i + 1)).append(name).append($('<td></td>').text(l.batch)).append($('<td></td>').text(l.uom))
                            .append($('<td class="text-right"></td>').text(l.qty))
                            .append($('<td class="text-right"></td>').append($('<b></b>').text(l.max)))
                            .append($('<td class="text-right"></td>').append($('<input type="number" class="form-control input-sm qty-input" min="1" step="1" />').attr('max', l.max).val(l.qty)))
                            .append($('<td></td>').append(reasonSelect(l.type)))
                            .append($('<td class="text-right"></td>').text(money(l.price)))
                            .append($('<td class="text-right"></td>').text(num(l.taxRate) + (l.cess ? ' +' + num(l.cess) + '% cess' : '')))
                            .append($('<td class="text-right line-value"></td>'))
                            .append($('<td class="text-right"></td>').append($('<button type="button" class="btn btn-default btn-xs toggle-line"><i class="fa fa-trash"></i> Remove</button>')));
                        body.append(tr);
                    });
                    $('#editPanel').show();
                    recalc();
                }, function () { Unloading(); showMessage('danger', 'The return could not be loaded. Please try again.'); });

                $('#editItems').on('click', '.toggle-line', function () {
                    var tr = $(this).closest('tr'), removed = !tr.hasClass('row-removed');
                    tr.toggleClass('row-removed', removed);
                    tr.find('.qty-input, .reason').prop('disabled', removed);
                    $(this).html(removed ? '<i class="fa fa-undo"></i> Restore' : '<i class="fa fa-trash"></i> Remove');
                    recalc();
                });
                $('#editItems').on('input change', '.qty-input, .reason', recalc);
                $('#note').on('input', recalc);

                // A kept line must have a valid quantity up to its maximum; at least one line must remain and something must change.
                function recalc() {
                    if (!r0) return { kept: 0, invalid: 0, changed: 0 };
                    var kept = 0, invalid = 0, changed = $.trim($('#note').val()) !== $.trim(r0.note) ? 1 : 0, taxable = 0, tax = 0, total = 0;
                    $('#editItems tr.tr-row').each(function () {
                        var tr = $(this), l = tr.data('row');
                        tr.removeClass('row-error');
                        if (tr.hasClass('row-removed')) { changed++; tr.find('.line-value').text('0.00'); return; }
                        var q = parseQty(tr.find('.qty-input').val());
                        if (!q.valid || q.qty > l.max) { invalid++; tr.addClass('row-error'); tr.find('.line-value').text('0.00'); return; }
                        kept++;
                        if (q.qty !== l.qty || parseInt(tr.find('.reason').val(), 10) !== l.type) changed++;
                        var a = lineAmounts(q.qty, l.price, l.discountRate, l.taxRate, l.cess);
                        taxable += a.taxable; tax += a.tax; total += a.total;
                        tr.find('.line-value').text(money(a.total));
                    });
                    $('#lblCount').text($('#editItems tr.tr-row').length);
                    $('#tLines').text(kept);
                    $('#tTaxable').text(money(taxable));
                    $('#tTax').text(money(tax));
                    $('#tTotal').text(money(total));
                    $('#selectionSummary').text(invalid ? 'Fix the highlighted quantities.' : (kept === 0 ? 'At least one item must remain. To remove all, cancel the return.' : (changed ? 'Changes to save.' : 'No changes.')));
                    $('#btnSave').prop('disabled', !(!saving && !finished && invalid === 0 && kept > 0 && changed > 0));
                    return { kept: kept, invalid: invalid, changed: changed };
                }

                $('#btnSave').on('click', function () {
                    if (saving || finished || !r0) return;
                    $('#returnMessage').empty();
                    var t = recalc();
                    if (t.invalid > 0) { showMessage('danger', 'Enter a whole quantity greater than zero, not above the maximum of its line.'); return; }
                    if (t.kept === 0) { showMessage('warning', 'A return must keep at least one item. To remove it all, cancel the return.'); return; }
                    if (t.changed === 0) { showMessage('warning', 'Nothing was changed.'); return; }
                    var out = [];
                    $('#editItems tr.tr-row').not('.row-removed').each(function () {
                        var tr = $(this), l = tr.data('row'), q = parseQty(tr.find('.qty-input').val());
                        out.push({ sriId: l.sriId, qty: q.qty, type: parseInt(tr.find('.reason').val(), 10) });
                    });
                    var req = { srmId: cfg.editId, version: r0.version, description: $.trim($('#note').val()), lines: out };
                    bootbox.confirm('Save the changes to this sales return?', function (ok) {
                        if (!ok || saving || finished) return;
                        saving = true;
                        $('#btnSave').prop('disabled', true);
                        loading();
                        call('updateReturn', { request: req }, function (r) {
                            if (afterSave(r, 'The sales return was updated.')) {
                                $('#note').prop('disabled', true);
                                $('#editItems .qty-input, #editItems .reason, #editItems .toggle-line').prop('disabled', true);
                            }
                        }, function () {
                            saving = false; Unloading();
                            $('#btnSave').prop('disabled', false);
                            showMessage('danger', 'The return could not be updated. Reload the page and check it before trying again.');
                        });
                    });
                });
            }
        });
    </script>
    <% } %>
</body>
</html>
