<%@ Page Language="C#" AutoEventWireup="true" CodeFile="manage_purchasereturns.aspx.cs" Inherits="web_purchase_manage_purchasereturns" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Purchase Return | Invoice Me</title>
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
        #viewMessage .alert { margin-bottom: 15px; }
        .tb-badge-s1 { background: #fff1e0; color: #b25e00; }
        .tb-badge-s2 { background: #e6f0fb; color: #1a56c4; }
        .tb-badge-s3 { background: #e3f6ec; color: #17794a; }
        .tb-badge-s4 { background: #eef0f3; color: #6b7280; }
        .pr-num { text-align: right; white-space: nowrap; }
        .kv { margin: 0 0 10px; }
        .kv dt { font-size: 11px; text-transform: uppercase; letter-spacing: .4px; color: #8a8f98; font-weight: 600; }
        .kv dd { margin: 0 0 8px; font-size: 14px; color: #1f2937; }
        .items-scroll { overflow: auto; }
        .items-scroll table { margin-bottom: 0; }
        .items-scroll thead th { background: #f1eeee; color: #525252; white-space: nowrap; font-size: 12px; }
        .totals-bar { display: flex; flex-wrap: wrap; justify-content: flex-end; align-items: center; gap: 28px; margin-top: 15px; padding-top: 12px; border-top: 2px solid #1e99c7; }
        .totals-bar .lbl { color: #73879c; }
        .totals-bar b { margin-left: 6px; }
        .sub-note { display: block; font-size: 11px; color: #73879c; }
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
                                    <label style="font-weight: bold; font-size: 16px;">Purchase - Purchase Return</label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <a href="list_purchasereturns.aspx" class="btn btn-default btn-sm" style="margin: 0;"><i class="fa fa-list"></i> Purchase Returns</a>
                                    <a href="purchasereturn.aspx" class="btn btn-success btn-sm" style="margin: 0;"><i class="fa fa-plus"></i> New Purchase Return</a>
                                </div>
                            </div>
                        </nav>
                    </div>
                </div>

                <div class="right_col" role="main">
                    <div id="viewMessage"></div>

                    <div class="x_panel so-section" id="headPanel" style="display: none;">
                        <div class="x_title">
                            <h2><i class="fa fa-undo"></i> <span id="hNumber"></span> <span id="hStatus" style="margin-left: 10px;"></span></h2>
                            <div style="float: right;" id="actions"></div>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="row">
                                <div class="col-md-3 col-sm-6 col-xs-12">
                                    <dl class="kv">
                                        <dt>Vendor</dt><dd id="hVendor"></dd>
                                        <dt>Vendor balance payable</dt><dd id="hBalance"></dd>
                                    </dl>
                                </div>
                                <div class="col-md-3 col-sm-6 col-xs-12">
                                    <dl class="kv">
                                        <dt>Warehouse</dt><dd id="hBranch"></dd>
                                        <dt>Against purchase</dt><dd id="hPurchase"></dd>
                                    </dl>
                                </div>
                                <div class="col-md-3 col-sm-6 col-xs-12">
                                    <dl class="kv">
                                        <dt>Return date</dt><dd id="hDate"></dd>
                                        <dt>Returned by</dt><dd id="hUser"></dd>
                                    </dl>
                                </div>
                                <div class="col-md-3 col-sm-6 col-xs-12">
                                    <dl class="kv">
                                        <dt>Note</dt><dd id="hNote"></dd>
                                        <dt>Last updated</dt><dd id="hUpdated"></dd>
                                    </dl>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div class="x_panel so-section" id="itemsPanel" style="display: none;">
                        <div class="x_title">
                            <h2><i class="fa fa-list"></i> Items <span class="badge" id="lblCount">0</span></h2>
                            <div class="clearfix"></div>
                        </div>
                        <div class="x_content">
                            <div class="items-scroll">
                                <table class="table table-bordered table-hover tb-table" id="tblItems">
                                    <thead>
                                        <tr>
                                            <th>#</th>
                                            <th>Item</th>
                                            <th>Batch</th>
                                            <th>Reason</th>
                                            <th class="pr-num">Qty</th>
                                            <th class="pr-num">Rate</th>
                                            <th class="pr-num">Discount</th>
                                            <th class="pr-num">Tax</th>
                                            <th class="pr-num">Total</th>
                                            <th>Received</th>
                                            <th>Approved</th>
                                        </tr>
                                    </thead>
                                    <tbody></tbody>
                                </table>
                            </div>
                            <div class="totals-bar">
                                <span><span class="lbl">Tax</span><b id="tTax">0.00</b></span>
                                <span><span class="lbl">Return total</span><b id="tTotal">0.00</b></span>
                            </div>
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
            var prmId = <%= ReturnId %>;
            var page = 'manage_purchasereturns.aspx/';
            var STATUS = { 1: ['Initiated', 's1', 'fa-hourglass-half'], 2: ['Received', 's2', 'fa-truck'], 3: ['Approved', 's3', 'fa-check-circle'], 4: ['Cancelled', 's4', 'fa-ban'] };
            var REASON = { 0: 'Damaged', 1: 'Expired', 2: 'Good condition' };
            var busy = false;

            function money(v) {
                var n = Number(v);
                if (isNaN(n)) return '-';
                var parts = n.toFixed(2).split('.');
                parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
                return parts.join('.');
            }

            function showMessage(type, text) {
                $('#viewMessage').html($('<div class="alert"></div>').addClass('alert-' + type).text(text));
            }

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

            // "who (date)" of a stamped line, or nothing.
            function stamp(by, date) {
                return by ? TB.esc(by) + '<span class="sub-note">' + TB.date(date) + '</span>' : '<span class="tb-muted">&mdash;</span>';
            }

            function load() {
                $('#headPanel, #itemsPanel').hide();
                loading();
                call('getReturn', { prmId: prmId }, function (r) {
                    Unloading();
                    if (!r.ok) { showMessage('danger', r.message || 'The purchase return was not found.'); return; }
                    render(r);
                }, function () { Unloading(); showMessage('danger', 'The purchase return could not be loaded. Please try again.'); });
            }

            function render(r) {
                var s = STATUS[r.status] || ['Unknown', 's4', 'fa-question'];
                document.title = 'Purchase Return ' + r.number + ' | Invoice Me';
                $('#hNumber').text(r.number);
                $('#hStatus').html('<span class="tb-badge tb-badge-' + s[1] + '"><i class="fa ' + s[2] + '"></i> ' + s[0] + '</span>');
                var v = r.vendor;
                var place = $.grep([v.city, v.state, v.country], function (x) { return x; }).join(', ');
                var vh = '<a href="managevendor.aspx?vendorId=' + encodeURIComponent(v.id) + '">' + TB.esc(v.name) + '</a>';
                if (v.address) vh += '<span class="sub-note">' + TB.esc(v.address.replace(/\n/g, ', ')) + '</span>';
                if (place) vh += '<span class="sub-note">' + TB.esc(place) + '</span>';
                if (v.phone) vh += '<span class="sub-note"><i class="fa fa-phone"></i> ' + TB.esc(v.phone) + '</span>';
                if (v.email) vh += '<span class="sub-note"><i class="fa fa-envelope-o"></i> ' + TB.esc(v.email) + '</span>';
                if (v.gst) vh += '<span class="sub-note">GST ' + TB.esc(v.gst) + '</span>';
                if (v.pan) vh += '<span class="sub-note">PAN ' + TB.esc(v.pan) + '</span>';
                $('#hVendor').html(vh);
                $('#hBalance').text(money(v.balance));
                $('#hBranch').text(r.branch.name);
                $('#hPurchase').html(r.purchase.id > 0 ? '<a href="managepurchase.aspx?purchaseId=' + encodeURIComponent(r.purchase.id) + '">#' + TB.esc(r.purchase.invoice) + '</a><span class="sub-note">'
                    + TB.esc(r.purchase.date) + '</span>' : '<span class="tb-muted">&mdash;</span>');
                $('#hDate').html(TB.date(r.date));
                $('#hUser').text(r.user || '-');
                $('#hNote').text(r.note || '-');
                $('#hUpdated').html(TB.date(r.updated));

                var a = '';
                if (r.canReceive) a += '<button type="button" class="btn btn-primary btn-sm act" data-action="receive"><i class="fa fa-truck"></i> Mark Received</button> ';
                if (r.canApprove) a += '<button type="button" class="btn btn-success btn-sm act" data-action="approve"><i class="fa fa-check"></i> Approve</button> ';
                if (r.canEdit) a += '<a class="btn btn-default btn-sm" href="purchasereturn.aspx?prmId=' + r.id + '"><i class="fa fa-pencil"></i> Edit</a> ';
                a += '<a class="btn btn-default btn-sm" target="_blank" href="printPurchaseReturn.aspx?id=' + r.id + '"><i class="fa fa-print"></i> Print</a> ';
                if (r.canCancel) a += '<button type="button" class="btn btn-danger btn-sm act" data-action="cancel"><i class="fa fa-ban"></i> Cancel Return</button>';
                $('#actions').html(a);
                $('#viewMessage').empty();
                if (r.legacy) showMessage('warning', 'This return was created before batch tracking. Its stock cannot be edited or cancelled here.');
                if (r.status === 4) showMessage('info', 'This purchase return is cancelled: the stock is back in the warehouse and the vendor account was credited.');

                var body = $('#tblItems tbody').empty();
                $.each(r.lines, function (i, l) {
                    var tr = $('<tr></tr>');
                    tr.append($('<td></td>').text(i + 1));
                    tr.append($('<td></td>').html('<div class="tb-item-name">' + TB.esc(l.item) + '</div><div class="tb-muted tb-small">' + TB.esc(l.code) + '</div>' + (l.dim ? '<small class="text-muted item-dim">' + TB.esc(l.dim) + '</small>' : '')));
                    tr.append($('<td></td>').html(l.batch ? '<span class="tb-batch-no">' + TB.esc(l.batch) + '</span>' : '<span class="tb-muted">&mdash;</span>'));
                    tr.append($('<td></td>').text(REASON[l.type] || ''));
                    tr.append($('<td class="pr-num"></td>').html(TB.esc(l.qty) + (l.uom ? ' <span class="tb-muted tb-small">' + TB.esc(l.uom) + '</span>' : '')));
                    tr.append($('<td class="pr-num"></td>').text(money(l.price)));
                    tr.append($('<td class="pr-num"></td>').text(money(l.discountAmount)));
                    tr.append($('<td class="pr-num"></td>').html(money(l.taxAmount) + ' <span class="tb-muted tb-small">(' + TB.esc(l.taxRate) + '%)</span>'));
                    tr.append($('<td class="pr-num"></td>').html('<b>' + money(l.total) + '</b>'));
                    tr.append($('<td></td>').html(stamp(l.receivedBy, l.receivedDate)));
                    tr.append($('<td></td>').html(stamp(l.approvedBy, l.approvedDate)));
                    body.append(tr);
                });
                $('#lblCount').text(r.lines.length);
                $('#tTax').text(money(r.tax));
                $('#tTotal').text(money(r.amount));
                $('#headPanel, #itemsPanel').show();
            }

            var TEXT = {
                receive: ['Mark this return as received by the vendor?', 'Mark Received'],
                approve: ['Approve this purchase return?', 'Approve'],
                cancel: ['Cancel this purchase return? The stock goes back to the warehouse batches and the vendor account is credited with the return amount. A cancelled return cannot be reopened.', 'Cancel Return']
            };

            $('#actions').on('click', '.act', function () {
                if (busy) return;
                var action = $(this).attr('data-action');
                bootbox.confirm(TEXT[action][0], function (ok) {
                    if (!ok || busy) return;
                    busy = true;
                    loading();
                    call('changeStatus', { request: { prmId: prmId, action: action } }, function (r) {
                        busy = false;
                        Unloading();
                        if (r.ok) { load(); setTimeout(function () { showMessage('success', r.message); }, 400); }
                        else { showMessage('danger', r.message || 'The status could not be changed.'); }
                    }, function () {
                        busy = false; Unloading();
                        showMessage('danger', 'The status could not be changed. Reload the page and check the return before trying again.');
                    });
                });
            });

            load();
        });
    </script>
</body>
</html>
