// Optional item-level remark for sales order and sales invoice items.
// A small note icon sits next to the item name (grey = no remark, amber = has a remark); clicking it opens one shared
// modal to add, edit or delete the remark. Needs jQuery, Bootstrap's modal and Font Awesome 4.
//
//   ItemRemark.html(note, readOnly)  markup of the icon button for a row ("" for a read-only row without a remark)
//   ItemRemark.noteOf($btn) / ItemRemark.set($btn, note)
//   ItemRemark.attach({ title: function ($btn) { return itemName; },
//                       save: function ($btn, note, done) { ...; done(errorMessageOrNull); } })
//   When save is omitted the remark only lives in the page (rows that are saved with the whole form).
var ItemRemark = (function ($) {
    var MAX = 500, built = false, ctx = null;

    function esc(s) {
        return String(s == null ? "" : s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
    }

    function titleOf(note, readOnly) {
        if (!note) return "Add remark";
        var t = note.length > 120 ? note.substring(0, 120) + "..." : note;
        return (readOnly ? "Remark: " : "View / edit remark: ") + t;
    }

    function html(note, readOnly, withText) {
        note = note || "";
        if (readOnly && !note) return "";
        return '<button type="button" class="item-remark-btn' + (note ? ' has-note' : '') + '" data-note="' + esc(note) + '"'
            + (readOnly ? ' data-readonly="1"' : '') + ' title="' + esc(titleOf(note, readOnly)) + '">'
            + '<i class="fa ' + (note ? 'fa-sticky-note' : 'fa-sticky-note-o') + '"></i></button>'
            + (withText ? '<span class="item-remark-text" title="' + esc(note) + '">' + esc(note) + '</span>' : '');
    }

    function noteOf($btn) { return $btn && $btn.length ? ($btn.attr("data-note") || "") : ""; }

    function set($btn, note) {
        note = note || "";
        var ro = $btn.attr("data-readonly") === "1";
        $btn.attr("data-note", note).toggleClass("has-note", !!note).attr("title", titleOf(note, ro));
        $btn.find("i").attr("class", "fa " + (note ? "fa-sticky-note" : "fa-sticky-note-o"));
        $btn.siblings(".item-remark-text").text(note).attr("title", note);
    }

    function style() {
        if ($("#itemRemarkStyle").length) return;
        $("head").append('<style id="itemRemarkStyle">'
            + ".item-remark-btn{background:none;border:0;padding:0 3px;margin-left:6px;color:#b5bdc6;cursor:pointer;font-size:14px;line-height:1;vertical-align:baseline;white-space:nowrap}"
            + ".item-remark-btn:hover,.item-remark-btn:focus{color:#1e99c7;outline:none}"
            + ".item-remark-btn.has-note{color:#e8a317}"
            + "td.ir-col,th.ir-cell{text-align:center;width:60px}td.ir-col .item-remark-btn,th.ir-cell .item-remark-btn{margin-left:0}th.ir-cell{font-weight:normal}thead th.ir-cell{font-weight:bold}"
            + ".item-remark-text{display:inline-block;max-width:240px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;vertical-align:middle;margin-left:6px;color:#555}"
            + "#itemRemarkModal .ir-item{color:#73879c;font-size:12px;margin-top:2px;word-break:break-word}"
            + "#itemRemarkModal textarea{resize:vertical}"
            + "#itemRemarkModal .ir-meta{display:flex;justify-content:space-between;gap:8px;margin-top:4px;font-size:12px}"
            + "#itemRemarkModal .ir-err{color:#d9534f}#itemRemarkModal .ir-count{color:#73879c;margin-left:auto}"
            + "</style>");
    }

    function build() {
        if (built) return;
        built = true;
        style();
        $("body").append(
            '<div class="modal fade" id="itemRemarkModal" tabindex="-1" role="dialog" aria-labelledby="itemRemarkTitle">'
            + '<div class="modal-dialog" role="document"><div class="modal-content">'
            + '<div class="modal-header"><button type="button" class="close" data-dismiss="modal" aria-label="Close">&times;</button>'
            + '<h4 class="modal-title" id="itemRemarkTitle">Item remark</h4><div class="ir-item"></div></div>'
            + '<div class="modal-body"><textarea class="form-control" rows="4" maxlength="' + MAX + '" placeholder="Optional remark for this item"></textarea>'
            + '<div class="ir-meta"><span class="ir-err"></span><span class="ir-count"></span></div></div>'
            + '<div class="modal-footer"><button type="button" class="btn btn-danger pull-left ir-delete"><i class="fa fa-trash"></i> Delete remark</button>'
            + '<button type="button" class="btn btn-default" data-dismiss="modal">Close</button>'
            + '<button type="button" class="btn btn-primary ir-save"><i class="fa fa-check"></i> Save</button></div>'
            + '</div></div></div>');
        var $m = $("#itemRemarkModal");
        $m.on("input", "textarea", function () { counter(); $m.find(".ir-err").text(""); });
        $m.on("click", ".ir-save", function () { commit($.trim($m.find("textarea").val())); });
        $m.on("click", ".ir-delete", function () {
            if (ctx && confirm("Delete this remark?")) { ctx.confirmedDelete = true; commit(""); }
        });
        $m.on("shown.bs.modal", function () { $m.find("textarea").focus(); });
    }

    function counter() {
        var $m = $("#itemRemarkModal");
        $m.find(".ir-count").text($m.find("textarea").val().length + " / " + MAX);
    }

    function busy(on) {
        $("#itemRemarkModal").find(".ir-save,.ir-delete").prop("disabled", on);
    }

    function commit(text) {
        var $m = $("#itemRemarkModal"), c = ctx;
        if (!c) return;
        if (text === c.original) { $m.modal("hide"); return; }
        if (text === "" && c.original !== "" && !c.confirmedDelete && !confirm("Delete this remark?")) return;
        if (text.length > MAX) { $m.find(".ir-err").text("A remark can have at most " + MAX + " characters."); return; }
        busy(true);
        var finish = function (err) {
            busy(false);
            if (err) { $m.find(".ir-err").text(err); return; }
            set(c.$btn, text);
            $m.modal("hide");
        };
        if (c.save) c.save(c.$btn, text, finish); else finish(null);
    }

    function open($btn, opts) {
        build();
        var $m = $("#itemRemarkModal"), note = noteOf($btn), ro = $btn.attr("data-readonly") === "1";
        ctx = { $btn: $btn, original: note, save: opts.save };
        $m.find(".ir-item").text(opts.title ? opts.title($btn) : "");
        $m.find(".ir-err").text("");
        $m.find("textarea").val(note).prop("readOnly", ro);
        $m.find(".ir-count").text("");
        if (!ro) counter();
        $m.find(".ir-save").toggle(!ro);
        $m.find(".ir-delete").toggle(!ro && note !== "");
        busy(false);
        $m.modal("show");
    }

    function attach(opts) {
        opts = opts || {};
        $(document).on("click", ".item-remark-btn", function (e) {
            e.preventDefault();
            e.stopPropagation();
            open($(this), opts);
        });
    }

    // Turns the server-rendered <span class="item-remark-slot" data-note="..." [data-readonly="1"]> placeholders into buttons.
    function init(root) {
        style();
        $(root || document).find(".item-remark-slot").each(function () {
            var $s = $(this);
            $s.replaceWith(html($s.attr("data-note") || "", $s.attr("data-readonly") === "1", $s.attr("data-text") === "1"));
        });
    }
    $(function () { init(); });

    // Live "Item Remarks" card at the bottom of the page: one line per item that has a remark (line no., item, spec, remark).
    // It follows the table by itself (rows added or removed, remarks or inputs changed) and is hidden while no item has a remark.
    // Clicking a line opens that item's remark. opts: { table, line($tr, index), name($tr), spec($tr) }
    function card(opts) {
        var $card = $(
            '<div class="row item-remark-card" style="display:none"><div class="col-md-12 col-sm-12 col-xs-12"><div class="x_panel">'
            + '<div class="x_title"><h2><i class="fa fa-sticky-note"></i> Item Remarks <span class="badge ir-card-count">0</span></h2><div class="clearfix"></div></div>'
            + '<div class="x_content" style="overflow-x:auto"><table class="table table-striped table-bordered" style="margin-bottom:0">'
            + '<thead><tr><th style="width:70px">Line</th><th>Item</th><th>Spec</th><th>Remark</th></tr></thead><tbody></tbody></table></div>'
            + '</div></div></div>');
        if (!$("#itemRemarkCardStyle").length)
            $("head").append('<style id="itemRemarkCardStyle">.item-remark-card tbody tr{cursor:pointer}.item-remark-card .ir-card-remark{white-space:pre-line;word-break:break-word}</style>');
        $(".right_col").first().append($card);
        var buttons = [], timer = null;

        function render() {
            var $tb = $card.find("tbody").empty(), n = 0;
            buttons = [];
            $(opts.table).find(".item-remark-btn").each(function () {
                var $b = $(this), note = noteOf($b);
                if (!note) return;
                var $tr = $b.closest("tr");
                buttons.push($b);
                $tb.append($("<tr></tr>").attr("data-idx", n)
                    .append($("<td></td>").text(opts.line ? opts.line($tr, n) : n + 1))
                    .append($("<td></td>").text(opts.name ? opts.name($tr) : ""))
                    .append($("<td></td>").text(opts.spec ? opts.spec($tr) : ""))
                    .append($('<td class="ir-card-remark"></td>').text(note)));
                n++;
            });
            $card.find(".ir-card-count").text(n);
            $card.toggle(n > 0);
        }
        function schedule() { clearTimeout(timer); timer = setTimeout(render, 60); }

        $card.on("click", "tbody tr", function () {
            var $b = buttons[parseInt($(this).attr("data-idx"), 10)];
            if ($b) $b.trigger("click");
        });
        var table = $(opts.table)[0];
        if (table && window.MutationObserver)
            new MutationObserver(schedule).observe(table, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ["data-note", "value"] });
        $(document).on("input change keyup", opts.table + " input, " + opts.table + " select", schedule);
        render();
        return { refresh: render };
    }

    // Item name of a name cell: its own text (the remark button, code line etc. are elements and are skipped).
    function nameOf($td) {
        var t = "";
        $td.contents().each(function () {
            if (this.nodeType === 3 && $.trim($(this).text()) !== "") { t = $.trim($(this).text()); return false; }
        });
        return t || $.trim($td.find("strong").first().text());
    }

    return { html: html, noteOf: noteOf, set: set, attach: attach, init: init, card: card, nameOf: nameOf, max: MAX };
})(jQuery);
