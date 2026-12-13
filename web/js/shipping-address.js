// Shipping address of a sales order or a sales invoice: a compact "Shipping Address" section with an "Add / Change Shipping Address"
// action. A lightweight modal lists the customer's saved addresses (click one to fill the text area, double-click to use it at once),
// lets the user type a new address or edit the chosen one, and returns the multi-line text. Needs jQuery, Bootstrap's modal and Font Awesome 4.
//
//   ShipAddress.mount('#box', {
//       address: 'initial text',
//       readOnly: false,
//       guard: function () { return errorMessageOrEmpty; },   // checked before the modal opens (e.g. "Select a customer first.")
//       load: function (done) { done(errorMessageOrNull, ['saved address', ...]); },
//       save: function (text, done) { ...; done(errorMessageOrNull); }   // omitted: the text only lives in the page and is posted with the form
//   });
//   ShipAddress.get('#box') / ShipAddress.set('#box', text)
// Line breaks are kept as typed; the address is always shown with CSS white-space: pre-line (never injected as HTML).
var ShipAddress = (function ($) {
    var MAX = 500, built = false, ctx = null, loadId = 0;

    function style() {
        if ($("#shipAddressStyle").length) return;
        $("head").append('<style id="shipAddressStyle">'
            + ".shp-box{margin:6px 0;padding:6px 10px;background:#fff;border:1px solid #e6e9ed;border-radius:3px}"
            + ".shp-head{display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap}"
            + ".shp-label{color:#73879c;font-size:11px;text-transform:uppercase;letter-spacing:.3px}"
            + ".shp-box .shp-change{padding:1px 8px;font-size:12px}"
            + ".shp-text{margin-top:4px;font-size:13px;line-height:1.35;font-weight:600;white-space:pre-line;word-break:break-word}"
            + ".shp-empty{font-weight:normal;color:#9aa5b1;font-style:italic}"
            + "#shipAddressModal .shp-list{max-height:210px;overflow-y:auto;margin-bottom:10px}"
            + "#shipAddressModal .shp-item{display:block;width:100%;text-align:left;padding:6px 10px;margin:0 0 -1px;background:#fff;border:1px solid #dde2e8;cursor:pointer;white-space:pre-line;word-break:break-word;font-size:13px}"
            + "#shipAddressModal .shp-item:hover,#shipAddressModal .shp-item:focus{background:#f3f8fb;outline:none}"
            + "#shipAddressModal .shp-item.active{background:#e8f4fb;border-color:#1e99c7;position:relative;z-index:1}"
            + "#shipAddressModal .shp-item.shp-new{color:#1e99c7;font-weight:600}"
            + "#shipAddressModal .shp-sub{color:#73879c;font-size:12px;margin:0 0 4px}"
            + "#shipAddressModal textarea{resize:vertical}"
            + "#shipAddressModal .shp-meta{display:flex;justify-content:space-between;gap:8px;margin-top:4px;font-size:12px}"
            + "#shipAddressModal .shp-err{color:#d9534f}#shipAddressModal .shp-count{color:#73879c;margin-left:auto}"
            + "</style>");
    }

    function norm(s) { return String(s == null ? "" : s).replace(/\r\n?/g, "\n"); }
    function trim(s) { return $.trim(norm(s)); }

    function render($box) {
        var o = $box.data("shp"), text = o.text;
        $box.find(".shp-text").empty().append(text ? document.createTextNode(text) : $('<span class="shp-empty"></span>').text("No shipping address"));
        $box.find(".shp-change").toggle(!o.opts.readOnly);
    }

    function mount(sel, opts) {
        style();
        opts = opts || {};
        var $c = $(sel);
        if (!$c.length) return;
        $c.empty().append('<div class="shp-box"><div class="shp-head"><span class="shp-label"><i class="fa fa-truck"></i> Shipping Address</span>'
            + '<button type="button" class="btn btn-default btn-xs shp-change"><i class="fa fa-pencil"></i> Add / Change Shipping Address</button></div>'
            + '<div class="shp-text"></div></div>');
        var $box = $c.find(".shp-box");
        $box.data("shp", { opts: opts, text: trim(opts.address) });
        render($box);
        $box.on("click", ".shp-change", function () { open($box); });
    }

    function get(sel) {
        var o = $(sel).find(".shp-box").data("shp");
        return o ? o.text : "";
    }

    function set(sel, text) {
        var $box = $(sel).find(".shp-box"), o = $box.data("shp");
        if (!o) return;
        o.text = trim(text);
        render($box);
    }

    function build() {
        if (built) return;
        built = true;
        $("body").append(
            '<div class="modal fade" id="shipAddressModal" tabindex="-1" role="dialog" aria-labelledby="shipAddressTitle">'
            + '<div class="modal-dialog" role="document"><div class="modal-content">'
            + '<div class="modal-header"><button type="button" class="close" data-dismiss="modal" aria-label="Close">&times;</button>'
            + '<h4 class="modal-title" id="shipAddressTitle"><i class="fa fa-truck"></i> Shipping Address</h4></div>'
            + '<div class="modal-body">'
            + '<div class="shp-saved" style="display:none"><div class="shp-sub">Saved addresses of this customer</div><div class="shp-list"></div></div>'
            + '<div class="shp-sub shp-loading" style="display:none"><i class="fa fa-spinner fa-spin"></i> Loading saved addresses...</div>'
            + '<textarea class="form-control" rows="5" maxlength="' + MAX + '" placeholder="Type the shipping address (one line per row)"></textarea>'
            + '<div class="shp-meta"><span class="shp-err"></span><span class="shp-count"></span></div></div>'
            + '<div class="modal-footer"><button type="button" class="btn btn-danger pull-left shp-remove"><i class="fa fa-trash"></i> Remove</button>'
            + '<button type="button" class="btn btn-default" data-dismiss="modal">Cancel</button>'
            + '<button type="button" class="btn btn-primary shp-apply"><i class="fa fa-check"></i> <span>Use This Address</span></button></div>'
            + '</div></div></div>');
        var $m = $("#shipAddressModal");
        $m.on("input", "textarea", function () { counter(); mark(); $m.find(".shp-err").text(""); });
        $m.on("click", ".shp-item", function () {
            var $i = $(this);
            if ($i.hasClass("shp-new")) $m.find("textarea").val("");
            else $m.find("textarea").val($i.data("address"));
            counter(); mark(); $m.find(".shp-err").text("");
            $m.find("textarea").focus();
        });
        $m.on("dblclick", ".shp-item:not(.shp-new)", function () { commit(); });
        $m.on("click", ".shp-apply", function () { commit(); });
        $m.on("click", ".shp-remove", function () { $m.find("textarea").val(""); commit(); });
        $m.on("shown.bs.modal", function () { $m.find("textarea").focus(); });
    }

    function counter() {
        var $m = $("#shipAddressModal");
        $m.find(".shp-count").text(trim($m.find("textarea").val()).length + " / " + MAX);
    }

    // highlights the saved address equal to the text area (nothing when it is a new or edited address)
    function mark() {
        var $m = $("#shipAddressModal"), cur = trim($m.find("textarea").val());
        $m.find(".shp-item").each(function () {
            var $i = $(this), isNew = $i.hasClass("shp-new");
            $i.toggleClass("active", isNew ? cur === "" : trim($i.data("address")) === cur);
        });
    }

    function busy(on) {
        $("#shipAddressModal").find(".shp-apply,.shp-remove").prop("disabled", on);
    }

    function commit() {
        var $m = $("#shipAddressModal"), c = ctx;
        if (!c) return;
        var text = trim($m.find("textarea").val());
        if (text.length > MAX) { $m.find(".shp-err").text("A shipping address can have at most " + MAX + " characters."); return; }
        var o = c.$box.data("shp");
        var done = function (err) {
            busy(false);
            if (err) { $m.find(".shp-err").text(err); return; }
            o.text = text;
            render(c.$box);
            $m.modal("hide");
            if (o.opts.onChange) o.opts.onChange(text);
        };
        if (text === o.text) { $m.modal("hide"); return; }
        if (!o.opts.save) { done(null); return; }
        busy(true);
        o.opts.save(text, done);
    }

    function fillSaved(list, current) {
        var $m = $("#shipAddressModal"), $l = $m.find(".shp-list").empty();
        var seen = {}, any = false;
        $.each(list || [], function (i, a) {
            a = trim(a);
            if (!a || seen[a]) return;
            seen[a] = true;
            any = true;
            $l.append($('<button type="button" class="shp-item" title="Click to select, double-click to use"></button>').text(a).data("address", a));
        });
        if (any) $l.prepend($('<button type="button" class="shp-item shp-new"></button>').html('<i class="fa fa-plus"></i> Enter a new address'));
        $m.find(".shp-saved").toggle(any);
        mark();
    }

    function open($box) {
        var o = $box.data("shp");
        if (o.opts.readOnly) return;
        var msg = o.opts.guard ? o.opts.guard() : "";
        if (msg) { (o.opts.notify || window.alert)(msg); return; }
        build();
        var $m = $("#shipAddressModal");
        ctx = { $box: $box };
        $m.find(".shp-err").text("");
        $m.find("textarea").val(o.text);
        $m.find(".shp-saved").hide();
        $m.find(".shp-list").empty();
        $m.find(".shp-remove").toggle(o.text !== "");
        $m.find(".shp-apply span").text(o.opts.save ? "Save" : "Use This Address");
        busy(false);
        counter();
        $m.modal("show");
        if (!o.opts.load) return;
        var id = ++loadId;
        $m.find(".shp-loading").show();
        o.opts.load(function (err, list) {
            if (id !== loadId) return;
            $m.find(".shp-loading").hide();
            if (err) { $m.find(".shp-err").text(err); return; }
            fillSaved(list);
        });
    }

    return { mount: mount, get: get, set: set };
})(jQuery);
