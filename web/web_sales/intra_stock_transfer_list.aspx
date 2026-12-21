<%@ Page Language="C#" AutoEventWireup="true" CodeFile="intra_stock_transfer_list.aspx.cs" Inherits="web_sales_intra_stock_transfer_list" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Intra Stock Transfers | Invoice Me</title>
    <script src="../js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="../js/jquery-2.0.3.js"></script>
    <script type="text/javascript" src="../js/jquery.cookie.js"></script>
    <script src="../js/pagination.js" type="text/javascript"></script>
    <script src="../js/track-batch.js" type="text/javascript"></script>

    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <link href="../css/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <link href="../css/bootstrap/daterangepicker.css" rel="stylesheet" />
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/mystyle.css" type="text/css" rel="stylesheet" />
    <link href="../css/track-batch.css" type="text/css" rel="stylesheet" />
    <link rel="stylesheet" href="../mobiscroll/css/jquery.mobile-1.1.0.min.css" />
    <script src="../mobiscroll/js/mobiscroll-2.0rc3.full.min.js" type="text/javascript"></script>
    <link href="../mobiscroll/css/mobiscroll-2.0rc3.full.min.css" rel="stylesheet" type="text/css" />

    <style>
        .st-amount { text-align: right; white-space: nowrap; }
        .tb-table > thead > tr > th.st-amount { text-align: right; }
        .st-warehouse { font-weight: 600; color: #1f2937; }
        .st-id { font-weight: 600; color: #1a56c4; white-space: nowrap; }
        .tb-badge-dispatched { background: #e6f0fb; color: #1a56c4; }
        .tb-badge-pending { background: #fff1e0; color: #b25e00; }
        .tb-badge-done { background: #e3f6ec; color: #17794a; }
        tr.st-detail > td { background: #f8fafc; padding: 10px 16px 14px 40px; }
        tr.st-detail .table { margin-bottom: 0; background: #fff; }
        tr.st-detail .table > thead > tr > th { font-size: 11px; text-transform: uppercase; color: #6b7280; background: #f6f7f9; white-space: nowrap; }
        tr.st-open > td { background: #f2f7fd; }
        .st-summary { margin-left: 14px; font-size: 13px; color: #4b5563; }
        .st-summary b { color: #1f2937; }
        .st-ref { display: block; font-size: 11px; color: #6b7280; white-space: nowrap; }
    </style>

    <script type="text/javascript">
        // The filters of the last search; paging, sorting and the page size reuse them.
        var query = { filters: {}, perpage: 25, sortBy: "date", sortDir: "desc" };
        var COLS = 10;

        $(document).ready(function () {
            if (!$.cookie("invntrystaffBranchId")) {
                location.href = "../dashboard.aspx";
                return false;
            }
            $('.footerDivContent').html("Copyright " + new Date().getFullYear() + " &copy;");
            var yyyy = new Date().getFullYear();
            $('#txtFromDate, #txtToDate').scroller({
                preset: 'date', endYear: yyyy + 100, setText: 'Next', invalid: {},
                theme: 'ios', display: 'modal', mode: 'scroller', dateFormat: 'dd-mm-yy'
            });
            $("#txtSearch").keypress(function (e) {
                if (e.which == 13) { runSearch(); return false; }
            });
            $('#form1').on('submit', function (e) { e.preventDefault(); });
            loadOptions();
            runSearch();
        });

        function fillSelect(id, allText, list) {
            var h = '<option value="">' + TB.esc(allText) + '</option>';
            $.each(list, function (i, o) { h += '<option value="' + TB.esc(o.id) + '">' + TB.esc(o.name) + '</option>'; });
            $(id).html(h);
        }

        function loadOptions() {
            TB.ajax("intra_stock_transfer_list.aspx/getOptions", {}, function (o) {
                fillSelect("#slSource", "All source warehouses", o.branches);
                fillSelect("#slTarget", "All target warehouses", o.branches);
                fillSelect("#slUser", "All users", o.users);
            }, function () { /* the dropdown filters are optional */ });
        }

        function money(v) {
            var n = Number(v);
            if (isNaN(n)) return "&mdash;";
            var parts = n.toFixed(2).split(".");
            parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",");
            return parts.join(".");
        }

        // Dispatched = left the source, waiting for the target; Pending receipt = the same transfer seen by a user of the target warehouse (action needed); Completed = received.
        function statusBadge(r) {
            if (r.status == "received") return '<span class="tb-badge tb-badge-done"><i class="fa fa-check-circle"></i> Completed</span>';
            if (r.canReceive) return '<span class="tb-badge tb-badge-pending" title="Dispatched to your warehouse and not received yet"><i class="fa fa-hourglass-half"></i> Pending receipt</span>';
            return '<span class="tb-badge tb-badge-dispatched" title="Dispatched and waiting for the target warehouse to receive it"><i class="fa fa-truck"></i> Dispatched</span>';
        }

        function readFilters() {
            var f = {};
            if ($.trim($("#txtSearch").val()) != "") f.search = $.trim($("#txtSearch").val());
            if ($("#txtFromDate").val() != "") f.from_date = $("#txtFromDate").val();
            if ($("#txtToDate").val() != "") f.to_date = $("#txtToDate").val();
            if ($("#slStatus").val() != "") f.status = $("#slStatus").val();
            if ($("#slDirection").val() != "") f.direction = $("#slDirection").val();
            if ($("#slSource").val() != "") f.source = $("#slSource").val();
            if ($("#slTarget").val() != "") f.target = $("#slTarget").val();
            if ($("#slUser").val() != "") f.user = $("#slUser").val();
            return f;
        }

        function runSearch() {
            query.filters = readFilters();
            query.perpage = parseInt($("#slPerpage").val(), 10);
            loadPage(1);
        }

        function clearFilters() {
            $("#txtSearch, #txtFromDate, #txtToDate").val("");
            $("#slStatus, #slDirection, #slSource, #slTarget, #slUser").val("");
            $("#slPerpage").val("25");
            query.sortBy = "date"; query.sortDir = "desc";
            runSearch();
        }

        function changePerPage() {
            query.perpage = parseInt($("#slPerpage").val(), 10);
            loadPage(1);
        }

        function sortBy(col) {
            if (query.sortBy == col) query.sortDir = query.sortDir == "asc" ? "desc" : "asc";
            else { query.sortBy = col; query.sortDir = (col == "date" || col == "id" || col == "amount" || col == "items") ? "desc" : "asc"; }
            loadPage(1);
        }

        function updateSortIcons() {
            $("#tblTransfers th.sortable").removeClass("active").find(".fa").attr("class", "fa fa-sort");
            $("#tblTransfers th.sortable[data-col='" + query.sortBy + "']").addClass("active")
                .find(".fa").attr("class", "fa " + (query.sortDir == "asc" ? "fa-sort-asc" : "fa-sort-desc"));
        }

        function showError(page) {
            $("#tblTransfers > tbody").html('<tr><td colspan="' + COLS + '"><div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>'
                + 'Unable to load intra stock transfers.<br /><button type="button" class="btn btn-primary btn-sm" style="margin-top:10px" onclick="loadPage(' + page + ')"><i class="fa fa-refresh"></i> Retry</button></div></td></tr>');
            $("#txtTotal").text("-");
            $("#divSummary").text("");
            $("#divRange").text("");
            $("#divPagination").html("");
        }

        function loadPage(page) {
            updateSortIcons();
            $("#tblTransfers > tbody").html(TB.skeletonRows(Math.min(query.perpage, 8), COLS));
            TB.ajax("intra_stock_transfer_list.aspx/searchTransfers",
                { page: page, filters: query.filters, perpage: query.perpage, sortBy: query.sortBy, sortDir: query.sortDir },
                function (obj) { render(obj, page); },
                function () { showError(page); });
        }

        function warehouseCell(name, state) {
            return '<div class="st-warehouse">' + TB.esc(name) + '</div>' + (state ? '<div class="tb-muted tb-small">' + TB.esc(state) + '</div>' : '');
        }

        function render(obj, page) {
            $("#txtTotal").text(obj.count);
            if (obj.count == 0) {
                $("#divSummary").text("");
                $("#divRange").text("");
                $("#tblTransfers > tbody").html('<tr><td colspan="' + COLS + '"><div class="tb-state"><i class="fa fa-search"></i>No intra stock transfers match your search.'
                    + '<br /><button type="button" class="btn btn-default btn-sm" style="margin-top:10px" onclick="clearFilters()">Clear filters</button></div></td></tr>');
                $("#divPagination").html("");
                return;
            }
            $("#divSummary").html('Awaiting receipt: <b>' + obj.pending + '</b> &nbsp;|&nbsp; Completed: <b>' + obj.received + '</b> &nbsp;|&nbsp; Value: <b>' + money(obj.totalAmount) + '</b>');
            var h = "";
            $.each(obj.rows, function (i, r) {
                h += '<tr class="st-row" data-id="' + r.id + '">';
                h += '<td class="st-id">Intra Out #' + TB.esc(r.id)
                    + (r.inId > 0 ? '<span class="st-ref">Intra In #' + TB.esc(r.inId) + '</span>' : '<span class="st-ref">Intra In: not received</span>') + '</td>';
                h += '<td class="tb-nowrap">' + TB.date(r.date) + '</td>';
                h += '<td>' + warehouseCell(r.from, r.fromState) + '</td>';
                h += '<td>' + warehouseCell(r.to, r.toState) + '</td>';
                h += '<td>' + statusBadge(r) + '</td>';
                h += '<td class="tb-nowrap">' + TB.esc(r.items) + '</td>';
                h += '<td class="st-amount"><b>' + money(r.amount) + '</b></td>';
                h += '<td>' + (r.user ? TB.esc(r.user) : '<span class="tb-muted">&mdash;</span>') + '</td>';
                h += '<td>' + (r.inId > 0 ? TB.date(r.inDate) + (r.inUser ? '<div class="tb-muted tb-small">' + TB.esc(r.inUser) + '</div>' : '') : '<span class="tb-muted">&mdash;</span>') + '</td>';
                h += '<td class="tb-nowrap">';
                h += '<button type="button" class="btn btn-default btn-xs" onclick="toggleLines(' + r.id + ', this)"><i class="fa fa-list"></i> Items</button> ';
                h += '<a class="btn btn-default btn-xs" target="_blank" href="intra_stock_print.aspx?stioId=' + encodeURIComponent(r.id) + '" title="Print the Delivery Challan"><i class="fa fa-print"></i> Challan</a> ';
                if (r.status == "received") h += '<a class="btn btn-default btn-xs" target="_blank" href="intra_stock_print.aspx?type=receipt&stioId=' + encodeURIComponent(r.id) + '" title="Print the Delivery Receipt"><i class="fa fa-print"></i> Receipt</a> ';
                if (r.canReceive) h += '<a class="btn btn-success btn-xs" href="intra_stock_receive.aspx?stioId=' + encodeURIComponent(r.id) + '"><i class="fa fa-download"></i> Receive</a> ';
                if (r.canEdit) h += '<a class="btn btn-primary btn-xs" href="intra_stock_transfer.aspx?stioId=' + encodeURIComponent(r.id) + '"><i class="fa fa-pencil"></i> Edit</a>';
                h += '</td></tr>';
            });
            $("#tblTransfers > tbody").html(h);
            var from = (page - 1) * query.perpage + 1, to = Math.min(page * query.perpage, obj.count);
            $("#divRange").text("Showing " + from + "-" + to + " of " + obj.count);
            $("#divPagination").html(paginate(obj.count, query.perpage, page, "loadPage"));
        }

        function toggleLines(id, btn) {
            var row = $(btn).closest("tr");
            var next = row.next("tr.st-detail");
            if (next.length) {
                next.remove();
                row.removeClass("st-open");
                return;
            }
            row.addClass("st-open");
            var detail = $('<tr class="st-detail"><td colspan="' + COLS + '"><span class="tb-muted"><i class="fa fa-spinner fa-spin"></i> Loading items...</span></td></tr>').insertAfter(row);
            TB.ajax("intra_stock_transfer_list.aspx/getDetail", { stioId: id }, function (t) {
                if (t.ok === false) { detail.find("td").html('<span class="text-danger">' + TB.esc(t.message || "Unable to load the items.") + '</span>'); return; }
                var done = t.status == "received";
                var h = '<div class="tb-small" style="margin-bottom:8px">'
                    + '<b>Intra Out #' + TB.esc(t.id) + '</b> dispatched ' + TB.date(t.date) + (t.user ? ' by ' + TB.esc(t.user) : '')
                    + (t.updatedBy && t.updated && !done ? ' &nbsp;|&nbsp; last edited ' + TB.date(t.updated) + ' by ' + TB.esc(t.updatedBy) : '')
                    + (done ? ' &nbsp;|&nbsp; <b>Intra In #' + TB.esc(t.inId) + '</b> received ' + TB.date(t.inDate) + (t.inUser ? ' by ' + TB.esc(t.inUser) : '') : ' &nbsp;|&nbsp; not received yet')
                    + '</div>';
                h += '<table class="table table-condensed table-bordered"><thead><tr><th>Item</th><th>Batch</th>'
                    + '<th class="st-amount">Dispatched</th>' + (done ? '<th class="st-amount">Received</th>' : '') + '<th class="st-amount">Rate</th><th class="st-amount">Amount</th></tr></thead><tbody>';
                if (t.lines.length == 0) h += '<tr><td colspan="6" class="tb-muted">No items.</td></tr>';
                $.each(t.lines, function (i, l) {
                    h += '<tr><td><div class="tb-item-name">' + TB.esc(l.item) + '</div>' + (l.dim ? '<small class="text-muted item-dim">' + TB.esc(l.dim) + '</small>' : '') + '<div class="tb-muted tb-small">' + TB.esc(l.code) + '</div></td>';
                    h += '<td>' + (l.batch ? '<span class="tb-batch-no">' + TB.esc(l.batch) + '</span>' : '<span class="tb-muted">&mdash;</span>') + '</td>';
                    h += '<td class="st-amount">' + TB.qtyUom(l.qty, l.uom) + '</td>';
                    if (done) h += '<td class="st-amount">' + TB.qtyUom(l.receivedQty, l.uom) + '</td>';
                    h += '<td class="st-amount">' + money(l.rate) + '</td>';
                    h += '<td class="st-amount"><b>' + money(l.amount) + '</b></td></tr>';
                });
                h += '</tbody></table>';
                detail.find("td").html(h);
            }, function () {
                detail.find("td").html('<span class="text-danger">Unable to load the items. Close and try again.</span>');
            });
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
                                    <label style="font-weight: bold; font-size: 16px;">Intra Stock Transfer - Transfers</label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <a href="intra_stock_receive.aspx" class="btn btn-warning btn-sm" style="margin: 0;"><i class="fa fa-download"></i> Intra In (Receive)</a>
                                    <a href="intra_stock_transfer.aspx" class="btn btn-success btn-sm" style="margin: 0;"><i class="fa fa-plus"></i> New Intra Out</a>
                                </div>
                            </div>
                        </nav>
                    </div>
                </div>

                <div class="right_col" role="main">
                    <div class="clearfix"></div>
                    <div class="row">
                        <div class="col-md-12 col-sm-12 col-xs-12">
                            <div class="x_panel tb-filter">
                                <div class="x_content">
                                    <div class="row">
                                        <div class="col-md-4 col-sm-12 col-xs-12 form-group">
                                            <label for="txtSearch">Search</label>
                                            <div class="input-group">
                                                <span class="input-group-addon"><i class="fa fa-search"></i></span>
                                                <input type="text" class="form-control" id="txtSearch" placeholder="Intra Out / Intra In no., item, batch" />
                                            </div>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="txtFromDate">Dispatch date from</label>
                                            <input type="text" class="form-control" id="txtFromDate" style="background-color: #fff" placeholder="From date" readonly="readonly" />
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="txtToDate">Dispatch date to</label>
                                            <input type="text" class="form-control" id="txtToDate" style="background-color: #fff" placeholder="To date" readonly="readonly" />
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="slStatus">Status</label>
                                            <select class="form-control" id="slStatus">
                                                <option value="">All statuses</option>
                                                <option value="pending">Dispatched - awaiting receipt</option>
                                                <option value="received">Completed (received)</option>
                                            </select>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="slDirection">My transfers</label>
                                            <select class="form-control" id="slDirection">
                                                <option value="">Out and in</option>
                                                <option value="out">Intra Out (dispatched by my warehouses)</option>
                                                <option value="in">Intra In (to my warehouses)</option>
                                            </select>
                                        </div>
                                        <div class="clearfix"></div>
                                        <div class="col-md-3 col-sm-6 col-xs-12 form-group">
                                            <label for="slSource">Source warehouse</label>
                                            <select class="form-control" id="slSource">
                                                <option value="">All source warehouses</option>
                                            </select>
                                        </div>
                                        <div class="col-md-3 col-sm-6 col-xs-12 form-group">
                                            <label for="slTarget">Target warehouse</label>
                                            <select class="form-control" id="slTarget">
                                                <option value="">All target warehouses</option>
                                            </select>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="slUser">Dispatched by</label>
                                            <select class="form-control" id="slUser">
                                                <option value="">All users</option>
                                            </select>
                                        </div>
                                        <div class="col-md-4 col-sm-12 col-xs-12 form-group" style="text-align: right; padding-top: 22px;">
                                            <button type="button" class="btn btn-default" onclick="clearFilters();"><i class="fa fa-times"></i> Clear Filters</button>
                                            <button type="button" class="btn btn-success" onclick="runSearch();"><i class="fa fa-search"></i> Search</button>
                                        </div>
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div class="row">
                        <div class="col-md-12 col-sm-12 col-xs-12">
                            <div class="x_panel">
                                <div class="x_title" style="margin-bottom: 0;">
                                    <div class="col-md-8 col-sm-8 col-xs-12">
                                        <strong>Intra Stock Transfers</strong>
                                        <span class="badge" style="background: #d00101; margin-left: 5px;" id="txtTotal"></span>
                                        <span class="st-summary" id="divSummary"></span>
                                    </div>
                                    <div class="col-md-4 col-sm-4 col-xs-12" style="text-align: right;">
                                        <span class="tb-muted tb-small">Rows per page</span>
                                        <select id="slPerpage" onchange="changePerPage();" class="input-sm">
                                            <option value="25" selected="selected">25</option>
                                            <option value="50">50</option>
                                            <option value="100">100</option>
                                        </select>
                                    </div>
                                    <div class="clearfix"></div>
                                </div>
                                <div class="x_content" style="overflow-x: auto;">
                                    <table id="tblTransfers" class="table table-hover tb-table">
                                        <thead>
                                            <tr>
                                                <th class="sortable" data-col="id" onclick="sortBy('id')">Transfer<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="date" onclick="sortBy('date')">Dispatch Date<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="source" onclick="sortBy('source')">Source Warehouse<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="target" onclick="sortBy('target')">Target Warehouse<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="status" onclick="sortBy('status')">Status<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="items" onclick="sortBy('items')">Items<i class="fa fa-sort"></i></th>
                                                <th class="sortable st-amount" data-col="amount" onclick="sortBy('amount')">Value<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="user" onclick="sortBy('user')">Dispatched By<i class="fa fa-sort"></i></th>
                                                <th>Received</th>
                                                <th>Actions</th>
                                            </tr>
                                        </thead>
                                        <tbody></tbody>
                                    </table>
                                    <div class="tb-pager">
                                        <div class="tb-muted tb-small" id="divRange"></div>
                                        <div id="divPagination"></div>
                                    </div>
                                </div>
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
