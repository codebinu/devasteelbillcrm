<%@ Page Language="C#" AutoEventWireup="true" CodeFile="stock_transfer_details.aspx.cs" Inherits="web_sales_stock_transfer_details" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Interstock Transfer Details | Invoice Me</title>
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
        .st-no { font-size: 22px; font-weight: 700; color: #1f2937; line-height: 1.2; }
        .right_col .x_panel { padding: 8px 12px; margin-bottom: 8px; }
        .st-wh { border: 1px solid #e5e7eb; border-left: 4px solid #1d7fd1; border-radius: 4px; padding: 8px 12px; background: #f8fbfe; height: 100%; }
        .st-wh.target { border-left-color: #17794a; background: #f6fbf8; }
        .st-wh .st-wh-role { font-size: 10px; text-transform: uppercase; letter-spacing: .4px; color: #6b7280; font-weight: 700; }
        .st-wh .st-wh-name { font-size: 14px; font-weight: 700; color: #1f2937; margin: 0 0 3px; }
        .st-wh .st-wh-info { display: flex; flex-wrap: wrap; gap: 2px 16px; font-size: 12px; color: #1f2937; }
        .st-wh .st-kv > span { font-size: 10px; text-transform: uppercase; color: #8a8f98; font-weight: 600; margin-right: 2px; }
        .st-wh .st-wh-addr { margin-top: 3px; font-size: 12px; color: #6b7280; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
        .st-wh-row { display: flex; flex-wrap: wrap; margin: 0 -6px; }
        .st-wh-row > div { padding: 4px 6px; flex: 1 1 340px; min-width: 0; }
        .st-flow { text-align: center; color: #b0b5bd; font-size: 18px; align-self: center; flex: 0 0 auto !important; padding: 0 !important; }
        .st-credit { color: #17794a; font-weight: 600; }
        .st-debit { color: #b42318; font-weight: 600; }
        .st-total td { border-top: 2px solid #1d7fd1 !important; font-weight: 700; background: #f8fafc; }
        .st-doc { border: 1px solid #e5e7eb; border-left: 4px solid #b0b5bd; border-radius: 4px; padding: 12px 16px; background: #fff; }
        .st-doc.done { border-left-color: #17794a; background: #f6fbf8; }
        .st-doc .st-doc-title { font-size: 11px; text-transform: uppercase; letter-spacing: .4px; color: #6b7280; font-weight: 700; }
        .st-doc .st-doc-main { font-size: 16px; font-weight: 700; color: #1f2937; margin: 2px 0 6px; }
        .st-doc .st-doc-line { font-size: 13px; color: #374151; }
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
            if (t == "intra") return '<span class="tb-badge tb-badge-intra"><i class="fa fa-exchange"></i> Intra-state (0% tax)</span>';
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

        function docCard(title, doc, party, partyLabel, action, url, viewLabel) {
            if (doc) {
                return '<div><div class="st-doc done"><div class="st-doc-title">' + title + '</div><div class="st-doc-main"><i class="fa fa-check-circle" style="color:#17794a"></i> '
                    + '<a href="' + TB.esc(url) + '">#' + TB.esc(doc.id) + (doc.no && String(doc.no) != String(doc.id) ? ' (' + TB.esc(doc.no) + ')' : '') + '</a></div>'
                    + '<div class="st-doc-line">' + TB.date(doc.date) + '</div>'
                    + (party ? '<div class="st-doc-line">' + partyLabel + ': ' + dash(party) + '</div>' : '')
                    + '<div class="st-doc-line">Amount: <b>' + money(doc.total) + '</b> &middot; Tax: <b>' + money(doc.tax) + '</b> &middot; Net: <b>' + money(doc.net) + '</b></div>'
                    + '<div style="margin-top:8px"><a class="btn btn-default btn-xs" href="' + TB.esc(url) + '"><i class="fa fa-eye"></i> ' + viewLabel + '</a></div></div></div>';
            }
            return '<div><div class="st-doc"><div class="st-doc-title">' + title + '</div><div class="st-doc-main">Not created</div>' + action + '</div></div>';
        }

        function renderDocs(t) {
            var inv = docCard("Invoice (source warehouse to target warehouse)", t.invoice, t.invoice && t.invoice.customer, "Customer",
                t.canCreateInvoice ? '<button type="button" class="btn btn-primary btn-sm" onclick="createDoc(\'invoice\')"><i class="fa fa-file-text-o"></i> Create Invoice</button>'
                    : '<div class="st-doc-line tb-muted">Only a user of the source warehouse can create the invoice.</div>',
                t.invoice ? 'manageorders.aspx?orderId=' + encodeURIComponent(t.invoice.id) : '', "View Invoice");
            var pur = docCard("Purchase entry (target warehouse)", t.purchase, t.purchase && t.purchase.vendor, "Vendor",
                t.canCreatePurchase ? '<button type="button" class="btn btn-primary btn-sm" onclick="createDoc(\'purchase\')"><i class="fa fa-shopping-cart"></i> Create Purchase Entry</button>'
                    : '<div class="st-doc-line tb-muted">Create the invoice first.</div>',
                t.purchase ? '../web_purchase/managepurchase.aspx?purchaseId=' + encodeURIComponent(t.purchase.id) : '', "View Purchase");
            $("#divDocs").html(inv + '<div class="st-flow"><i class="fa fa-long-arrow-right"></i></div>' + pur);
        }

        function showDocMessage(ok, text) {
            $("#divDocMessage").html('<div class="alert alert-' + (ok ? 'success' : 'danger') + '" style="margin-bottom:10px">' + TB.esc(text) + '</div>');
        }

        function createDoc(kind) {
            var invoice = kind == "invoice";
            bootbox.confirm(invoice
                ? "Create the invoice for interstock transfer #" + StId + "? It is issued to the target warehouse's customer account with GST added to the transfer rate (IGST for an inter-state transfer, no tax for an intra-state one). No stock is moved."
                : "Create the purchase entry for interstock transfer #" + StId + " in the target warehouse? It is booked against the source warehouse's vendor account. No stock is moved; items transferred for sales orders are reserved for them in the target warehouse.",
                function (yes) {
                    if (!yes) return;
                    $("#divDocs button").prop("disabled", true);
                    TB.ajax("stock_transfer_details.aspx/" + (invoice ? "createInvoice" : "createPurchase"), { stId: StId }, function (r) {
                        if (r.ok) { load(r.message); return; }
                        showDocMessage(false, r.message || "The document could not be created.");
                        $("#divDocs button").prop("disabled", false);
                    }, function () {
                        showDocMessage(false, "The request failed. Check the documents below before trying again.");
                        $("#divDocs button").prop("disabled", false);
                    });
                });
        }

        function load(notice) {
            $("#divBody").hide();
            $("#divState").html('<div class="tb-state"><i class="fa fa-spinner fa-spin"></i>Loading transfer...</div>').show();
            TB.ajax("stock_transfer_details.aspx/getDetails", { stId: StId }, function (t) {
                if (!t) {
                    $("#divState").html('<div class="tb-state"><i class="fa fa-search"></i>This interstock transfer was not found, or it does not involve one of your warehouses.'
                        + '<br /><a href="stock_transfer_list.aspx" class="btn btn-default btn-sm" style="margin-top:10px">Back to transfers</a></div>');
                    return;
                }
                render(t);
                if (notice) showDocMessage(true, notice);
            }, function () {
                $("#divState").html('<div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>Unable to load the interstock transfer.<br />'
                    + '<button type="button" class="btn btn-primary btn-sm" style="margin-top:10px" onclick="load()"><i class="fa fa-refresh"></i> Retry</button></div>');
            });
        }

        function warehouseCard(w, role, cls) {
            function kv(label, value) { return value ? '<span class="st-kv"><span>' + label + '</span> ' + TB.esc(value) + '</span>' : ''; }
            var address = (w.address || "").replace(/\n+/g, ", ");
            return '<div class="st-wh ' + cls + '"><div class="st-wh-role">' + role + '</div><div class="st-wh-name">' + TB.esc(w.name) + '</div>'
                + '<div class="st-wh-info">' + kv("State", w.state) + kv("GST", w.regId) + kv("Phone", w.phone) + kv("Email", w.email) + '</div>'
                + (address ? '<div class="st-wh-addr" title="' + TB.esc(address) + '"><i class="fa fa-map-marker"></i> ' + TB.esc(address) + '</div>' : '') + '</div>';
        }

        function render(t) {
            $("#divState").hide();
            $("#lblNo").text("#" + t.id);
            $("#spnType").html(typeBadge(t.type));
            $("#spnDate").html(TB.date(t.date));
            $("#spnUser").html(dash(t.user));
            $("#spnUpdated").html(t.updated ? TB.date(t.updated) + (t.updatedBy ? ' &middot; ' + TB.esc(t.updatedBy) : '') : '<span class="tb-muted">&mdash;</span>');
            document.title = "Interstock Transfer #" + t.id + " | Invoice Me";

            $("#divWarehouses").html('<div>' + warehouseCard(t.from, "Source warehouse (stock out)", "") + '</div>'
                + '<div class="st-flow"><i class="fa fa-long-arrow-right"></i></div>'
                + '<div>' + warehouseCard(t.to, "Target warehouse (stock in)", "target") + '</div>');

            var qtys = $.map(t.quantities, function (q) { return TB.qtyUom(q.qty, q.uom); }).join(' &middot; ');
            $("#divDocMessage").html("");
            renderDocs(t);
            $("#divTiles").html(
                '<div class="tb-tile"><div class="v">' + t.lines.length + '</div><div class="l">Items</div></div>'
                + '<div class="tb-tile"><div class="v">' + t.orders.length + '</div><div class="l">Sales orders</div></div>'
                + '<div class="tb-tile q"><div class="v">' + (qtys || '&mdash;') + '</div><div class="l">Quantity transferred</div></div>'
                + '<div class="tb-tile q"><div class="v">' + money(t.totalAmount) + '</div><div class="l">Total value</div></div>');

            var h = "";
            $.each(t.lines, function (i, l) {
                h += '<tr><td>' + (i + 1) + '</td>';
                h += '<td><div class="tb-item-name">' + TB.esc(l.item) + '</div>' + (l.dim ? '<small class="text-muted item-dim">' + TB.esc(l.dim) + '</small>' : '') + '<div class="tb-muted tb-small">' + TB.esc(l.code) + '</div></td>';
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
                g += '<td><div class="tb-item-name">' + TB.esc(e.item) + '</div>' + (e.dim ? '<small class="text-muted item-dim">' + TB.esc(e.dim) + '</small>' : '') + '<div class="tb-muted tb-small">' + TB.esc(e.code) + '</div></td>';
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
                                    <label style="font-weight: bold; font-size: 16px;">Interstock Transfer - Details</label>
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
                                        <div class="tb-muted tb-small">Interstock transfer</div>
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
                            <div class="x_title"><strong>Documents</strong><div class="clearfix"></div></div>
                            <div class="x_content">
                                <div id="divDocMessage"></div>
                                <div class="st-wh-row" id="divDocs"></div>
                                <div class="tb-note">The transfer has already moved the stock. The invoice and the purchase entry are records of it and do not change any stock; creating the purchase entry reserves the items of sales order lines for those orders in the target warehouse.</div>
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
