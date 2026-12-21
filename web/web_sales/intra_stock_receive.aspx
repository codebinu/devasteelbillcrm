<%@ Page Language="C#" AutoEventWireup="true" CodeFile="intra_stock_receive.aspx.cs" Inherits="web_sales_intra_stock_receive" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Intra In | Invoice Me</title>
    <script src="../js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="../js/jquery-2.0.3.js"></script>
    <script type="text/javascript" src="../js/jquery.cookie.js"></script>
    <script src="../js/track-batch.js" type="text/javascript"></script>

    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <link href="../css/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/mystyle.css" type="text/css" rel="stylesheet" />
    <link href="../css/track-batch.css" type="text/css" rel="stylesheet" />

    <style>
        .so-section { margin-bottom: 15px; }
        .so-section .x_title h2 { font-size: 16px; font-weight: 600; }
        .so-section label { font-size: 12px; font-weight: 600; color: #73879c; text-transform: uppercase; letter-spacing: .3px; }
        #receiveMessage .alert { margin-bottom: 15px; }
        .st-amount { text-align: right; white-space: nowrap; }
        .tb-table > thead > tr > th.st-amount { text-align: right; }
        .st-warehouse { font-weight: 600; color: #1f2937; }
        .st-id { font-weight: 600; color: #1a56c4; white-space: nowrap; }
        .wh-fixed { padding: 7px 10px; background: #f7fbfd; border: 1px solid #e6e9ed; border-radius: 3px; min-height: 34px; }
        .wh-fixed small { color: #73879c; margin-left: 6px; }
        tr.st-open > td { background: #f2f7fd; }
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
                                    <label style="font-weight: bold; font-size: 16px;">Intra Stock Transfer - Intra In (Receive)</label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <a href="intra_stock_transfer_list.aspx" class="btn btn-default btn-sm" style="margin: 0;"><i class="fa fa-list"></i> Transfers</a>
                                </div>
                            </div>
                        </nav>
                    </div>
                </div>

                <div class="right_col" role="main">
                    <div id="receiveMessage"></div>

                    <div class="x_panel so-section" id="receivePanel" style="display: none;">
                        <div class="x_title">
                            <h2><i class="fa fa-download"></i> Receive Intra Out <span id="rcvTitle"></span></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="row">
                                <div class="col-md-4 col-sm-6 col-xs-12"><div class="form-group"><label>Dispatched From</label><div class="wh-fixed" id="rcvFrom">-</div></div></div>
                                <div class="col-md-4 col-sm-6 col-xs-12"><div class="form-group"><label>Receiving Warehouse</label><div class="wh-fixed" id="rcvTo">-</div></div></div>
                                <div class="col-md-2 col-sm-6 col-xs-12"><div class="form-group"><label>Dispatch Date</label><div class="wh-fixed" id="rcvDate">-</div></div></div>
                                <div class="col-md-2 col-sm-6 col-xs-12"><div class="form-group"><label for="receiptDate">Receipt Date</label><input type="date" id="receiptDate" class="form-control" /></div></div>
                            </div>
                            <div style="overflow-x: auto;">
                                <table class="table table-bordered table-hover" id="tblReceive">
                                    <thead>
                                        <tr><th>#</th><th>Item</th><th>Batch</th><th>UOM</th><th class="st-amount">Quantity Dispatched</th><th class="st-amount">Rate</th><th class="st-amount">Amount</th></tr>
                                    </thead>
                                    <tbody></tbody>
                                </table>
                            </div>
                            <div class="totals-bar">
                                <span class="text-muted">All items and quantities of the dispatch are received together.</span>
                                <span><span class="lbl">Total value</span><b id="rcvTotal">0.00</b></span>
                                <button type="button" id="btnClose" class="btn btn-default">Close</button>
                                <button type="button" id="btnReceive" class="btn btn-success" disabled="disabled"><i class="fa fa-check"></i> Receive Stock</button>
                            </div>
                        </div>
                    </div>

                    <div class="x_panel so-section">
                        <div class="x_title">
                            <h2><i class="fa fa-truck"></i> Awaiting Receipt <span class="badge" style="background: #d00101;" id="pendingCount">0</span>
                                <small class="text-muted" style="margin-left: 8px; font-size: 12px; font-weight: normal;">Dispatched to your warehouses and not received yet</small></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content" style="overflow-x: auto;">
                            <table id="tblPending" class="table table-hover tb-table">
                                <thead>
                                    <tr>
                                        <th>Intra Out No.</th>
                                        <th>Dispatch Date</th>
                                        <th>From Warehouse</th>
                                        <th>Receiving Warehouse</th>
                                        <th>Items</th>
                                        <th class="st-amount">Value</th>
                                        <th>Dispatched By</th>
                                        <th>Actions</th>
                                    </tr>
                                </thead>
                                <tbody></tbody>
                            </table>
                        </div>
                    </div>
                </div>
                <footer>
                    <div class="pull-right">
                        <div class="footerDiv">
                            <div class="footerDivContent"></div>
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
    <script type="text/javascript">
        $(function () {
            var page = 'intra_stock_receive.aspx/', openId = <%= OpenId %>, current = null, saving = false, finished = false;

            function money(v) {
                var n = Number(v);
                if (isNaN(n)) return '&mdash;';
                var parts = n.toFixed(2).split('.');
                parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
                return parts.join('.');
            }

            function showMessage(type, text) {
                $('#receiveMessage').html($('<div class="alert"></div>').addClass('alert-' + type).text(text));
                $('html, body').animate({ scrollTop: 0 }, 200);
            }

            function call(method, data, done, fail) {
                $.ajax({
                    type: 'POST', url: page + method, data: JSON.stringify(data || {}),
                    contentType: 'application/json; charset=utf-8', dataType: 'json',
                    success: function (msg) {
                        if (msg.d === 'E') { fail(); return; }
                        var r;
                        try { r = JSON.parse(msg.d); } catch (e) { fail(); return; }
                        done(r);
                    },
                    error: function () { fail(); }
                });
            }

            function warehouse(name, state) {
                return '<div class="st-warehouse">' + TB.esc(name) + '</div>' + (state ? '<div class="tb-muted tb-small">' + TB.esc(state) + '</div>' : '');
            }

            function loadPending() {
                $('#tblPending > tbody').html(TB.skeletonRows(3, 8));
                call('getPending', {}, function (obj) {
                    $('#pendingCount').text(obj.count);
                    if (!obj.rows.length) {
                        $('#tblPending > tbody').html('<tr><td colspan="8"><div class="tb-state"><i class="fa fa-check-circle"></i>No transfers are waiting for receipt in your warehouses.</div></td></tr>');
                        return;
                    }
                    var h = '';
                    $.each(obj.rows, function (i, r) {
                        h += '<tr data-id="' + r.id + '">';
                        h += '<td class="st-id">#' + TB.esc(r.id) + '</td>';
                        h += '<td class="tb-nowrap">' + TB.date(r.date) + '</td>';
                        h += '<td>' + warehouse(r.from, r.fromState) + '</td>';
                        h += '<td>' + warehouse(r.to, r.toState) + '</td>';
                        h += '<td class="tb-nowrap">' + TB.esc(r.items) + '</td>';
                        h += '<td class="st-amount"><b>' + money(r.amount) + '</b></td>';
                        h += '<td>' + (r.user ? TB.esc(r.user) : '<span class="tb-muted">&mdash;</span>') + '</td>';
                        h += '<td class="tb-nowrap"><a class="btn btn-default btn-xs" target="_blank" href="intra_stock_print.aspx?stioId=' + r.id + '"><i class="fa fa-print"></i> Challan</a> '
                            + (r.canReceive ? '<button type="button" class="btn btn-success btn-xs btn-open" data-id="' + r.id + '"><i class="fa fa-download"></i> Review &amp; Receive</button>' : '') + '</td>';
                        h += '</tr>';
                    });
                    $('#tblPending > tbody').html(h);
                }, function () {
                    $('#tblPending > tbody').html('<tr><td colspan="8"><div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>Unable to load the transfers. '
                        + '<button type="button" class="btn btn-primary btn-sm btn-retry"><i class="fa fa-refresh"></i> Retry</button></div></td></tr>');
                });
            }

            $('#tblPending').on('click', '.btn-retry', loadPending);
            $('#tblPending').on('click', '.btn-open', function () { openTransfer(parseInt($(this).attr('data-id'), 10)); });

            function openTransfer(id) {
                if (saving) return;
                $('#receiveMessage').empty();
                loading();
                call('getTransfer', { stioId: id }, function (r) {
                    Unloading();
                    if (!r.ok) { showMessage('danger', r.message || 'The transfer could not be loaded.'); return; }
                    if (!r.canReceive) {
                        showMessage('warning', r.status === 'received'
                            ? 'Intra Out #' + r.id + ' was already received (Intra In #' + r.inId + ').'
                            : 'Only a user of the receiving warehouse can receive this transfer.');
                        return;
                    }
                    current = r;
                    finished = false;
                    $('#rcvTitle').text('#' + r.id);
                    $('#rcvFrom').text(r.from.name).append($('<small></small>').text(r.from.state));
                    $('#rcvTo').text(r.to.name).append($('<small></small>').text(r.to.state));
                    $('#rcvDate').text(r.date);
                    $('#receiptDate').attr({ min: r.date, max: r.today }).val(r.today).prop('disabled', false);
                    var body = $('#tblReceive tbody').empty();
                    $.each(r.lines, function (i, l) {
                        var tr = $('<tr></tr>');
                        tr.append($('<td></td>').text(i + 1)).append($('<td></td>').text(l.item).append($('<div class="tb-muted tb-small"></div>').text(l.code)).append(l.dim ? $('<small class="text-muted item-dim" style="display:block"></small>').text(l.dim) : null))
                            .append($('<td></td>').text(l.batch)).append($('<td></td>').text(l.uom))
                            .append($('<td class="st-amount"></td>').html(TB.qty(l.qty))).append($('<td class="st-amount"></td>').html(money(l.rate)))
                            .append($('<td class="st-amount"></td>').html('<b>' + money(l.amount) + '</b>'));
                        body.append(tr);
                    });
                    $('#rcvTotal').html(money(r.totalAmount));
                    $('#btnReceive').prop('disabled', false);
                    $('#receivePanel').show();
                    $('html, body').animate({ scrollTop: 0 }, 200);
                }, function () { Unloading(); showMessage('danger', 'The transfer could not be loaded. Please try again.'); });
            }

            $('#btnClose').on('click', function () {
                if (saving) return;
                current = null;
                $('#receivePanel').hide();
                $('#receiveMessage').empty();
            });

            $('#btnReceive').on('click', function () {
                if (saving || finished || !current) return;
                $('#receiveMessage').empty();
                var d = $('#receiptDate').val();
                if (!/^\d{4}-\d{2}-\d{2}$/.test(d)) { showMessage('warning', 'Select the receipt date.'); return; }
                if (d > current.today) { showMessage('warning', 'The receipt date cannot be later than today.'); return; }
                if (d < current.date) { showMessage('warning', 'The receipt date cannot be earlier than the dispatch date (' + current.date + ').'); return; }
                bootbox.confirm('Receive Intra Out #' + current.id + ' (' + current.lines.length + ' item line(s)) into ' + current.to.name + '? The stock is added to the warehouse and the transfer is completed.', function (ok) {
                    if (!ok || saving || finished) return;
                    saving = true;
                    $('#btnReceive').prop('disabled', true);
                    loading();
                    call('receiveTransfer', { request: { stioId: current.id, version: current.version, receiptDate: d } }, function (r) {
                        Unloading();
                        saving = false;
                        if (r.ok) {
                            finished = true;
                            var receivedId = current.id;
                            current = null;
                            $('#receivePanel').hide();
                            showMessage('success', r.message || 'The transfer was received.');
                            $('#receiveMessage .alert').append(' <a href="intra_stock_print.aspx?type=receipt&stioId=' + receivedId + '" target="_blank"><i class="fa fa-print"></i> Print Delivery Receipt</a>');
                            loadPending();
                            return;
                        }
                        $('#btnReceive').prop('disabled', false);
                        showMessage('danger', r.message || 'The transfer could not be received.');
                    }, function () {
                        Unloading();
                        saving = false;
                        $('#btnReceive').prop('disabled', false);
                        showMessage('danger', 'The transfer could not be received. Check the Intra Stock Transfers list before trying again.');
                    });
                });
            });

            loadPending();
            if (openId > 0) openTransfer(openId);
        });
    </script>
</body>
</html>
