<%@ Page Language="C#" AutoEventWireup="true" CodeFile="list_purchasereturns.aspx.cs" Inherits="web_purchase_list_purchasereturns" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Purchase Returns | Invoice Me</title>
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
        .pr-amount { text-align: right; white-space: nowrap; }
        .tb-table > thead > tr > th.pr-amount { text-align: right; }
        .pr-name { font-weight: 600; color: #1f2937; }
        .pr-id { font-weight: 600; color: #1a56c4; white-space: nowrap; }
        .tb-badge-s1 { background: #fff1e0; color: #b25e00; }
        .tb-badge-s2 { background: #e6f0fb; color: #1a56c4; }
        .tb-badge-s3 { background: #e3f6ec; color: #17794a; }
        .tb-badge-s4 { background: #eef0f3; color: #6b7280; }
        tr.pr-detail > td { background: #f8fafc; padding: 10px 16px 14px 40px; }
        tr.pr-detail .table { margin-bottom: 0; background: #fff; }
        tr.pr-detail .table > thead > tr > th { font-size: 11px; text-transform: uppercase; color: #6b7280; background: #f6f7f9; white-space: nowrap; }
        tr.pr-open > td { background: #f2f7fd; }
        tr.pr-cancelled > td { color: #9aa0a8; }
        .pr-summary { margin-left: 14px; font-size: 13px; color: #4b5563; }
        .pr-summary b { color: #1f2937; }
        .pr-ref { display: block; font-size: 11px; color: #6b7280; white-space: nowrap; }
    </style>

    <script type="text/javascript">
        // The filters of the last search; paging, sorting and the page size reuse them.
        var query = { filters: {}, perpage: 25, sortBy: "date", sortDir: "desc" };
        var COLS = 10;
        var STATUS = { 1: ["Initiated", "s1", "fa-hourglass-half"], 2: ["Received", "s2", "fa-truck"], 3: ["Approved", "s3", "fa-check-circle"], 4: ["Cancelled", "s4", "fa-ban"] };
        var REASON = { 0: "Damaged", 1: "Expired", 2: "Good condition" };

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
            TB.ajax("list_purchasereturns.aspx/getOptions", {}, function (o) {
                fillSelect("#slBranch", "All warehouses", o.branches);
                fillSelect("#slVendor", "All vendors", o.vendors);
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

        function statusBadge(status) {
            var s = STATUS[status] || ["Unknown", "s4", "fa-question"];
            return '<span class="tb-badge tb-badge-' + s[1] + '"><i class="fa ' + s[2] + '"></i> ' + s[0] + '</span>';
        }

        function readFilters() {
            var f = {};
            if ($.trim($("#txtSearch").val()) != "") f.search = $.trim($("#txtSearch").val());
            if ($("#txtFromDate").val() != "") f.from_date = $("#txtFromDate").val();
            if ($("#txtToDate").val() != "") f.to_date = $("#txtToDate").val();
            if ($("#slStatus").val() != "") f.status = $("#slStatus").val();
            if ($("#slBranch").val() != "") f.branch = $("#slBranch").val();
            if ($("#slVendor").val() != "") f.vendor = $("#slVendor").val();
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
            $("#slStatus, #slBranch, #slVendor, #slUser").val("");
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
            $("#tblReturns th.sortable").removeClass("active").find(".fa").attr("class", "fa fa-sort");
            $("#tblReturns th.sortable[data-col='" + query.sortBy + "']").addClass("active")
                .find(".fa").attr("class", "fa " + (query.sortDir == "asc" ? "fa-sort-asc" : "fa-sort-desc"));
        }

        function showError(page) {
            $("#tblReturns > tbody").html('<tr><td colspan="' + COLS + '"><div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>'
                + 'Unable to load purchase returns.<br /><button type="button" class="btn btn-primary btn-sm" style="margin-top:10px" onclick="loadPage(' + page + ')"><i class="fa fa-refresh"></i> Retry</button></div></td></tr>');
            $("#txtTotal").text("-");
            $("#divSummary").text("");
            $("#divRange").text("");
            $("#divPagination").html("");
        }

        function loadPage(page) {
            updateSortIcons();
            $("#tblReturns > tbody").html(TB.skeletonRows(Math.min(query.perpage, 8), COLS));
            TB.ajax("list_purchasereturns.aspx/searchReturns",
                { page: page, filters: query.filters, perpage: query.perpage, sortBy: query.sortBy, sortDir: query.sortDir },
                function (obj) { render(obj, page); },
                function () { showError(page); });
        }

        function render(obj, page) {
            $("#txtTotal").text(obj.count);
            if (obj.count == 0) {
                $("#divSummary").text("");
                $("#divRange").text("");
                $("#tblReturns > tbody").html('<tr><td colspan="' + COLS + '"><div class="tb-state"><i class="fa fa-search"></i>No purchase returns match your search.'
                    + '<br /><button type="button" class="btn btn-default btn-sm" style="margin-top:10px" onclick="clearFilters()">Clear filters</button></div></td></tr>');
                $("#divPagination").html("");
                return;
            }
            $("#divSummary").html('Initiated: <b>' + obj.initiated + '</b> &nbsp;|&nbsp; Received: <b>' + obj.received + '</b> &nbsp;|&nbsp; Approved: <b>' + obj.approved
                + '</b> &nbsp;|&nbsp; Cancelled: <b>' + obj.cancelled + '</b> &nbsp;|&nbsp; Value (not cancelled): <b>' + money(obj.totalAmount) + '</b>');
            var h = "";
            $.each(obj.rows, function (i, r) {
                h += '<tr class="pr-row' + (r.status == 4 ? ' pr-cancelled' : '') + '" data-id="' + r.id + '">';
                h += '<td class="pr-id"><a href="manage_purchasereturns.aspx?returnId=' + encodeURIComponent(r.id) + '">' + TB.esc(r.number) + '</a><span class="pr-ref">Ref #' + TB.esc(r.id) + '</span></td>';
                h += '<td class="tb-nowrap">' + TB.date(r.date) + '</td>';
                h += '<td><div class="pr-name">' + TB.esc(r.vendor) + '</div></td>';
                h += '<td>' + TB.esc(r.branch) + '</td>';
                h += '<td class="tb-nowrap">' + (r.purchase ? TB.esc(r.purchase) : '<span class="tb-muted">&mdash;</span>') + '</td>';
                h += '<td>' + statusBadge(r.status) + '</td>';
                h += '<td class="tb-nowrap">' + TB.esc(r.items) + '</td>';
                h += '<td class="pr-amount"><b>' + money(r.amount) + '</b>' + (r.tax > 0 ? '<span class="pr-ref">tax ' + money(r.tax) + '</span>' : '') + '</td>';
                h += '<td>' + (r.user ? TB.esc(r.user) : '<span class="tb-muted">&mdash;</span>') + '</td>';
                h += '<td class="tb-nowrap">';
                h += '<button type="button" class="btn btn-default btn-xs" onclick="toggleLines(' + r.id + ', this)"><i class="fa fa-list"></i> Items</button> ';
                h += '<a class="btn btn-default btn-xs" href="manage_purchasereturns.aspx?returnId=' + encodeURIComponent(r.id) + '"><i class="fa fa-eye"></i> View</a> ';
                h += '<a class="btn btn-default btn-xs" target="_blank" href="printPurchaseReturn.aspx?id=' + encodeURIComponent(r.id) + '" title="Print the purchase return"><i class="fa fa-print"></i> Print</a> ';
                if (r.canEdit) h += '<a class="btn btn-primary btn-xs" href="purchasereturn.aspx?prmId=' + encodeURIComponent(r.id) + '"><i class="fa fa-pencil"></i> Edit</a>';
                h += '</td></tr>';
            });
            $("#tblReturns > tbody").html(h);
            var from = (page - 1) * query.perpage + 1, to = Math.min(page * query.perpage, obj.count);
            $("#divRange").text("Showing " + from + "-" + to + " of " + obj.count);
            $("#divPagination").html(paginate(obj.count, query.perpage, page, "loadPage"));
        }

        function toggleLines(id, btn) {
            var row = $(btn).closest("tr");
            var next = row.next("tr.pr-detail");
            if (next.length) {
                next.remove();
                row.removeClass("pr-open");
                return;
            }
            row.addClass("pr-open");
            var detail = $('<tr class="pr-detail"><td colspan="' + COLS + '"><span class="tb-muted"><i class="fa fa-spinner fa-spin"></i> Loading items...</span></td></tr>').insertAfter(row);
            TB.ajax("list_purchasereturns.aspx/getDetail", { prmId: id }, function (t) {
                if (t.ok === false) { detail.find("td").html('<span class="text-danger">' + TB.esc(t.message || "Unable to load the items.") + '</span>'); return; }
                var h = '<div class="tb-small" style="margin-bottom:8px">'
                    + '<b>' + TB.esc(t.number) + '</b> returned ' + TB.date(t.date) + (t.user ? ' by ' + TB.esc(t.user) : '')
                    + (t.purchase.id > 0 ? ' &nbsp;|&nbsp; against purchase <b>' + TB.esc(t.purchase.invoice) + '</b>' : '')
                    + (t.note ? ' &nbsp;|&nbsp; ' + TB.esc(t.note) : '') + '</div>';
                h += '<table class="table table-condensed table-bordered"><thead><tr><th>Item</th><th>Batch</th><th>Reason</th><th class="pr-amount">Qty</th><th class="pr-amount">Rate</th>'
                    + '<th class="pr-amount">Discount</th><th class="pr-amount">Tax</th><th class="pr-amount">Total</th></tr></thead><tbody>';
                if (t.lines.length == 0) h += '<tr><td colspan="8" class="tb-muted">No items.</td></tr>';
                $.each(t.lines, function (i, l) {
                    h += '<tr><td><div class="tb-item-name">' + TB.esc(l.item) + '</div><div class="tb-muted tb-small">' + TB.esc(l.code) + '</div>' + (l.dim ? '<small class="text-muted item-dim">' + TB.esc(l.dim) + '</small>' : '') + '</td>';
                    h += '<td>' + (l.batch ? '<span class="tb-batch-no">' + TB.esc(l.batch) + '</span>' : '<span class="tb-muted">&mdash;</span>') + '</td>';
                    h += '<td>' + TB.esc(REASON[l.type] || "") + '</td>';
                    h += '<td class="pr-amount">' + TB.esc(l.qty) + (l.uom ? ' <span class="tb-muted tb-small">' + TB.esc(l.uom) + '</span>' : '') + '</td>';
                    h += '<td class="pr-amount">' + money(l.price) + '</td>';
                    h += '<td class="pr-amount">' + money(l.discountAmount) + '</td>';
                    h += '<td class="pr-amount">' + money(l.taxAmount) + ' <span class="tb-muted tb-small">(' + TB.esc(l.taxRate) + '%)</span></td>';
                    h += '<td class="pr-amount"><b>' + money(l.total) + '</b></td></tr>';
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
                                    <label style="font-weight: bold; font-size: 16px;">Purchase - Purchase Returns</label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <a href="purchasereturn.aspx" class="btn btn-success btn-sm" style="margin: 0;"><i class="fa fa-plus"></i> New Purchase Return</a>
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
                                                <input type="text" class="form-control" id="txtSearch" placeholder="Return no., purchase invoice, vendor, item, batch" />
                                            </div>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="txtFromDate">Return date from</label>
                                            <input type="text" class="form-control" id="txtFromDate" style="background-color: #fff" placeholder="From date" readonly="readonly" />
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="txtToDate">Return date to</label>
                                            <input type="text" class="form-control" id="txtToDate" style="background-color: #fff" placeholder="To date" readonly="readonly" />
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="slStatus">Status</label>
                                            <select class="form-control" id="slStatus">
                                                <option value="">All statuses</option>
                                                <option value="1">Initiated</option>
                                                <option value="2">Received</option>
                                                <option value="3">Approved</option>
                                                <option value="4">Cancelled</option>
                                            </select>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="slBranch">Warehouse</label>
                                            <select class="form-control" id="slBranch">
                                                <option value="">All warehouses</option>
                                            </select>
                                        </div>
                                        <div class="clearfix"></div>
                                        <div class="col-md-4 col-sm-6 col-xs-12 form-group">
                                            <label for="slVendor">Vendor</label>
                                            <select class="form-control" id="slVendor">
                                                <option value="">All vendors</option>
                                            </select>
                                        </div>
                                        <div class="col-md-3 col-sm-6 col-xs-12 form-group">
                                            <label for="slUser">Returned by</label>
                                            <select class="form-control" id="slUser">
                                                <option value="">All users</option>
                                            </select>
                                        </div>
                                        <div class="col-md-5 col-sm-12 col-xs-12 form-group" style="text-align: right; padding-top: 22px;">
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
                                        <strong>Purchase Returns</strong>
                                        <span class="badge" style="background: #d00101; margin-left: 5px;" id="txtTotal"></span>
                                        <span class="pr-summary" id="divSummary"></span>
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
                                    <table id="tblReturns" class="table table-hover tb-table">
                                        <thead>
                                            <tr>
                                                <th class="sortable" data-col="id" onclick="sortBy('id')">Return No.<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="date" onclick="sortBy('date')">Return Date<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="vendor" onclick="sortBy('vendor')">Vendor<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="branch" onclick="sortBy('branch')">Warehouse<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="purchase" onclick="sortBy('purchase')">Purchase<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="status" onclick="sortBy('status')">Status<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="items" onclick="sortBy('items')">Items<i class="fa fa-sort"></i></th>
                                                <th class="sortable pr-amount" data-col="amount" onclick="sortBy('amount')">Amount<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="user" onclick="sortBy('user')">Returned By<i class="fa fa-sort"></i></th>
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
