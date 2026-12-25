<%@ Page Language="C#" AutoEventWireup="true" CodeFile="qr_mapping.aspx.cs" Inherits="web_inventory_qr_mapping" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>QR Item Mapping | Invoice Me</title>
    <script src="../js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="../js/jquery-2.0.3.js"></script>
    <script type="text/javascript" src="../js/jquery.cookie.js"></script>
    <script src="../js/track-batch.js" type="text/javascript"></script>
    <script src="../js/jsQR.js" type="text/javascript"></script>

    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <link href="../css/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/mystyle.css" type="text/css" rel="stylesheet" />
    <link href="../css/track-batch.css" type="text/css" rel="stylesheet" />

    <style>
        /* Brand theme, from the DEVA STEELS logo: yellow #FFC629, orange #F26334 (dark #D94E1F), charcoal #39343A, grey #9A9A9A. This page only. */
        .right_col { background: #faf7f2; }
        .top_nav .nav_menu { background: #fff; border-bottom: 3px solid #FFC629; }
        .top_nav .nav_menu .nav.toggle a { color: #39343A; }
        .qm-nav-title { display: flex; align-items: center; gap: 10px; margin: 0; font-size: 16px; font-weight: 700; color: #39343A; letter-spacing: .2px; }
        .qm-nav-title img { height: 28px; width: auto; display: block; }
        .qm-nav-title b { color: #F26334; }
        /* Mobile first: one column, big touch targets, 16px inputs (no zoom on iOS), a fixed action bar at the bottom. */
        .qm-wrap { max-width: 640px; margin: 0 auto; padding-bottom: 84px; }
        .qm-wrap .btn { min-height: 46px; font-size: 15px; border-radius: 8px; }
        .qm-wrap .form-control { height: 46px; font-size: 16px; border-color: #e0d9ce; }
        .qm-wrap .form-control:focus { border-color: #F26334; box-shadow: 0 0 0 3px rgba(242,99,52,.18); }
        .qm-wrap .input-group-addon { background: #fff8e1; border-color: #e0d9ce; color: #D94E1F; }
        .qm-wrap .btn-success, #barMap .btn-success { background: linear-gradient(135deg, #F26334, #D94E1F); border-color: #D94E1F; color: #fff; }
        .qm-wrap .btn-success:hover, #barMap .btn-success:hover, #barMap .btn-success:focus { background: #D94E1F; border-color: #c2410c; }
        .qm-wrap .btn-success[disabled], #barMap .btn-success[disabled] { background: #e5ddd3; border-color: #e5ddd3; color: #9a9a9a; opacity: 1; }
        .qm-wrap .btn-primary, #barNext .btn-primary { background: #39343A; border-color: #39343A; color: #fff; }
        .qm-wrap .btn-primary:hover, #barNext .btn-primary:hover { background: #2a2629; border-color: #2a2629; }
        .qm-wrap .btn-primary i, #barNext .btn-primary i { color: #FFC629; }
        .qm-wrap .btn-default { background: #fff; border-color: #e0d9ce; color: #39343A; }
        .qm-card { background: #fff; border: 1px solid #ece6dc; border-radius: 12px; padding: 14px; margin-bottom: 12px; box-shadow: 0 1px 2px rgba(57,52,58,.04); }
        /* the 4:3 box is made with padding-top (works in every browser; aspect-ratio / inset are not supported by older ones and collapse the box).
           The clipping (overflow) is on an absolute inner layer: overflow on the box itself makes it a block formatting context, which the template's floated column squeezes to width 0. */
        .qm-cam { position: relative; height: 0; padding-top: 75%; min-height: 285px; }
        .qm-cam-in { position: absolute; left: 0; top: 0; right: 0; bottom: 0; background: #2b2729; border-radius: 14px; overflow: hidden; box-shadow: 0 6px 18px rgba(57,52,58,.25); }
        .qm-cam video { position: absolute; left: 0; top: 0; width: 100%; height: 100%; object-fit: cover; display: block; }
        .qm-frame { position: absolute; left: 50%; top: 50%; width: 62%; height: 0; padding-bottom: 62%; transform: translate(-50%, -50%); border: 3px solid #FFC629; border-radius: 14px; box-shadow: 0 0 0 999px rgba(43,39,41,.45); pointer-events: none; }
        .qm-cam-msg { position: absolute; left: 0; top: 0; right: 0; bottom: 0; display: flex; align-items: center; justify-content: center; text-align: center; color: #f3efe9; padding: 20px; font-size: 14px; background: rgba(43,39,41,.55); }
        /* idle state: the camera is off until the big start button is tapped */
        .qm-idle { position: absolute; left: 0; top: 0; right: 0; bottom: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center; padding: 16px 20px; color: #fff;
            background: radial-gradient(circle at 50% 0%, #5a5256 0%, #3d383b 45%, #2b2729 100%); }
        .qm-idle:before { content: ""; position: absolute; left: 0; right: 0; top: 0; height: 5px; background: linear-gradient(90deg, #FFC629 0%, #FFC629 50%, #F26334 50%, #F26334 100%); }
        .qm-brand-mark { height: 40px; width: auto; display: block; margin-bottom: 3px; }
        .qm-brand { font-family: Georgia, "Times New Roman", serif; font-weight: 700; font-size: 14px; letter-spacing: 3px; margin-bottom: 10px; color: #fff; }
        .qm-brand b { font-family: Arial, Helvetica, sans-serif; color: #FFC629; font-weight: 700; }
        .qm-start { width: 88px; height: 88px; border-radius: 50%; border: 4px solid rgba(255,255,255,.9); background: linear-gradient(135deg, #FFC629 0%, #F26334 100%); color: #39343A; font-size: 38px; display: flex; align-items: center; justify-content: center;
            box-shadow: 0 8px 24px rgba(0,0,0,.4); animation: qm-pulse 1.8s infinite; cursor: pointer; padding: 0; }
        .qm-start:active { transform: scale(.94); }
        .qm-idle-title { font-size: 20px; font-weight: 700; margin-top: 12px; letter-spacing: .3px; }
        .qm-idle-sub { font-size: 13px; color: #cfc8c0; margin-top: 3px; max-width: 280px; }
        .qm-idle-sub.err { background: rgba(0,0,0,.3); border-radius: 8px; padding: 8px 10px; color: #fff; }
        @keyframes qm-pulse { 0% { box-shadow: 0 8px 24px rgba(0,0,0,.4), 0 0 0 0 rgba(255,198,41,.6); } 70% { box-shadow: 0 8px 24px rgba(0,0,0,.4), 0 0 0 22px rgba(255,198,41,0); } 100% { box-shadow: 0 8px 24px rgba(0,0,0,.4), 0 0 0 0 rgba(255,198,41,0); } }
        /* a scanning line sweeps the frame while the camera is on */
        .qm-scanline { position: absolute; left: 19%; width: 62%; height: 3px; background: #F26334; box-shadow: 0 0 12px #F26334; border-radius: 2px; pointer-events: none; animation: qm-sweep 2s ease-in-out infinite; }
        @keyframes qm-sweep { 0% { top: 22%; } 50% { top: 78%; } 100% { top: 22%; } }
        #camControls { display: none; }
        #camControls.on { display: flex; }
        .qm-chip { display: inline-block; background: #fff3d1; color: #b4410f; font-weight: 700; border-radius: 20px; padding: 4px 12px; font-size: 15px; border: 1px solid #ffe29a; }
        .qm-title { font-size: 18px; font-weight: 700; color: #39343A; line-height: 1.25; }
        .qm-sub { font-size: 13px; color: #7a7479; }
        .qm-row { display: flex; justify-content: space-between; gap: 12px; padding: 7px 0; border-bottom: 1px solid #f3eee6; font-size: 14px; }
        .qm-row:last-child { border-bottom: 0; }
        .qm-row span:first-child { color: #7a7479; }
        .qm-row span:last-child { color: #39343A; font-weight: 600; text-align: right; }
        .qm-batch { border: 2px solid #ece6dc; border-radius: 12px; padding: 12px; margin-bottom: 10px; background: #fff; cursor: pointer; position: relative; }
        .qm-batch.sel { border-color: #F26334; background: #fff6ef; }
        .qm-batch .qm-tick { position: absolute; right: 12px; top: 12px; color: #F26334; display: none; font-size: 20px; }
        .qm-batch.sel .qm-tick { display: block; }
        .qm-bar { position: fixed; left: 0; right: 0; bottom: 0; background: #fff; border-top: 3px solid #FFC629; padding: 10px 14px; z-index: 900; display: none; box-shadow: 0 -4px 14px rgba(57,52,58,.08); }
        .qm-bar .inner { max-width: 640px; margin: 0 auto; display: flex; gap: 10px; align-items: center; }
        .qm-bar .qm-sel-text { flex: 1; font-size: 13px; color: #5b565c; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
        .qm-acc { border: 1px solid #ece6dc; border-radius: 10px; margin-bottom: 8px; background: #fff; }
        .qm-acc > .head { padding: 11px 12px; display: flex; justify-content: space-between; font-weight: 600; color: #39343A; cursor: pointer; }
        .qm-acc > .head .fa-angle-down { color: #F26334; }
        .qm-acc > .head .fa:first-child { color: #F26334; }
        .qm-acc > .body { display: none; padding: 0 12px 8px; font-size: 13px; }
        .qm-acc.open { border-left: 4px solid #FFC629; }
        .qm-acc.open > .body { display: block; }
        .qm-ev { padding: 8px 0; border-top: 1px solid #f3eee6; }
        .qm-ev:first-child { border-top: 0; }
        .tb-badge-mapped { background: #e3f6ec; color: #17794a; }
        .tb-badge-unmapped { background: #fff3c4; color: #8a5a00; }
        .qm-view { display: none; }
        @media (min-width: 768px) { .qm-wrap { padding-top: 6px; } }
    </style>

    <script type="text/javascript">
        var cur = { serial: "", scan: null };
        var cam = { stream: null, timer: null, facing: "environment", detector: null, canvas: null, busy: false, active: false };
        var bq = { stage: "item", itemId: 0, itemName: "", search: "", status: "unmapped", page: 1, itemPage: 1, selected: null, loading: false, timer: null, itemTimer: null, remap: false };
        var lastStatus = "unmapped";   // the batch status filter the user chose last, kept for the next QR code
        var historyLoaded = false;

        $(document).ready(function () {
            if (!$.cookie("invntrystaffBranchId")) {
                location.href = "../dashboard.aspx";
                return false;
            }
            $('.footerDivContent').html("Copyright " + new Date().getFullYear() + " &copy;");
            $('#form1').on('submit', function (e) { e.preventDefault(); });
            $("#txtManual").on("input", function () { $(this).val($(this).val().replace(/\D/g, "")); })
                .keypress(function (e) { if (e.which == 13) { submitManual(); return false; } });
            $("#txtHistSearch").on("input", function () {
                clearTimeout(hist.timer);
                hist.timer = setTimeout(function () { loadHistory(1); }, 350);
            }).keypress(function (e) { if (e.which == 13) { clearTimeout(hist.timer); loadHistory(1); return false; } });
            $("#slHistStatus").on("change", function () { loadHistory(1); });
            $("#txtItemSearch").on("input", function () {
                clearTimeout(bq.itemTimer);
                bq.itemTimer = setTimeout(function () { loadItems(1); }, 350);
            }).keypress(function (e) { if (e.which == 13) { clearTimeout(bq.itemTimer); loadItems(1); return false; } });
            $("#txtBatchSearch").on("input", function () {
                clearTimeout(bq.timer);
                bq.timer = setTimeout(function () { loadBatches(1); }, 350);
            }).keypress(function (e) { if (e.which == 13) { clearTimeout(bq.timer); loadBatches(1); return false; } });
            $("#slBatchStatus").on("change", function () { lastStatus = $(this).val(); loadBatches(1); });
            if ("BarcodeDetector" in window) {
                try { cam.detector = new BarcodeDetector({ formats: ["qr_code"] }); } catch (e) { cam.detector = null; }
            }
            $(window).on("beforeunload", stopCamera);
            showView("scan");
            showIdle();
        });

        // ---------- views ----------
        function showView(name) {
            $(".qm-view").hide();
            $("#v" + name).show();
            $("#barMap").toggle(name == "map" && bq.stage == "batch");
            $("#barNext").toggle(name == "mapped" || name == "msg");
            window.scrollTo(0, 0);
            if (name != "scan") stopCamera();
        }

        // "Scan next QR" is itself a tap, so the camera starts right away; the first visit waits for the big start button.
        function scanNext() {
            cur = { serial: "", scan: null };
            $("#txtManual").val("");
            showView("scan");
            showIdle();
            startCamera();
        }

        // ---------- camera ----------
        // The camera runs only after the start button is tapped (also what mobile browsers require for the permission prompt).
        function camMessage(text) {
            if (text) $("#camMsg").html(text).show(); else $("#camMsg").hide().empty();
        }

        function showIdle(error) {
            $("#camIdle").show();
            $("#camFrame, #camLine").hide();
            $("#camControls").removeClass("on");
            camMessage("");
            $("#camIdleSub").toggleClass("err", !!error).html(error || "Point the camera at the QR label");
        }

        function showScanning() {
            $("#camIdle").hide();
            $("#camFrame, #camLine").show();
            $("#camControls").addClass("on");
        }

        function stopScanning() {
            stopCamera();
            showIdle();
        }

        function startCamera() {
            if (cam.active || cam.starting) return;
            if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
                showIdle('The camera is not available here.' + (window.isSecureContext ? '' : ' It needs a secure (HTTPS) connection.') + ' Enter the serial number below.');
                return;
            }
            cam.starting = true;
            $("#camIdle").hide();
            camMessage('<i class="fa fa-spinner fa-spin"></i>&nbsp; Starting the camera...');
            navigator.mediaDevices.getUserMedia({ video: { facingMode: { ideal: cam.facing }, width: { ideal: 1280 }, height: { ideal: 720 } }, audio: false }).then(function (stream) {
                cam.starting = false;
                if ($("#vscan").is(":hidden")) { $.each(stream.getTracks(), function (i, t) { t.stop(); }); return; }
                cam.stream = stream;
                cam.active = true;
                var v = document.getElementById("camVideo");
                v.setAttribute("playsinline", "true");
                v.srcObject = stream;
                v.play();
                camMessage("");
                showScanning();
                cam.timer = setInterval(scanFrame, 160);
            }).catch(function (err) {
                cam.starting = false;
                showIdle(err && err.name == "NotAllowedError"
                    ? 'Camera permission was denied. Allow the camera for this site and tap again, or enter the serial number below.'
                    : 'The camera could not be started. Tap to try again, or enter the serial number below.');
            });
        }

        function stopCamera() {
            clearInterval(cam.timer);
            cam.timer = null;
            cam.active = false;
            if (cam.stream) { $.each(cam.stream.getTracks(), function (i, t) { t.stop(); }); cam.stream = null; }
            var v = document.getElementById("camVideo");
            if (v) v.srcObject = null;
        }

        function switchCamera() {
            cam.facing = cam.facing == "environment" ? "user" : "environment";
            stopCamera();
            startCamera();
        }

        function scanFrame() {
            var v = document.getElementById("camVideo");
            if (cam.busy || !cam.active || v.readyState < 2 || !v.videoWidth) return;
            cam.busy = true;
            if (cam.detector) {
                cam.detector.detect(v).then(function (codes) {
                    cam.busy = false;
                    if (codes && codes.length) found(codes[0].rawValue);
                }).catch(function () { cam.busy = false; cam.detector = null; });
                return;
            }
            // jsQR on a downscaled frame
            var w = Math.min(640, v.videoWidth), h = Math.round(v.videoHeight * w / v.videoWidth);
            if (!cam.canvas) cam.canvas = document.createElement("canvas");
            cam.canvas.width = w; cam.canvas.height = h;
            var ctx = cam.canvas.getContext("2d");
            ctx.drawImage(v, 0, 0, w, h);
            var img = ctx.getImageData(0, 0, w, h);
            var code = jsQR(img.data, w, h, { inversionAttempts: "dontInvert" });
            cam.busy = false;
            if (code && code.data) found(code.data);
        }

        function found(text) {
            if (!cam.active) return;
            stopCamera();
            if (navigator.vibrate) navigator.vibrate(60);
            lookup(text);
        }

        function submitManual() {
            var t = $.trim($("#txtManual").val());
            if (t == "") { $("#txtManual").focus(); return; }
            stopCamera();
            lookup(t);
        }

        // ---------- scan result ----------
        function showMessage(icon, text) {
            $("#msgText").html('<i class="fa ' + icon + '" style="font-size:34px;display:block;margin-bottom:8px"></i>' + text);
            showView("msg");
        }

        function lookup(text) {
            showMessage("fa-spinner fa-spin", "Checking the QR code...");
            $("#barNext").hide();
            TB.ajax("qr_mapping.aspx/scan", { serial: String(text) }, function (o) {
                if (o.ok === false) { showMessage("fa-exclamation-triangle text-danger", TB.esc(o.message || "Unable to check the QR code.")); return; }
                if (!o.found) { showMessage("fa-question-circle", TB.esc(o.message || "QR code not found.")); return; }
                cur.serial = String(o.serial);
                cur.scan = o;
                if (o.mapped) showMapped(o); else openMapping(false);
            }, function () { showMessage("fa-exclamation-triangle text-danger", "Unable to check the QR code. Check the connection and scan again."); });
        }

        // ---------- mapped QR: batch info ----------
        function row(label, value) {
            return '<div class="qm-row"><span>' + label + '</span><span>' + (value == null || value === "" ? '<span class="tb-muted">&mdash;</span>' : value) + '</span></div>';
        }

        function showMapped(o, notice) {
            var i = o.info;
            var h = (notice ? '<div class="alert alert-success" style="margin-bottom:12px"><i class="fa fa-check-circle"></i> ' + TB.esc(notice) + '</div>' : '');
            h += '<div class="qm-card"><div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:8px"><span class="qm-chip"><i class="fa fa-qrcode"></i> ' + TB.esc(o.serial)
                + '</span><span class="tb-badge tb-badge-mapped"><i class="fa fa-check-circle"></i> Mapped</span></div>';
            if (!i.batchExists) {
                h += '<div class="text-danger">The batch this QR code was mapped to no longer exists.</div></div>';
            } else {
                h += '<div class="qm-title">' + TB.esc(i.item) + '</div>';
                if (i.dim) h += '<div class="qm-sub">' + TB.esc(i.dim) + '</div>';
                h += '<div class="qm-sub" style="margin-bottom:8px">' + TB.esc(i.code) + '</div>';
                h += row("Batch", '<span class="tb-batch-no">' + TB.esc(i.batch) + '</span>');
                h += row("Warehouse", TB.esc(i.branch));
                h += row("Current stock", TB.qtyUom(i.current, i.uom));
                h += row("Original quantity", TB.qtyUom(i.original, i.uom));
                h += row("Batch created", i.created ? TB.date(i.created) : "");
                h += row("Mapped by", TB.esc(i.mappedBy));
                h += row("Mapped on", i.mappedAt ? TB.date(i.mappedAt) : "");
                h += row("QR batch", "#" + TB.esc(o.qrBatch) + ' <span class="tb-muted tb-small">(' + TB.esc(o.qrRange) + ')</span>');
                h += '</div>';
                h += '<button type="button" class="btn btn-default btn-block" id="btnAdvanced" onclick="toggleAdvanced();" style="margin-bottom:12px"><i class="fa fa-history"></i> Full batch activity <i class="fa fa-chevron-down" id="icoAdv"></i></button>';
                h += '<div id="divAdvanced" style="display:none"></div>';
            }
            h += '<button type="button" class="btn btn-default btn-block" onclick="openMapping(true);" style="margin-bottom:12px"><i class="fa fa-exchange"></i> Remap to another batch</button>';
            if (o.previous && o.previous.length) {
                var prev = $.map(o.previous, function (p) {
                    return '<div class="qm-ev"><b>' + (p.item ? TB.esc(p.item) : 'Batch removed') + '</b><div class="tb-muted tb-small">' + (p.batch ? TB.esc(p.batch) + ' &middot; ' : '')
                        + 'mapped ' + (p.mappedAt ? TB.date(p.mappedAt) : '') + (p.mappedBy ? ' by ' + TB.esc(p.mappedBy) : '') + ' &middot; replaced ' + TB.date(p.archivedAt) + '</div></div>';
                });
                h += section("Previous mappings", "fa-clock-o", prev);
            }
            $("#mappedBody").html(h);
            historyLoaded = false;
            showView("mapped");
        }

        // ---------- advanced: full batch activity ----------
        function toggleAdvanced() {
            var box = $("#divAdvanced");
            if (box.is(":visible")) { box.hide(); $("#icoAdv").attr("class", "fa fa-chevron-down"); return; }
            box.show();
            $("#icoAdv").attr("class", "fa fa-chevron-up");
            if (historyLoaded) return;
            box.html('<div class="qm-card tb-muted"><i class="fa fa-spinner fa-spin"></i> Loading batch activity...</div>');
            TB.ajax("qr_mapping.aspx/getBatchHistory", { batchId: cur.scan.info.batchId }, function (d) {
                if (d.noAccess) { box.html('<div class="qm-card tb-muted">You do not have access to the batch history.</div>'); return; }
                if (d.notFound) { box.html('<div class="qm-card tb-muted">The batch history is not available for your warehouses.</div>'); return; }
                historyLoaded = true;
                renderActivity(box, d);
            }, function () { box.html('<div class="qm-card text-danger">Unable to load the batch activity. Close and try again.</div>'); });
        }

        function ev(title, sub, qty, uom, status) {
            return '<div class="qm-ev"><div style="display:flex;justify-content:space-between;gap:8px"><b>' + TB.esc(title) + '</b><span>' + (qty == null ? "" : TB.qtyUom(qty, uom)) + '</span></div>'
                + '<div class="tb-muted tb-small">' + sub + (status ? ' &middot; ' + TB.esc(status) : '') + '</div></div>';
        }

        function section(title, icon, items) {
            var h = '<div class="qm-acc"><div class="head" onclick="$(this).parent().toggleClass(\'open\')"><span><i class="fa ' + icon + '"></i> ' + title
                + ' <span class="badge" style="background:#39343A">' + items.length + '</span></span><i class="fa fa-angle-down"></i></div><div class="body">';
            h += items.length ? items.join("") : '<div class="tb-muted" style="padding:8px 0">None.</div>';
            return h + '</div></div>';
        }

        function renderActivity(box, d) {
            var purchases = $.map(d.purchases || [], function (p) {
                return ev("Purchase " + p.number, TB.date(p.date) + (p.party ? ' &middot; ' + TB.esc(p.party) : '') + (p.role ? ' &middot; ' + TB.esc(p.role) : ''), p.qty, p.uom, p.status && p.status[0]);
            });
            var sales = $.map(d.invoices || [], function (s) {
                return ev("Invoice " + s.number, TB.date(s.date) + (s.customer ? ' &middot; ' + TB.esc(s.customer) : '') + (s.order ? ' &middot; Order ' + TB.esc(s.order) : ''), s.qty, s.uom, s.status && s.status[0]);
            });
            var production = $.map(d.production || [], function (p) {
                return ev("Production " + p.number, TB.date(p.date) + (p.role ? ' &middot; ' + TB.esc(p.role) : '') + (p.order ? ' &middot; Order ' + TB.esc(p.order) : ''), p.qty, p.uom, null);
            });
            var returns = function (type) {
                return $.map($.grep(d.other || [], function (x) { return x.type == type; }), function (x) {
                    return ev(type + " " + x.reference, TB.date(x.date) + (x.note ? ' &middot; ' + TB.esc(x.note) : ''), x.qty, x.uom, x.direction == "in" ? "Stock in" : "Stock out");
                });
            };
            box.html(section("Purchases", "fa-truck", purchases) + section("Sales", "fa-shopping-cart", sales) + section("Production", "fa-industry", production)
                + section("Sales returns", "fa-undo", returns("Sales Return")) + section("Purchase returns", "fa-reply", returns("Purchase Return")));
        }

        // ---------- mapping history ----------
        var hist = { page: 1, timer: null, loading: false };

        function openHistory() {
            $("#txtHistSearch").val("");
            $("#slHistStatus").val("");
            showView("hist");
            loadHistory(1);
        }

        function loadHistory(page) {
            hist.page = page;
            if (page == 1) { $("#histList").html('<div class="tb-muted" style="padding:14px"><i class="fa fa-spinner fa-spin"></i> Loading history...</div>'); $("#btnMoreHist").hide(); }
            hist.loading = true;
            TB.ajax("qr_mapping.aspx/getMappingHistory", { search: $.trim($("#txtHistSearch").val()), status: $("#slHistStatus").val(), page: page }, function (o) {
                hist.loading = false;
                if (page == 1 && o.rows.length == 0) { $("#histList").html(emptyCard("fa-history", "No mappings found.")); return; }
                var h = "";
                $.each(o.rows, function (i, r) {
                    h += '<div class="qm-batch" style="cursor:pointer" onclick="lookup(\'' + r.serial + '\')">'
                        + '<div style="display:flex;justify-content:space-between;align-items:center;gap:8px;margin-bottom:6px"><span class="qm-chip" style="font-size:14px"><i class="fa fa-qrcode"></i> ' + TB.esc(r.serial) + '</span>'
                        + (r.replaced ? '<span class="tb-badge tb-badge-unmapped">Replaced</span>' : '<span class="tb-badge tb-badge-mapped">Current</span>') + '</div>'
                        + '<div class="qm-title" style="font-size:15px">' + (r.item ? TB.esc(r.item) : '<span class="tb-muted">Batch removed</span>') + '</div>'
                        + '<div class="qm-sub">' + (r.batch ? '<span class="tb-batch-no">' + TB.esc(r.batch) + '</span> &middot; ' : '') + 'mapped ' + TB.date(r.mappedAt) + (r.mappedBy ? ' by ' + TB.esc(r.mappedBy) : '')
                        + (r.replaced ? ' &middot; replaced ' + TB.date(r.archivedAt) : '') + '</div></div>';
                });
                if (page == 1) $("#histList").html(h); else $("#histList").append(h);
                $("#btnMoreHist").toggle(o.hasMore);
            }, function () {
                hist.loading = false;
                if (page == 1) $("#histList").html('<div class="qm-card text-danger">Unable to load the history. <a href="javascript:void(0)" onclick="loadHistory(1)">Retry</a></div>');
            });
        }

        // ---------- choose an item, then its batch (unmapped QR) or a new one (remap) ----------
        function openMapping(remap) {
            bq = { stage: "item", itemId: 0, itemName: "", search: "", status: lastStatus, page: 1, itemPage: 1, selected: null, loading: false, timer: null, itemTimer: null, remap: !!remap };
            $("#txtItemSearch, #txtBatchSearch").val("");
            $("#slBatchStatus").val(lastStatus);
            $("#lblMapSerial").text(cur.serial);
            if (bq.remap) {
                var i = cur.scan.info;
                $("#mapBadge").attr("class", "tb-badge tb-badge-mapped").html('<i class="fa fa-check-circle"></i> Mapped');
                $("#mapHint").html('Remap: now ' + (i.batchExists ? '<b>' + TB.esc(i.item) + '</b>, batch ' + TB.esc(i.batch) : 'a batch that no longer exists') + '. Find the item, then choose the new batch; the current mapping is kept in the history.');
            } else {
                $("#mapBadge").attr("class", "tb-badge tb-badge-unmapped").text("Not mapped");
                $("#mapHint").text("Find the item, then choose the batch this QR code belongs to.");
            }
            $("#btnCancelRemap").toggle(bq.remap);
            setStage("item");
            showView("map");
            loadItems(1);
        }

        function setStage(stage) {
            bq.stage = stage;
            $("#stItem").toggle(stage == "item");
            $("#stBatch").toggle(stage == "batch");
            $("#barMap").toggle(stage == "batch" && $("#vmap").is(":visible"));
            updateMapBar();
            window.scrollTo(0, 0);
        }

        function emptyCard(icon, text) {
            return '<div class="qm-card tb-muted" style="text-align:center"><i class="fa ' + icon + '" style="font-size:26px;display:block;margin-bottom:6px"></i>' + text + '</div>';
        }

        // step 1: items that have batches
        function loadItems(page) {
            bq.itemPage = page;
            if (page == 1) { $("#itemList").html('<div class="tb-muted" style="padding:14px"><i class="fa fa-spinner fa-spin"></i> Loading items...</div>'); $("#btnMoreItems").hide(); }
            bq.loading = true;
            TB.ajax("qr_mapping.aspx/getItems", { search: $.trim($("#txtItemSearch").val()), page: page }, function (o) {
                bq.loading = false;
                if (page == 1 && o.rows.length == 0) { $("#itemList").html(emptyCard("fa-search", "No items with batches found.")); return; }
                var h = "";
                $.each(o.rows, function (i, it) {
                    h += '<div class="qm-batch" data-id="' + it.id + '" data-name="' + TB.esc(it.item) + '" onclick="pickItem(this)">'
                        + '<div class="qm-title" style="padding-right:24px">' + TB.esc(it.item) + '</div>'
                        + '<div class="qm-sub">' + TB.esc(it.code) + ' &middot; ' + it.batches + (it.batches == 1 ? ' batch' : ' batches') + ' &middot; latest ' + TB.date(it.latest) + '</div>'
                        + '<i class="fa fa-angle-right" style="position:absolute;right:14px;top:50%;margin-top:-10px;font-size:22px;color:#F26334"></i></div>';
                });
                if (page == 1) $("#itemList").html(h); else $("#itemList").append(h);
                $("#btnMoreItems").toggle(o.hasMore);
            }, function () {
                bq.loading = false;
                if (page == 1) $("#itemList").html('<div class="qm-card text-danger">Unable to load the items. <a href="javascript:void(0)" onclick="loadItems(1)">Retry</a></div>');
            });
        }

        function pickItem(el) {
            bq.itemId = parseInt($(el).data("id"), 10);
            bq.itemName = $(el).data("name");
            $("#lblItemName").text(bq.itemName);
            $("#txtBatchSearch").val("");
            setStage("batch");
            loadBatches(1);
        }

        function changeItem() {
            bq.itemId = 0;
            bq.selected = null;
            setStage("item");
        }

        // step 2: the batches of the item
        function loadBatches(page) {
            bq.search = $.trim($("#txtBatchSearch").val());
            bq.status = $("#slBatchStatus").val();
            bq.page = page;
            if (page == 1) { bq.selected = null; updateMapBar(); $("#batchList").html('<div class="tb-muted" style="padding:14px"><i class="fa fa-spinner fa-spin"></i> Loading batches...</div>'); $("#btnMore").hide(); }
            bq.loading = true;
            TB.ajax("qr_mapping.aspx/getBatches", { itemId: bq.itemId, search: bq.search, status: bq.status, page: page, excludeBatchId: bq.remap && cur.scan.info ? cur.scan.info.batchId : 0 }, function (o) {
                bq.loading = false;
                if (page == 1 && o.rows.length == 0) {
                    $("#batchList").html(emptyCard("fa-search", "No batches found for this item" + (bq.status != "both" ? ". Try the <b>Both</b> status." : ".")));
                    return;
                }
                var h = "";
                $.each(o.rows, function (i, b) {
                    h += '<div class="qm-batch" data-id="' + b.id + '" data-item="' + TB.esc(b.item) + '" data-batch="' + TB.esc(b.batch) + '" onclick="pickBatch(this)"><i class="fa fa-check-circle qm-tick"></i>'
                        + '<div class="qm-title" style="padding-right:28px">' + TB.esc(b.item) + '</div>'
                        + (b.dim ? '<div class="qm-sub">' + TB.esc(b.dim) + '</div>' : '')
                        + '<div style="margin:6px 0"><span class="tb-batch-no">' + TB.esc(b.batch) + '</span> '
                        + (b.qrCount > 0 ? '<span class="tb-badge tb-badge-mapped">' + b.qrCount + ' QR mapped</span>' : '<span class="tb-badge tb-badge-unmapped">No QR yet</span>') + '</div>'
                        + '<div class="qm-sub">' + TB.qtyUom(b.current, b.uom) + ' &middot; ' + TB.esc(b.branch) + ' &middot; ' + TB.date(b.created) + '</div></div>';
                });
                if (page == 1) $("#batchList").html(h); else $("#batchList").append(h);
                $("#btnMore").toggle(o.hasMore);
            }, function () {
                bq.loading = false;
                if (page == 1) $("#batchList").html('<div class="qm-card text-danger">Unable to load the batches. <a href="javascript:void(0)" onclick="loadBatches(1)">Retry</a></div>');
            });
        }

        function loadMore() { if (!bq.loading) loadBatches(bq.page + 1); }
        function loadMoreItems() { if (!bq.loading) loadItems(bq.itemPage + 1); }

        function pickBatch(el) {
            $(".qm-batch").removeClass("sel");
            $(el).addClass("sel");
            bq.selected = { id: parseInt($(el).data("id"), 10), item: $(el).data("item"), batch: $(el).data("batch") };
            updateMapBar();
        }

        function updateMapBar() {
            $("#btnMap").prop("disabled", !bq.selected);
            $("#mapSelText").html(bq.selected ? '<b>' + TB.esc(bq.selected.item) + '</b><br />' + TB.esc(bq.selected.batch) : 'Select a batch to map the QR code to.');
        }

        var mapping = false;
        function mapNow() {
            if (!bq.selected || mapping) return;
            bootbox.confirm((bq.remap ? "Remap QR <b>" : "Map QR <b>") + TB.esc(cur.serial) + "</b> to<br /><b>" + TB.esc(bq.selected.item) + "</b><br />Batch " + TB.esc(bq.selected.batch) + "?"
                + (bq.remap ? "<br /><span class='tb-muted tb-small'>The current mapping is kept in the history.</span>" : ""), function (yes) {
                if (!yes) return;
                mapping = true;
                $("#btnMap").prop("disabled", true).html('<i class="fa fa-spinner fa-spin"></i> Mapping...');
                var done = function () { mapping = false; $("#btnMap").html('<i class="fa fa-link"></i> Map QR to batch'); updateMapBar(); };
                TB.ajax("qr_mapping.aspx/mapQr", { serial: cur.serial, batchId: bq.selected.id, remap: bq.remap }, function (o) {
                    done();
                    if (o.ok === false) { bootbox.alert(TB.esc(o.message || "Unable to map the QR code.")); return; }
                    cur.scan = o;
                    showMapped(o, bq.remap ? "QR code remapped. The previous mapping is kept in the history." : "QR code mapped to this batch.");
                }, function () { done(); bootbox.alert("The request failed. Scan the QR code again to check whether it was " + (bq.remap ? "remapped." : "mapped.")); });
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
                                <div class="col-md-12 col-xs-10">
                                    <div class="qm-nav-title"><img src="../images/deva-mark.png" alt="" /><span>QR Item <b>Mapping</b></span></div>
                                </div>
                            </div>
                        </nav>
                    </div>
                </div>

                <div class="right_col" role="main">
                    <div class="clearfix"></div>
                    <div class="qm-wrap">

                        <!-- 1. Scan -->
                        <div class="qm-view" id="vscan">
                            <div class="qm-cam"><div class="qm-cam-in">
                                <video id="camVideo" muted="muted" playsinline="playsinline"></video>
                                <div class="qm-frame" id="camFrame" style="display: none;"></div>
                                <div class="qm-scanline" id="camLine" style="display: none;"></div>
                                <div class="qm-cam-msg" id="camMsg" style="display: none;"></div>
                                <div class="qm-idle" id="camIdle">
                                    <img class="qm-brand-mark" src="../images/deva-mark.png" alt="" />
                                    <div class="qm-brand">DEVA<b>STEELS</b></div>
                                    <button type="button" class="qm-start" onclick="startCamera();" aria-label="Start scanning"><i class="fa fa-qrcode"></i></button>
                                    <div class="qm-idle-title">Tap to scan</div>
                                    <div class="qm-idle-sub" id="camIdleSub">Point the camera at the QR label</div>
                                </div>
                            </div></div>
                            <div id="camControls" style="gap: 10px; margin: 10px 0 14px;">
                                <button type="button" class="btn btn-default" style="flex: 1" onclick="switchCamera();"><i class="fa fa-refresh"></i> Switch camera</button>
                                <button type="button" class="btn btn-danger" style="flex: 1" onclick="stopScanning();"><i class="fa fa-stop-circle-o"></i> Stop</button>
                            </div>
                            <div class="qm-card" style="margin-top: 14px;">
                                <label for="txtManual" class="qm-sub">Or enter the serial number</label>
                                <div style="display: flex; gap: 8px;">
                                    <input type="text" class="form-control" id="txtManual" inputmode="numeric" maxlength="19" placeholder="e.g. 100001" />
                                    <button type="button" class="btn btn-success" onclick="submitManual();"><i class="fa fa-search"></i> Check</button>
                                </div>
                            </div>
                            <button type="button" class="btn btn-default btn-block" onclick="openHistory();"><i class="fa fa-history"></i> Mapping history</button>
                        </div>

                        <!-- mapping history -->
                        <div class="qm-view" id="vhist">
                            <div class="qm-card">
                                <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px;">
                                    <div class="qm-title"><i class="fa fa-history"></i> Mapping history</div>
                                    <button type="button" class="btn btn-default btn-sm" style="min-height: 36px;" onclick="scanNext();"><i class="fa fa-qrcode"></i> Scan</button>
                                </div>
                                <div class="input-group" style="margin-bottom: 10px;">
                                    <span class="input-group-addon"><i class="fa fa-search"></i></span>
                                    <input type="text" class="form-control" id="txtHistSearch" placeholder="Serial, item or batch" />
                                </div>
                                <select class="form-control" id="slHistStatus">
                                    <option value="">All mappings</option>
                                    <option value="current">Current mappings</option>
                                    <option value="replaced">Replaced by a remap</option>
                                </select>
                            </div>
                            <div id="histList"></div>
                            <button type="button" class="btn btn-default btn-block" id="btnMoreHist" onclick="loadHistory(hist.page + 1);" style="display: none; margin-bottom: 10px;"><i class="fa fa-angle-double-down"></i> Load more</button>
                        </div>

                        <!-- message / loading / not found -->
                        <div class="qm-view" id="vmsg">
                            <div class="qm-card" style="text-align: center; padding: 30px 16px; color: #4b5563;" id="msgText"></div>
                        </div>

                        <!-- 2. Mapped QR: batch info -->
                        <div class="qm-view" id="vmapped">
                            <div id="mappedBody"></div>
                        </div>

                        <!-- 3. Unmapped QR: choose a batch -->
                        <div class="qm-view" id="vmap">
                            <div class="qm-card">
                                <span class="qm-chip"><i class="fa fa-qrcode"></i> <span id="lblMapSerial"></span></span>
                                <span class="tb-badge tb-badge-unmapped" id="mapBadge" style="margin-left: 6px;">Not mapped</span>
                                <div class="qm-sub" style="margin-top: 6px;" id="mapHint">Choose the batch this QR code belongs to.</div>
                                <button type="button" class="btn btn-default btn-sm" id="btnCancelRemap" style="display: none; margin-top: 8px; min-height: 36px;" onclick="showMapped(cur.scan);"><i class="fa fa-arrow-left"></i> Cancel remap</button>
                            </div>
                            <!-- step 1: find the item -->
                            <div id="stItem">
                                <div class="qm-card">
                                    <div class="qm-sub" style="margin-bottom: 6px;">Step 1 &middot; Find the item</div>
                                    <div class="input-group">
                                        <span class="input-group-addon"><i class="fa fa-search"></i></span>
                                        <input type="text" class="form-control" id="txtItemSearch" placeholder="Search by item name or code" />
                                    </div>
                                </div>
                                <div id="itemList"></div>
                                <button type="button" class="btn btn-default btn-block" id="btnMoreItems" onclick="loadMoreItems();" style="display: none; margin-bottom: 10px;"><i class="fa fa-angle-double-down"></i> Load more</button>
                            </div>

                            <!-- step 2: choose one of its batches -->
                            <div id="stBatch" style="display: none;">
                                <div class="qm-card">
                                    <div class="qm-sub">Step 2 &middot; Choose the batch</div>
                                    <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px;">
                                        <div class="qm-title" id="lblItemName"></div>
                                        <button type="button" class="btn btn-default btn-sm" style="min-height: 36px;" onclick="changeItem();"><i class="fa fa-pencil"></i> Change item</button>
                                    </div>
                                </div>
                                <div class="qm-card">
                                    <div class="form-group" style="margin-bottom: 10px;">
                                        <div class="input-group">
                                            <span class="input-group-addon"><i class="fa fa-search"></i></span>
                                            <input type="text" class="form-control" id="txtBatchSearch" placeholder="Batch number" />
                                        </div>
                                    </div>
                                    <select class="form-control" id="slBatchStatus">
                                        <option value="unmapped" selected="selected">Unmapped batches (no QR yet)</option>
                                        <option value="mapped">Mapped batches (have QR codes)</option>
                                        <option value="both">Both</option>
                                    </select>
                                    <div class="qm-sub" style="margin-top: 6px;">A batch can be mapped to any number of QR codes.</div>
                                </div>
                                <div id="batchList"></div>
                                <button type="button" class="btn btn-default btn-block" id="btnMore" onclick="loadMore();" style="display: none; margin-bottom: 10px;"><i class="fa fa-angle-double-down"></i> Load more</button>
                            </div>
                        </div>
                    </div>
                </div>

                <!-- fixed action bars -->
                <div class="qm-bar" id="barMap">
                    <div class="inner">
                        <div class="qm-sel-text" id="mapSelText"></div>
                        <button type="button" class="btn btn-success" id="btnMap" onclick="mapNow();" disabled="disabled"><i class="fa fa-link"></i> Map QR to batch</button>
                    </div>
                </div>
                <div class="qm-bar" id="barNext">
                    <div class="inner">
                        <button type="button" class="btn btn-primary btn-block" onclick="scanNext();"><i class="fa fa-qrcode"></i> Scan next QR</button>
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
