<%@ Page Language="C#" AutoEventWireup="true" CodeFile="qr_batch.aspx.cs" Inherits="web_inventory_qr_batch" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>QR Batch | Invoice Me</title>
    <script src="../js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="../js/jquery-2.0.3.js"></script>
    <script type="text/javascript" src="../js/jquery.cookie.js"></script>
    <script src="../js/pagination.js" type="text/javascript"></script>
    <script src="../js/track-batch.js" type="text/javascript"></script>
    <script src="../js/qrcode.js" type="text/javascript"></script>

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
        .qr-serial { font-weight: 600; color: #1a56c4; white-space: nowrap; }
        .qr-summary { margin-left: 14px; font-size: 13px; color: #4b5563; }
        .qr-summary b { color: #1f2937; }
        .tb-badge-printed { background: #e3f6ec; color: #17794a; }
        .tb-badge-notprinted { background: #fff1e0; color: #b25e00; }
        .tb-badge-mapped { background: #e3f6ec; color: #17794a; }
        .tb-badge-unmapped { background: #eef0f3; color: #4b5563; }
        .qr-info { display: flex; flex-wrap: wrap; gap: 8px 32px; font-size: 13px; color: #4b5563; }
        .qr-info b { display: block; font-size: 15px; color: #1f2937; }
        #tblQrs tbody tr.qr-row { cursor: pointer; }
        .qr-serial i { margin-right: 5px; color: #6b7280; }
        #popupQrView .modal-body { text-align: center; }
        #popupQrView canvas { width: 100%; max-width: 440px; height: auto; border: 1px dashed #c3c8d0; border-radius: 6px; background: #fff; }
        #popupQrView .qv-meta { margin-top: 12px; text-align: left; font-size: 13px; color: #4b5563; }
        #popupQrView .qv-meta div { display: flex; justify-content: space-between; gap: 12px; padding: 5px 0; border-bottom: 1px solid #f1f2f4; }
        #popupQrView .qv-meta div:last-child { border-bottom: 0; }
        #popupQrView .qv-meta b { color: #1f2937; text-align: right; }
        #popupQrView .qv-note { font-size: 12px; color: #6b7280; margin-top: 6px; }
    </style>

    <script type="text/javascript">
        // The filters of the last search; paging, sorting and the page size reuse them.
        var query = { filters: {}, perpage: 50, sortBy: "serial", sortDir: "asc" };
        var COLS = 6;
        var headerId = 0;
        var pageRows = [];   // the QR codes on screen, for the preview's Previous / Next
        var viewIdx = -1;

        $(document).ready(function () {
            if (!$.cookie("invntrystaffBranchId")) {
                location.href = "../dashboard.aspx";
                return false;
            }
            headerId = parseInt((/[?&]id=(\d+)/.exec(location.search) || [])[1], 10);
            if (!headerId) {
                location.href = "qr_manager.aspx";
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
            $("#tblQrs").on("click", "tr.qr-row", function () { openView(parseInt($(this).data("idx"), 10)); });
            $("#popupQrView").on("keydown", function (e) {
                if (e.which == 37) openView(viewIdx - 1); else if (e.which == 39) openView(viewIdx + 1);
            });
            $('#form1').on('submit', function (e) { e.preventDefault(); });
            loadBatch();
            runSearch();
        });

        function num(v) {
            return String(v).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
        }

        function loadBatch() {
            $("#lblBatchTitle").text("QR Batch #" + headerId);
            TB.ajax("qr_batch.aspx/getBatch", { headerId: headerId }, function (b) {
                if (b.ok === false) { $("#divBatch").html('<span class="text-danger">' + TB.esc(b.message || "Unable to load the batch.") + '</span>'); return; }
                var h = '<div><span class="tb-muted tb-small">Serial range</span><b>' + TB.esc(b.start) + ' &ndash; ' + TB.esc(b.end) + '</b></div>';
                h += '<div><span class="tb-muted tb-small">QR codes</span><b>' + num(b.qty) + '</b></div>';
                h += '<div><span class="tb-muted tb-small">Mapped</span><b>' + num(b.mapped) + ' <span class="tb-muted tb-small">of ' + num(b.qty) + '</span></b></div>';
                h += '<div><span class="tb-muted tb-small">Printed</span><b>' + (b.printed ? '<span class="tb-badge tb-badge-printed"><i class="fa fa-print"></i> Printed</span>'
                    : '<span class="tb-badge tb-badge-notprinted"><i class="fa fa-clock-o"></i> Not printed</span>') + '</b></div>';
                h += '<div><span class="tb-muted tb-small">Generated by</span><b>' + (b.user ? TB.esc(b.user) : '&mdash;') + '</b></div>';
                h += '<div><span class="tb-muted tb-small">Generated on</span><b>' + TB.date(b.created) + '</b></div>';
                $("#divBatch").html('<div class="qr-info">' + h + '</div>');
            }, function () { $("#divBatch").html('<span class="text-danger">Unable to load the batch.</span>'); });
        }

        function readFilters() {
            var f = {};
            if ($.trim($("#txtSearch").val()) != "") f.search = $.trim($("#txtSearch").val());
            if ($("#slStatus").val() != "") f.status = $("#slStatus").val();
            if ($("#txtFromDate").val() != "") f.from_date = $("#txtFromDate").val();
            if ($("#txtToDate").val() != "") f.to_date = $("#txtToDate").val();
            return f;
        }

        function runSearch() {
            query.filters = readFilters();
            query.perpage = parseInt($("#slPerpage").val(), 10);
            loadPage(1);
        }

        function clearFilters() {
            $("#txtSearch, #txtFromDate, #txtToDate").val("");
            $("#slStatus").val("");
            $("#slPerpage").val("50");
            query.sortBy = "serial"; query.sortDir = "asc";
            runSearch();
        }

        function changePerPage() {
            query.perpage = parseInt($("#slPerpage").val(), 10);
            loadPage(1);
        }

        function sortBy(col) {
            if (query.sortBy == col) query.sortDir = query.sortDir == "asc" ? "desc" : "asc";
            else { query.sortBy = col; query.sortDir = col == "mapped_at" ? "desc" : "asc"; }
            loadPage(1);
        }

        function updateSortIcons() {
            $("#tblQrs th.sortable").removeClass("active").find(".fa").attr("class", "fa fa-sort");
            $("#tblQrs th.sortable[data-col='" + query.sortBy + "']").addClass("active")
                .find(".fa").attr("class", "fa " + (query.sortDir == "asc" ? "fa-sort-asc" : "fa-sort-desc"));
        }

        function showError(page) {
            $("#tblQrs > tbody").html('<tr><td colspan="' + COLS + '"><div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>'
                + 'Unable to load the QR codes.<br /><button type="button" class="btn btn-primary btn-sm" style="margin-top:10px" onclick="loadPage(' + page + ')"><i class="fa fa-refresh"></i> Retry</button></div></td></tr>');
            $("#txtTotal").text("-");
            $("#divSummary").text("");
            $("#divRange").text("");
            $("#divPagination").html("");
        }

        function loadPage(page) {
            updateSortIcons();
            $("#tblQrs > tbody").html(TB.skeletonRows(Math.min(query.perpage, 8), COLS));
            TB.ajax("qr_batch.aspx/searchQrs",
                { headerId: headerId, page: page, filters: query.filters, perpage: query.perpage, sortBy: query.sortBy, sortDir: query.sortDir },
                function (obj) { render(obj, page); },
                function () { showError(page); });
        }

        function dash() { return '<span class="tb-muted">&mdash;</span>'; }

        // ---------- QR preview (the label as the printer prints it: 110 x 50 mm = 880 x 400 dots) ----------
        // Same layout as QrPrint.BuildPrn: QR code (21 modules, 10 dots each, ECC M, content = the serial) at x=80, serial number to its right, both vertically centred.
        function drawLabel(serial) {
            var cv = document.getElementById("cvLabel"), ctx = cv.getContext("2d");
            var W = 880, H = 400, cell = 10;
            cv.width = W; cv.height = H;
            ctx.fillStyle = "#fff"; ctx.fillRect(0, 0, W, H);
            var qr = qrcode(0, "M");
            qr.addData(String(serial), "Numeric");
            qr.make();
            var n = qr.getModuleCount(), size = n * cell, x0 = 80, y0 = Math.round((H - size) / 2);
            ctx.fillStyle = "#000";
            for (var r = 0; r < n; r++)
                for (var c = 0; c < n; c++)
                    if (qr.isDark(r, c)) ctx.fillRect(x0 + c * cell, y0 + r * cell, cell, cell);
            var text = String(serial), tx = x0 + size + 60, maxW = W - tx - 24, fs = 96;
            ctx.textBaseline = "middle";
            do { ctx.font = "bold " + fs + "px Arial, Helvetica, sans-serif"; fs -= 4; } while (ctx.measureText(text).width > maxW && fs > 24);
            ctx.fillText(text, tx, H / 2);
        }

        function openView(idx) {
            if (idx < 0 || idx >= pageRows.length) return;
            viewIdx = idx;
            var r = pageRows[idx];
            drawLabel(r.serial);
            $("#lblViewSerial").text(r.serial);
            var m = '<div><span>Status</span><b>' + (r.mapped ? 'Mapped' : 'Not mapped') + '</b></div>';
            if (r.mapped) {
                m += '<div><span>Item</span><b>' + (r.item ? TB.esc(r.item) : '&mdash;') + '</b></div>';
                m += '<div><span>Batch</span><b>' + (r.batch ? TB.esc(r.batch) : '&mdash;') + '</b></div>';
                m += '<div><span>Mapped by</span><b>' + (r.user ? TB.esc(r.user) : '&mdash;') + '</b></div>';
                m += '<div><span>Mapped on</span><b>' + TB.date(r.mappedAt) + '</b></div>';
            }
            $("#divViewMeta").html(m);
            $("#btnViewPrev").prop("disabled", idx == 0);
            $("#btnViewNext").prop("disabled", idx == pageRows.length - 1);
            $("#popupQrView").modal("show");
        }

        function downloadLabel() {
            var a = document.createElement("a");
            a.href = document.getElementById("cvLabel").toDataURL("image/png");
            a.download = "QR_" + pageRows[viewIdx].serial + ".png";
            document.body.appendChild(a); a.click(); document.body.removeChild(a);
        }

        function render(obj, page) {
            $("#txtTotal").text(obj.count);
            if (obj.count == 0) {
                $("#divSummary").text("");
                $("#divRange").text("");
                $("#tblQrs > tbody").html('<tr><td colspan="' + COLS + '"><div class="tb-state"><i class="fa fa-qrcode"></i>No QR codes match your search.'
                    + '<br /><button type="button" class="btn btn-default btn-sm" style="margin-top:10px" onclick="clearFilters()">Clear filters</button></div></td></tr>');
                $("#divPagination").html("");
                return;
            }
            $("#divSummary").html('Mapped: <b>' + num(obj.mapped) + '</b> &nbsp;|&nbsp; Not mapped: <b>' + num(obj.count - obj.mapped) + '</b>');
            var h = "";
            pageRows = obj.rows;
            $.each(obj.rows, function (i, r) {
                h += '<tr class="qr-row" data-idx="' + i + '" title="Click to preview this QR code">';
                h += '<td class="qr-serial"><i class="fa fa-qrcode"></i>' + TB.esc(r.serial) + '</td>';
                h += '<td>' + (r.mapped ? '<span class="tb-badge tb-badge-mapped"><i class="fa fa-check-circle"></i> Mapped</span>' : '<span class="tb-badge tb-badge-unmapped">Not mapped</span>') + '</td>';
                h += '<td>' + (r.item ? '<div class="tb-item-name">' + TB.esc(r.item) + '</div><div class="tb-muted tb-small">' + TB.esc(r.code) + '</div>' : dash()) + '</td>';
                h += '<td>' + (r.batch ? '<span class="tb-batch-no">' + TB.esc(r.batch) + '</span>' : dash()) + '</td>';
                h += '<td>' + (r.user ? TB.esc(r.user) : dash()) + '</td>';
                h += '<td class="tb-nowrap">' + TB.date(r.mappedAt) + '</td>';
                h += '</tr>';
            });
            $("#tblQrs > tbody").html(h);
            var from = (page - 1) * query.perpage + 1, to = Math.min(page * query.perpage, obj.count);
            $("#divRange").text("Showing " + num(from) + "-" + num(to) + " of " + num(obj.count));
            $("#divPagination").html(paginate(obj.count, query.perpage, page, "loadPage"));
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
                                    <label style="font-weight: bold; font-size: 16px;" id="lblBatchTitle">QR Batch</label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <a href="qr_manager.aspx" class="btn btn-default btn-sm" style="margin: 0;"><i class="fa fa-arrow-left"></i> Back to QR Manager</a>
                                </div>
                            </div>
                        </nav>
                    </div>
                </div>

                <div class="right_col" role="main">
                    <div class="clearfix"></div>
                    <div class="row">
                        <div class="col-md-12 col-sm-12 col-xs-12">
                            <div class="x_panel">
                                <div class="x_content" id="divBatch"><span class="tb-muted"><i class="fa fa-spinner fa-spin"></i> Loading batch...</span></div>
                            </div>
                        </div>
                    </div>

                    <div class="row">
                        <div class="col-md-12 col-sm-12 col-xs-12">
                            <div class="x_panel tb-filter">
                                <div class="x_content">
                                    <div class="row">
                                        <div class="col-md-4 col-sm-12 col-xs-12 form-group">
                                            <label for="txtSearch">Search</label>
                                            <div class="input-group">
                                                <span class="input-group-addon"><i class="fa fa-search"></i></span>
                                                <input type="text" class="form-control" id="txtSearch" placeholder="Serial number, item, batch" />
                                            </div>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="slStatus">Status</label>
                                            <select class="form-control" id="slStatus">
                                                <option value="">All</option>
                                                <option value="mapped">Mapped</option>
                                                <option value="unmapped">Not mapped</option>
                                            </select>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="txtFromDate">Mapped from</label>
                                            <input type="text" class="form-control" id="txtFromDate" style="background-color: #fff" placeholder="From date" readonly="readonly" />
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="txtToDate">Mapped to</label>
                                            <input type="text" class="form-control" id="txtToDate" style="background-color: #fff" placeholder="To date" readonly="readonly" />
                                        </div>
                                        <div class="col-md-2 col-sm-12 col-xs-12 form-group" style="text-align: right; padding-top: 22px;">
                                            <button type="button" class="btn btn-default" onclick="clearFilters();"><i class="fa fa-times"></i></button>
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
                                        <strong>QR Codes</strong>
                                        <span class="badge" style="background: #d00101; margin-left: 5px;" id="txtTotal"></span>
                                        <span class="qr-summary" id="divSummary"></span>
                                    </div>
                                    <div class="col-md-4 col-sm-4 col-xs-12" style="text-align: right;">
                                        <span class="tb-muted tb-small">Rows per page</span>
                                        <select id="slPerpage" onchange="changePerPage();" class="input-sm">
                                            <option value="25">25</option>
                                            <option value="50" selected="selected">50</option>
                                            <option value="100">100</option>
                                            <option value="200">200</option>
                                        </select>
                                    </div>
                                    <div class="clearfix"></div>
                                </div>
                                <div class="x_content" style="overflow-x: auto;">
                                    <table id="tblQrs" class="table table-hover tb-table">
                                        <thead>
                                            <tr>
                                                <th class="sortable" data-col="serial" onclick="sortBy('serial')">Serial No.<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="status" onclick="sortBy('status')">Status<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="item" onclick="sortBy('item')">Item<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="batch" onclick="sortBy('batch')">Batch<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="user" onclick="sortBy('user')">Mapped By<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="mapped_at" onclick="sortBy('mapped_at')">Mapped On<i class="fa fa-sort"></i></th>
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
        <!-- QR preview modal -->
        <div class="modal fade" id="popupQrView" tabindex="-1" role="dialog" aria-labelledby="popupQrViewTitle">
            <div class="modal-dialog" role="document">
                <div class="modal-content">
                    <div class="modal-header">
                        <button type="button" class="close" data-dismiss="modal" aria-label="Close">&times;</button>
                        <h4 class="modal-title" id="popupQrViewTitle"><i class="fa fa-qrcode"></i> QR <span id="lblViewSerial"></span></h4>
                    </div>
                    <div class="modal-body">
                        <canvas id="cvLabel" width="880" height="400"></canvas>
                        <div class="qv-note">Label preview: 110 &times; 50 mm. The QR code contains the serial number.</div>
                        <div class="qv-meta" id="divViewMeta"></div>
                    </div>
                    <div class="modal-footer">
                        <button type="button" class="btn btn-default pull-left" id="btnViewPrev" onclick="openView(viewIdx - 1);"><i class="fa fa-chevron-left"></i> Previous</button>
                        <button type="button" class="btn btn-default pull-left" id="btnViewNext" onclick="openView(viewIdx + 1);">Next <i class="fa fa-chevron-right"></i></button>
                        <button type="button" class="btn btn-default" onclick="downloadLabel();"><i class="fa fa-download"></i> Download PNG</button>
                        <button type="button" class="btn btn-primary" data-dismiss="modal">Close</button>
                    </div>
                </div>
            </div>
        </div>
    </form>

    <script src="../js/bootstrap/bootstrap.min.js"></script>
    <script src="../js/bootstrap/fastclick.js"></script>
    <script src="../js/bootstrap/nprogress.js"></script>
    <script src="../js/bootstrap/icheck.min.js"></script>
    <script src="../js/bootstrap/custom.min.js"></script>
</body>
</html>
