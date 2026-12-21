/*
 * UomConversion - reusable, DOM-independent UOM conversion engine.
 *
 * Public API (all results are plain objects: { value, uomId, uomName, error, warning }):
 *   UomConversion.init(uoms, types)            Load configuration once.
 *       uoms:  [{ tum_id, tum_name, tum_type_id, tum_convertion_fac }]   (tbl_item_uom)
 *       types: [{ tumt_id, tumt_name, tum_id }]                          (tbl_item_uom_type; tum_id = default UOM)
 *   UomConversion.findUom(id)                  UOM record or null.
 *   UomConversion.findType(typeId)             Category record or null.
 *   UomConversion.getDefaultUom(typeId)        Default UOM record of a category, or null.
 *   UomConversion.getTypeByName(name)          Category record by name (case-insensitive), or null.
 *   UomConversion.validate(uomId)              { valid, error, uom, type }.
 *   UomConversion.convert(qty, fromId, toId)   Converts between compatible units: qty * fromFac / toFac.
 *   UomConversion.toDefault(qty, uomId)        Converts into the default UOM of the unit's category.
 *   UomConversion.calculateFinalQuantity({ uomId, quantity, length, width })   (width in the UOM's linear unit; pass widthMetres instead to give it in metres)
 *       Length only        -> length converted to the Length category default UOM.
 *       Length and Width   -> (length x width) converted to the Area category default UOM.
 *       Neither            -> quantity converted to its own category default UOM.
 *   UomConversion.getPurchaseRequirements(uomId, kind, totalKg) / calculatePurchaseQuantity({ uomId, kind, ... }) / validatePurchaseLine(...)
 *       Purchase rules by item kind: 'finished' = quantity only, 'raw' (BOM component, KG) = pieces + Length + Total KG, Final = Total KG.
 *   UomConversion.feetInchToLength(feet, inch, uomId)   Sales Order only: Feet + Inch length -> length in the UOM's linear unit.
 *   UomConversion.widthToUnit(metres, uomId) / widthToMetres(unitWidth, uomId) / masterWidthToMetres(text)
 *       The Item Specification width is always metres; these convert it to / from the UOM's linear unit (and read an Item Master width text).
 *   UomConversion.checkMasterData()            Array of inconsistency messages.
 *
 * Usage:
 *   UomConversion.init(uomRows, typeRows);
 *   var r = UomConversion.calculateFinalQuantity({ uomId: 5, length: 8, width: 4 });
 *   if (r.error) { ... } else { show(r.value, r.uomName); }
 */
var UomConversion = (function () {
    var uoms = {}, types = {}, typeNames = {}, uomList = [];

    function num(v) {
        var n = parseFloat(v);
        return isNaN(n) ? 0 : n;
    }
    function res(value, uom, error, warning) {
        return {
            value: value,
            uomId: uom ? Number(uom.tum_id) : null,
            uomName: uom ? uom.tum_name : null,
            error: error || null,
            warning: warning || null
        };
    }
    function factor(u) {
        var f = parseFloat(u && u.tum_convertion_fac);
        return (isNaN(f) || f <= 0) ? 0 : f;
    }
    // Round to 4 decimals, avoiding binary floating point artefacts.
    function round(v) {
        return Math.round((v + Number.EPSILON) * 10000) / 10000;
    }

    function init(uomRows, typeRows) {
        uoms = {}; types = {}; typeNames = {}; uomList = uomRows || [];
        for (var i = 0; i < uomList.length; i++) uoms[String(uomList[i].tum_id)] = uomList[i];
        var t = typeRows || [];
        for (var j = 0; j < t.length; j++) {
            types[String(t[j].tumt_id)] = t[j];
            typeNames[String(t[j].tumt_name || "").toLowerCase()] = t[j];
        }
    }
    function findUom(id) { return uoms[String(id)] || null; }
    function findType(id) { return types[String(id)] || null; }
    function getTypeByName(name) { return typeNames[String(name || "").toLowerCase()] || null; }
    function getDefaultUom(typeId) {
        var t = findType(typeId);
        if (!t || !t.tum_id || Number(t.tum_id) <= 0) return null;
        return findUom(t.tum_id);
    }

    function validate(uomId) {
        var u = findUom(uomId);
        if (!u) return { valid: false, error: "Unit of measure is missing or unknown.", uom: null, type: null };
        var t = findType(u.tum_type_id);
        if (!t) return { valid: false, error: "Category of " + u.tum_name + " is not configured.", uom: u, type: null };
        if (!factor(u)) return { valid: false, error: "Conversion factor of " + u.tum_name + " is missing or invalid.", uom: u, type: t };
        return { valid: true, error: null, uom: u, type: t };
    }

    function convert(qty, fromId, toId) {
        var a = validate(fromId), b = validate(toId);
        if (!a.valid) return res(null, null, a.error);
        if (!b.valid) return res(null, null, b.error);
        if (String(a.uom.tum_type_id) !== String(b.uom.tum_type_id))
            return res(null, null, "Cannot convert " + a.uom.tum_name + " to " + b.uom.tum_name + ": incompatible categories.");
        return res(round(num(qty) * factor(a.uom) / factor(b.uom)), b.uom);
    }

    function toDefault(qty, uomId) {
        var v = validate(uomId);
        if (!v.valid) return res(null, null, v.error);
        var def = getDefaultUom(v.uom.tum_type_id);
        if (!def) return res(round(num(qty)), v.uom, null, "No default UOM configured for " + v.type.tumt_name + "; quantity kept in " + v.uom.tum_name + ".");
        return convert(qty, uomId, def.tum_id);
    }

    // UOMs that can be converted into targetId (same category). Empty array if target is unknown.
    function getCompatibleUoms(targetId) {
        var t = findUom(targetId), out = [];
        if (!t) return out;
        for (var i = 0; i < uomList.length; i++)
            if (String(uomList[i].tum_type_id) === String(t.tum_type_id) && factor(uomList[i])) out.push(uomList[i]);
        return out;
    }

    // Which measurement inputs the UOM needs: { length, width, kg } (kg and length inputs stay enabled by the UI).
    function getRequirements(uomId) {
        var u = findUom(uomId), r = { length: false, width: false, kg: true };
        if (!u) return r;
        var lt = getTypeByName("Length"), at = getTypeByName("Area");
        if (lt && String(u.tum_type_id) === String(lt.tumt_id)) r.length = true;
        else if (at && String(u.tum_type_id) === String(at.tumt_id)) { r.length = true; r.width = true; }
        return r;
    }

    function isWeightUom(u) {
        var wt = getTypeByName("Weight");
        return !!(u && wt && String(u.tum_type_id) === String(wt.tumt_id));
    }

    // Purchase-screen rules by item kind (the item_kind the server returns):
    //   'finished' (Finished Good, e.g. SQMT / METER / NOS): the normal UOM rules (Length / Area UOMs multiply by Length (and Width))
    //     but no Total KG.
    //   'raw' (BOM component) in a Weight UOM (KG): Quantity = pieces, Length and Total KG mandatory, Final Quantity = Total KG.
    //   anything else: the plain UOM rules of getRequirements (Length/Area UOMs need Length (and Width) and Total KG).
    //     In a Weight UOM (KG) such an item also takes Final Quantity = Total KG as soon as a Total KG is entered (totalKg),
    //     so Total KG and Final Quantity can never differ for KG stock; without a Total KG the entered quantity is the KG quantity.
    // Returns { length, width, kg (input enabled), lengthRequired, widthRequired, kgRequired, qtyRequired, noKg, finalFromKg }.
    function getPurchaseRequirements(uomId, kind, totalKg) {
        var b = getRequirements(uomId);
        var r = { length: b.length, width: b.width, kg: true, lengthRequired: b.length, widthRequired: b.width, kgRequired: b.length,
                  qtyRequired: false, noKg: false, finalFromKg: false };
        var weight = isWeightUom(findUom(uomId));
        if (kind === "finished") {
            r.kg = r.kgRequired = false;
            r.noKg = true;
        } else if (kind === "raw" && weight) {
            r.length = true;
            r.lengthRequired = r.kgRequired = r.qtyRequired = r.finalFromKg = true;
        } else if (weight && num(totalKg) > 0) {
            r.finalFromKg = true;
        }
        return r;
    }

    // Final Quantity of a purchase line (o.kind as above, o.totalKg = Total KG). Same result shape as calculateFinalQuantity.
    // KG stock: Final Quantity = Total KG (never Meter KG, which is only Total KG / length).
    function calculatePurchaseQuantity(o) {
        o = o || {};
        var req = getPurchaseRequirements(o.uomId, o.kind, o.totalKg);
        if (req.finalFromKg) {
            var kg = num(o.totalKg);
            if (kg <= 0) return res(null, null, "");
            var wt = getTypeByName("Weight"), kgUom = wt ? getDefaultUom(wt.tumt_id) : null;
            if (!kgUom) return res(null, null, "No default UOM configured for Weight.");
            if (!o.targetUomId) return res(round(kg), kgUom);
            return convert(kg, kgUom.tum_id, o.targetUomId);
        }
        return calculateFinalQuantity(o);
    }

    // First problem of a purchase line, or null. o = { uomId, kind, uomName, quantity, length, width, totalKg, finalQty };
    // returns { field: "Qty" | "Length" | "Width" | "TotalKg" | "FinalQty", message }.
    function validatePurchaseLine(o) {
        o = o || {};
        if (!o.uomId || String(o.uomId) === "-1") return null;
        var req = getPurchaseRequirements(o.uomId, o.kind, o.totalKg);
        var label = o.kind === "raw" ? "BOM component items" : o.uomName;
        if (req.qtyRequired && !(num(o.quantity) > 0)) return { field: "Qty", message: "No Of Pieces is required for " + label };
        if (req.lengthRequired && !(num(o.length) > 0)) return { field: "Length", message: "Length is required for " + label };
        if (req.widthRequired && !(num(o.width) > 0)) return { field: "Width", message: "Width is required for " + label };
        if (req.kgRequired && !(num(o.totalKg) > 0)) return { field: "TotalKg", message: "Total KG is required for " + label };
        if ((req.lengthRequired || req.finalFromKg) && !(num(o.finalQty) > 0)) return { field: "FinalQty", message: null };
        return null;
    }

    // Target-aware calculation: o.targetUomId = item's Final Quantity UOM (itsv_uom_purchase).
    // Length UOM: Length x Quantity (Quantity treated as 1 when blank). Area UOM: Length x Width x Quantity,
    // with Length/Width entered in the selected UOM's linear unit (SQMT->MTR, SQFT->FEET). Others: Quantity.
    // When the width is given in metres (o.widthMetres) an Area line is length (metres) x width (metres) x quantity, the length converted with the
    // linear unit of the UOM (feet x 0.305, inch x 0.0254), then expressed in the target UOM. The width is never converted to the UOM's unit.
    function calculateForTarget(o) {
        var qty = num(o.quantity), len = num(o.length), wid = num(o.width), wm = num(o.widthMetres);
        var v = validate(o.uomId), t = validate(o.targetUomId);
        if (!v.valid) return res(null, null, v.error);
        if (!t.valid) return res(null, null, t.error);
        if (String(v.uom.tum_type_id) !== String(t.uom.tum_type_id))
            return res(null, null, v.uom.tum_name + " cannot be converted to " + t.uom.tum_name + ".");
        var req = getRequirements(v.uom.tum_id), mult = qty > 0 ? qty : 1, base;
        if (!req.length) {
            if (qty <= 0) return res(null, null, "");
            base = qty;
        } else {
            if (len <= 0) return res(null, null, "Length is required for " + v.uom.tum_name + ".");
            if (req.width && wid <= 0) return res(null, null, "Width is required for " + v.uom.tum_name + ".");
            var k = req.width && wm > 0 ? widthUnitMetres(v.uom.tum_id) : null, defArea = k ? getDefaultUom(v.uom.tum_type_id) : null;
            if (k && defArea) return convert(len * k * wm * mult, defArea.tum_id, t.uom.tum_id);
            base = req.width ? len * wid * mult : len * mult;
        }
        return convert(base, v.uom.tum_id, t.uom.tum_id);
    }

    // Length typed as Feet + Inch (Sales Order only), expressed in the linear unit of the selected Length / Area UOM: (feet x 12 + inch) x 0.0254 m
    // divided by the metres in one unit of that UOM (its factor against the category default; for an Area UOM widthUnitMetres: SQFT 0.305).
    // Same rule as SalesOrderEdit.FeetInchLength on the server. Result shape as above (value = the length, 6 decimals).
    function feetInchToLength(feet, inch, uomId) {
        var ft = num(feet), inc = num(inch), v = validate(uomId);
        if (!v.valid) return res(null, null, v.error);
        var req = getRequirements(v.uom.tum_id);
        if (!req.length) return res(null, null, "Feet + Inch can only be used with a Length or Area unit of measure.");
        if (ft < 0 || inc < 0) return res(null, null, "Feet and inches cannot be negative.");
        if (inc >= 12) return res(null, null, "Inches must be less than 12.");
        if (ft + inc <= 0) return res(null, null, "Enter the length in feet and inches.");
        var def = getDefaultUom(v.uom.tum_type_id);
        if (!def || !factor(def)) return res(null, null, "No default UOM configured for " + v.type.tumt_name + ".");
        var ratio = factor(v.uom) / factor(def), perUnit = req.width ? (widthUnitMetres(uomId) || Math.sqrt(ratio)) : ratio;
        return res(Math.round(((ft * 12 + inc) * 0.0254 / perUnit + Number.EPSILON) * 1000000) / 1000000, v.uom);
    }

    // Metres in one linear unit of an Area UOM (the side of one square unit: SQMT 1, SQFT 0.305, SQINCH 0.0254); null when the UOM takes no width.
    // 0.305 per foot is the rate the business quotes with (the FEET UOM holds the same value).
    // Recognised names are used as such, any other Area UOM falls back to the square root of its factor against the category default.
    function widthUnitMetres(uomId) {
        var u = findUom(uomId);
        if (!u || !getRequirements(u.tum_id).width) return null;
        var s = String(u.tum_name || "").toUpperCase().replace(/^SQ\.?\s*/, "").replace(/[\s.]/g, "");
        if (/^(M|MT|MTR|MTRS|METER|METERS|METRE|METRES)$/.test(s)) return 1;
        if (/^(FT|FEET|FOOT)$/.test(s)) return 0.305;
        if (/^(IN|INCH|INCHES)$/.test(s)) return 0.0254;
        var def = getDefaultUom(u.tum_type_id);
        return def && factor(def) && factor(u) ? Math.sqrt(factor(u) / factor(def)) : null;
    }

    // The Item Specification width is always entered and shown in metres. These convert it to / from the linear unit of the line's UOM
    // (6 decimals), which only the legacy width columns keep: the quantity is calculated from the width in metres.
    function widthToUnit(metres, uomId) {
        var m = num(metres), k = widthUnitMetres(uomId);
        if (!(m > 0) || !k) return m > 0 ? m : 0;
        return Math.round((m / k + Number.EPSILON) * 1000000) / 1000000;
    }
    function widthToMetres(unitWidth, uomId) {
        var w = num(unitWidth), k = widthUnitMetres(uomId);
        if (!(w > 0) || !k) return w > 0 ? w : 0;
        return Math.round((w * k + Number.EPSILON) * 1000000) / 1000000;
    }

    // Item Master width text such as 1.10M, 1100MM, 110CM, 3.6FT or 43" -> metres (6 decimals); a number without a unit (or with an unknown one) is taken as metres; null if there is no number.
    var MASTER_UNIT_METRES = { MM: 0.001, CM: 0.01, M: 1, MT: 1, MTR: 1, MTRS: 1, METER: 1, METERS: 1, METRE: 1, METRES: 1, FT: 0.305, FEET: 0.305, FOOT: 0.305, "'": 0.305, IN: 0.0254, INCH: 0.0254, INCHES: 0.0254, '"': 0.0254 };
    function masterWidthToMetres(text) {
        var m = String(text || "").match(/(\d+(?:\.\d+)?|\.\d+)\s*([A-Za-z'"]*)/);
        if (!m) return null;
        var k = MASTER_UNIT_METRES[m[2].toUpperCase()] || 1;
        return Math.round((parseFloat(m[1]) * k + Number.EPSILON) * 1000000) / 1000000;
    }

    // o.widthMetres (metres) takes the place of o.width (linear unit of the UOM) when given.
    function calculateFinalQuantity(o) {
        o = o || {};
        if (o.widthMetres !== undefined) {
            var c = {};
            for (var k in o) c[k] = o[k];
            c.width = widthToUnit(o.widthMetres, o.uomId);
            o = c;
        }
        if (o.targetUomId) return calculateForTarget(o);
        var qty = num(o.quantity), len = num(o.length), wid = num(o.width);
        if (len <= 0 && wid <= 0) return toDefault(qty, o.uomId);
        if (len <= 0) return res(null, null, "Length is required when Width is entered.");

        var v = validate(o.uomId);
        if (!v.valid) return res(null, null, v.error);
        var lenType = getTypeByName("Length");
        if (!lenType || String(v.uom.tum_type_id) !== String(lenType.tumt_id))
            return res(null, null, "Length/Width require a Length unit; " + v.uom.tum_name + " belongs to " + v.type.tumt_name + ".");
        var defLen = getDefaultUom(lenType.tumt_id);
        if (!defLen) return res(null, null, "No default UOM configured for Length.");
        var l = convert(len, v.uom.tum_id, defLen.tum_id);
        if (l.error) return l;
        if (wid <= 0) return l;
        var w = convert(wid, v.uom.tum_id, defLen.tum_id);
        if (w.error) return w;

        var areaType = getTypeByName("Area");
        var defArea = areaType ? getDefaultUom(areaType.tumt_id) : null;
        if (!defArea) return res(null, null, "No default UOM configured for Area.");
        return res(round(l.value * w.value), defArea);
    }

    function checkMasterData() {
        var msgs = [];
        for (var i = 0; i < uomList.length; i++) {
            var u = uomList[i];
            if (!findType(u.tum_type_id)) msgs.push(u.tum_name + ": unknown category " + u.tum_type_id);
            if (!factor(u)) msgs.push(u.tum_name + ": invalid conversion factor");
        }
        for (var k in types) {
            var t = types[k];
            if (t.tum_id && Number(t.tum_id) > 0) {
                var d = findUom(t.tum_id);
                if (!d) msgs.push(t.tumt_name + ": default UOM " + t.tum_id + " not found");
                else if (String(d.tum_type_id) !== String(t.tumt_id)) msgs.push(t.tumt_name + ": default UOM " + d.tum_name + " belongs to a different category");
            }
        }
        return msgs;
    }

    return {
        init: init, findUom: findUom, findType: findType, getDefaultUom: getDefaultUom,
        getTypeByName: getTypeByName, validate: validate, convert: convert, toDefault: toDefault,
        getCompatibleUoms: getCompatibleUoms, getRequirements: getRequirements,
        getPurchaseRequirements: getPurchaseRequirements, calculatePurchaseQuantity: calculatePurchaseQuantity,
        validatePurchaseLine: validatePurchaseLine, feetInchToLength: feetInchToLength,
        widthToUnit: widthToUnit, widthToMetres: widthToMetres, masterWidthToMetres: masterWidthToMetres, widthUnitMetres: widthUnitMetres,
        calculateFinalQuantity: calculateFinalQuantity, checkMasterData
    };
})();
