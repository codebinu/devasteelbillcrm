<%@ Page Language="C#" AutoEventWireup="true" CodeFile="qr_manager.aspx.cs" Inherits="web_inventory_qr_manager" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>QR Manager | Invoice Me</title>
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
        .qr-id { font-weight: 600; color: #1a56c4; white-space: nowrap; }
        .qr-num { text-align: right; white-space: nowrap; }
        .tb-table > thead > tr > th.qr-num { text-align: right; }
        .qr-range { font-weight: 600; color: #1f2937; white-space: nowrap; }
        .qr-summary { margin-left: 14px; font-size: 13px; color: #4b5563; }
        .qr-summary b { color: #1f2937; }
        .tb-badge-printed { background: #e3f6ec; color: #17794a; }
        .tb-badge-notprinted { background: #fff1e0; color: #b25e00; }
        .tb-badge-mapped { background: #e3f6ec; color: #17794a; }
        .tb-badge-partial { background: #e6f0fb; color: #1a56c4; }
        .tb-badge-unmapped { background: #eef0f3; color: #4b5563; }
        #popupQr .form-control[readonly] { background: #f3f4f6; font-weight: 600; }
        #popupQr .qr-hint { font-size: 12px; color: #6b7280; margin-top: 4px; }
        #popupQr .qr-error { display: none; margin: 0 0 10px; }
        #popupPrint .pr-bar { display: flex; flex-wrap: wrap; align-items: flex-end; gap: 8px 18px; margin-bottom: 10px; }
        #popupPrint .pr-bar label { display: block; font-size: 12px; color: #6b7280; margin-bottom: 2px; }
        #popupPrint .pr-list { max-height: 300px; overflow-y: auto; border: 1px solid #e5e7eb; }
        #popupPrint .pr-list .table { margin-bottom: 0; }
        #popupPrint .pr-selected { font-size: 14px; color: #4b5563; }
        #popupPrint .pr-selected b { color: #d00101; font-size: 16px; }
        #popupPrint .pr-done { display: none; margin-top: 12px; }
        #popupPrint .pr-history { margin-top: 14px; }
        #popupPrint .pr-history h5 { margin: 0 0 6px; font-weight: 600; }
        #popupPrint .pr-error { display: none; margin: 0 0 10px; }
        .tb-badge-confirmed { background: #e3f6ec; color: #17794a; }
    </style>

    <script type="text/javascript">
        // The filters of the last search; paging, sorting and the page size reuse them.
        var query = { filters: {}, perpage: 25, sortBy: "date", sortDir: "desc" };
        var COLS = 8;
        var MAX_PER_RUN = 10000;
        var qrStart = 0;     // start serial shown in the modal
        var generating = false;
        var curPage = 1;
        var batchRows = {};  // the listed batches by id, for the Print modal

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
            $("#txtCount").on("input", function () {
                var digits = $(this).val().replace(/\D/g, "").replace(/^0+/, "");
                $(this).val(digits);
                updateEnd();
            }).keypress(function (e) {
                if (e.which == 13) { generateQr(); return false; }
            });
            $("#popupQr").on("shown.bs.modal", function () { $("#txtCount").focus(); });
            $("#tblPrQrs").on("change", ".chkQr", function () {
                setSerial($(this).val(), this.checked);
                updateSelected();
                $("#chkPage").prop("checked", $(".chkQr:not(:checked)").length == 0);
            });
            $("#chkPage").on("change", function () {
                var on = this.checked;
                $(".chkQr").each(function () { setSerial($(this).val(), on); $(this).prop("checked", on); });
                updateSelected();
                $("#chkPage").prop("checked", on);
            });
            $("#txtPrSearch").keypress(function (e) { if (e.which == 13) { loadPrintPage(1); return false; } });
            $("#slPrPerpage").on("change", function () { pr.perpage = parseInt($(this).val(), 10); loadPrintPage(1); });
            $("#txtPrFrom, #txtPrTo").on("input", function () { $(this).val($(this).val().replace(/\D/g, "")); });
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
            TB.ajax("qr_manager.aspx/getOptions", {}, function (o) {
                fillSelect("#slUser", "All users", o.users);
            }, function () { /* the dropdown filter is optional */ });
        }

        function num(v) {
            return String(v).replace(/\B(?=(\d{3})+(?!\d))/g, ",");
        }

        function printedBadge(p) {
            return p ? '<span class="tb-badge tb-badge-printed"><i class="fa fa-print"></i> Printed</span>'
                : '<span class="tb-badge tb-badge-notprinted"><i class="fa fa-clock-o"></i> Not printed</span>';
        }

        function mappingBadge(r) {
            if (r.mapped <= 0) return '<span class="tb-badge tb-badge-unmapped">Not mapped</span>';
            if (r.mapped >= r.qty) return '<span class="tb-badge tb-badge-mapped"><i class="fa fa-check-circle"></i> All mapped</span>';
            return '<span class="tb-badge tb-badge-partial">Partly mapped</span>';
        }

        function readFilters() {
            var f = {};
            if ($.trim($("#txtSearch").val()) != "") f.search = $.trim($("#txtSearch").val());
            if ($("#txtFromDate").val() != "") f.from_date = $("#txtFromDate").val();
            if ($("#txtToDate").val() != "") f.to_date = $("#txtToDate").val();
            if ($("#slPrinted").val() != "") f.printed = $("#slPrinted").val();
            if ($("#slMapping").val() != "") f.mapping = $("#slMapping").val();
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
            $("#slPrinted, #slMapping, #slUser").val("");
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
            else { query.sortBy = col; query.sortDir = (col == "date" || col == "id" || col == "start" || col == "qty" || col == "mapped") ? "desc" : "asc"; }
            loadPage(1);
        }

        function updateSortIcons() {
            $("#tblBatches th.sortable").removeClass("active").find(".fa").attr("class", "fa fa-sort");
            $("#tblBatches th.sortable[data-col='" + query.sortBy + "']").addClass("active")
                .find(".fa").attr("class", "fa " + (query.sortDir == "asc" ? "fa-sort-asc" : "fa-sort-desc"));
        }

        function showError(page) {
            $("#tblBatches > tbody").html('<tr><td colspan="' + COLS + '"><div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>'
                + 'Unable to load the QR batches.<br /><button type="button" class="btn btn-primary btn-sm" style="margin-top:10px" onclick="loadPage(' + page + ')"><i class="fa fa-refresh"></i> Retry</button></div></td></tr>');
            $("#txtTotal").text("-");
            $("#divSummary").text("");
            $("#divRange").text("");
            $("#divPagination").html("");
        }

        function loadPage(page) {
            curPage = page;
            updateSortIcons();
            $("#tblBatches > tbody").html(TB.skeletonRows(Math.min(query.perpage, 8), COLS));
            TB.ajax("qr_manager.aspx/searchBatches",
                { page: page, filters: query.filters, perpage: query.perpage, sortBy: query.sortBy, sortDir: query.sortDir },
                function (obj) { render(obj, page); },
                function () { showError(page); });
        }

        function render(obj, page) {
            $("#txtTotal").text(obj.count);
            if (obj.count == 0) {
                $("#divSummary").text("");
                $("#divRange").text("");
                $("#tblBatches > tbody").html('<tr><td colspan="' + COLS + '"><div class="tb-state"><i class="fa fa-qrcode"></i>No QR batches match your search.'
                    + '<br /><button type="button" class="btn btn-default btn-sm" style="margin-top:10px" onclick="clearFilters()">Clear filters</button></div></td></tr>');
                $("#divPagination").html("");
                return;
            }
            $("#divSummary").html('QR codes: <b>' + num(obj.qr) + '</b> &nbsp;|&nbsp; Mapped: <b>' + num(obj.mapped) + '</b> &nbsp;|&nbsp; Printed batches: <b>' + obj.printed + '</b>');
            var h = "";
            batchRows = {};
            $.each(obj.rows, function (i, r) {
                batchRows[r.id] = r;
                h += '<tr data-id="' + r.id + '">';
                h += '<td class="qr-id"><a href="qr_batch.aspx?id=' + encodeURIComponent(r.id) + '" title="View the QR codes of this batch">#' + TB.esc(r.id) + '</a></td>';
                h += '<td class="qr-range">' + TB.esc(r.start) + ' &ndash; ' + TB.esc(r.end) + '</td>';
                h += '<td class="qr-num"><b>' + num(r.qty) + '</b></td>';
                h += '<td class="qr-num">' + num(r.mapped) + ' <span class="tb-muted tb-small">of ' + num(r.qty) + '</span><div>' + mappingBadge(r) + '</div></td>';
                h += '<td>' + printedBadge(r.printed) + '</td>';
                h += '<td>' + (r.user ? TB.esc(r.user) : '<span class="tb-muted">&mdash;</span>') + '</td>';
                h += '<td class="tb-nowrap">' + TB.date(r.created) + '</td>';
                h += '<td class="tb-nowrap"><a class="btn btn-default btn-xs" href="qr_batch.aspx?id=' + encodeURIComponent(r.id) + '"><i class="fa fa-qrcode"></i> View QR Codes</a> '
                    + '<button type="button" class="btn btn-primary btn-xs" onclick="openPrint(' + r.id + ');"><i class="fa fa-print"></i> Print</button></td>';
                h += '</tr>';
            });
            $("#tblBatches > tbody").html(h);
            var from = (page - 1) * query.perpage + 1, to = Math.min(page * query.perpage, obj.count);
            $("#divRange").text("Showing " + from + "-" + to + " of " + obj.count);
            $("#divPagination").html(paginate(obj.count, query.perpage, page, "loadPage"));
        }

        // ---------- Print QR Codes ----------
        var pr = { id: 0, start: 0, end: 0, qty: 0, sel: {}, count: 0, page: 1, perpage: 50, total: 0, lastPrintId: 0 };

        function showPrintError(msg) {
            if (msg) $("#divPrError").text(msg).show(); else $("#divPrError").hide().text("");
        }

        function updateSelected() {
            $("#lblSelected").text(num(pr.count));
            $("#lblSelectedOf").text(num(pr.qty));
            $("#btnPrnGenerate").prop("disabled", pr.count == 0);
            $("#chkPage").prop("checked", false);
        }

        function openPrint(id) {
            var b = batchRows[id];
            if (!b) return;
            pr = { id: b.id, start: b.start, end: b.end, qty: b.qty, sel: {}, count: 0, page: 1, perpage: parseInt($("#slPrPerpage").val(), 10), total: 0, lastPrintId: 0 };
            $("#lblPrBatch").text("#" + b.id + "  (" + b.start + " - " + b.end + ")");
            $("#txtPrSearch, #txtPrFrom, #txtPrTo").val("");
            $("#divPrDone").hide();
            showPrintError("");
            updateSelected();
            $("#popupPrint").modal("show");
            loadPrintPage(1);
            loadPrints();
        }

        function loadPrintPage(page) {
            pr.page = page;
            $("#tblPrQrs > tbody").html(TB.skeletonRows(6, 3));
            var f = {};
            if ($.trim($("#txtPrSearch").val()) != "") f.search = $.trim($("#txtPrSearch").val());
            TB.ajax("qr_manager.aspx/searchQrs", { headerId: pr.id, page: page, filters: f, perpage: pr.perpage, sortBy: "serial", sortDir: "asc" }, function (o) {
                pr.total = o.count;
                if (o.count == 0) {
                    $("#tblPrQrs > tbody").html('<tr><td colspan="3"><div class="tb-state"><i class="fa fa-search"></i>No QR codes match.</div></td></tr>');
                    $("#divPrPaging").html("");
                    return;
                }
                var h = "";
                $.each(o.rows, function (i, r) {
                    h += '<tr><td style="width:36px"><input type="checkbox" class="chkQr" value="' + r.serial + '"' + (pr.sel[r.serial] ? ' checked="checked"' : '') + ' /></td>';
                    h += '<td class="qr-range">' + TB.esc(r.serial) + '</td>';
                    h += '<td>' + (r.mapped ? '<span class="tb-badge tb-badge-mapped">Mapped</span>' : '<span class="tb-badge tb-badge-unmapped">Not mapped</span>') + '</td></tr>';
                });
                $("#tblPrQrs > tbody").html(h);
                $("#divPrPaging").html(paginate(o.count, pr.perpage, page, "loadPrintPage"));
                $("#chkPage").prop("checked", $(".chkQr").length > 0 && $(".chkQr:not(:checked)").length == 0);
            }, function () {
                $("#tblPrQrs > tbody").html('<tr><td colspan="3"><div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>Unable to load the QR codes.</div></td></tr>');
            });
        }

        function setSerial(serial, on) {
            if (on && !pr.sel[serial]) { pr.sel[serial] = true; pr.count++; }
            else if (!on && pr.sel[serial]) { delete pr.sel[serial]; pr.count--; }
        }

        function printSelectAll() {
            for (var s = pr.start; s <= pr.end; s++) setSerial(s, true);
            $(".chkQr").prop("checked", true);
            updateSelected();
            $("#chkPage").prop("checked", $(".chkQr").length > 0);
        }

        function printDeselectAll() {
            pr.sel = {}; pr.count = 0;
            $(".chkQr").prop("checked", false);
            updateSelected();
        }

        function printSelectRange() {
            var from = parseInt($("#txtPrFrom").val(), 10), to = parseInt($("#txtPrTo").val(), 10);
            if (isNaN(from) || isNaN(to)) { showPrintError("Enter the first and the last serial number of the range."); return; }
            if (from > to) { showPrintError("The first serial number is greater than the last one."); return; }
            if (from < pr.start || to > pr.end) { showPrintError("The range must be inside this batch (" + pr.start + " - " + pr.end + ")."); return; }
            showPrintError("");
            for (var s = from; s <= to; s++) setSerial(s, true);
            $(".chkQr").each(function () { if (pr.sel[$(this).val()]) $(this).prop("checked", true); });
            updateSelected();
            $("#chkPage").prop("checked", $(".chkQr").length > 0 && $(".chkQr:not(:checked)").length == 0);
        }

        function selectionText() {
            var keys = $.map(pr.sel, function (v, k) { return parseInt(k, 10); }).sort(function (a, b) { return a - b; });
            var parts = [], i = 0;
            while (i < keys.length) {
                var j = i;
                while (j + 1 < keys.length && keys[j + 1] == keys[j] + 1) j++;
                parts.push(keys[i] == keys[j] ? String(keys[i]) : keys[i] + "-" + keys[j]);
                i = j + 1;
            }
            return parts.join(",");
        }

        function downloadPrn(printId) {
            var f = $('<iframe style="display:none"></iframe>').attr("src", "qr_print_download.aspx?id=" + encodeURIComponent(printId)).appendTo("body");
            setTimeout(function () { f.remove(); }, 60000);
        }

        function loadPrints() {
            $("#divPrHistory").html('<span class="tb-muted"><i class="fa fa-spinner fa-spin"></i> Loading print history...</span>');
            TB.ajax("qr_manager.aspx/getPrints", { headerId: pr.id }, function (o) {
                if (o.ok === false || !o.rows || o.rows.length == 0) { $("#divPrHistory").html('<span class="tb-muted tb-small">Not printed yet.</span>'); return; }
                var h = '<table class="table table-condensed table-bordered"><thead><tr><th>Print</th><th>Labels</th><th>Serials</th><th>Generated</th><th>Status</th><th></th></tr></thead><tbody>';
                $.each(o.rows, function (i, p) {
                    h += '<tr><td>#' + p.id + '</td><td>' + num(p.count) + (p.full ? ' <span class="tb-muted tb-small">(whole batch)</span>' : '') + '</td>';
                    h += '<td class="tb-small" style="word-break:break-all">' + TB.esc(p.selection) + '</td>';
                    h += '<td class="tb-nowrap">' + TB.date(p.created) + (p.user ? '<div class="tb-muted tb-small">' + TB.esc(p.user) + '</div>' : '') + '</td>';
                    h += '<td>' + (p.confirmed ? '<span class="tb-badge tb-badge-confirmed"><i class="fa fa-check-circle"></i> Printed</span>' : '<span class="tb-badge tb-badge-notprinted">Not confirmed</span>') + '</td>';
                    h += '<td class="tb-nowrap"><button type="button" class="btn btn-default btn-xs" onclick="downloadPrn(' + p.id + ');"><i class="fa fa-download"></i> PRN</button>'
                        + (p.confirmed ? '' : ' <button type="button" class="btn btn-success btn-xs" onclick="confirmPrint(' + p.id + ');"><i class="fa fa-check"></i> Confirm printed</button>') + '</td></tr>';
                });
                $("#divPrHistory").html(h + '</tbody></table>');
            }, function () { $("#divPrHistory").html('<span class="text-danger tb-small">Unable to load the print history.</span>'); });
        }

        var prnBusy = false;
        function generatePrn() {
            if (prnBusy || pr.count == 0) return;
            prnBusy = true;
            $("#btnPrnGenerate").prop("disabled", true).html('<i class="fa fa-spinner fa-spin"></i> Generating...');
            showPrintError("");
            var done = function () { prnBusy = false; $("#btnPrnGenerate").html('<i class="fa fa-download"></i> Generate PRN &amp; Download'); updateSelected(); };
            TB.ajax("qr_manager.aspx/createPrint", { headerId: pr.id, selection: selectionText() }, function (o) {
                done();
                if (o.ok === false) { showPrintError(o.message || "Unable to generate the PRN file."); return; }
                pr.lastPrintId = o.printId;
                downloadPrn(o.printId);
                $("#lblDoneText").html("PRN file of print <b>#" + o.printId + "</b> (" + num(o.count) + " labels" + (o.full ? ", the whole batch" : ", partial selection") + ") downloaded. "
                    + (o.full ? "Once the labels are printed, confirm it to mark the batch as printed." : "Confirm it once the labels are printed; a partial print does not mark the batch as printed."));
                $("#divPrDone").show();
                loadPrints();
            }, function () { done(); showPrintError("The request failed. Please try again."); });
        }

        function confirmPrint(printId) {
            TB.ajax("qr_manager.aspx/confirmPrint", { printId: printId }, function (o) {
                if (o.ok === false) { showPrintError(o.message || "Unable to confirm the print."); return; }
                showPrintError("");
                if (printId == pr.lastPrintId) $("#divPrDone").hide();
                loadPrints();
                if (o.batchPrinted) loadPage(curPage);
            }, function () { showPrintError("The request failed. Please try again."); });
        }

        // ---------- New QR Generation ----------
        function showModalError(msg) {
            if (msg) $("#divQrError").text(msg).show(); else $("#divQrError").hide().text("");
        }

        function updateEnd() {
            var n = parseInt($("#txtCount").val(), 10);
            showModalError("");
            if (!qrStart || isNaN(n) || n < 1) { $("#txtEndSerial").val(""); return; }
            if (n > MAX_PER_RUN) { $("#txtEndSerial").val(""); showModalError("At most " + num(MAX_PER_RUN) + " QR codes can be generated at a time."); return; }
            $("#txtEndSerial").val(qrStart + n - 1);
        }

        function openGenerate() {
            generating = false;
            $("#txtCount, #txtStartSerial, #txtEndSerial").val("");
            $("#btnGenerate").prop("disabled", true);
            showModalError("");
            qrStart = 0;
            $("#popupQr").modal("show");
            TB.ajax("qr_manager.aspx/getNextSerial", {}, function (o) {
                if (o.ok === false) { showModalError(o.message || "Unable to load the start serial."); return; }
                qrStart = o.start;
                MAX_PER_RUN = o.max || MAX_PER_RUN;
                $("#txtStartSerial").val(qrStart);
                $("#btnGenerate").prop("disabled", false);
                updateEnd();
            }, function () { showModalError("Unable to load the start serial. Close and try again."); });
        }

        function generateQr() {
            if (generating) return;
            var n = parseInt($("#txtCount").val(), 10);
            if (isNaN(n) || n < 1) { showModalError("Enter the number of QR codes to generate."); $("#txtCount").focus(); return; }
            if (n > MAX_PER_RUN) { updateEnd(); return; }
            generating = true;
            $("#btnGenerate").prop("disabled", true).html('<i class="fa fa-spinner fa-spin"></i> Generating...');
            showModalError("");
            var done = function () { generating = false; $("#btnGenerate").prop("disabled", false).html('<i class="fa fa-qrcode"></i> Generate'); };
            TB.ajax("qr_manager.aspx/generate", { count: n }, function (o) {
                done();
                if (o.ok === false) { showModalError(o.message || "Unable to generate the QR codes."); return; }
                $("#popupQr").modal("hide");
                bootbox.alert("<b>" + num(o.count) + "</b> QR codes generated (batch #" + o.id + ").<br />Serials <b>" + o.start + "</b> to <b>" + o.end + "</b>.");
                clearFilters();
            }, function () {
                done();
                showModalError("The request failed. Check the list before trying again, as the QR codes may already have been generated.");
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
                                    <label style="font-weight: bold; font-size: 16px;">QR Manager</label>
                                </div>
                                <div class="col-md-6 col-xs-6" style="text-align: right;">
                                    <button type="button" class="btn btn-success btn-sm" style="margin: 0;" onclick="openGenerate();"><i class="fa fa-plus"></i> New QR Generation</button>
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
                                                <input type="text" class="form-control" id="txtSearch" placeholder="Batch no., QR serial number, user" />
                                            </div>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="txtFromDate">Generated from</label>
                                            <input type="text" class="form-control" id="txtFromDate" style="background-color: #fff" placeholder="From date" readonly="readonly" />
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="txtToDate">Generated to</label>
                                            <input type="text" class="form-control" id="txtToDate" style="background-color: #fff" placeholder="To date" readonly="readonly" />
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="slPrinted">Printed</label>
                                            <select class="form-control" id="slPrinted">
                                                <option value="">All</option>
                                                <option value="1">Printed</option>
                                                <option value="0">Not printed</option>
                                            </select>
                                        </div>
                                        <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                                            <label for="slMapping">Mapping</label>
                                            <select class="form-control" id="slMapping">
                                                <option value="">All</option>
                                                <option value="none">Not mapped</option>
                                                <option value="partial">Partly mapped</option>
                                                <option value="full">All mapped</option>
                                            </select>
                                        </div>
                                        <div class="clearfix"></div>
                                        <div class="col-md-3 col-sm-6 col-xs-12 form-group">
                                            <label for="slUser">Generated by</label>
                                            <select class="form-control" id="slUser">
                                                <option value="">All users</option>
                                            </select>
                                        </div>
                                        <div class="col-md-9 col-sm-6 col-xs-12 form-group" style="text-align: right; padding-top: 22px;">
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
                                        <strong>QR Batches</strong>
                                        <span class="badge" style="background: #d00101; margin-left: 5px;" id="txtTotal"></span>
                                        <span class="qr-summary" id="divSummary"></span>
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
                                    <table id="tblBatches" class="table table-hover tb-table">
                                        <thead>
                                            <tr>
                                                <th class="sortable" data-col="id" onclick="sortBy('id')">Batch<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="start" onclick="sortBy('start')">Serial Range<i class="fa fa-sort"></i></th>
                                                <th class="sortable qr-num" data-col="qty" onclick="sortBy('qty')">QR Codes<i class="fa fa-sort"></i></th>
                                                <th class="sortable qr-num" data-col="mapped" onclick="sortBy('mapped')">Mapped<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="printed" onclick="sortBy('printed')">Printed<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="user" onclick="sortBy('user')">Generated By<i class="fa fa-sort"></i></th>
                                                <th class="sortable" data-col="date" onclick="sortBy('date')">Generated On<i class="fa fa-sort"></i></th>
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

        <!-- New QR Generation modal -->
        <div class="modal fade" id="popupQr" tabindex="-1" role="dialog" aria-labelledby="popupQrTitle" data-backdrop="static">
            <div class="modal-dialog modal-sm" role="document">
                <div class="modal-content">
                    <div class="modal-header">
                        <button type="button" class="close" data-dismiss="modal" aria-label="Close">&times;</button>
                        <h4 class="modal-title" id="popupQrTitle"><i class="fa fa-qrcode"></i> New QR Generation</h4>
                    </div>
                    <div class="modal-body">
                        <div class="alert alert-danger qr-error" id="divQrError" role="alert"></div>
                        <div class="form-group">
                            <label for="txtStartSerial">Start Serial</label>
                            <input type="text" class="form-control" id="txtStartSerial" readonly="readonly" />
                        </div>
                        <div class="form-group">
                            <label for="txtEndSerial">End Serial</label>
                            <input type="text" class="form-control" id="txtEndSerial" readonly="readonly" />
                        </div>
                        <div class="form-group" style="margin-bottom: 0;">
                            <label for="txtCount">Number of QR Codes</label>
                            <input type="text" class="form-control" id="txtCount" maxlength="5" inputmode="numeric" placeholder="e.g. 500" />
                            <div class="qr-hint">Up to 10,000 at a time.</div>
                        </div>
                    </div>
                    <div class="modal-footer">
                        <button type="button" class="btn btn-default" data-dismiss="modal">Cancel</button>
                        <button type="button" class="btn btn-success" id="btnGenerate" onclick="generateQr();" disabled="disabled"><i class="fa fa-qrcode"></i> Generate</button>
                    </div>
                </div>
            </div>
        </div>
        <!-- Print QR Codes modal -->
        <div class="modal fade" id="popupPrint" tabindex="-1" role="dialog" aria-labelledby="popupPrintTitle" data-backdrop="static">
            <div class="modal-dialog modal-lg" role="document">
                <div class="modal-content">
                    <div class="modal-header">
                        <button type="button" class="close" data-dismiss="modal" aria-label="Close">&times;</button>
                        <h4 class="modal-title" id="popupPrintTitle"><i class="fa fa-print"></i> Print QR Codes &ndash; Batch <span id="lblPrBatch"></span></h4>
                    </div>
                    <div class="modal-body">
                        <div class="alert alert-danger pr-error" id="divPrError" role="alert"></div>
                        <div class="pr-bar">
                            <div>
                                <button type="button" class="btn btn-default btn-sm" onclick="printSelectAll();"><i class="fa fa-check-square-o"></i> Select All</button>
                                <button type="button" class="btn btn-default btn-sm" onclick="printDeselectAll();"><i class="fa fa-square-o"></i> Deselect All</button>
                            </div>
                            <div>
                                <label for="txtPrFrom">Serial range</label>
                                <input type="text" class="form-control input-sm" id="txtPrFrom" style="width: 110px; display: inline-block;" placeholder="From" maxlength="19" inputmode="numeric" />
                                <input type="text" class="form-control input-sm" id="txtPrTo" style="width: 110px; display: inline-block;" placeholder="To" maxlength="19" inputmode="numeric" />
                                <button type="button" class="btn btn-default btn-sm" onclick="printSelectRange();"><i class="fa fa-plus"></i> Select Range</button>
                            </div>
                            <div>
                                <label for="txtPrSearch">Find a serial</label>
                                <input type="text" class="form-control input-sm" id="txtPrSearch" style="width: 140px; display: inline-block;" placeholder="Serial number" />
                                <button type="button" class="btn btn-default btn-sm" onclick="loadPrintPage(1);"><i class="fa fa-search"></i></button>
                            </div>
                            <div class="pr-selected" style="margin-left: auto;">Selected: <b id="lblSelected">0</b> of <span id="lblSelectedOf">0</span></div>
                        </div>
                        <div class="pr-list">
                            <table class="table table-condensed table-hover" id="tblPrQrs">
                                <thead>
                                    <tr><th style="width: 36px"><input type="checkbox" id="chkPage" title="Select the QR codes on this page" /></th><th>Serial No.</th><th>Status</th></tr>
                                </thead>
                                <tbody></tbody>
                            </table>
                        </div>
                        <div class="tb-pager">
                            <div id="divPrPaging"></div>
                            <div>
                                <span class="tb-muted tb-small">Rows per page</span>
                                <select id="slPrPerpage" class="input-sm">
                                    <option value="50" selected="selected">50</option>
                                    <option value="100">100</option>
                                    <option value="200">200</option>
                                </select>
                            </div>
                        </div>
                        <div class="alert alert-info pr-done" id="divPrDone" role="alert">
                            <span id="lblDoneText"></span>
                            <div class="tb-small" style="margin-top: 6px;">
                                Label: 110 &times; 50 mm, gap 3 mm (TVS LP 46 DLite). Send the downloaded <b>.PRN</b> file to the printer as raw data, e.g.
                                <code>copy /b "file.prn" "\\localhost\&lt;printer share name&gt;"</code>.
                            </div>
                            <div style="margin-top: 8px;">
                                <button type="button" class="btn btn-default btn-sm" onclick="downloadPrn(pr.lastPrintId);"><i class="fa fa-download"></i> Download again</button>
                                <button type="button" class="btn btn-success btn-sm" onclick="confirmPrint(pr.lastPrintId);"><i class="fa fa-check"></i> Labels printed &ndash; Confirm</button>
                            </div>
                        </div>
                        <div class="pr-history">
                            <h5>Print history of this batch</h5>
                            <div id="divPrHistory"></div>
                        </div>
                    </div>
                    <div class="modal-footer">
                        <button type="button" class="btn btn-default" data-dismiss="modal">Close</button>
                        <button type="button" class="btn btn-primary" id="btnPrnGenerate" onclick="generatePrn();" disabled="disabled"><i class="fa fa-download"></i> Generate PRN &amp; Download</button>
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
    <script src="../js/bootbox.min.js"></script>
</body>
</html>
