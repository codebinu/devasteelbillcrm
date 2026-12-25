// Dashboard (dashboard.aspx). The figures come from three page methods that DashboardData answers:
//   init    -> user, warehouses, readable page permissions
//   summary -> indexed, aggregate figures of the warehouse (shown first)
//   extras  -> heavier figures (outstanding, QR codes), requested after the summary
// The requests are sent before the page has finished loading, and the last answer of a warehouse is shown at once from sessionStorage
// (marked as stale) while the fresh one is on its way.
var Dash = (function () {
    var SUMMARY_KEY = "dash.summary.", EXTRAS_KEY = "dash.extras.";
    var STATUS_ORDER = [1, 2, 3, 9, 13, 0, 10];
    var STATUS_COLOR = { 0: "#9ca3af", 1: "#d98a00", 2: "#17794a", 3: "#1a56c4", 9: "#1d7fd1", 10: "#2a9d8f", 13: "#6b3fb4" };
    var STATUS_NAME = { 0: "Draft", 1: "To be confirmed", 2: "Approved", 3: "Processed", 9: "Partially Delivered", 10: "Fully Delivered", 13: "On Hold" };
    var RUPEE = "\u20B9";

    var branchId = 0, requestNo = 0, requestedFor = null;

    // The requests start before the page has loaded; whatever touches the page waits for it (runs at once when it is ready).
    function onDom(fn) { $(fn); }

    function esc(s) {
        return String(s == null ? "" : s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
    }

    function num(v) { return Number(v || 0).toLocaleString("en-IN"); }

    // Large amounts in Lakh / Crore, the full value in the tooltip.
    function money(v) {
        v = Number(v || 0);
        var a = Math.abs(v);
        if (a >= 10000000) return RUPEE + (v / 10000000).toFixed(2) + " Cr";
        if (a >= 100000) return RUPEE + (v / 100000).toFixed(2) + " L";
        return RUPEE + v.toLocaleString("en-IN", { maximumFractionDigits: 0 });
    }
    function fullMoney(v) { return RUPEE + Number(v || 0).toLocaleString("en-IN", { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }

    function call(method, data, done, failed) {
        $.ajax({
            type: "POST", url: "dashboard.aspx/" + method, data: JSON.stringify(data || {}),
            contentType: "application/json; charset=utf-8", dataType: "json",
            global: false, // no full-page loading overlay (common.js): the dashboard fills in as the answers arrive
            success: function (msg) {
                var o = null;
                try { o = JSON.parse(msg.d); } catch (e) { o = null; }
                if (o && o.ok) done(o);
                else if (o && o.error === "login") location.href = "login.aspx";
                else if (failed) failed();
            },
            error: function () { if (failed) failed(); }
        });
    }

    function store(key, o) { try { sessionStorage.setItem(key, JSON.stringify(o)); } catch (e) { } }
    function stored(key) {
        try { var s = sessionStorage.getItem(key); return s ? JSON.parse(s) : null; } catch (e) { return null; }
    }

    function setCard(id, show, value, sub, title) {
        var $c = $("#card" + id);
        if (!show) { $c.addClass("db-off"); return; }
        $c.removeClass("db-off");
        $("#v" + id).html(value).attr("title", title || "");
        if (sub != null) $("#s" + id).html(sub);
    }

    function branchQuery() { return "branch=" + encodeURIComponent(branchId); }

    // ---------- rendering ----------
    function renderSummary(s, stale) {
        if (!s || s.branchId != branchId) return;
        $(".db-cards").toggleClass("db-stale", !!stale);
        $("#dbAsOf").text(stale ? "Updating\u2026" : "Updated " + s.asOf).removeClass("db-muted");

        var o = s.orders, i = s.invoices;
        if (o) setCard("OrdersMonth", true, num(o.monthCount), money(o.monthValue) + " &middot; " + esc(s.monthName), fullMoney(o.monthValue));
        else setCard("OrdersMonth", false);
        if (i) {
            setCard("InvToday", true, money(i.todayValue), num(i.todayCount) + (i.todayCount == 1 ? " invoice" : " invoices"), fullMoney(i.todayValue));
            setCard("InvMonth", true, money(i.monthValue), num(i.monthCount) + (i.monthCount == 1 ? " invoice" : " invoices") + " &middot; " + esc(s.monthName), fullMoney(i.monthValue));
            setCard("Awaiting", true, num(i.awaitingDelivery), null);
        } else {
            setCard("InvToday", false); setCard("InvMonth", false); setCard("Awaiting", false);
        }
        if (s.purchases) setCard("Purchases", true, money(s.purchases.monthValue), num(s.purchases.monthCount) + " bills &middot; " + esc(s.monthName), fullMoney(s.purchases.monthValue));
        else setCard("Purchases", false);
        if (s.lowStock != null) setCard("Low", true, num(s.lowStock), null);
        else setCard("Low", false);
        if (s.intraPending != null) setCard("Intra", true, num(s.intraPending), null);
        else setCard("Intra", false);

        renderPipeline(o);
        renderRecent(s.recent);
    }

    function renderExtras(x, stale) {
        if (!x || x.branchId != branchId) return;
        if (x.outstanding) setCard("Outstanding", true, money(x.outstanding.amount), num(x.outstanding.count) + " unpaid invoices", fullMoney(x.outstanding.amount));
        else setCard("Outstanding", false);
        if (x.qr) {
            var pct = x.qr.total > 0 ? Math.round(x.qr.mapped * 100 / x.qr.total) : 0;
            setCard("Qr", true, num(x.qr.mapped) + ' <small>/ ' + num(x.qr.total) + '</small>', pct + "% mapped &middot; " + num(x.qr.unprintedBatches) + " batches not fully printed");
        } else setCard("Qr", false);
    }

    function renderPipeline(o) {
        if (!o) { $("#dbPipeline").html('<div class="db-empty">The orders could not be loaded.</div>'); return; }
        var counts = o.byStatus || {}, max = 0, total = 0, rows = "";
        $.each(STATUS_ORDER, function (k, st) { var n = counts[st] || 0; total += n; if (n > max) max = n; });
        if (total === 0) { $("#dbPipeline").html('<div class="db-empty"><i class="fa fa-inbox"></i> No sales orders in this warehouse yet.</div>'); return; }
        $.each(STATUS_ORDER, function (k, st) {
            var n = counts[st] || 0;
            var w = max > 0 ? Math.max(n > 0 ? 3 : 0, Math.round(n * 100 / max)) : 0;
            rows += '<a class="db-pipe" href="web_sales/sales_order_list.aspx?status=' + st + '&amp;' + branchQuery() + '">'
                + '<span class="db-pipe-n">' + esc(STATUS_NAME[st]) + '</span>'
                + '<span class="db-pipe-bar"><i style="width:' + w + '%;background:' + STATUS_COLOR[st] + '"></i></span>'
                + '<span class="db-pipe-c">' + num(n) + '</span></a>';
        });
        $("#dbPipeline").html(rows);
    }

    function renderRecent(list) {
        if (!list) { $("#dbRecent").html('<div class="db-empty">The latest orders could not be loaded.</div>'); return; }
        if (list.length === 0) { $("#dbRecent").html('<div class="db-empty"><i class="fa fa-inbox"></i> No sales orders yet.</div>'); return; }
        var h = '<table class="table db-table"><thead><tr><th>Order</th><th>Date</th><th>Customer</th><th>Status</th><th class="num">Amount</th></tr></thead><tbody>';
        $.each(list, function (k, r) {
            h += '<tr><td class="nw"><a href="web_sales/view_sales_order.aspx?smoId=' + encodeURIComponent(r.id) + '"><b>' + esc(r.no) + '</b></a></td>'
                + '<td class="nw">' + esc(r.date) + '</td><td class="db-cut" title="' + esc(r.customer) + '">' + esc(r.customer) + '</td>'
                + '<td><span class="' + esc(r.statusCss) + '">' + esc(r.statusName) + '</span></td>'
                + '<td class="num" title="' + esc(fullMoney(r.amount)) + '">' + money(r.amount) + '</td></tr>';
        });
        $("#dbRecent").html(h + '</tbody></table>');
    }

    // ---------- loading ----------
    function loadWarehouse() {
        var no = ++requestNo, id = branchId;
        var cs = stored(SUMMARY_KEY + id), cx = stored(EXTRAS_KEY + id);
        onDom(function () {
            if (no !== requestNo) return;
            $("#lnkAllOrders, #cardOrdersMonth").attr("href", "web_sales/sales_order_list.aspx?" + branchQuery());
            $("#dbAsOf").text("Loading figures\u2026").addClass("db-muted");
            if (cs) renderSummary(cs, true);
            if (cx) renderExtras(cx, true);
        });

        call("summary", { branchId: id }, function (s) {
            if (no !== requestNo) return;
            store(SUMMARY_KEY + id, s);
            onDom(function () { renderSummary(s, false); });
            call("extras", { branchId: id }, function (x) {
                if (no !== requestNo) return;
                store(EXTRAS_KEY + id, x);
                onDom(function () { renderExtras(x, false); });
            }, function () {
                if (no === requestNo && !cx) onDom(function () { renderExtras({ branchId: id }, false); });
            });
        }, function () {
            if (no !== requestNo) return;
            onDom(function () {
                $("#dbAsOf").text("Could not load the figures.");
                if (!cs) { renderPipeline(null); renderRecent(null); $(".db-skel").closest(".db-card-v").text("\u2014"); }
            });
        });
    }

    // Links and cards of a page the user may not read stay hidden (CSS); null shows all, the server still enforces every permission.
    function applyPerms(list) {
        onDom(function () {
            $("[data-perm]").each(function () {
                if (!list || $.inArray(parseInt($(this).attr("data-perm"), 10), list) >= 0) $(this).addClass("perm-ok");
            });
        });
    }

    function saveBranch(opt) {
        var expires = new Date();
        expires.setFullYear(expires.getFullYear() + 10);
        $.cookie("invntrystaffBranchId", opt.id, { expires: expires });
        $.cookie("invntrystaffBranchName", opt.name, { expires: expires });
        $.cookie("invntryTimeZone", opt.tz, { expires: expires });
        $.cookie("invntrystaffCountryId", opt.country, { expires: expires });
    }

    function fillBranches(o) {
        var list = o.branches || [], h = "", found = null, i;
        if (list.length === 0) {
            $("#comboBranchName").html('<option value="0">No warehouse assigned</option>');
            $("#dbNotice").text("No warehouse is assigned to your user. Please ask an administrator to assign one.").show();
            $("#dbAsOf").text("");
            return;
        }
        for (i = 0; i < list.length; i++) {
            h += '<option value="' + esc(list[i].id) + '">' + esc(list[i].name) + '</option>';
            if (String(list[i].id) === String(branchId)) found = list[i];
        }
        $("#comboBranchName").html(h);
        $("#comboBranchName").data("branches", list);
        if (!found) { found = list[0]; branchId = found.id; saveBranch(found); }
        $("#comboBranchName").val(String(found.id));
        // The cookie may have been stale; the summary requested up front for it is dropped.
        if (String(requestedFor) !== String(found.id)) { requestedFor = found.id; loadWarehouse(); }
    }

    function changeBranch() {
        var id = parseInt($("#comboBranchName").val(), 10), list = $("#comboBranchName").data("branches") || [], i;
        for (i = 0; i < list.length; i++) {
            if (list[i].id === id) { saveBranch(list[i]); branchId = id; requestedFor = id; loadWarehouse(); return; }
        }
    }

    function greeting() {
        var h = new Date().getHours();
        return h < 12 ? "Good morning" : h < 17 ? "Good afternoon" : "Good evening";
    }

    function boot() {
        if (!$.cookie("invntrystaffId")) { location.href = "login.aspx"; return; }
        branchId = parseInt($.cookie("invntrystaffBranchId"), 10) || 0;

        // Ask for everything now; the DOM is filled when it is ready.
        $(function () {
            var first = $.cookie("invntrystaffFirstName");
            $("#dbGreeting").text(greeting());
            $("#dbUser").text(first ? ", " + first : "");
            $("#dbToday").text(new Date().toLocaleDateString("en-GB", { weekday: "long", day: "numeric", month: "long", year: "numeric" }));
            $(".footerDivContent").html("Copyright " + new Date().getFullYear() + " &copy;");
            $("#comboBranchName").on("change", changeBranch);
            $("#btnRefresh").on("click", function () { if (branchId > 0) loadWarehouse(); });
            // Until the warehouse list arrives, the select shows the warehouse of the cookie.
            if (branchId > 0 && $("#comboBranchName option").length === 0) {
                $("#comboBranchName").html('<option value="' + esc(branchId) + '">' + esc($.cookie("invntrystaffBranchName") || "") + '</option>').val(String(branchId));
            }
        });

        if (branchId > 0) {
            requestedFor = branchId;
            // The summary does not wait for the warehouse list: the cookie says which warehouse to show.
            loadWarehouse();
        }
        call("init", {}, function (o) {
            applyPerms(o.pages || []);
            $(function () { fillBranches(o); });
        }, function () {
            applyPerms(null); // the server still enforces every permission
            $(function () { $("#dbNotice").text("Could not load your warehouses. Please check the connection and refresh.").show(); });
        });
    }

    boot();
    return { reload: function () { if (branchId > 0) loadWarehouse(); } };
})();
