<%@ Page Language="C#" AutoEventWireup="true" CodeFile="stock_transfer_details.aspx.cs" Inherits="web_sales_stock_transfer_details" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Stock Transfer Details | Invoice Me</title>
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
        .st-amount { text-align: right; white-space: nowrap; }
        .tb-table > thead > tr > th.st-amount { text-align: right; }
        .tb-badge-inter { background: #fff1e0; color: #b25e00; }
        .tb-badge-intra { background: #e3f6ec; color: #17794a; }
        .tb-badge-unknown { background: #eef0f3; color: #4b5563; }
        .st-no { font-size: 26px; font-weight: 700; color: #1f2937; }
        .st-wh { border: 1px solid #e5e7eb; border-left: 4px solid #1d7fd1; border-radius: 4px; padding: 12px 16px; background: #f8fbfe; height: 100%; }
        .st-wh.target { border-left-color: #17794a; background: #f6fbf8; }
        .st-wh .st-wh-role { font-size: 11px; text-transform: uppercase; letter-spacing: .4px; color: #6b7280; font-weight: 700; }
        .st-wh .st-wh-name { font-size: 16px; font-weight: 700; color: #1f2937; margin: 2px 0 6px; }
        .st-wh dl { margin: 0; }
        .st-wh dt { font-size: 11px; text-transform: uppercase; color: #8a8f98; font-weight: 600; margin-top: 6px; }
        .st-wh dd { margin: 0; font-size: 13px; color: #1f2937; white-space: pre-line; }
        .st-wh-row { display: flex; flex-wrap: wrap; margin: 0 -8px; }
        .st-wh-row > div { padding: 8px; flex: 1 1 340px; }
        .st-flow { text-align: center; color: #b0b5bd; font-size: 22px; align-self: center; flex: 0 0 auto !important; padding: 0 !important; }
        .st-credit { color: #17794a; font-weight: 600; }
        .st-debit { color: #b42318; font-weight: 600; }
        .st-total td { border-top: 2px solid #1d7fd1 !important; font-weight: 700; background: #f8fafc; }
    </style>

    <script type="text/javascript">
        var StId = <%= StId %>;

        $(document).ready(function () {
            if (!$.cookie("invntrystaffBranchId")) {
                location.href = "../dashboard.aspx";
                return false;
            }
            $('.footerDivContent').html("Copyright " + new Date().getFullYear() + " &copy;");
            $('#form1').on('submit', function (e) { e.preventDefault(); });
            load();
        });

        function money(v) {
            var n = Number(v);
            if (isNaN(n)) return "&mdash;";
            var parts = n.toFixed(2).split(".");
            parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",");
            return parts.join(".");
        }

        function dash(s) { return s ? TB.esc(s) : '<span class="tb-muted">&mdash;</span>'; }

        function typeBadge(t) {
            if (t == "inter") return '<span class="tb-badge tb-badge-inter"><i class="fa fa-random"></i> Inter-state (IGST)</span>';
            if (t == "intra") return '<span class="tb-badge tb-badge-intra"><i class="fa fa-exchange"></i> Intra-state (CGST + SGST)</span>';
            return '<span class="tb-badge tb-badge-unknown" title="The state of a warehouse is not set">Unknown type</span>';
        }

        function batchLink(id, no) {
            if (!no) return '<span class="tb-muted">&mdash;</span>';
            return id > 0 ? '<a class="tb-batch-no" href="../web_reports/track_batch_details.aspx?batchId=' + encodeURIComponent(id) + '">' + TB.esc(no) + '</a>'
                : '<span class="tb-batch-no">' + TB.esc(no) + '</span>';
        }

        function orderLink(id, no) {
            if (!(id > 0)) return '<span class="tb-muted">&mdash;</span>';
            return '<a href="view_sales_order.aspx?smoId=' + encodeURIComponent(id) + '">#' + TB.esc(id) + '</a>' + (no ? ' <span class="tb-muted tb-small">(' + TB.esc(no) + ')</span>' : '');
        }

        function load() {
            $("#divBody").hide();
            $("#divState").html('<div class="tb-state"><i class="fa fa-spinner fa-spin"></i>Loading transfer...</div>').show();
            TB.ajax("stock_transfer_details.aspx/getDetails", { stId: StId }, function (t) {
                if (!t) {
                    $("#divState").html('<div class="tb-state"><i class="fa fa-search"></i>This stock transfer was not found, or it does not involve one of your warehouses.'
                        + '<br /><a href="stock_transfer_list.aspx" class="btn btn-default btn-sm" style="margin-top:10px">Back to transfers</a></div>');
                    return;
                }
                render(t);
            }, function () {
                $("#divState").html('<div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>Unable to load the stock transfer.<br />'
                    + '<button type="button" class="btn btn-primary btn-sm" style="margin-top:10px" onclick="load()"><i class="fa fa-refresh"></i> Retry</button></div>');
            });
        }

        function warehouseCard(w, role, cls) {
            return '<div class="st-wh ' + cls + '"><div class="st-wh-role">' + role + '</div><div class="st-wh-name">' + TB.esc(w.name) + '</div><dl>'
                + '<dt>State</dt><dd>' + dash(w.state) + '</dd>'
                + '<dt>GST registration no.</dt><dd>' + dash(w.regId) + '</dd>'
                + '<dt>Phone</dt><dd>' + dash(w.phone) + '</dd>'
                + '<dt>Email</dt><dd>' + dash(w.email) + '</dd>'
                + '<dt>Address</dt><dd>' + dash(w.address) + '</dd></dl></div>';
        }

        function render(t) {
            $("#divState").hide();
            $("#lblNo").text("#" + t.id);
            $("#spnType").html(typeBadge(t.type));
            $("#spnDate").html(TB.date(t.date));
            $("#spnUser").html(dash(t.user));
            $("#spnUpdated").html(t.updated ? TB.date(t.updated) + (t.updatedBy ? ' &middot; ' + TB.esc(t.updatedBy) : '') : '<span class="tb-muted">&mdash;</span>');
            document.title = "Stock Transfer #" + t.id + " | Invoice Me";

            $("#divWarehouses").html('<div>' + warehouseCard(t.from, "Source warehouse (stock out)", "") + '</div>'
                + '<div class="st-flow"><i class="fa fa-long-arrow-right"></i></div>'
                + '<div>' + warehouseCard(t.to, "Target warehouse (stock in)", "target") + '</div>');

            var qtys = $.map(t.quantities, function (q) { return TB.qtyUom(q.qty, q.uom); }).join(' &middot; ');
            $("#divTiles").html(
                '<div class="tb-tile"><div class="v">' + t.lines.length + '</div><div class="l">Items</div></div>'
                + '<div class="tb-tile"><div class="v">' + t.orders.length + '</div><div class="l">Sales orders</div></div>'
                + '<div class="tb-tile q"><div class="v">' + (qtys || '&mdash;') + '</div><div class="l">Quantity transferred</div></div>'
                + '<div class="tb-tile q"><div class="v">' + money(t.totalAmount) + '</div><div class="l">Total value</div></div>');

            var h = "";
            $.each(t.lines, function (i, l) {
                h += '<tr><td>' + (i + 1) + '</td>';
                h += '<td><div class="tb-item-name">' + TB.esc(l.item) + '</div><div class="tb-muted tb-small">' + TB.esc(l.code) + '</div></td>';
                h += '<td>' + batchLink(l.batchId, l.batch) + '</td>';
                h += '<td>' + orderLink(l.orderId, l.orderNo) + (l.customer ? '<div class="tb-muted tb-small">' + TB.esc(l.customer) + '</div>' : '') + '</td>';
                h += '<td class="st-amount">' + TB.qtyUom(l.qty, l.uom) + '</td>';
                h += '<td class="st-amount">' + money(l.rate) + '</td>';
                h += '<td class="st-amount"><b>' + money(l.amount) + '</b></td></tr>';
            });
            h += '<tr class="st-total"><td colspan="6" class="st-amount">Total</td><td class="st-amount">' + money(t.totalAmount) + '</td></tr>';
            $("#tblLines > tbody").html(h);

            if (t.orders.length > 0) {
                var o = "";
                $.each(t.orders, function (i, x) {
                    o += '<tr><td>' + orderLink(x.id, x.orderNo) + '</td><td>' + dash(x.customer) + '</td><td class="st-amount">' + x.lines + '</td><td class="st-amount">' + money(x.amount) + '</td></tr>';
                });
                $("#tblOrders > tbody").html(o);
                $("#panelOrders").show();
            } else {
                $("#panelOrders").hide();
            }

            var g = "";
            $.each(t.ledger, function (i, e) {
                g += '<tr><td class="tb-nowrap">' + TB.date(e.date) + '</td><td>' + dash(e.warehouse) + '</td>';
                g += '<td><div class="tb-item-name">' + TB.esc(e.item) + '</div><div class="tb-muted tb-small">' + TB.esc(e.code) + '</div></td>';
                g += '<td>' + batchLink(e.batchId, e.batch) + '</td>';
                g += '<td class="st-amount">' + (e.debit > 0 ? '<span class="st-debit">-' + TB.qty(e.debit) + '</span>' : '<span class="tb-muted">&mdash;</span>') + '</td>';
                g += '<td class="st-amount">' + (e.credit > 0 ? '<span class="st-credit">+' + TB.qty(e.credit) + '</span>' : '<span class="tb-muted">&mdash;</span>') + '</td>';
                g += '<td class="st-amount">' + TB.qty(e.closing) + '</td>';
                g += '<td class="st-amount">' + money(e.cost) + '</td></tr>';
            });
            if (t.ledger.length == 0) g = '<tr><td colspan="8" class="tb-muted">No stock ledger entries were found for this transfer.</td></tr>';
            $("#tblLedger > tbody").html(g);

            $("#divBody").show();
        }
    </script>
</head>

<body class="nav-md">
    <form id="form1" runat="server" autocomplete="off">
        <div class="container body">
            <div class="main_container">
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
                                    <label style="font-weight: bold; font-size: 16px;">Stock Transfer - Details</label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <a href="stock_transfer_list.aspx" class="btn btn-default btn-sm" style="margin: 0;"><i class="fa fa-arrow-left"></i> Back to transfers</a>
                                </div>
                            </div>
                        </nav>
                    </div>
                </div>

                <div class="right_col" role="main">
                    <div class="clearfix"></div>
                    <div id="divState"></div>
                    <div id="divBody" style="display: none;">
                        <div class="x_panel">
                            <div class="x_content">
                                <div class="row">
                                    <div class="col-md-4 col-sm-12 col-xs-12">
                                        <div class="tb-muted tb-small">Stock transfer</div>
                                        <div class="st-no" id="lblNo"></div>
                                        <div style="margin-top: 6px;" id="spnType"></div>
                                    </div>
                                    <div class="col-md-8 col-sm-12 col-xs-12">
                                        <dl class="tb-kv row">
                                            <div class="col-md-4 col-sm-6"><dt>Transfer date</dt><dd id="spnDate"></dd></div>
                                            <div class="col-md-4 col-sm-6"><dt>Created by</dt><dd id="spnUser"></dd></div>
                                            <div class="col-md-4 col-sm-6"><dt>Last updated</dt><dd id="spnUpdated"></dd></div>
                                        </dl>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <div class="x_panel">
                            <div class="x_content">
                                <div class="st-wh-row" id="divWarehouses"></div>
                            </div>
                        </div>

                        <div class="x_panel">
                            <div class="x_content">
                                <div class="tb-tiles" id="divTiles"></div>
                            </div>
                        </div>

                        <div class="x_panel">
                            <div class="x_title"><strong>Items transferred</strong><div class="clearfix"></div></div>
                            <div class="x_content" style="overflow-x: auto;">
                                <table id="tblLines" class="table table-hover tb-table">
                                    <thead>
                                        <tr>
                                            <th>#</th>
                                            <th>Item</th>
                                            <th>Batch</th>
                                            <th>Sales Order</th>
                                            <th class="st-amount">Quantity</th>
                                            <th class="st-amount">Rate</th>
                                            <th class="st-amount">Amount</th>
                                        </tr>
                                    </thead>
                                    <tbody></tbody>
                                </table>
                            </div>
                        </div>

                        <div class="x_panel" id="panelOrders">
                            <div class="x_title"><strong>Sales orders</strong><div class="clearfix"></div></div>
                            <div class="x_content" style="overflow-x: auto;">
                                <table id="tblOrders" class="table table-hover tb-table">
                                    <thead>
                                        <tr>
                                            <th>Sales Order</th>
                                            <th>Customer</th>
                                            <th class="st-amount">Items</th>
                                            <th class="st-amount">Amount</th>
                                        </tr>
                                    </thead>
                                    <tbody></tbody>
                                </table>
                            </div>
                        </div>

                        <div class="x_panel">
                            <div class="x_title"><strong>Stock movement</strong><div class="clearfix"></div></div>
                            <div class="x_content" style="overflow-x: auto;">
                                <table id="tblLedger" class="table table-hover tb-table">
                                    <thead>
                                        <tr>
                                            <th>Date</th>
                                            <th>Warehouse</th>
                                            <th>Item</th>
                                            <th>Batch</th>
                                            <th class="st-amount">Out</th>
                                            <th class="st-amount">In</th>
                                            <th class="st-amount">Closing Stock</th>
                                            <th class="st-amount">Cost</th>
                                        </tr>
                                    </thead>
                                    <tbody></tbody>
                                </table>
                                <div class="tb-note">Out is the stock leaving the source warehouse, In is the stock received by the target warehouse. Closing stock is the item stock of that warehouse after the transfer.</div>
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
</body>
</html>
