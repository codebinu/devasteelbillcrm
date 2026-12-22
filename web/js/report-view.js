// Generic report screen (report_view.aspx?r=<key>). Columns, filters and summary cards come from the server (ReportDefs.cs); this file only renders them.
var RV = (function () {
    var key = "", meta = null;
    var query = { wh: "all", from: "", to: "", search: "", extra: {}, perpage: 25, sortBy: "", sortDir: "asc", page: 1 };
    var visible = [];

    function pad(n) { return (n < 10 ? "0" : "") + n; }
    function iso(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()); }

    function stateKey() { return "reportState_" + key; }
    function saveState() { try { sessionStorage.setItem(stateKey(), JSON.stringify(query)); } catch (e) { } }

    function restoreState() {
        try {
            var s = JSON.parse(sessionStorage.getItem(stateKey()) || "null");
            if (s) query = $.extend(query, s);
        } catch (e) { }
    }

    function fmt(type, v) {
        if (v == null || v === "") return '<span class="tb-muted">&mdash;</span>';
        var n = Number(v);
        if (isNaN(n)) return TB.esc(v);
        var d = type == "int" ? 0 : type == "qty" ? 3 : 2;
        var parts = n.toFixed(d).split(".");
        parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",");
        return parts.join(".") + (type == "pct" ? "%" : "");
    }

    function showMsg(text) {
        if (text) $("#divMsg").text(text).show(); else $("#divMsg").hide().text("");
    }

    // The report key is declared by each report page (var REPORT_KEY); the page methods are the page's own (e.g. daily_sales_register.aspx/getOptions).
    function pageUrl(method) {
        return location.pathname.substring(location.pathname.lastIndexOf("/") + 1) + "/" + method;
    }

    function init() {
        key = window.REPORT_KEY || "";
        if (!$.cookie("invntrystaffBranchId")) { location.href = "../dashboard.aspx"; return; }
        restoreState();
        TB.ajax(pageUrl("getOptions"), {}, function (o) {
            meta = o;
            document.title = o.title + " | Invoice Me";
            $("#lblTitle").text(o.title);
            $("#lblDesc").text(o.description || "");
            $("#lblDateFrom").text(o.dateLabel || "Date");
            $("#txtSearch").attr("placeholder", o.searchHint || "Search");

            var h = '<option value="all">All Warehouses</option>';
            $.each(o.warehouses, function (i, w) { h += '<option value="' + TB.esc(w.id) + '">' + TB.esc(w.name) + '</option>'; });
            $("#slWarehouse").html(h);
            if ($("#slWarehouse option[value='" + query.wh + "']").length == 0) query.wh = "all";
            $("#slWarehouse").val(query.wh);

            var today = new Date(), start = new Date();
            start.setDate(today.getDate() - 6);
            if (!query.from) query.from = iso(start);
            if (!query.to) query.to = iso(today);
            $("#txtFrom").val(query.from);
            $("#txtTo").val(query.to);
            $("#txtSearch").val(query.search || "");
            $("#slPerpage").val(String(query.perpage));
            if (!query.sortBy) { query.sortBy = o.defaultSort; query.sortDir = o.defaultDir; }

            var f = "";
            $.each(o.filters, function (i, x) {
                f += '<div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>' + TB.esc(x.label) + '</label><select class="form-control rv-extra" data-key="' + TB.esc(x.key) + '">'
                    + '<option value="">All</option>';
                $.each(x.options, function (j, op) { f += '<option value="' + TB.esc(op.id) + '">' + TB.esc(op.name) + '</option>'; });
                f += '</select></div>';
            });
            $("#divFilters").append(f);
            $(".rv-extra").each(function () { $(this).val(query.extra[$(this).data("key")] || ""); });

            visible = $.grep(o.cols, function (c) { return c.type != "hidden"; });
            var cards = "";
            $.each(o.cards, function (i, c) {
                cards += '<div class="sv-card rv-card" data-i="' + i + '"><div class="l" title="' + TB.esc(c.hint || "") + '">' + TB.esc(c.label) + '</div><div class="v">-</div><div class="s"></div></div>';
            });
            $("#divCards").html(cards);
            buildHead();
            $("#txtSearch").keypress(function (e) { if (e.which == 13) { run(); return false; } });
            load(query.page || 1);
        }, function () {
            $("#tblReport > tbody").html('<tr><td><div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>Unable to open this report.</div></td></tr>');
        });
    }

    function buildHead() {
        var h = "<tr>";
        $.each(visible, function (i, c) {
            var num = c.type == "int" || c.type == "qty" || c.type == "money" || c.type == "pct";
            h += '<th class="' + (c.sort ? "sortable " : "") + (num ? "num" : "") + '" data-col="' + TB.esc(c.key) + '"' + (c.sort ? ' onclick="RV.sort(\'' + c.key + '\')"' : "") + '>'
                + TB.esc(c.title) + (c.sort ? '<i class="fa fa-sort"></i>' : "")
                + (c.tip ? '<i class="fa fa-info-circle" title="' + TB.esc(c.tip) + '"></i>' : "") + '</th>';
        });
        $("#tblReport > thead").html(h + "</tr>");
    }

    function updateSortIcons() {
        $("#tblReport th.sortable").removeClass("active").find(".fa-sort, .fa-sort-asc, .fa-sort-desc").attr("class", "fa fa-sort");
        $("#tblReport th.sortable[data-col='" + query.sortBy + "']").addClass("active")
            .find(".fa-sort, .fa-sort-asc, .fa-sort-desc").attr("class", "fa " + (query.sortDir == "asc" ? "fa-sort-asc" : "fa-sort-desc"));
    }

    // The filters as the server expects them (the warehouse and the dates are always sent).
    function filters() {
        var f = { wh: query.wh, from: query.from, to: query.to };
        if (query.search) f.search = query.search;
        $.each(query.extra, function (k, v) { if (v) f[k] = v; });
        return f;
    }

    function readForm() {
        query.wh = $("#slWarehouse").val() || "all";
        query.from = $("#txtFrom").val();
        query.to = $("#txtTo").val();
        query.search = $.trim($("#txtSearch").val());
        query.extra = {};
        $(".rv-extra").each(function () { if ($(this).val()) query.extra[$(this).data("key")] = $(this).val(); });
        query.perpage = parseInt($("#slPerpage").val(), 10);
    }

    // Warehouse and both dates are mandatory.
    function validate() {
        if (!query.wh) return "Select a warehouse.";
        if (!query.from || !query.to) return "Select the From and To dates.";
        if (query.from > query.to) return "The From date cannot be after the To date.";
        var days = (new Date(query.to) - new Date(query.from)) / 86400000;
        if (days >= meta.maxDays) return "The date range cannot be longer than " + meta.maxDays + " days.";
        return "";
    }

    function run() {
        readForm();
        load(1);
    }

    function load(page) {
        var err = validate();
        showMsg(err);
        if (err) return;
        query.page = page;
        saveState();
        updateSortIcons();
        $(".rv-card .v").html('<span class="tb-skel" style="width:60%;height:22px"></span>');
        $("#btnExport").prop("disabled", false);
        $("#tblReport > tbody").html(TB.skeletonRows(Math.min(query.perpage, 8), visible.length));
        TB.ajax(pageUrl("searchReport"),
            { page: page, filters: filters(), perpage: query.perpage, sortBy: query.sortBy, sortDir: query.sortDir },
            function (obj) {
                if (obj.error) {
                    showMsg(obj.error);
                    $("#tblReport > tbody").html("");
                    return;
                }
                query.page = obj.page;
                render(obj);
            },
            function () {
                $("#tblReport > tbody").html('<tr><td colspan="' + visible.length + '"><div class="tb-state tb-error"><i class="fa fa-exclamation-triangle"></i>'
                    + 'Unable to load the report.<br /><button type="button" class="btn btn-primary btn-sm" style="margin-top:10px" onclick="RV.reload()"><i class="fa fa-refresh"></i> Retry</button></div></td></tr>');
                $(".rv-card .v").text("-");
                $("#divRange, #divPagination").html("");
            });
    }

    function renderCards(summary) {
        $.each(summary, function (i, s) {
            $('.rv-card[data-i="' + i + '"] .v').html(s.fmt == "money" || s.fmt == "pct" || s.fmt == "qty" || s.fmt == "int" ? fmt(s.fmt, s.value) : TB.esc(s.value));
        });
    }

    function linkUrl(template, row) {
        return template.replace(/\{(\w+)\}/g, function (m, k) {
            for (var i = 0; i < meta.cols.length; i++)
                if (meta.cols[i].key == k) return encodeURIComponent(row[i] == null ? "" : row[i]);
            return "";
        });
    }

    function render(obj) {
        renderCards(obj.summary);
        $("#txtTotal").text(obj.count);
        $("#lblScope").text(obj.warehouse + " \u00b7 " + TB.date(obj.from).replace(/<[^>]*>/g, "") + " to " + TB.date(obj.to).replace(/<[^>]*>/g, ""));
        if (obj.count == 0) {
            $("#divRange, #divPagination").html("");
            $("#tblReport > tbody").html('<tr><td colspan="' + visible.length + '"><div class="tb-state"><i class="fa fa-search"></i>No records match the filters.'
                + '<br /><button type="button" class="btn btn-default btn-sm" style="margin-top:10px" onclick="RV.clear()">Clear filters</button></div></td></tr>');
            return;
        }
        var h = "";
        $.each(obj.rows, function (r, row) {
            h += "<tr>";
            $.each(meta.cols, function (i, c) {
                if (c.type == "hidden") return;
                var v = row[i];
                if (c.type == "int" || c.type == "qty" || c.type == "money" || c.type == "pct")
                    h += '<td class="num">' + fmt(c.type, v) + '</td>';
                else if (c.type == "date")
                    h += '<td class="tb-nowrap">' + TB.date(v) + '</td>';
                else if (v == null || v === "")
                    h += '<td><span class="tb-muted">&mdash;</span></td>';
                else if (c.link)
                    h += '<td class="rv-cell"><a href="' + TB.esc(linkUrl(c.link, row)) + '" target="_blank">' + TB.esc(v) + '</a></td>';
                else
                    h += '<td class="rv-cell" title="' + TB.esc(v) + '">' + TB.esc(v) + '</td>';
            });
            h += "</tr>";
        });
        $("#tblReport > tbody").html(h);
        var from = (obj.page - 1) * obj.perpage + 1, to = Math.min(obj.page * obj.perpage, obj.count);
        $("#divRange").text("Showing " + from + "-" + to + " of " + obj.count);
        $("#divPagination").html(paginate(obj.count, obj.perpage, obj.page, "RV.load"));
    }

    function sort(col) {
        if (query.sortBy == col) query.sortDir = query.sortDir == "asc" ? "desc" : "asc";
        else { query.sortBy = col; query.sortDir = "asc"; }
        load(1);
    }

    function clear() {
        $("#txtSearch").val("");
        $(".rv-extra").val("");
        query.sortBy = meta.defaultSort; query.sortDir = meta.defaultDir;
        run();
    }

    function exportExcel() {
        readForm();
        var err = validate();
        showMsg(err);
        if (err) return;
        var p = $.extend({ r: key, sortBy: query.sortBy, sortDir: query.sortDir }, filters());
        window.location.href = "report_export.aspx?" + $.param(p);
    }

    $(document).ready(init);

    return {
        run: run, load: load, sort: sort, clear: clear, exportExcel: exportExcel,
        reload: function () { readForm(); load(query.page || 1); },
        changePerPage: function () { readForm(); load(1); }
    };
})();
