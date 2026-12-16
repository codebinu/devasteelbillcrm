// Editable Print Name of a sales order line. A small print icon sits next to the item name (grey = the item master's Print Name is used,
// amber = this line has its own Print Name); clicking it opens one shared modal to change the name or reset it to the item's default.
// The item master is never changed: the page saves only the line's own name ('' = use the item's default). Needs jQuery, Bootstrap's modal and Font Awesome 4.
//
//   PrintName.html(custom, def, readOnly)   markup of the icon button ("" when read-only)
//   PrintName.customOf($btn) / PrintName.effective($btn) / PrintName.set($btn, custom)
//   PrintName.attach({ title: function ($btn) { return itemName; },
//                      save: function ($btn, custom, done) { ...; done(errorMessageOrNull); } })
//   When save is omitted the name only lives in the page (rows that are saved with the whole form).
//   Setting a name also refreshes the tooltip ("Print Name: ...") of the cell the button is in.
var PrintName = (function ($) {
    var MAX = 255, built = false, ctx = null;

    function esc(s) {
        return String(s == null ? "" : s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
    }

    function clean(s) { return $.trim(String(s == null ? "" : s).replace(/[\r\n]+/g, " ")); }

    function titleOf(custom, def) {
        return custom ? "Print Name (edited): " + custom : "Edit Print Name" + (def ? " (item default: " + def + ")" : "");
    }

    function html(custom, def, readOnly) {
        if (readOnly) return "";
        custom = clean(custom);
        return '<button type="button" class="print-name-btn' + (custom ? ' has-custom' : '') + '" data-custom="' + esc(custom) + '" data-default="' + esc(clean(def)) + '"'
            + ' title="' + esc(titleOf(custom, clean(def))) + '"><i class="fa fa-print"></i></button>';
    }

    function customOf($btn) { return $btn && $btn.length ? ($btn.attr("data-custom") || "") : ""; }
    function defaultOf($btn) { return $btn && $btn.length ? ($btn.attr("data-default") || "") : ""; }
    function effective($btn) { return customOf($btn) || defaultOf($btn); }

    function refreshCell($btn) {
        var name = effective($btn), $td = $btn.closest("td");
        if (name) $td.attr("title", "Print Name: " + name); else $td.removeAttr("title");
    }

    function set($btn, custom) {
        custom = clean(custom);
        $btn.attr("data-custom", custom).toggleClass("has-custom", !!custom).attr("title", titleOf(custom, defaultOf($btn)));
        refreshCell($btn);
    }

    function style() {
        if ($("#printNameStyle").length) return;
        $("head").append('<style id="printNameStyle">'
            + ".print-name-btn{background:none;border:0;padding:0 3px;margin-left:6px;color:#b5bdc6;cursor:pointer;font-size:14px;line-height:1;vertical-align:baseline;white-space:nowrap}"
            + ".print-name-btn:hover,.print-name-btn:focus{color:#1e99c7;outline:none}"
            + ".print-name-btn.has-custom{color:#e8a317}"
            + "#printNameModal .pn-item{color:#73879c;font-size:12px;margin-top:2px;word-break:break-word}"
            + "#printNameModal .pn-default{color:#73879c;font-size:12px;margin-top:6px;word-break:break-word}"
            + "#printNameModal .pn-meta{display:flex;justify-content:space-between;gap:8px;margin-top:4px;font-size:12px}"
            + "#printNameModal .pn-err{color:#d9534f}#printNameModal .pn-count{color:#73879c;margin-left:auto}"
            + "</style>");
    }

    function build() {
        if (built) return;
        built = true;
        style();
        $("body").append(
            '<div class="modal fade" id="printNameModal" tabindex="-1" role="dialog" aria-labelledby="printNameTitle">'
            + '<div class="modal-dialog" role="document"><div class="modal-content">'
            + '<div class="modal-header"><button type="button" class="close" data-dismiss="modal" aria-label="Close">&times;</button>'
            + '<h4 class="modal-title" id="printNameTitle">Print Name</h4><div class="pn-item"></div></div>'
            + '<div class="modal-body"><input type="text" class="form-control" maxlength="' + MAX + '" placeholder="Print Name used on the printed sales order" />'
            + '<div class="pn-default"></div>'
            + '<div class="pn-meta"><span class="pn-err"></span><span class="pn-count"></span></div></div>'
            + '<div class="modal-footer"><button type="button" class="btn btn-default pull-left pn-reset"><i class="fa fa-undo"></i> Use item default</button>'
            + '<button type="button" class="btn btn-default" data-dismiss="modal">Close</button>'
            + '<button type="button" class="btn btn-primary pn-save"><i class="fa fa-check"></i> Save</button></div>'
            + '</div></div></div>');
        var $m = $("#printNameModal");
        $m.on("input", "input", function () { counter(); $m.find(".pn-err").text(""); });
        $m.on("keydown", "input", function (e) { if (e.which === 13) { e.preventDefault(); $m.find(".pn-save").trigger("click"); } });
        $m.on("click", ".pn-save", function () { commit(clean($m.find("input").val())); });
        $m.on("click", ".pn-reset", function () { commit(""); });
        $m.on("shown.bs.modal", function () { $m.find("input").focus().select(); });
    }

    function counter() {
        var $m = $("#printNameModal");
        $m.find(".pn-count").text($m.find("input").val().length + " / " + MAX);
    }

    function busy(on) {
        $("#printNameModal").find(".pn-save,.pn-reset").prop("disabled", on);
    }

    function commit(text) {
        var $m = $("#printNameModal"), c = ctx;
        if (!c) return;
        // The item's own name is not a change: it is stored as "use the default"
        if (text === c.def) text = "";
        if (text === c.original) { $m.modal("hide"); return; }
        if (text.length > MAX) { $m.find(".pn-err").text("A Print Name can have at most " + MAX + " characters."); return; }
        busy(true);
        var finish = function (err) {
            busy(false);
            if (err) { $m.find(".pn-err").text(err); return; }
            set(c.$btn, text);
            $m.modal("hide");
        };
        if (c.save) c.save(c.$btn, text, finish); else finish(null);
    }

    function open($btn, opts) {
        build();
        var $m = $("#printNameModal"), custom = customOf($btn), def = defaultOf($btn);
        ctx = { $btn: $btn, original: custom, def: def, save: opts.save };
        $m.find(".pn-item").text(opts.title ? opts.title($btn) : "");
        $m.find(".pn-default").text(def ? "Item default: " + def : "The item has no default Print Name.");
        $m.find(".pn-err").text("");
        $m.find("input").val(custom || def);
        counter();
        $m.find(".pn-reset").toggle(custom !== "");
        busy(false);
        $m.modal("show");
    }

    function attach(opts) {
        opts = opts || {};
        $(document).on("click", ".print-name-btn", function (e) {
            e.preventDefault();
            e.stopPropagation();
            open($(this), opts);
        });
    }

    // Turns the server-rendered <span class="print-name-slot" data-custom="..." data-default="..."> placeholders into buttons.
    function init(root) {
        style();
        $(root || document).find(".print-name-slot").each(function () {
            var $s = $(this);
            $s.replaceWith(html($s.attr("data-custom") || "", $s.attr("data-default") || "", false));
        });
    }
    $(function () { init(); });

    return { html: html, customOf: customOf, defaultOf: defaultOf, effective: effective, set: set, attach: attach, init: init, max: MAX };
})(jQuery);
