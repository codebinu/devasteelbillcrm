<%@ Page Language="C#" AutoEventWireup="true" CodeFile="intra_stock_transfer.aspx.cs" Inherits="web_sales_intra_stock_transfer" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Intra Out | Invoice Me</title>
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
        #transferMessage .alert { margin-bottom: 15px; }
        .busy { color: #777; padding: 8px 0; }

        .type-pill { display: inline-block; padding: 3px 12px; border-radius: 12px; font-size: 12px; font-weight: 600; line-height: 1.4; color: #fff !important; background: #1c8f77; vertical-align: middle; }
        .wh-fixed { padding: 7px 10px; background: #f7fbfd; border: 1px solid #e6e9ed; border-radius: 3px; min-height: 34px; }
        .wh-fixed small { color: #73879c; margin-left: 6px; }

        .item-search { position: relative; }
        #itemResults { position: absolute; z-index: 20; left: 0; right: 0; top: 100%; max-height: 300px; overflow-y: auto; box-shadow: 0 4px 10px rgba(0,0,0,.15); display: none; background: #fff; }
        #itemResults .list-group-item { cursor: pointer; padding: 8px 12px; }
        #itemResults .list-group-item:hover { background: #eef6fb; }
        #itemResults .sub { display: block; font-size: 11px; color: #73879c; }
        #itemResults .free { float: right; font-weight: 600; color: #1c8f77; }

        .items-scroll { overflow: auto; min-height: 220px; max-height: calc(100vh - 380px); }
        .items-scroll table { margin-bottom: 0; }
        .items-scroll thead th { position: sticky; top: 0; z-index: 2; background: #f1eeee; color: #525252; }
        #transferItems td, #transferItems th, #editItems td, #editItems th { padding: 8px; vertical-align: middle; }
        #transferItems .qty-input, #editItems .qty-input { width: 110px; text-align: right; }
        #transferItems .form-control, #editItems .form-control { height: 30px; }
        tr.item-head td { background: #e9f3f8; color: #2a3f54; font-weight: 600; border-top: 2px solid #1e99c7; }
        tr.item-head .sub { font-weight: normal; color: #73879c; margin-left: 12px; }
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
                                    <label style="font-weight: bold; font-size: 16px;"><%= EditId > 0 ? "Intra Stock Transfer - Edit Intra Out #" + EditId : "Intra Stock Transfer - Intra Out" %></label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <a href="intra_stock_transfer_list.aspx" class="btn btn-default btn-sm" style="margin: 0;"><i class="fa fa-list"></i> Transfers</a>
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
                    <div id="transferMessage"></div>

                    <% if (EditId == 0) { %>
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
                                            <% foreach (IntraWarehouse w in Warehouses.sources) { %>
                                            <option value="<%= w.branchId %>"><%= Enc(w.name) %></option>
                                            <% } %>
                                        </select>
                                        <% if (Warehouses.sources.Count == 0) { %><span class="help-block text-danger">No warehouse is assigned to your user.</span><% } %>
                                    </div>
                                </div>
                                <div class="col-md-5 col-sm-6 col-xs-12">
                                    <div class="form-group">
                                        <label for="targetBranch">Target Warehouse (same state)</label>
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
                        </div>
                    </div>

                    <div class="x_panel so-section" id="itemsPanel">
                        <div class="x_title">
                            <h2><i class="fa fa-list"></i> Items <span class="badge" id="lblCount">0</span>
                                <i class="fa fa-info-circle text-muted" title="Search an item of the source warehouse. Its batches are listed with the stock, the active reservations and the free stock. Only the free stock (stock minus reservations) can be transferred."></i>
                                <small id="selectionSummary" class="text-muted">No items selected.</small></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="row">
                                <div class="col-md-6 col-sm-12 col-xs-12">
                                    <div class="form-group item-search">
                                        <label for="itemSearch">Add Item</label>
                                        <div class="input-group">
                                            <span class="input-group-addon"><i class="fa fa-search"></i></span>
                                            <input type="text" id="itemSearch" class="form-control" placeholder="Select the source warehouse, then search an item by name or code" disabled="disabled" autocomplete="off" />
                                        </div>
                                        <div id="itemResults" class="list-group"></div>
                                    </div>
                                </div>
                            </div>
                            <div id="itemsBusy" class="busy" style="display: none;"><i class="fa fa-spinner fa-spin"></i> Loading batches...</div>
                            <div class="items-scroll">
                                <table class="table table-bordered table-hover" id="transferItems">
                                    <thead>
                                        <tr>
                                            <th>#</th>
                                            <th>Batch</th>
                                            <th>UOM</th>
                                            <th class="text-right">In Stock</th>
                                            <th class="text-right">Reserved</th>
                                            <th class="text-right">Free (Transferable)</th>
                                            <th class="text-right">Transfer Qty</th>
                                            <th class="text-right">Value</th>
                                        </tr>
                                    </thead>
                                    <tbody>
                                        <tr class="empty-row"><td colspan="8" class="text-center text-muted">Select the source warehouse and add the items to transfer.</td></tr>
                                    </tbody>
                                </table>
                            </div>
                            <div class="totals-bar">
                                <span><span class="lbl">Batch lines</span><b id="tLines">0</b></span>
                                <span><span class="lbl">Value at batch cost</span><b id="tValue">0.00</b></span>
                                <button type="button" id="btnSave" class="btn btn-primary" disabled="disabled"><i class="fa fa-truck"></i> Dispatch Transfer</button>
                            </div>
                        </div>
                    </div>
                    <% } else { %>
                    <div class="x_panel so-section">
                        <div class="x_title">
                            <h2><i class="fa fa-pencil"></i> Transfer Details <span id="typeInfo" style="margin-left: 10px;"></span></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="row">
                                <div class="col-md-4 col-sm-6 col-xs-12"><div class="form-group"><label>Source Warehouse</label><div class="wh-fixed" id="editFrom">-</div></div></div>
                                <div class="col-md-5 col-sm-6 col-xs-12"><div class="form-group"><label>Target Warehouse</label><div class="wh-fixed" id="editTo">-</div></div></div>
                                <div class="col-md-3 col-sm-12 col-xs-12"><div class="form-group"><label>Transfer Date</label><div class="wh-fixed" id="editDate">-</div></div></div>
                            </div>
                        </div>
                    </div>

                    <div class="x_panel so-section" id="editPanel" style="display: none;">
                        <div class="x_title">
                            <h2><i class="fa fa-list"></i> Items <span class="badge" id="lblCount">0</span>
                                <i class="fa fa-info-circle text-muted" title="Change a quantity or remove an item until the transfer is received. A quantity can be raised by no more than the free stock of its batch (stock minus reservations); a lowered quantity or removed item returns to the source warehouse."></i>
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
                                            <th class="text-right">Dispatched</th>
                                            <th class="text-right">Free Now</th>
                                            <th class="text-right">Max Qty</th>
                                            <th class="text-right">New Qty</th>
                                            <th class="text-right">Value</th>
                                            <th></th>
                                        </tr>
                                    </thead>
                                    <tbody></tbody>
                                </table>
                            </div>
                            <div class="totals-bar">
                                <span><span class="lbl">Lines kept</span><b id="tLines">0</b></span>
                                <span><span class="lbl">Value at batch cost</span><b id="tValue">0.00</b></span>
                                <a href="intra_stock_transfer_list.aspx" class="btn btn-default">Cancel</a>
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
            var cfg = { token: '<%= SessionToken %>', editId: <%= EditId %> };
            var page = 'intra_stock_transfer.aspx/';
            var saving = false, finished = false, seq = 0;

            function money(n) { return (isFinite(n) ? n : 0).toFixed(2); }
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

            // A quantity of up to three decimals, greater than zero.
            function parseQty(text) {
                text = $.trim(text);
                var q = parseFloat(text);
                return { empty: text === '', valid: /^\d+(?:\.\d{1,3})?$/.test(text) && isFinite(q) && q > 0, qty: q };
            }

            function afterSave(r, okText) {
                saving = false;
                $('#btnSave').prop('disabled', false);
                Unloading();
                if (r.ok) {
                    finished = true;
                    $('#btnSave').prop('disabled', true);
                    showMessage('success', r.message || okText);
                    $('#transferMessage .alert').append(' <a href="intra_stock_print.aspx?stioId=' + (cfg.editId || r.id) + '" target="_blank"><i class="fa fa-print"></i> Print Delivery Challan</a> | <a href="intra_stock_transfer_list.aspx">View transfers</a>' + (cfg.editId ? '' : ' | <a href="intra_stock_transfer.aspx">New Intra Out</a>'));
                    return true;
                }
                showMessage('danger', r.message || 'The transfer could not be saved.');
                return false;
            }

            if (cfg.editId > 0) { initEdit(); } else { initNew(); }

            // ---------- new dispatch ----------
            function initNew() {
                var targets = <%= TargetsJson %>, sources = {}, ctx = null, rows = {};
                $('#sourceBranch option').each(function () { var v = parseInt($(this).val(), 10); if (v) sources[v] = null; });
                $.each(targets, function (i, w) { if (sources.hasOwnProperty(w.branchId)) sources[w.branchId] = w; });
                (function () {
                    var n = new Date(), p = function (x) { return (x < 10 ? '0' : '') + x; };
                    $('#transferDate').val(n.getFullYear() + '-' + p(n.getMonth() + 1) + '-' + p(n.getDate()));
                })();

                function sourceId() { return parseInt($('#sourceBranch').val(), 10) || 0; }
                function targetId() { return parseInt($('#targetBranch').val(), 10) || 0; }

                // Only warehouses of the source warehouse's own state are offered; the server checks it again.
                function fillTargets(s) {
                    var sel = $('#targetBranch').empty(), src = sources[s];
                    if (!s) { sel.append($('<option></option>').val('').text('-- Select the source warehouse first --')).prop('disabled', true); return; }
                    sel.append($('<option></option>').val('').text('-- Select target warehouse --'));
                    if (src && src.stateId) {
                        $.each(targets, function (i, w) {
                            if (w.branchId !== s && w.stateId === src.stateId) sel.append($('<option></option>').val(w.branchId).text(w.name));
                        });
                    }
                    if (sel.children().length < 2) {
                        sel.empty().append($('<option></option>').val('').text(src && src.stateId ? '-- No other warehouse in ' + src.stateName + ' --' : '-- Source warehouse state is not set --'));
                    }
                    sel.prop('disabled', sel.children().length < 2);
                }

                function resetItems() {
                    rows = {};
                    $('#transferItems tbody').empty().append($('<tr class="empty-row"></tr>').append($('<td colspan="8" class="text-center text-muted"></td>')
                        .text(sourceId() ? 'Search an item above to add its batches.' : 'Select the source warehouse and add the items to transfer.')));
                    recalc();
                }

                function loadContext() {
                    var s = sourceId(), t = targetId(), my = ++seq;
                    ctx = null;
                    $('#typeInfo').empty();
                    recalc();
                    if (!s || !t) return;
                    call('getContext', { sourceBranchId: s, targetBranchId: t }, function (r) {
                        if (my !== seq) return;
                        ctx = r;
                        if (!r.ok) { showMessage('danger', r.message || 'The warehouses could not be checked.'); recalc(); return; }
                        $('#typeInfo').append($('<span class="type-pill"></span>').text('Intra-state transfer | ' + (sources[s] ? sources[s].stateName : '') + ' | No tax'));
                        $('#transferDate').attr('max', r.today);
                        if (!$('#transferDate').val() || $('#transferDate').val() > r.today) $('#transferDate').val(r.today);
                        recalc();
                    }, function () {
                        if (my !== seq) return;
                        showMessage('danger', 'The warehouses could not be checked. Please try again.');
                    });
                }

                $('#sourceBranch').on('change', function () {
                    $('#transferMessage').empty();
                    var s = sourceId();
                    fillTargets(s);
                    $('#itemSearch').prop('disabled', !s).val('');
                    $('#itemResults').hide();
                    resetItems();
                    loadContext();
                });
                $('#targetBranch').on('change', function () { $('#transferMessage').empty(); loadContext(); });

                // Item picker: the items of the source warehouse that have free stock.
                var searchTimer = null, searchSeq = 0;
                $('#itemSearch').on('input focus', function () {
                    clearTimeout(searchTimer);
                    var term = $.trim($(this).val());
                    searchTimer = setTimeout(function () {
                        var s = sourceId(), my = ++searchSeq;
                        if (!s) return;
                        call('searchItems', { sourceBranchId: s, term: term }, function (r) {
                            if (my !== searchSeq) return;
                            var box = $('#itemResults').empty();
                            if (!r.ok) { box.append($('<div class="list-group-item text-danger"></div>').text(r.message || 'The search failed.')).show(); return; }
                            if (!r.items.length) { box.append($('<div class="list-group-item text-muted"></div>').text('No item with free stock found.')).show(); return; }
                            $.each(r.items, function (i, it) {
                                var a = $('<a class="list-group-item"></a>').data('item', it);
                                a.append($('<span class="free"></span>').text(qty3(it.free) + ' ' + it.uom));
                                a.append($('<span></span>').text(it.name)).append($('<span class="sub"></span>').text((it.code || '') + ' | ' + it.batches + ' batch(es) with free stock'));
                                box.append(a);
                            });
                            box.show();
                        }, function () { $('#itemResults').hide(); });
                    }, 250);
                });
                $(document).on('click', function (e) { if (!$(e.target).closest('.item-search').length) $('#itemResults').hide(); });
                $('#itemResults').on('click', '.list-group-item', function () {
                    var it = $(this).data('item');
                    $('#itemResults').hide();
                    if (!it) return;
                    $('#itemSearch').val('');
                    addItem(it);
                });

                function addItem(it) {
                    if (rows[it.itmId]) { showMessage('warning', it.name + ' is already in the list.'); return; }
                    $('#transferMessage').empty();
                    var s = sourceId();
                    $('#itemsBusy').show();
                    call('getBatches', { sourceBranchId: s, itmId: it.itmId }, function (r) {
                        $('#itemsBusy').hide();
                        if (s !== sourceId()) return;
                        if (!r.ok) { showMessage('danger', r.message || 'The batches could not be loaded.'); return; }
                        if (!r.batches.length) { showMessage('warning', 'No batch of ' + it.name + ' has stock in this warehouse.'); return; }
                        rows[it.itmId] = true;
                        var body = $('#transferItems tbody');
                        body.find('.empty-row').remove();
                        var head = $('<td colspan="8"></td>').append($('<span></span>').text(it.name)).append($('<span class="sub"></span>').text((it.code || '') + (it.uom ? ' | UOM: ' + it.uom : '')))
                            .append($('<button type="button" class="btn btn-link btn-xs pull-right drop-item" title="Remove this item"><i class="fa fa-times"></i> Remove</button>'));
                        body.append($('<tr class="item-head"></tr>').attr('data-item', it.itmId).append(head));
                        $.each(r.batches, function (i, b) {
                            var tr = $('<tr class="tr-row"></tr>').data('row', { itmId: it.itmId, batch: b }).attr('data-item', it.itmId);
                            var canMove = b.free > 0;
                            var batchCell = $('<td></td>').text(b.batchNo);
                            if (b.dim) batchCell.append($('<small class="text-muted item-dim" style="display:block"></small>').text(b.dim));
                            if (b.created) batchCell.append($('<span class="sub-note"></span>').text('Created ' + b.created));
                            if (!canMove) batchCell.append($('<span class="row-note"></span>').text('Fully reserved: nothing is free to transfer.'));
                            tr.append($('<td class="line-no"></td>')).append(batchCell).append($('<td></td>').text(it.uom))
                                .append($('<td class="text-right"></td>').text(qty3(b.onHand))).append($('<td class="text-right"></td>').text(qty3(b.reserved)))
                                .append($('<td class="text-right"></td>').html('<b></b>').find('b').text(qty3(b.free)).end())
                                .append($('<td class="text-right"></td>').append($('<input type="number" class="form-control input-sm qty-input" min="0.001" step="0.001" />').attr('max', b.free).prop('disabled', !canMove)))
                                .append($('<td class="text-right line-value">0.00</td>'));
                            body.append(tr);
                        });
                        recalc();
                    }, function () { $('#itemsBusy').hide(); showMessage('danger', 'The batches could not be loaded. Please try again.'); });
                }

                $('#transferItems').on('click', '.drop-item', function () {
                    var id = $(this).closest('tr').attr('data-item');
                    $('#transferItems tr[data-item="' + id + '"]').remove();
                    delete rows[id];
                    if (!$('#transferItems tr.tr-row').length) resetItems(); else recalc();
                });
                $('#transferItems').on('input change', '.qty-input', recalc);

                // Rows with a quantity are the transfer; a quantity above the batch's free stock is an error.
                function recalc() {
                    var selected = 0, invalid = 0, value = 0, n = 0, items = {};
                    $('#transferItems tr.tr-row').each(function () {
                        var tr = $(this), d = tr.data('row'), b = d.batch, q = parseQty(tr.find('.qty-input').val());
                        tr.removeClass('row-error').find('.line-no').text(++n);
                        if (q.empty) { tr.find('.line-value').text('0.00'); return; }
                        if (!q.valid || q.qty > b.free + 0.0005) { invalid++; tr.addClass('row-error'); tr.find('.line-value').text('0.00'); return; }
                        selected++;
                        items[d.itmId] = 1;
                        value += q.qty * b.rate;
                        tr.find('.line-value').text(money(q.qty * b.rate));
                    });
                    $('#lblCount').text(n);
                    $('#tLines').text(selected);
                    $('#tValue').text(money(value));
                    $('#selectionSummary').text(selected > 0 ? selected + ' batch line(s) from ' + Object.keys(items).length + ' item(s) selected' : 'No items selected.');
                    $('#btnSave').prop('disabled', !(ctx && ctx.ok && !saving && !finished && selected > 0));
                    return { selected: selected, invalid: invalid };
                }

                function lines() {
                    var out = [];
                    $('#transferItems tr.tr-row').each(function () {
                        var tr = $(this), d = tr.data('row'), q = parseQty(tr.find('.qty-input').val());
                        if (q.valid) out.push({ itmId: d.itmId, itbhId: d.batch.itbhId, qty: q.qty });
                    });
                    return out;
                }

                $('#btnSave').on('click', function () {
                    if (saving || finished) return;
                    $('#transferMessage').empty();
                    if (!ctx || !ctx.ok) { showMessage('warning', (ctx && ctx.message) || 'Select the source and target warehouses of the same state.'); return; }
                    var d = $('#transferDate').val();
                    if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) { showMessage('warning', 'Select the transfer date.'); return; }
                    if (d > ctx.today) { showMessage('warning', 'The transfer date cannot be later than today.'); return; }
                    var t = recalc();
                    if (t.invalid > 0) { showMessage('danger', 'Enter a quantity greater than zero, with up to three decimals, not above the free stock of its batch.'); return; }
                    if (t.selected === 0) { showMessage('warning', 'Enter the transfer quantity of at least one batch.'); return; }
                    var req = { sourceBranchId: sourceId(), targetBranchId: targetId(), sessionId: cfg.token, transferDate: d, lines: lines() };
                    bootbox.confirm('Dispatch ' + req.lines.length + ' batch line(s) from ' + $('#sourceBranch option:selected').text() + ' to ' + $('#targetBranch option:selected').text()
                        + '? The stock leaves the source warehouse now and joins the target warehouse when the target receives it (Intra In).', function (ok) {
                        if (!ok || saving || finished) return;
                        saving = true;
                        $('#btnSave').prop('disabled', true);
                        loading();
                        call('saveTransfer', { request: req }, function (r) {
                            if (afterSave(r, 'The transfer was saved.')) {
                                $('#sourceBranch, #targetBranch, #transferDate, #itemSearch').prop('disabled', true);
                                $('#transferItems .qty-input, #transferItems .drop-item').prop('disabled', true);
                            }
                        }, function () {
                            saving = false; Unloading();
                            $('#btnSave').prop('disabled', false);
                            showMessage('danger', 'The transfer could not be saved. Check the Intra Stock Transfers list before trying again.');
                        });
                    });
                });

                resetItems();
            }

            // ---------- edit a dispatch that is not received yet ----------
            function initEdit() {
                var tr0 = null;
                $('#editPanel').hide();
                loading();
                call('getTransfer', { stioId: cfg.editId }, function (r) {
                    Unloading();
                    if (!r.ok) { showMessage('danger', r.message || 'The transfer could not be loaded.'); return; }
                    $('#editFrom').text(r.from.name).append($('<small></small>').text(r.from.state));
                    $('#editTo').text(r.to.name).append($('<small></small>').text(r.to.state));
                    $('#editDate').text(r.date);
                    if (!r.canEdit) {
                        showMessage('warning', r.status === 'received'
                            ? 'This transfer was received (Intra In #' + r.inId + ') and can no longer be changed.'
                            : 'Only a user of the dispatching warehouse can edit this transfer.');
                        return;
                    }
                    tr0 = r;
                    var body = $('#editItems tbody').empty();
                    $.each(r.lines, function (i, l) {
                        var tr = $('<tr class="tr-row"></tr>').data('row', l).attr('data-id', l.stioiId);
                        var name = $('<td></td>').text(l.item).append($('<span class="sub-note"></span>').text(l.code));
                        if (l.dim) name.append($('<small class="text-muted item-dim" style="display:block"></small>').text(l.dim));
                        tr.append($('<td class="line-no"></td>').text(i + 1)).append(name).append($('<td></td>').text(l.batch)).append($('<td></td>').text(l.uom))
                            .append($('<td class="text-right"></td>').text(qty3(l.qty)))
                            .append($('<td class="text-right"></td>').text(l.free === null ? '-' : qty3(l.free)))
                            .append($('<td class="text-right"></td>').html('<b></b>').find('b').text(qty3(l.max)).end())
                            .append($('<td class="text-right"></td>').append($('<input type="number" class="form-control input-sm qty-input" min="0.001" step="0.001" />').attr('max', l.max).val(qty3(l.qty))))
                            .append($('<td class="text-right line-value"></td>'))
                            .append($('<td class="text-right"></td>').append($('<button type="button" class="btn btn-default btn-xs toggle-line"><i class="fa fa-trash"></i> Remove</button>')));
                        body.append(tr);
                    });
                    $('#editPanel').show();
                    recalc();
                }, function () { Unloading(); showMessage('danger', 'The transfer could not be loaded. Please try again.'); });

                $('#editItems').on('click', '.toggle-line', function () {
                    var tr = $(this).closest('tr'), removed = !tr.hasClass('row-removed');
                    tr.toggleClass('row-removed', removed);
                    tr.find('.qty-input').prop('disabled', removed);
                    $(this).html(removed ? '<i class="fa fa-undo"></i> Restore' : '<i class="fa fa-trash"></i> Remove');
                    recalc();
                });
                $('#editItems').on('input change', '.qty-input', recalc);

                // A kept line must have a valid quantity up to its maximum; at least one line must remain and something must change.
                function recalc() {
                    var kept = 0, invalid = 0, changed = 0, value = 0;
                    $('#editItems tr.tr-row').each(function () {
                        var tr = $(this), l = tr.data('row');
                        tr.removeClass('row-error');
                        if (tr.hasClass('row-removed')) { changed++; tr.find('.line-value').text('0.00'); return; }
                        var q = parseQty(tr.find('.qty-input').val());
                        if (!q.valid || q.qty > l.max + 0.0005) { invalid++; tr.addClass('row-error'); tr.find('.line-value').text('0.00'); return; }
                        kept++;
                        if (Math.abs(q.qty - l.qty) > 0.0005) changed++;
                        value += q.qty * l.rate;
                        tr.find('.line-value').text(money(q.qty * l.rate));
                    });
                    $('#lblCount').text($('#editItems tr.tr-row').length);
                    $('#tLines').text(kept);
                    $('#tValue').text(money(value));
                    $('#selectionSummary').text(invalid ? 'Fix the highlighted quantities.' : (kept === 0 ? 'At least one item must remain.' : (changed ? changed + ' line(s) changed.' : 'No changes.')));
                    $('#btnSave').prop('disabled', !(tr0 && !saving && !finished && invalid === 0 && kept > 0 && changed > 0));
                    return { kept: kept, invalid: invalid, changed: changed };
                }

                $('#btnSave').on('click', function () {
                    if (saving || finished || !tr0) return;
                    $('#transferMessage').empty();
                    var t = recalc();
                    if (t.invalid > 0) { showMessage('danger', 'Enter a quantity greater than zero, with up to three decimals, not above the maximum of its batch.'); return; }
                    if (t.kept === 0) { showMessage('warning', 'At least one item must remain in the transfer.'); return; }
                    var out = [];
                    $('#editItems tr.tr-row').each(function () {
                        var tr = $(this);
                        if (tr.hasClass('row-removed')) return;
                        out.push({ stioiId: tr.data('row').stioiId, qty: parseQty(tr.find('.qty-input').val()).qty });
                    });
                    bootbox.confirm('Save the changes to Intra Out #' + cfg.editId + '? Lowered or removed quantities return to ' + tr0.from.name + ' and raised quantities are taken from its free stock.', function (ok) {
                        if (!ok || saving || finished) return;
                        saving = true;
                        $('#btnSave').prop('disabled', true);
                        loading();
                        call('updateTransfer', { request: { stioId: cfg.editId, version: tr0.version, lines: out } }, function (r) {
                            if (afterSave(r, 'The transfer was updated.')) $('#editItems .qty-input, #editItems .toggle-line').prop('disabled', true);
                        }, function () {
                            saving = false; Unloading();
                            $('#btnSave').prop('disabled', false);
                            showMessage('danger', 'The transfer could not be updated. Reload the page and check the transfer before trying again.');
                        });
                    });
                });
            }
        });
    </script>
    <% } %>
</body>
</html>
