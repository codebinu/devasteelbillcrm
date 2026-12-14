<%@ Page Language="C#" AutoEventWireup="true" CodeFile="purchaseentry.aspx.cs" Inherits="web_purchase_purchaseentry" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Purchse Entry  | Invoice Me</title>

    <script src="../js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="../js/jquery-2.0.3.js"></script>

    <script type="text/javascript" src="../js/jquery.cookie.js"></script>
    <script src="../js/pagination.js" type="text/javascript"></script>
    <script src="../js/uom-conversion.js" type="text/javascript"></script>
    <link rel="stylesheet" href="../mobiscroll/css/jquery.mobile-1.1.0.min.css" />
    <script src="../mobiscroll/js/mobiscroll-2.0rc3.full.min.js" type="text/javascript"></script>
    <link href="../mobiscroll/css/mobiscroll-2.0rc3.full.min.css" rel="stylesheet" type="text/css" />
    <!-- Bootstrap -->
    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <!-- Font Awesome -->
    <link href="../css/bootstrap/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <!-- NProgress -->
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <!-- Custom Theme Style -->
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />
    <!--My Style-->
    <link href="../css/bootstrap/mystyle.css" rel="stylesheet" type="text/css" />
    <%-- autosearch --%>
    <script src="../autosearch/jquery-ui.js" type="text/javascript"></script>
    <link href="../autosearch/jquery-ui.css" rel="Stylesheet" type="text/css" />
    <script src="../autosearch/jquery-ui.min.js" type="text/javascript"></script>
    <script src="../autosearch/jquery-1.12.4.js" type="text/css"></script>
    <%-- autosearch --%>
    <script type="text/javascript">
        var vendorid = 0;
        var itm_id = 0;
        var tax_type = 2;
        var isInclusive = 0;
        var uomData = [];
        function setSpecAction(action) {
            $("#btnSpecSave").text(action).attr("data-action", action);
        }

        function loadUomData(uom_type) {
            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/loadUomData",
                data: JSON.stringify({ uom_type: uom_type || 0 }),
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                async: false,
                success: function(response) {
                    uomData = JSON.parse(response.d);
                    fillItemSpecUom(uom_type);
                    if (!uom_type) loadUomTypes();

                },
                error: function (xhr) {
                    console.log(xhr.responseText);
                }
            });
            return uomData;
        }

function loadUomTypes() {
            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/loadUomTypes",
                data: "{}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                async: false,
                success: function (response) {
                    UomConversion.init(uomData, JSON.parse(response.d));
                    var issues = UomConversion.checkMasterData();
                    if (issues.length) console.warn("UOM master data issues:", issues);
                },
                error: function (xhr) {
                    console.log(xhr.responseText);
                }
            });
        }

        // Linear unit of an area UOM name (SQMT -> MT, SQFT -> FT, SQINCH -> Inch); "" if the name isn't recognised.
        function specLinearUnit(areaName) {
            var s = $.trim(areaName).toUpperCase().replace(/^SQ\.?\s*/, "").replace(/[\s.]/g, "");
            if (/^(M|MT|MTR|MTRS|METER|METERS|METRE|METRES)$/.test(s)) return "MT";
            if (/^(FT|FEET|FOOT)$/.test(s)) return "FT";
            if (/^(IN|INCH|INCHES)$/.test(s)) return "Inch";
            return "";
        }

        var SPEC_UNIT_METRES = { MM: 0.001, CM: 0.01, MT: 1, FT: 0.3048, Inch: 0.0254 };

        // Unit of an Item Master width such as 1.10M, 8 FEET, 12' or 50"; no unit means metres, unknown units return null.
        function specUnitKey(u) {
            var s = $.trim(u).toUpperCase();
            if (s === "") return "MT";
            if (s === "MM") return "MM";
            if (s === "CM") return "CM";
            if (/^(M|MT|MTR|MTRS|METER|METERS|METRE|METRES)$/.test(s)) return "MT";
            if (/^(FT|FEET|FOOT|')$/.test(s)) return "FT";
            if (/^(IN|INCH|INCHES|")$/.test(s)) return "Inch";
            return null;
        }

        // Keeps only the number from Item Master widths like 1.20M, 12' or 50"; the unit is remembered so Width can follow the selected UOM.
        function specWidthFromItem(item) {
            if (!item || $.trim(item.itst_name).toLowerCase() !== "width") return null;
            var wm = String(item.itsv_name || "").match(/(\d+(?:\.\d+)?|\.\d+)\s*([A-Za-z'"]*)/);
            return wm ? { text: wm[1], unit: specUnitKey(wm[2]) } : null;
        }

        // Rows loaded from the grid don't carry the spec width, so fetch it for the item being edited.
        // Width exactly as stored in the Item Master (e.g. 1.10M); "" when the item has no width spec.
        function specWidthRaw(item) {
            if (!item || $.trim(item.itst_name).toLowerCase() !== "width") return "";
            return $.trim(String(item.itsv_name || "").replace(/&quot;/g, '"'));
        }

        // Shows the item type (Finished Good / BOM Item) and the Item Master width in the item specification header.
        function specShowItemInfo() {
            var k = specItem ? specItem.kind : null;
            $("#itemSpec_Type").text(!specItem ? "" : k === "finished" ? "Finished Good" : k === "raw" ? "BOM Item" : "Other");
            $("#itemSpec_DefWidth").text(specItem && specItem.widthRaw ? specItem.widthRaw : "");
        }

        function specFetchSpecWidth(itbsId) {
            var cur = specItem;
            if (!cur || !itbsId) return;
            $.ajax({
                type: "POST",
                contentType: "application/json; charset=utf-8",
                url: "purchaseentry.aspx/selectOrderItem",
                data: "{'itemId':'" + itbsId + "'}",
                dataType: "json",
                success: function (msg) {
                    var o = JSON.parse(msg.d);
                    if (specItem === cur && o.length) {
                        cur.specWidth = specWidthFromItem(o[0]);
                        cur.widthRaw = specWidthRaw(o[0]);
                        if (o[0].item_kind) cur.kind = o[0].item_kind;
                        specShowItemInfo();
                    }
                }
            });
        }

        // Re-expresses the item's spec width in the linear unit of the selected area UOM (e.g. 1.10M -> 3.609 for SQFT).
        function specApplySpecWidth() {
            var sw = specItem && specItem.specWidth;
            if (!sw) return;
            var uomId = $("#itemSpec_Uom").val(), val = sw.text;
            if (sw.unit && uomId && uomId != "-1" && UomConversion.getRequirements(uomId).width) {
                var tu = specLinearUnit($("#itemSpec_Uom option:selected").text());
                if (tu && tu !== sw.unit) {
                    val = (parseFloat(sw.text) * SPEC_UNIT_METRES[sw.unit] / SPEC_UNIT_METRES[tu]).toFixed(3);
                }
            }
            $("#itemSpec_Width").val(val);
        }

        // Purchase rules for the selected UOM and the item kind (finished / raw / other) of the item being entered.
        function specReq() {
            var uomId = $("#itemSpec_Uom").val();
            return UomConversion.getPurchaseRequirements((uomId && uomId != "-1") ? uomId : null, specItem ? specItem.kind : null, $("#itemSpec_TotalKg").val());
        }

        function updateSpecDimLabels() {
            var uomId = $("#itemSpec_Uom").val();
            var name = "";
            if (uomId && uomId != "-1") {
                name = $.trim($("#itemSpec_Uom option:selected").text());
            }
            var r = specReq();
            // Area UOMs take Length/Width in their linear unit: SQMT -> MT, SQFT -> FT, SQINCH -> Inch; BOM components in KG take metres
            var linear = name;
            if (r.width && name) {
                var lu = specLinearUnit(name);
                if (lu) linear = lu;
            } else if (r.finalFromKg) {
                linear = "MT";
            }
            var suffix = linear ? " (" + linear + ")" : "";
            $("label[for='itemSpec_Qty']").text(r.finalFromKg ? "No Of Pieces *" : "No Of Pieces");
            $("label[for='itemSpec_Length']").text("Length/Unit" + suffix + (r.lengthRequired ? " *" : ""));
            $("label[for='itemSpec_Width']").text("Width/Unit" + suffix);
            var mkg = specMeterKg();
            $("label[for='itemSpec_TotalKg']").text("Total KG" + (r.kgRequired ? " *" : "") + (mkg ? " (Meter KG: " + mkg + ")" : ""));
        }

        function specApplyFieldRules() {
            var r = specReq(), uomId = $("#itemSpec_Uom").val();
            // Finished Goods don't use Total KG; Length and Width follow the UOM as before
            $("#itemSpec_Length").prop("disabled", false);
            $("#itemSpec_TotalKg").prop("disabled", r.noKg);
            if (r.noKg) $("#itemSpec_TotalKg").val("");
            $("#itemSpec_Width").prop("disabled", !!(uomId && uomId != "-1" && !r.width));
        }

        // Length is entered in the selected UOM's linear unit (Length UOM itself; SQMT -> metres, SQFT -> feet); returns metres or null.
        function specLengthInMetres(len, uomId) {
            var u = (uomId && uomId != "-1") ? UomConversion.findUom(uomId) : null;
            var type = u ? UomConversion.findType(u.tum_type_id) : null;
            var typeName = type ? String(type.tumt_name || "").toLowerCase() : "";
            if (typeName === "length") {
                var meter = null;
                $.each(UomConversion.getCompatibleUoms(u.tum_id), function (i, c) {
                    if (/^(m|mtr|mtrs|meter|meters|metre|metres)$/i.test($.trim(c.tum_name))) { meter = c; return false; }
                });
                if (!meter) return null;
                var r = UomConversion.convert(len, u.tum_id, meter.tum_id);
                return r.error ? null : r.value;
            }
            if (typeName === "area") {
                var lu = specLinearUnit(u.tum_name);
                if (lu === "FT") return len * 0.3048;
                if (lu === "Inch") return len * 0.0254;
            }
            return len;
        }

        // Total Length (m) = Quantity x Length/Unit (for a KGS UOM the Length/Unit is already the length, so it is not multiplied);
        // Meter KG = Total KG / Total Length, 3 decimals; "" unless Length and Total KG are valid.
        // Meter KG is information only - the stock quantity of KG items is the Total KG.
        function specTotalLengthM() {
            var len = parseFloat($("#itemSpec_Length").val());
            var qty = parseFloat($("#itemSpec_Qty").val());
            var uomId = $("#itemSpec_Uom").val();
            var wt = UomConversion.getTypeByName("Weight"), u = (uomId && uomId != "-1") ? UomConversion.findUom(uomId) : null;
            if (!(qty > 0) || (u && wt && String(u.tum_type_id) === String(wt.tumt_id))) qty = 1;
            var m = len > 0 ? specLengthInMetres(len, uomId) : null;
            return (m > 0) ? qty * m : 0;
        }
        function specMeterKg() {
            var kg = parseFloat($("#itemSpec_TotalKg").val());
            var total = specTotalLengthM();
            var v = (kg > 0 && total > 0) ? kg / total : NaN;
            return isFinite(v) ? v.toFixed(3) : "";
        }

        function specRecalcFinal() {
            specApplyFieldRules();
            updateSpecDimLabels();
            var $f = $("#itemSpec_FinalQty"), $e = $("#itemSpec_FinalQtyErr");
            var uomId = $("#itemSpec_Uom").val();
            if (!uomId || uomId == "-1") {
                $f.val("");
                $e.text("");
                return;
            }
            var r = UomConversion.calculatePurchaseQuantity({
                uomId: uomId,
                kind: specItem ? specItem.kind : null,
                targetUomId: specItem ? specItem.defUomId : null,
                quantity: $("#itemSpec_Qty").val(),
                length: $("#itemSpec_Length").val(),
                width: $("#itemSpec_Width").val(),
                totalKg: $("#itemSpec_TotalKg").val()
            });
            if (r.error || r.value === null) {
                $f.val("");
                $e.text(r.error || "");
            } else {
                $f.val(r.value > 0 ? r.value.toFixed(3) : "");
                $e.text(r.warning || "");
            }
        }

function fillItemSpecUom(uom_type) {
            var data = uomData;
            var $ddl = $("#itemSpec_Uom");
            var prev = $ddl.val();
            if (specItem && specItem.defUomId && UomConversion.findUom(specItem.defUomId)) {
                data = UomConversion.getCompatibleUoms(specItem.defUomId);
            }
            $ddl.empty().append('<option value="-1">Select</option>');
            $.each(data, function (i, u) {
                $ddl.append($('<option></option>').val(u.tum_id).text(u.tum_name));
            });
            if (prev && $ddl.find("option[value='" + prev + "']").length) {
                $ddl.val(prev);
            } else if (specItem && specItem.defUomId && $ddl.find("option[value='" + specItem.defUomId + "']").length) {
                $ddl.val(specItem.defUomId);
            } else {
                $ddl.val("-1");
            }
            updateSpecDimLabels();
        }

        $(document).ready(function () {
            var BranchId = $.cookie("invntrystaffBranchId");
            var CountryId = $.cookie("invntrystaffCountryId");
            if (!BranchId) {
                location.href = "../dashboard.aspx";
                return false;
            }
            if (!CountryId) {
                location.href = "../dashboard.aspx";
                return false;
            }
            var dt = new Date();
            day = dt.getDate();
            month = dt.getMonth() + 1;
            if (day.toString().length <= 1) {
                day = '0' + day;
            }
            if (month.toString().length <= 1) {
                month = '0' + month;
            }
            cur_dat = dt.getFullYear() + '-' + month + '-' + day;
            $("#txtpurchaseDate").val(cur_dat);
            $('.footerDivContent').html("Copyright " + new Date().getFullYear() + " Â© ");
            SearchAutoVendor();
            searchAutoItems();
            bindItemModalSearch();
            showBranches();
            loadUomData(0);
            $("#vendorNames").val("");
            $("#txtinvoiceId").val("");
            $("#itemNames").val("");
            //datepicker
            var yyyy = new Date().getFullYear();
            var curr_date = new Date().getDate();
            $('#txtpurchaseDate').scroller({
                preset: 'date',
                endYear: yyyy + 100,
                setText: 'Next',
                invalid: {},
                theme: 'ios',
                display: 'modal',
                mode: 'scroller',
                dateFormat: 'yy-mm-dd'
                // dateFormat: 'dd-MM-yy'
            });

            $('#txtChequeDate').scroller({
                preset: 'date',
                endYear: yyyy + 100,
                setText: 'Next',
                invalid: {},
                theme: 'ios',
                display: 'modal',
                mode: 'scroller',
                dateFormat: 'yy-mm-dd'
                // dateFormat: 'dd-MM-yy'
            });
            // showWarehouses();
            disablepayment();


        });

        
        //function for load branches
        function showBranches() {
            //alert("");
            //  var loggedInBranch = $.cookie("staffBranchId");
            loading();
            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/showBranches",
                data: "{}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    Unloading();
                    // alert(msg.d);
                    if (msg.d == "" || msg.d == "N") {
                        return;
                    }
                    else {

                        $("#warehousediv").html(msg.d).attr("title", $.trim($("#warehousediv option:selected").text()));
                        loadTaxes(-1);
                        // searchGroupClass(1);
                        return;
                    }
                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem..!");
                }
            });
        }

        function getBranchTaxDetails() {
            tax_type = 2; // Tax method is always GST
    
            isInclusive = $("#warehousediv option:selected").attr("inclusiveStatus");
            $("#selTaxType").val(tax_type);
            $("#selInclusive").val(isInclusive);

        }

        function checkBranch() {
            if ($("#warehousediv").val() == 0) {
                alert("Please choose a warehouse");
                $("#selTaxType").val(2);
                $("#selInclusive").val(-1);
                
                return false;
            }
         //   alert($('#tblPurchaseItems tr').length);
            if ($('#tblPurchaseItems tr').length > 3) {
                window.location.reload();
            } else {
                tax_type = $("#selTaxType").val();
                isInclusive = $("#selInclusive").val();
            }
        }

        function loadTaxes(currentVal) {
            var taxType = 2; // Tax method is always GST
            loading();
            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/loadTaxes",
                data: "{'taxType':" + taxType + "}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    Unloading();
                    // alert(msg.d);
                    if (msg.d == "") {
                        alert("Error..!");
                        return;
                    }
                    else {
                        $("#selTaxcode").html(msg.d);
                        $("#selTaxcode").val(currentVal);
                        getBranchTaxDetails();
                        return;
                    }
                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem..!");
                }
            });
        }
        //auto populate in vendor search
        function SearchAutoVendor() {
            $("#vendorNames").keyup(function () {
                //alert("ch");
                if ($("#warehousediv").val() == 0) {
                    alert("Select a warehouse");
                    return;
                }
                if ($("#vendorNames").val().trim() === "") {
                    $("#searchTitle").hide();
                }
            });

            $("#vendorNames").autocomplete({
                source: function (request, response) {
                    $.ajax({
                        type: "POST",
                        contentType: "application/json; charset=utf-8",
                        url: "purchaseentry.aspx/GetAutoCompleteVendorData",
                        data: "{'variable':'" + $("#vendorNames").val() + "'}",
                        dataType: "json",
                        success: function (data) {
                            var data1 = jQuery.parseJSON(data.d);
                            console.log(data1);
                            response(data1.slice(0, 20));
                        }
                    });
                },
                select: function (event, ui) {
                    if (ui.item.id == -1) {
                        $("#vendorNames").val("");
                    } else {
                        $("#vendorNames").val(ui.item.label);
                        vendorid = ui.item.id;
                        selectVendor();
                    }

                    event.preventDefault();
                },
                minLength: 1

            });
        }

         //auto populate for item search
 function searchAutoItems() {

     $("#itemNames").keyup(function () {
         //alert("ch");
         if ($("#txtvendorId").text() == "") {
             alert("Please Select a Suplier...!");
             $("#itemNames").val("");
             return false;
         }
         if ($("#itemNames").val().trim() === "") {
             $("#searchTitle").hide();
         }
     });

     $("#itemNames").autocomplete({
         source: function (request, response) {
             var selBranchId1 = 0;
             if ($("#warehousediv").val() == "-1") {
                 alert("Please Select a Branch...!");
                
                 return false;
             } else {
                 selBranchId1 = $("#warehousediv").val();
             }
             //alert(selBranchId1);
             $.ajax({
                 type: "POST",
                 contentType: "application/json; charset=utf-8",
                 url: "purchaseentry.aspx/GetAutoCompleteItemData",
                 data: JSON.stringify({ variable: $("#itemNames").val(), BranchId: String(selBranchId1) }),
                 dataType: "json",
                 success: function (data) {
                     var data1 = jQuery.parseJSON(data.d);
                     console.log(data1);
                     response(data1.slice(0, 20));
                 }
             });
         },
         select: function (event, ui) {
             $("#itemNames").val(ui.item.label); //ui.item is your object from the array
             selectOrderItem(ui.item.id);
             event.preventDefault();
         },
         minLength: 1

     });
 }

        //search items: shows in popup
        function resetItemlist() {
            if ($("#selTaxType").val() == -1) {
                alert("Please choose a tax method");
                return false;
            }
            if ($("#selInclusive").val() == -1) {
                alert("Please choose a isinclusive/exclusive");
                return false;
            }
            $("#searchposContent1,#searchposContent2").val('');
            searchOrderitems(1);
        }

        var itemReqId = 0, itemTimer = null;

        function itemEsc(s) { return $("<div>").text(s == null ? "" : s).html(); }
        function itemHl(text, q) {
            var t = text == null ? "" : String(text), s = $.trim(q || "");
            var i = s ? t.toLowerCase().indexOf(s.toLowerCase()) : -1;
            if (i < 0) return itemEsc(t);
            return itemEsc(t.substring(0, i)) + "<mark>" + itemEsc(t.substring(i, i + s.length)) + "</mark>" + itemEsc(t.substring(i + s.length));
        }
        function itemCleanTerm(v) { return $.trim(String(v || "").replace(/['"\\]/g, "")); }
        function itemModalState(text, isErr) {
            $("#tableItemlist tbody").html('<tr><td colspan="3" style="text-align:center;padding:12px;font-weight:bold;' + (isErr ? 'color:#c9302c;' : '') + '">' + text + '</td></tr>');
        }

        // Live search while typing (debounced), results of an outdated request are ignored
        function bindItemModalSearch() {
            $("#searchposContent1,#searchposContent2").on("input", function () {
                clearTimeout(itemTimer);
                itemTimer = setTimeout(function () { searchOrderitems(1); }, 300);
            }).on("keydown", function (e) {
                if (e.which === 13) { e.preventDefault(); clearTimeout(itemTimer); searchOrderitems(1); }
            });
            $("#popupItems").on("shown.bs.modal", function () { $("#searchposContent2").focus(); });
            $("#tableItemlist tbody").on("click", "tr[data-itbs]", function () { selectOrderItem($(this).attr("data-itbs")); });
            $("#tableItemlist tbody").on("click", "button[data-additem]", function (e) {
                e.stopPropagation();
                showAddItemPopUp($(this).attr("data-additem"), $(this).attr("data-name"));
            });
        }

        function searchOrderitems(page) {
            if ($("#txtvendorId").text() == "") {
                alert("Please Select a supplier...!");
                return false;
            }
            var warehouse = $("#warehousediv").val();
            if (!warehouse || warehouse == 0 || warehouse == -1) {
                alert("Please Select a Branch...!");
                return false;
            }
            var code = itemCleanTerm($("#searchposContent1").val()), name = itemCleanTerm($("#searchposContent2").val());
            var filters = { warehouse: String(warehouse) };
            if (name) filters.itemname = name;
            if (code) filters.itemcode = code;
            var perpage = parseInt($("#txtpospageno").val()) || 25;
            var reqId = ++itemReqId;

            // Open the popup straight away and fill it when the data arrives
            $("#popupItems").modal('show');
            itemModalState('<i class="fa fa-spinner fa-spin"></i> Loading...');
            $("#paginatedivone").empty();

            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/searchOrderitems",
                data: JSON.stringify({ page: page, filters: filters, perpage: perpage }),
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    if (reqId !== itemReqId) return;
                    if (msg.d == "N") {
                        $("#lblItemTotalrecords").text(0);
                        itemModalState("No items match your search.");
                        return;
                    }
                    var obj;
                    try { obj = JSON.parse(msg.d); } catch (ex) {
                        $("#lblItemTotalrecords").text(0);
                        itemModalState("Unable to load items.", true);
                        return;
                    }
                    $("#lblItemTotalrecords").text(obj.count);
                    var htm = "";
                    $.each(obj.data, function (i, row) {
                        var cells = "<td>" + itemHl(row.itm_code, code) + "</td><td>" + itemHl(row.itm_name, name);
                        if (row.itbsId == 0) {
                            htm += "<tr style='cursor:pointer;color: #a7a7a7;'>" + cells
                                + "  <button type='button' class='btn btn-primary btn-sm pull-right' data-additem='" + row.itm_id + "' data-name=\"" + itemEsc(row.itm_name).replace(/"/g, "&quot;") + "\"><label style='font-weight:950'> + </label></button></td><td>" + itemEsc(row.stock) + "</td></tr>";
                        } else {
                            htm += "<tr data-itbs='" + row.itbsId + "' style='cursor:pointer;'>" + cells + "</td><td>" + itemEsc(row.stock) + "</td></tr>";
                        }
                    });
                    htm += '<tr><td colspan="3"><div id="paginatedivone" style="text-align: center;"></div></td></tr>';
                    $("#tableItemlist tbody").html(htm);
                    $("#paginatedivone").html(paginate(obj.count, perpage, page, "searchOrderitems"));
                },
                error: function () {
                    if (reqId !== itemReqId) return;
                    itemModalState('Could not load items. <a href="javascript:void(0);" onclick="searchOrderitems(' + page + ');">Retry</a>', true);
                }
            });
        }
        //function for select vendor
        function selectVendor() {
            $("#divVendorField").hide();
            $("#btnAddvendor").hide();
            loading();

            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/selectVendorData",
                data: "{'vendorId':" + vendorid + "}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    Unloading();
                    if (msg.d != "N") {
                        var obj = JSON.parse(msg.d);
                        var v = obj[0];
                        $("#txtvendorId").text(vendorid);
                        $("#textName").text(v.vn_name);
                        var phones = [v.vn_phone1, v.vn_phone2].filter(function (p) { return p && String(p).trim() !== ""; });
                        $("#txtPhone").text(phones.length ? phones.join(", ") : "-");
                        $("#txtEmail").text(v.vn_email || "-");
                        $("#txtVendorGst").text(v.vn_gst || "-");
                        $("#txtVendorPan").text(v.vn_pan || "-");
                        var addr = [v.vn_address, v.vn_city, v.vn_state].filter(function (p) { return p && String(p).trim() !== ""; }).join(", ");
                        $("#txtVendorAddress").text(addr || "-");
                        var bal = parseFloat(v.vn_balance) || 0;
                        // vn_balance is credit minus debit: positive means we owe the supplier
                        $("#txtVendorBalance").text(bal.toFixed(2)).css("color", bal > 0 ? "red" : "green");
                        $("#divVendorDetails").show();
                    } else {
                        alert("No data found");
                    }

                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem..!");
                }
            });

        }

		var specEditUid = null;
		var specRowSeq = 0;
		var specItem = null;
		var specFields = "#itemSpec_Qty,#itemSpec_Length,#itemSpec_Width,#itemSpec_TotalKg,#itemSpec_FinalQty,#itemSpec_Price,#itemSpec_Discount,#itemSpec_DiscountAmt,#itemSpec_CostWith,#itemSpec_CostWithout,#itemSpec_VendorBatch,#itemSpec_NetCost";

		function specShowDefUom(name) {
			$("#itemSpec_DefUom").text(name || "");
			$("#itemSpec_FinalQtyUom").text(name ? " (" + name + ")" : "");
		}

		function specResetForm() {
			specEditUid = null;
			specItem = null;
			$("#itemSpec_Code,#itemSpec_Name,#itemSpec_Hsn,#itemSpec_TaxPerc").text("");
			$(specFields).val("");
			fillItemSpecUom();
			$("#itemSpec_Uom").val("-1");
			specApplyFieldRules();
			updateSpecDimLabels();
			specShowDefUom("");
			specShowItemInfo();
			$("#itemSpec_Taxable,#itemSpec_TaxAmount,#itemSpec_Net").val("");
			$("#tblPurchaseItems tr.spec-editing")
			setSpecAction("Add");
		}

		// start: Showing Details of selected  Item from autopopulate / popup (loads item spec form only)
		function selectOrderItem(id) {
			if (specEditUid !== null && !confirm("An item is being edited. Discard pending changes and select another item?")) {
				return;
			}
			$.ajax({
				type: "POST",
				contentType: "application/json; charset=utf-8",
				url: "purchaseentry.aspx/selectOrderItem",
				data: "{'itemId':'" + id + "'}",
				dataType: "json",
				success: function (msg) {
					var obj = JSON.parse(msg.d);
					specResetForm();
					specItem = { id: id, itm_id: obj[0].itm_id, cess: parseFloat(obj[0].tp_cess) || 0, kind: obj[0].item_kind || "other" };
					itemSpecPopulate(obj[0]);
					$("#itemNames").val("");
					var defId = String(obj[0].itsv_uom_purchase);
					var defName = "";
					$.each(uomData, function (i, u) { if (String(u.tum_id) === defId) { defName = u.tum_name; return false; } });
					if (defName) {
						specItem.defUomId = defId;
						specItem.defUomName = defName;
						$("#itemSpec_Uom").val("-1");
						fillItemSpecUom();
						$("#itemSpec_Uom").val(defId);
					} else {
                      specItem.defUomId = null;
                        specItem.defUomName = null;
						fillItemSpecUom();
						$("#itemSpec_Uom").val("-1");
					}
					specShowDefUom(defName);
					specApplySpecWidth();
					specRecalcFinal();
					itemSpecCalc();
					popupclose('popupItems');
				},
				error: function (xhr, status) {
					Unloading();
					alert("Internet Problem..!");
				}
			});
		}
		// Stop: Showing Details of selected  Item from autopopulate

		function specCollect() {
			var d = {
				id: specItem.id, itm_id: specItem.itm_id, cess: specItem.cess, kind: specItem.kind,
				code: $("#itemSpec_Code").text(), name: $("#itemSpec_Name").text(),
				hsn: $("#itemSpec_Hsn").text(), taxPerc: $("#itemSpec_TaxPerc").text(),
				uom: $("#itemSpec_Uom").val(),
				defUomId: specItem.defUomId, defUomName: specItem.defUomName
			};
			$.each(["Qty", "Length", "Width", "TotalKg", "FinalQty", "Price", "Discount", "DiscountAmt", "CostWith", "CostWithout", "VendorBatch", "NetCost"], function (i, k) {
				d[k] = $("#itemSpec_" + k).val();
			});
			return d;
		}

		function specLoad(d) {
			specItem = { id: d.id, itm_id: d.itm_id, cess: d.cess, kind: d.kind, defUomId: d.defUomId, defUomName: d.defUomName };
			specShowDefUom(d.defUomName);
			specShowItemInfo();
			$("#itemSpec_Code").text(d.code);
			$("#itemSpec_Name").text(d.name);
			$("#itemSpec_Hsn").text(d.hsn);
			$("#itemSpec_TaxPerc").text(d.taxPerc);
			fillItemSpecUom();
			$("#itemSpec_Uom").val(d.uom);
			$.each(["Qty", "Length", "Width", "TotalKg", "FinalQty", "Price", "Discount", "DiscountAmt", "CostWith", "CostWithout", "VendorBatch", "NetCost"], function (i, k) {
				$("#itemSpec_" + k).val(d[k]);
			});
			specRecalcFinal();
			itemSpecCalc();
			specFetchSpecWidth(d.id);
		}

		function specUomName(id) {
			var name = "";
			if (id === undefined || id === null || id === "" || String(id) === "-1") return name;
			$.each(uomData, function (i, u) { if (String(u.tum_id) === String(id)) { name = u.tum_name; return false; } });
			return name;
		}

		// UOM values (quantity, length, width, kg) keep 3 decimals; amounts keep 2.
		var specUomFields = ["Qty", "Length", "Width", "TotalKg", "FinalQty"];
		var specAmountFields = ["Price", "Discount", "DiscountAmt", "CostWith", "CostWithout", "NetCost"];
		function specRoundTo(v, dp) {
			var x = parseFloat(v);
			if (isNaN(x)) return v;
			var f = Math.pow(10, dp);
			return Math.round((x + Number.EPSILON) * f) / f;
		}
		function specNormalize(d) {
			$.each(specUomFields, function (i, k) { d[k] = specRoundTo(d[k], 3); });
			$.each(specAmountFields, function (i, k) { d[k] = specRoundTo(d[k], 2); });
			return d;
		}

		function specBuildRow(d, uid) {
			specNormalize(d);
			var qty = parseFloat(d.FinalQty) || parseFloat(d.Qty) || 0;
			var price = parseFloat(d.Price) || 0;
			var disc = parseFloat(d.Discount) || 0;
			var rate = parseFloat(d.taxPerc);
			if (isNaN(rate) || tax_type == 0) rate = 0;
			var cess = d.cess || 0;
			var real = price;
			if (isInclusive == 1) {
				real = cess > 0 ? (10000 * price) / (10000 + 100 * rate + rate * cess) : price / (rate / 100 + 1);
			}
			var amount = real * qty;
			var discAmt = amount * disc / 100;
			var taxable = amount - discAmt;
			var tax = tax_type == 0 ? 0 : calculateTaxAmt(taxable, rate, cess);
			var net = taxable + parseFloat(tax);
            var h = "<tr class='classtest' data-uid='" + uid + "'>";
            h += "<td>" + d.code + "</td>";
            h += "<td>" + d.name + "</td>";
            h += "<td>" + (parseFloat(d.Qty) ? parseFloat(d.Qty).toFixed(3) : "") + "</td>";
            h += "<td>" + specUomName(d.uom) + "</td>";
            h += "<td data-value='" + qty + "' data-taxrate='" + rate + "' data-cessrate='" + cess + "'>" + qty.toFixed(3) + "</td>";
            h += "<td>" + (d.defUomName || "") + "</td>";
            h += "<td data-value='" + price + "'>" + price.toFixed(2) + "</td>";
            h += "<td>" + amount.toFixed(2) + "</td>";
            h += "<td data-value='" + disc + "'>" + disc.toFixed(2) + "</td>";
            h += "<td>" + discAmt.toFixed(2) + "</td>";
            h += "<td>" + taxable.toFixed(2) + "</td>";
            h += "<td data-value='" + rate + "'>" + rate + "</td>";
            h += "<td data-value='" + parseFloat(tax).toFixed(2) + "'>" + parseFloat(tax).toFixed(2) + "</td>";
			h += "<td>" + net.toFixed(2) + "</td>";
			h += "<td style='display:none;'>" + d.id + "</td>";
			//h += "<td></td>";
			//h += "<td></td>";
            h += "<td style='white-space:nowrap;'><a class='btn btn-info btn-xs' title='Edit' onclick='EditRaw(this);'><li class='fa fa-pencil'></li></a> <a class='btn btn-danger btn-xs'><li class='fa fa-close' onclick='DeleteRaw(this);'></li></a></td>";
			h += "</tr>";
			return h;
		}

		function specSave() {
			if (!specItem) {
				alert("Please select an item first");
				return;
			}
			var d = specCollect();
			if (d.uom && d.uom != "-1") {
				var bad = UomConversion.validatePurchaseLine({
					uomId: d.uom, kind: d.kind, uomName: specUomName(d.uom), quantity: d.Qty,
					length: d.Length, width: d.Width, totalKg: d.TotalKg, finalQty: d.FinalQty
				});
				if (bad) {
					alert(bad.message || $.trim($("#itemSpec_FinalQtyErr").text()) || "Final quantity could not be calculated. Check the quantity, length and width");
					$("#itemSpec_" + bad.field).focus();
					return;
				}
			}
			if (!(parseFloat(d.FinalQty) > 0 || parseFloat(d.Qty) > 0)) {
				alert("Enter a quantity");
				$("#itemSpec_Qty").focus();
				return;
			}
			if (!(parseFloat(d.Price) >= 0) || d.Price === "") {
				alert("Enter a purchase price");
				$("#itemSpec_Price").focus();
				return;
			}
			if (specEditUid !== null) {
				var $old = $("#tblPurchaseItems tr[data-uid='" + specEditUid + "']");
				if ($old.length == 0) {
					alert("The row being edited no longer exists");
					specResetForm();
					return;
				}
				var $new = $(specBuildRow(d, specEditUid)).data("spec", d);
				$old.replaceWith($new);
				finalCalculation(1);
			} else {
				specRowSeq++;
				$('#TrSum').before($(specBuildRow(d, specRowSeq)).data("spec", d));
				finalCalculation(1);
			}
			specResetForm();
		}

		function EditRaw(ctrl) {
			var $tr = $(ctrl).closest("tr");
			var d = $tr.data("spec");
			if (!d) return;
			if (specEditUid !== null && specEditUid != $tr.attr("data-uid") && !confirm("Discard the pending edit and edit this row instead?")) {
				return;
			}
			specResetForm();
			specEditUid = $tr.attr("data-uid");
			$tr.addClass("spec-editing").css("background-color", "#fff3cd");
            var rowQty = $tr.find('td:eq(4)').attr('data-value') || $.trim($tr.find('td:eq(4)').text());
            var rowPrice = $tr.find('td:eq(6)').attr('data-value') || $.trim($tr.find('td:eq(6)').text());
            var rowDisc = $tr.find('td:eq(8)').attr('data-value') || $.trim($tr.find('td:eq(8)').text());
            var rowTaxPerc = $tr.find('td:eq(11)').attr('data-value') || $.trim($tr.find('td:eq(11)').text());
            var gridQty = parseFloat(rowQty);
            if (gridQty != (parseFloat(d.FinalQty) || parseFloat(d.Qty) || 0)) { d.Qty = rowQty; d.Length = ''; d.Width = ''; d.uom = '-1'; }
            d.Price = rowPrice; d.Discount = rowDisc; d.taxPerc = rowTaxPerc;
			specLoad(d);
			setSpecAction("Update");
		}

		$(document).on("click", "#btnSpecSave", specSave);
		$(document).on("click", "#btnSpecCancel", function () {
			if (specEditUid !== null || specItem) {
				if (!confirm("Clear the item specification form?")) return;
			}
			specResetForm();
		});

        // Item Specification section
        function itemSpecNum(sel) {
            var v = parseFloat($(sel).val());
            return isNaN(v) ? 0 : v;
        }

        function itemSpecPopulate(item) {
            item = item || {};
            $("#itemSpec_Code").text(item.itm_code || "");
            $("#itemSpec_Name").text((item.itm_name || "").replace(/\u00a0/g, " "));
            $("#itemSpec_Hsn").text(item.tp_tax_title || "");
            var rate = parseFloat(item.tp_tax_percentage);
            $("#itemSpec_TaxPerc").text(isNaN(rate) ? "" : rate);
            $("#itemSpec_SysBatch").text("");
            $("#itemSpec_Qty,#itemSpec_Length,#itemSpec_Width,#itemSpec_TotalKg,#itemSpec_FinalQty,#itemSpec_Discount,#itemSpec_CostWith,#itemSpec_CostWithout,#itemSpec_VendorBatch,#itemSpec_NetCost").val("");
            if (specItem) { specItem.specWidth = specWidthFromItem(item); specItem.widthRaw = specWidthRaw(item); }
            specShowItemInfo();
            if (specItem && specItem.specWidth) $("#itemSpec_Width").val(specItem.specWidth.text);
            var pp = parseFloat(item.itbs_purchase_price);
            $("#itemSpec_Price").val(isNaN(pp) ? "" : specRoundTo(pp, 2));
            specRecalcFinal();
            itemSpecCalc();
        }
        // Same rules as the items grid: discount in percent, optional inclusive tax, tax_type 0 = no tax.
        // Net Purchase Cost = (Net Amount + Cost With Invoice + Cost Without Invoice) / Quantity.
        function itemSpecCalc() {
            var qty = itemSpecNum("#itemSpec_FinalQty") || itemSpecNum("#itemSpec_Qty");
            var price = itemSpecNum("#itemSpec_Price");
            var disc = itemSpecNum("#itemSpec_Discount");
            var rate = parseFloat($("#itemSpec_TaxPerc").text());
            if (isNaN(rate) || tax_type == 0) rate = 0;
            var cess = (specItem && specItem.cess) || 0;
            var real = price;
            if (typeof isInclusive !== "undefined" && isInclusive == 1) {
                real = cess > 0 ? (10000 * price) / (10000 + 100 * rate + rate * cess) : price / (rate / 100 + 1);
            }
            var amount = real * qty;
            var discAmt = amount * disc / 100;
            // Cost With Invoice is billed on the invoice, so it is part of the Taxable Value
            var costWith = itemSpecNum("#itemSpec_CostWith"), costWithout = itemSpecNum("#itemSpec_CostWithout");
            var taxable = amount - discAmt + costWith;
            var tax = taxable * rate / 100;
            if (cess > 0) tax += tax * cess / 100;
            var net = taxable + tax;
            $("#itemSpec_DiscountAmt").val(discAmt.toFixed(2));
            $("#itemSpec_Taxable").val(taxable.toFixed(2));
            $("#itemSpec_TaxAmount").val(tax.toFixed(2));
            $("#itemSpec_Net").val(net.toFixed(2));
            // Net Purchase Cost = (Taxable Value + Cost With Invoice + Cost Without Invoice + Round Off) / Final Quantity, rounded up to 2 decimals (tax excluded; no line-level round off)
            $("#itemSpec_NetCost").val(qty > 0 ? (Math.ceil((taxable + costWithout) / qty * 100 - 1e-9) / 100).toFixed(2) : "");
        }
        $(document).on("input", ".itemspec-decimal, .itemspec-amount", function () {
            var dp = $(this).hasClass("itemspec-amount") ? 2 : 3;
            var v = this.value.replace(/[^0-9.]/g, "");
            var p = v.indexOf(".");
            if (p >= 0) v = v.substring(0, p + 1) + v.substring(p + 1).replace(/\./g, "").substring(0, dp);
            this.value = v;
        });
        $(document).on("input", ".itemspec-calc", itemSpecCalc);
        $(document).on("input", "#itemSpec_Qty,#itemSpec_Length,#itemSpec_Width,#itemSpec_TotalKg", function () { specRecalcFinal(); itemSpecCalc(); });
        $(document).on("change", "#itemSpec_Uom", function () { specApplySpecWidth(); specRecalcFinal(); itemSpecCalc(); });
        $(document).on("change", "#warehousediv", function () { $(this).attr("title", $.trim($(this).find("option:selected").text())); });
        // Default purchase date follows the selected warehouse's branch time zone (not the browser clock); a date the user picked is left alone.
        var autoPurchaseDate = null;
        $(document).on("change", "#warehousediv", function () {
            var branchId = $(this).val();
            if (!branchId || branchId == "0") return;
            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/getBranchDate",
                data: JSON.stringify({ branchId: branchId }),
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    var d = msg.d;
                    if (!d) return;
                    var cur = $("#txtpurchaseDate").val();
                    if (cur === autoPurchaseDate || cur === cur_dat) {
                        $("#txtpurchaseDate").val(d);
                        autoPurchaseDate = d;
                    }
                }
            });
        });

        function AddNewRaw(html) {
            $('#TrSum').before(html);
            finalCalculation(1);
        }


        //changing each value in table
        function modifyValues(thisRowId, valueType) {
            //start check number only
            $('.number-only').keyup(function (e) {
                if (this.value != '-')
                    while (isNaN(this.value))
                        this.value = this.value.split('').reverse().join('').replace(/[\D]/i, '')
                                               .split('').reverse().join('');
            })
             .on("cut copy paste", function (e) {
                 e.preventDefault();
             });
            //end check number only
            if (thisRowId != "1") {
                var rowId = $(thisRowId).closest('td').parent()[0].sectionRowIndex;
            }
            else {
                var rowId = thisRowId;
            }

            var unit_price = $.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(3)').find('input').val());//price
            var item_qty = $.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(2)').find('input').val());//qty
            var purchase_amount = $.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(4)').text());//amount
            var discnt_percent = $.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val());//dis %
            var discnt_amount = $.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(6)').text());//dis amount
            var tax_rate = $.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(8)').find('input').val());//tax amt
            var tax_amt = $.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(9)').find('input').val());//tax amt
            var net_amount = $.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(10)').text());//net amount
            var regexqty = new RegExp(/^\+?[0-9(),]+$/);
            if (item_qty.match(regexqty)) {

            }
            else {
                var newVal1 = item_qty.toString();
                var newVal = newVal1.substr(0, newVal1.length - 1);
                $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(4)').find('input').val(newVal);
            }


            if (discnt_percent == "") {
                discnt_percent = 0.00;
            }
            else {
                discnt_percent = (parseFloat($.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val()))).toFixed(2);
            }
            if (discnt_amount == "") {
                discnt_amount = 0.00;
            }
            else {
                discnt_amount = (parseFloat($.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(6)').text()))).toFixed(2);
            }
            if (tax_amt == "") {
                tax_amt = 0.00;
            }
            else {
                tax_amt = (parseFloat($.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(9)').find('input').val()))).toFixed(2);
                
            }
            if (tax_rate == "") {
                tax_rate = 0.00;
            }
            else {
                tax_rate = (parseFloat($.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(10)').find('input').val()))).toFixed(2);
            }
            if (net_amount == "") {
                net_amount = 0.00;
            }
            else {
                net_amount = (parseFloat($.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(10)').text()))).toFixed(2);
            }
            if (purchase_amount == "") {
                purchase_amount = 0.00;
            }
            else {
                purchase_amount = (parseFloat($.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(4)').text()))).toFixed(2);
            }

            purchase_amount = unit_price * item_qty;
            var realprice = 0;
            var discount = 0;
            if (valueType == "ItemPrice") {
                saleprice = parseFloat($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(3)').find('input').val());
                if (isNaN(saleprice) == true) {
                    //   alert("Check Sales Price..!");
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(3)').find('input').val("");
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(4)').text(0);
                   // $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(6)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(10)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(7)').text(0);
                //    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(8)').find('input').val(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(9)').find('input').val(0);
                    $("#txtTotalDiscountRate").text("0");
                    $("#txtTotalDiscountAmount").text("0");
                    $(thisRowId).addClass("err");
                    // return false;
                } else {
                    $(thisRowId).removeClass("err");
                    calculateValues(thisRowId);

                }
            } else if (valueType == "ItemQty") {
                if (item_qty == "" || item_qty == "0") {
                    $(thisRowId).addClass("err");
                    $("#divsaveorder").css('pointer-events', 'none');
                    $("#divprintorder").css('pointer-events', 'none');
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(7)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(10)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(9)').find('input').val(0);
                   // return;
                }
                item_qty = parseFloat($.trim($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(2)').find('input').val()));

                if (isNaN(item_qty) == true) {
                    // alert("Check Quantity..!");
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(2)').find('input').val("0");
                   // return false;
                }
                else {
                    $(thisRowId).removeClass("err");
                    calculateValues(thisRowId);
                }
               
            } else if (valueType == "DiscountPercent") {
                discount = parseFloat($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val());
                if (discnt_percent == "") {
                    $(thisRowId).addClass("err");
                    $("#divsaveorder").css('pointer-events', 'none');
                    $("#divprintorder").css('pointer-events', 'none');
                   
                    return;
                }
                if (discnt_percent > 100) {
                    // alert("Check Discount Percentage..!");
                    var newVal1 = discnt_percent.toString();
                    var newVal = newVal1.substr(0, newVal1.length - 1);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val(newVal);
                    $(thisRowId).addClass("err");

                }
                else if (isNaN(discnt_percent) == true) {
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val("0");
                    return false;
                } else if (discnt_percent == "") {
                    return true;
                }
                else {
                    $(thisRowId).removeClass("err");
                    calculateValues(thisRowId);

                }
            } else if (valueType == "ItemTax") {
                //   alert(discnt_amount);

                taxAmt = parseFloat($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(9)').find('input').val());
                if (isNaN(taxAmt) == true) {
                    //   alert("Check Sales Price..!");
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(3)').find('input').val("");
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(4)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(6)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(10)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(7)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(8)').find('input').val(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(9)').find('input').val(0);
                    $("#txtTotalDiscountRate").text("0");
                    $("#txtTotalDiscountAmount").text("0");
                    $(thisRowId).addClass("err");
                    // return false;
                } else {
                    $(thisRowId).removeClass("err");
                    calculateValues(thisRowId);

                }
            }
            else if (valueType == "ItemTaxPerc") {
                //   alert(discnt_amount);

                taxAmtperc = parseFloat($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(8)').find('input').val());
                if (isNaN(taxAmtperc) == true) {
                    //   alert("Check Sales Price..!");
                  //  $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(3)').find('input').val("");
                   // $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(4)').text(0);
                  //  $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val(0);
                   // $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(6)').text(0);
               //     $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(10)').text(0);
                   // $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(7)').text(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(8)').find('input').val(0);
                    $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(9)').find('input').val(0);
                  //  $("#txtTotalDiscountRate").text("0");
                   // $("#txtTotalDiscountAmount").text("0");
                  //  $(thisRowId).addClass("err");
                    // return false;
                } else {
                    $(thisRowId).removeClass("err");
                    calculateValues(thisRowId);

                }
            }
            finalCalculation();
            //finalCalculation(2);

           // paymentMethod();
        }

        function calculateValues(ctrl) {
            var parentRow = $(ctrl).closest('td').parent()[0];
            var rowId = parentRow.sectionRowIndex;
            var cessRate = parseFloat($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(2)').find('input').attr('data-cessRate'));
            var tax_rate = parseFloat( $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(8)').find('input').val());
            var saleprice = parseFloat($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(3)').find('input').val());
            var item_qty = $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(2)').find('input').val();
            var discount = parseFloat($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val());
            if (isInclusive == 1) { // tax is included with the price

                if (parseFloat(cessRate) > 0) {

                    var denominator = 10000 * saleprice;
                    var base = 10000 + (100 * tax_rate) + (tax_rate * cessRate);
                    realtotal = denominator / base;
                }
                else {
                    var constant = (tax_rate / 100) + 1; // equation for the dividing constant
                    realtotal = saleprice / constant;
                }
            }
            else {
                realtotal = saleprice;
            }

            service_cost = parseFloat(realtotal * item_qty);
            discount_amt = ((service_cost * discount) / 100);
            net_amount = (service_cost - ((service_cost * discount) / 100));
            tax_amount = calculateTaxAmt(net_amount, tax_rate, parseFloat($('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(2)').find('input').attr('data-cessRate')));
            Total_net_amount = parseFloat(parseFloat(net_amount) + parseFloat(tax_amount));
            $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(4)').text(service_cost.toFixed(2));
           // $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(5)').find('input').val(discount);
            $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(6)').text(discount_amt.toFixed(2));
            $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(7)').text(net_amount.toFixed(2));
            $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(8)').find('input').val(tax_rate);
            $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(9)').find('input').val(tax_amount);
            $('#tblPurchaseItems tr:eq(' + rowId + ') td:eq(10)').text(Total_net_amount.toFixed(2));

        }

        //start function for calculate taxAmount
        function calculateTaxAmt(realprice, tax_rate, cessRate) {
            if (tax_rate == 0) {
                return 0;
            }
            else {

                tax_amount = ((realprice * tax_rate) / 100);
                if (cessRate > 0) {

                    cessAmount = ((tax_amount * cessRate) / 100);
                    tax_amount = parseFloat(parseFloat(tax_amount) + parseFloat(cessAmount)).toFixed(2);
                }
                else {

                    tax_amount = tax_amount;
                }
                return tax_amount.toFixed(2);
            }
        }
        //end function for calculate taxAmount
        //calculations for total
        function finalCalculation(actionType) {
            // actionType=1 for initial case of adding items and actionType=2 is for after changing values
            var rowCount = $('#tblPurchaseItems tr').length;
            if (rowCount == 3) {
                //alert(rowCount);
                $("#txtposTotalCost").text("0");
                $("#txtTotalTaxexcludedAmt").text("0");
                
                $("#txtTotalDiscountRate").text("0");
                $("#txtTotalDiscountAmount").text("0");
                $("#txtTotalNetAmount").text("0");
                $("#txtPosPaidAmount").val("0");
                $("#txtPosBalanceAmount").val("0");

                $("#cbCashPayment").prop("disabled", true);
                $("#cbCashPayment").attr("checked", false);
                $("#cbCardPayment").prop("disabled", true);
                $("#cbCardPayment").attr("checked", false);
                $("#cbChequePayment").prop("disabled", true);
                $("#cbChequePayment").attr("checked", false);
                $('#txtCashAmount').val('0');
                $('#txtCashAmount').prop("disabled", true);
                $('#txtCardAmount').val('0');
                $('#txtCardAmount').prop("disabled", true);
                $('#txtCardNo').val('');
                $('#txtCardNo').prop("disabled", true);
                $('#txtCardType').val('');
                $('#txtCardType').prop("disabled", true);
                $('#txtCardBank').val('');
                $('#txtCardBank').prop("disabled", true);
                $('#txtChequeAmount').val('0');
                $('#txtChequeAmount').prop("disabled", true);
                $('#txtChequeNo').val('');
                $('#txtChequeNo').prop("disabled", true);
                $('#txtChequeDate').val('');
                $('#txtChequeDate').prop("disabled", true);
                $('#txtBankName').val('');
                $('#txtBankName').prop("disabled", true);

                return false;
            }
            var unit_price = 0.00; //unit price Column:2
            var item_qty = 1; //quantity Column:2
            var purchase_amount = 0.00; //Service Cost Column:2
            var discnt_percent = 0.00; //Discount Percentage Column:3
            var discnt_amount = 0.00; //Discount Amount Column:4
            var tax_exclude_amt=0.00;
            var net_amount = 0.00; //Net Amount Column:5

            var total_service_cost = 0.00; // Total Service Cost 
            var total_discnt_percent = 0.00; //Total Discount Percentage 
            var total_discnt_amount = 0.00; //Total Discount Amount 
            var total_net_amount = 0.00; //Total Net Amount 
            var total_tax_amt = 0;
            var grand_tax_amt = 0;
            var grand_total = 0.00;
            var grand_distcnt_perc = 0.00;
            // alert(grand_distcnt_perc);
            var grand_distcnt_amount = 0.00;
            var grand_netamount = 0.00;
            var total_tax_exclude_amt = 0.00;
            var grand_tax_exclude_amt = 0.00;
            var start_row = rowCount - 3; //For Identify Start RowId

            var cellOf = function (r, c) { return $('#tblPurchaseItems tr:eq(' + r + ') td:eq(' + c + ')'); };
            var cellVal = function (r, c) { var $c = cellOf(r, c); return $.trim($c.attr('data-value') || $c.text()); };
            var cellNum = function (r, c) { var v = cellVal(r, c); return v == "" ? 0.00 : parseFloat(v); };
            for (var i = 1; i <= start_row; i++) {

                unit_price = cellVal(i, 6);
                item_qty = parseInt(cellVal(i, 4));
                purchase_amount = cellNum(i, 7);
                discnt_percent = cellNum(i, 8);
                discnt_amount = cellNum(i, 9);
                tax_exclude_amt = cellNum(i, 10);
                tax_amount = cellNum(i, 12);
                net_amount = cellNum(i, 13);

                purchase_amount = unit_price * item_qty;
                total_service_cost += +purchase_amount;
                total_discnt_percent += +discnt_percent;
              //  alert(total_discnt_percent);
                total_discnt_amount += +discnt_amount;
                total_tax_exclude_amt+=tax_exclude_amt;
                total_net_amount += +net_amount;
                total_tax_amt += +tax_amount;
            }

            grand_total += total_service_cost;
            // alert(total_net_amount);//Have to Add Tax Finally with grand total
            grand_distcnt_perc += (((total_service_cost -total_tax_exclude_amt) * 100) / total_service_cost);
             // alert(grand_distcnt_perc);
            if (!isFinite(grand_distcnt_perc)) {
                grand_distcnt_perc = 0;
                //  alert(grand_distcnt_perc);
            }
            //    alert(grand_distcnt_perc);
            grand_distcnt_amount += total_discnt_amount;
            grand_tax_exclude_amt += total_tax_exclude_amt;
            grand_tax_amt += total_tax_amt;
            grand_netamount += total_net_amount;

            var total_rowid = rowCount - 2;                                                                 //For Identify Total Rowid
            var grand_total_rowid = rowCount - 1;                                                           //For Identify Grand Total Rowid

            $('#tblPurchaseItems tr:eq(' + total_rowid + ') td:eq(7)').text(grand_total.toFixed(2));

            $('#tblPurchaseItems tr:eq(' + total_rowid + ') td:eq(8)').text(grand_distcnt_perc.toFixed(2));    //Total Discount Percentage
            $('#tblPurchaseItems tr:eq(' + total_rowid + ') td:eq(9)').text(grand_distcnt_amount.toFixed(2));
            $('#tblPurchaseItems tr:eq(' + total_rowid + ') td:eq(10)').text(grand_tax_exclude_amt.toFixed(2));//Total Discount Amount
            $('#tblPurchaseItems tr:eq(' + total_rowid + ') td:eq(12)').text(grand_tax_amt.toFixed(2));//total tax amt
            $('#tblPurchaseItems tr:eq(' + total_rowid + ') td:eq(13)').text(grand_netamount.toFixed(2));       //Total Net Amount

            var grand_with_roundoff = grand_netamount + roundOffAmount() + carryForwardAmount();
            $("#txtTotalGrossamount").text(grand_with_roundoff.toFixed(2)); //Grand Total Amount
            $("#txtPosPaidAmount").val(0.00);                       //Paid Amount
            $("#txtPosBalanceAmount").val(grand_with_roundoff.toFixed(2)); //Balance Amount
            paymentMethod();
        }

        // Manual round off (may be negative); added to the grand total
        function roundOffAmount() {
            var v = parseFloat($("#txtRoundOff").val());
            return isFinite(v) ? v : 0;
        }

        // Carry forward amount (may be negative); added to the grand total
        function carryForwardAmount() {
            var v = parseFloat($("#txtCarryForwardAmt").val());
            return isFinite(v) ? v : 0;
        }

        //for disabling and enabling payment method textboxes
        function paymentMethod() {
            var tblrowCount = $('#tblPurchaseItems tr').length;
            if ($("#txtTotalGrossamount").text() == "0.00" && tblrowCount <= 3) {
                $("#cbCashPayment").prop("disabled", true);
                $("#cbCashPayment").attr("checked", false);
                $("#cbCardPayment").prop("disabled", true);
                $("#cbCardPayment").attr("checked", false);
                $("#cbChequePayment").attr("disabled", true);
                $("#cbChequePayment").attr("checked", false);
                $("#txtCashAmount").val('');
                $("#txtCardAmount").val('');
                $("#txtCardNo").val('');
                $("#txtCardType").val('');
                $("#txtCardBank").val('');
                $("#txtChequeAmount").val('');
                $("#txtChequeNo").val('');
                $("#txtChequeDate").val('');
                $("#txtBankName").val('');
            }
            else {
                $("#cbCashPayment").prop("disabled", false);
                $("#cbCardPayment").prop("disabled", false);
                $("#cbChequePayment").prop("disabled", false);
            }

            if ($("#cbCashPayment").is(':checked')) {
                $("#txtCashAmount").attr("disabled", false);
                if (isNaN($('#txtCashAmount').val())) {
                    alert("Enter a valid Cash Amount");
                    $('#txtCashAmount').val(0);
                }
            }
            else {
                $("#txtCashAmount").attr("disabled", true);
                $("#txtCashAmount").val('');
            }
            if ($("#cbCardPayment").is(':checked')) {
                $("#txtCardAmount").attr("disabled", false);
                $("#txtCardNo").attr("disabled", false);
                $("#txtCardType").attr("disabled", false);
                $("#txtCardBank").attr("disabled", false);
                if (isNaN($('#txtCardAmount').val())) {
                    alert("Enter a valid Card Amount");
                    $('#txtCardAmount').val(0);
                }
            }
            else {
                $("#txtCardAmount").attr("disabled", true);
                $("#txtCardNo").attr("disabled", true);
                $("#txtCardType").attr("disabled", true);
                $("#txtCardBank").attr("disabled", true);
                $("#txtCardAmount").val('');
                $("#txtCardNo").val('');
                $("#txtCardType").val('');
                $("#txtCardBank").val('');
            }
            if ($("#cbChequePayment").is(':checked')) {
                $("#txtChequeAmount").attr("disabled", false);
                $("#txtChequeNo").attr("disabled", false);
                $("#txtChequeDate").attr("disabled", false);
                $("#txtBankName").attr("disabled", false);
                if (isNaN($('#txtChequeAmount').val())) {
                    alert("Enter a valid Cheque Amount");
                    $('#txtChequeAmount').val(0);
                }
            }
            else {
                $("#txtChequeAmount").attr("disabled", true);
                $("#txtChequeNo").attr("disabled", true);
                $("#txtChequeDate").attr("disabled", true);
                $("#txtBankName").attr("disabled", true);
                $("#txtChequeAmount").val('');
                $("#txtChequeNo").val('');
                $("#txtChequeDate").val('');
                $("#txtBankName").val('');
            }

            if ($(document).find(".err").length > 0) {
                console.log($(document).find(".err").length);
                $("#divsaveorder").css('pointer-events', 'none');
                $("#divprintorder").css('pointer-events', 'none');
            }
            else {
                $("#divsaveorder").css('pointer-events', 'auto');
                $("#divprintorder").css('pointer-events', 'auto');
            }
            calculteFromPayMethod();
        }

        // calculating total and balance from payment method values
        function calculteFromPayMethod() {
            var cashAmount = $("#txtCashAmount").val();
            //alert(cashAmount);
            if (cashAmount == "") {
                cashAmount = 0;
            }
            var cardAmount = $("#txtCardAmount").val();
            if (cardAmount == "") {
                cardAmount = 0;
            }
            var chequeAmount = $("#txtChequeAmount").val();
            if (chequeAmount == "") {
                chequeAmount = 0;
            }
            var cashTotal = parseFloat(cashAmount) + parseFloat(cardAmount) + parseFloat(chequeAmount);

            //alert(cashTotal);
            $('#txtPosPaidAmount').val(cashTotal.toFixed(2));
            var balance = parseFloat($('#txtTotalGrossamount').text()) - parseFloat($('#txtPosPaidAmount').val());
            //alert(balance);
            //  $('#tblPurchaseItems tr:eq(' + row + ') td:eq(9)').text(total.toFixed(2));
            if (balance <= 0) {
                $("#txtOutstandingBillDate").prop("disabled", true);
                $("#txtOutstandingBillDate").val('');
            }
            else {
                $("#txtOutstandingBillDate").prop("disabled", false);
            }

            $("#txtPosBalanceAmount").val(balance.toFixed(2));
        }

        function DeleteRaw(ctrl) {

            $(ctrl).closest('tr').remove();
            var rowCount = parseInt($('#tblPurchaseItems tr').length);
            if (rowCount <= 4) {
                //  $("#TrSum").text('');
                $("#txtposTotalCost").text(0.0);
                $("#txtTotalTaxexcludedAmt").text(0.0);
                $("#txtTotalDiscountRate").text(0.0);
                $("#txtTotalDiscountAmount").text(0.0);
                $("#txtTotalNetAmount").text(0.0);
                $("#txtTotalGrossamount").text(0.0);
                $("#txtPosPaidAmount").val(0.0);
                $("#txtPosBalanceAmount").val(0.0);
                $("#txtTotalTaxamt").text(0.0);
         
            }
            // calculteTable();
            finalCalculation(2);
        }

        function addNewSupplier() {
            window.open('../web_purchase/vendors.aspx', '_blank');
        }

        //function for disable payment
        function disablepayment() {
            $("#cbCashPayment").prop("disabled", true);
            $("#cbCashPayment").attr("checked", false);
            $("#walletPayment").prop("disabled", true);
            $("#walletPayment").attr("checked", false);
            $("#cbCardPayment").prop("disabled", true);
            $("#cbCardPayment").attr("checked", false);
            $("#cbChequePayment").prop("disabled", true);
            $("#cbChequePayment").attr("checked", false);
            $('#txtCashAmount').val('0');
            $('#txtCashAmount').prop("disabled", true);
            $('#walletPayment').prop("disabled", true);
            $("#textwalletamt").val('0');
            $('#txtCardAmount').val('0');
            $('#txtCardAmount').prop("disabled", true);
            $('#txtCardNo').val('');
            $('#txtCardNo').prop("disabled", true);
            $('#txtCardType').val('');
            $('#txtCardType').prop("disabled", true);
            $('#txtCardBank').val('');
            $('#txtCardBank').prop("disabled", true);
            $('#txtChequeAmount').val('0');
            $('#txtChequeAmount').prop("disabled", true);
            $('#txtChequeNo').val('');
            $('#txtChequeNo').prop("disabled", true);
            $('#txtChequeDate').val('');
            $('#txtChequeDate').prop("disabled", true);
            $('#txtBankName').val('');
            $('#txtBankName').prop("disabled", true);
        }

        function addNewItem() {
            window.open('../web_inventory/itemmaster.aspx', '_blank');
        }

        function gotoVendor() {
            window.open('../web_purchase/managevendor.aspx?vendorId=' + vendorid, '_blank');
        }
        //popupclose
        function popupclose(divid) {
            $("#" + divid).modal('hide');
        }

        //Start:TO Replace single quotes with double quotes
        function sqlInjection() {
            $('input, select, textarea').each(
                function (index) {
                    var input = $(this);
                    var type = this.type ? this.type : this.nodeName.toLowerCase();
                    //alert(type);
                    if (type == "text" || type == "textarea") {
                        //var mytest=input.val().replace("'",'"');
                        //alert('Type: ' + type + 'Name: ' + input.attr('id') + 'Value: ' + input.val().replace("'",'"'));

                        //$("#"+input.attr('id')).val(input.val().replace("'",'"'));
                        $("#" + input.attr('id')).val(input.val().replace(/'/g, '"'));
                    }
                    else {
                    }
                }
            );
        }
        //Stop:TO Replace single quotes with double quotes

        function saveAndPrintPurchase(take_print) {

            sqlInjection();
            var filters = {};
            filters.TimeZone = $.cookie("invntryTimeZone");

            filters.userid = $.cookie("invntrystaffId");
            filters.vendorId = $("#txtvendorId").text();
          //  alert(filters.vendorId);
            filters.warehouse = $("#warehousediv").val();
            if (filters.warehouse == "0") {
                alert("Choose a warehouse");
                return false;
            }
            if (filters.vendorId == "0" || filters.vendorId=="") {
                alert("Choose a vendor");
                return false;
            }
            filters.invoiceno = $("#txtinvoiceId").val();
            if ($("#txtinvoiceId").val() == "") {
                alert("Enter an invoice number");
                $("#txtinvoiceId").focus();
                return false;
            }
            filters.note = $("#txtSpecialNote").val();
            filters.TotalAmount = $("#txtposTotalCost").text();
            filters.TotalDiscountRate = $("#txtTotalDiscountRate").text();
            filters.TotalDiscountAmount = $("#txtTotalDiscountAmount").text();
            filters.TotalDiscountAmount = $("#txtTotalDiscountAmount").text();
            // alert("tax"+TaxAmount);
            filters.TotalNetAmount = $("#txtTotalGrossamount").text();
            filters.PaidAmount = $("#txtPosPaidAmount").val();
            filters.TotalBalanceAmount = $("#txtPosBalanceAmount").val();
            filters.purchasedate = $("#txtpurchaseDate").val();
            filters.totalTaxamt = $("#txtTotalTaxamt").text();
            var tblrowCount = $('#tblPurchaseItems tr').length;
            if (tblrowCount <= 3) {
                alert("Please Add Item");
                return;
            }


            filters.SpecialNote = $("#txtSpecialNote").val();
            filters.BankName = $("#txtBankName").val();
            filters.ChequeDate = $("#txtChequeDate").val();
            filters.ChequeNo = $("#txtChequeNo").val();
            filters.ChequeAmount = $("#txtChequeAmount").val();
            filters.CashAmount = $("#txtCashAmount").val();
            if (filters.CashAmount == '') {
                filters.CashAmount = 0;
            }
            if (filters.ChequeAmount == '') {
                filters.ChequeAmount = 0;
            }

            // save to pos
            filters.rowCount = $('#tblPurchaseItems tr').length;
            filters.rowCount = filters.rowCount - 3;
            //  alert(rowCount);
            if (filters.rowCount == 0) {
                alert("select an item");
                return;
            }

       
            //start changes on 18-apr-2017
            if ($("#cbCashPayment").is(':checked')) {
                if ($('#txtCashAmount').val() == "" || isNaN($('#txtCashAmount').val())) {
                    alert("Enter a valid Cash Amount");
                    return;
                }
                //paymentmode = "Cash";
            }

       
            if ($("#cbChequePayment").is(':checked')) {
                if ($('#txtChequeAmount').val() == "" || isNaN($('#txtChequeAmount').val())) {
                    alert("Enter a valid Cheque Amount");
                    return;
                }
                else if ($('#txtChequeNo').val() == "") {
                    alert("Enter Cheque No");
                    return;
                }
                else if ($('#txtChequeDate').val() == "") {
                    alert("Enter Cheque Date");
                    return;
                }
                else if ($('#txtBankName').val() == "") {
                    alert("Enter Bank Name");
                    return;
                }
                // paymentmode = "Cheque";
            }
            var creditamount = 0;
            var query = '';
            var itemstring = '';



            for (var row = 1; row <= filters.rowCount; row++) {
                itemstring += "{";
                for (var col = 0; col <= 12; col++) {
                    if (col == 0) {
                        itemstring += "'itemcode':'" + $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text() + "',";
                    }
                    if (col == 1) {
                        itemstring += "'itemname':'" + $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text() + "',";
                    }
                    if (col == 2) {
                        itemstring += "'pi_qty':'" + $.trim($("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").attr('data-value') || $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text()) + "',";
                    }
                    if (col == 3) {
                        itemstring += "'pi_price':'" + $.trim($("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").attr('data-value') || $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text()) + "',";
                    }
                    if (col == 4) {
                        itemstring += "'amount':'" + $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text() + "',";
                    }
                    if (col == 5) {
                        itemstring += "'pi_discount_rate':'" + $.trim($("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").attr('data-value') || $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text()) + "',";
                    }
                    if (col == 6) {
                        itemstring += "'disamount':'" + $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text() + "',";
                    }
                    if (col == 8) {
                        itemstring += "'pi_taxperc':'" + $.trim($("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").attr('data-value') || $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text()) + "',";
                    }
                    if (col == 10) {
                        itemstring += "'netamount':'" + $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text() + "',";
                    }
                    if (col == 11) {
                        itemstring += "'itbs_id':'" + $("#tblPurchaseItems tr:eq(" + row + ") td:eq(" + col + ")").text() + "',";
                    }
                }
                itemstring += "},";
            }

            var lastChar = itemstring.slice(-1);
            if (lastChar == ',') {
                itemstring = itemstring.slice(0, -1);
            }
            console.log(itemstring);
            itemstring = "[" + itemstring + "]";
            console.log(itemstring);
            console.log(creditamount);
            filters.walletAmt = creditamount;
            filters.branch_tax_method = tax_type;
            filters.branch_tax_inclusive = isInclusive;
            filters.excluded_amt = 0;
            bootbox.confirm("Do you want to continue?", function (result) {
                console.log(result)
                if (result) {
                    loading();
                    // alert("{'MemberId':'" + MemberId + "','MemberName':'" + MemberName + "','TotalCost':'" + TotalCost + "','TotalDiscountRate':'" + TotalDiscountRate + "','TotalDiscountAmount':'" + TotalDiscountAmount + "','Tax':'" + TaxAmount + "','billdate':'" + cur_dat + "','userid':'" + userid + "','TotalAmount':'" + TotalAmount + "','TotalCurrentAmount':'" + TotalCurrentAmount + "','TotalBalanceAmount':'" + TotalBalanceAmount + "','TotalPaidinFull':'" + TotalPaidinFull + "','paymentmode':'" + paymentmode + "','BankName':'" + BankName + "','ChequeAmount':'" + ChequeAmount + "','ChequeDate':'" + ChequeDate + "','ChequeNo':'" + ChequeNo + "','CardAmount':'" + CardAmount + "','CardNo':'" + CardNo + "','CardType':'" + CardType + "','CardBank':'" + CardBank + "','CashAmount':'" + CashAmount + "','CountryId':'" + CountryId + "','BranchId':'" + BranchId + "','SpecialNote':'" + SpecialNote + "','outstandingBillDate':'" + outstand_bl_dt + "','TimeZone':'" + TimeZone + "','tableString':'" + tableString + "','rowCount':" + rowCount + ",'PosCurrentPaidAmount':'" + PosCurrentPaidAmount + "','PosBalanceAmount':'" + PosBalanceAmount + "'}");
                    $.ajax({
                        type: "POST",
                        url: "purchaseentry.aspx/savePurchaseEntry",
                        data: "{'filters':" + JSON.stringify(filters) + ",'tableString':" + JSON.stringify(itemstring) + "}",
                        contentType: "application/json; charset=utf-8",
                        dataType: "json",
                        success: function (msg) {
                            Unloading();
                            if (msg.d == "N") {
                                alert("Error!.. Please Try Again...");
                                return;
                            } else if (msg.d == "Y") {
                                alert("Entry saved successfully");
                                window.location = 'listPurchaseEntries.aspx';
                            } else {
                                alert("Error!.. Please Try Again...");
                                return;
                            }
                        },
                        error: function (xhr, status) {
                            Unloading();
                            console.log(xhr);
                            console.log(status);
                            var msgObj = JSON.parse(xhr.responseJSON.d);
                            alert(msgObj.message);
                        }
                    });
                } else {
                    bootbox.hideAll()
                    // What to do here?
                }
            });

        }


        function savePurchaseEntry() {
            function num(v) {
                var n = parseFloat(v);
                return isNaN(n) ? null : n;
            }
            function txt(v) {
                v = $.trim(v);
                return v === "" ? null : v;
            }
            var filters = {};
            filters.pm_id = null;
            filters.pm_ref_no = null;
            filters.invoiceno = txt($("#txtinvoiceId").val());
            filters.vendorId = $("#txtvendorId").text();
            filters.userid = $.cookie("invntrystaffId");
            filters.purchasedate = $("#txtpurchaseDate").val();
            filters.note = txt($("#txtSpecialNote").val());
            filters.warehouse = $("#warehousediv").val();
            filters.pm_status = 1;
            filters.pm_cancelled_date = null;
            filters.branch_tax_method = String(tax_type);
            filters.branch_tax_inclusive = String(isInclusive);
            filters.pm_sessionid = null;

            var amountPattern = /^-?\d{0,8}(\.\d{0,2})?$/;
            var roundOffText = $.trim($("#txtRoundOff").val());
            var carryText = $.trim($("#txtCarryForwardAmt").val());
            if (!amountPattern.test(roundOffText)) {
                alert("Enter a valid Round Off (up to 2 decimal places)");
                $("#txtRoundOff").focus();
                return false;
            }
            if (!amountPattern.test(carryText)) {
                alert("Enter a valid Carry Forward Amount (up to 2 decimal places)");
                $("#txtCarryForwardAmt").focus();
                return false;
            }
            filters.roundoff = num(roundOffText) || 0;
            filters.carry_forward_amt = num(carryText) || 0;

            if (filters.warehouse == "0") {
                alert("Choose a warehouse");
                return false;
            }
            if (filters.vendorId == "0" || filters.vendorId == "") {
                alert("Choose a vendor");
                return false;
            }
            if (!filters.invoiceno) {
                alert("Enter an invoice number");
                $("#txtinvoiceId").focus();
                return false;
            }
            if ($("#cbCashPayment").is(':checked') && ($('#txtCashAmount').val() == "" || isNaN($('#txtCashAmount').val()))) {
                alert("Enter a valid Cash Amount");
                return false;
            }
            if ($("#cbChequePayment").is(':checked')) {
                if ($('#txtChequeAmount').val() == "" || isNaN($('#txtChequeAmount').val())) {
                    alert("Enter a valid Cheque Amount");
                    return false;
                } else if ($('#txtChequeNo').val() == "") {
                    alert("Enter Cheque No");
                    return false;
                } else if ($('#txtChequeDate').val() == "") {
                    alert("Enter Cheque Date");
                    return false;
                } else if ($('#txtBankName').val() == "") {
                    alert("Enter Bank Name");
                    return false;
                }
            }

            var cash = num($("#txtCashAmount").val()) || 0;
            var cheque = num($("#txtChequeAmount").val()) || 0;
            filters.payment = {
                paid_amount: cash + cheque,
                cash_amount: cash,
                cheque_amount: cheque,
                cheque_no: txt($("#txtChequeNo").val()),
                cheque_date: txt($("#txtChequeDate").val()),
                cheque_bank: txt($("#txtBankName").val())
            };

            var items = [];
            var missingItem = false;
            $("#tblPurchaseItems tr.classtest").each(function (i) {
                var $tr = $(this);
                var d = $tr.data("spec") || {};
                var cell = function (idx) {
                    return $tr.find("td:eq(" + idx + ")").attr("data-value") || $.trim($tr.find("td:eq(" + idx + ")").text());
                };
                var qty = num(cell(4));
                var cost = num(d.NetCost);
                var uom = num(d.uom);
              var defaultUom = num(d.defUomId);
                if (d.itm_id === undefined || d.itm_id === null) {
                    missingItem = true;
                }
                if (defaultUom === null || defaultUom < 0) {
                    defaultUom = (uom === null || uom < 0) ? null : uom;
                }
                items.push({
                    row_no: i + 1,
                    itm_id: num(d.itm_id),
                    itm_code: txt($tr.find("td:eq(0)").text()),
                    itm_name: txt($tr.find("td:eq(1)").text()),
                    pi_org_price: num(cell(6)),
                    pi_price: num(cell(6)),
                    pi_qty: qty,
                    pi_discount_rate: num(cell(8)),
                    pi_item_tax: num(cell(11)),
                    pi_item_cess: num(d.cess),
                    pi_carton_count: null,
                    pi_item_per_carton: null,
                    itbh_custbatchid: txt(d.VendorBatch),
                    tum_id: (uom === null || uom < 0) ? null : uom,
                    itbh_no_piece: num(d.Qty),
                    itbh_length: num(d.Length),
                    itbh_width: num(d.Width),
                    itbh_kg: num(d.TotalKg),
                    itbh_kgmeter: null,
                    itbh_sqmt: null,
                    itbh_status: 1,
                    itbh_cost: cost,
                    itbh_costwithinvoice: num(d.CostWith),
                    itbh_costwithoutinvoice: num(d.CostWithout),
                    itbh_costotal: (cost === null || qty === null) ? null : cost * qty,
                    itbh_createddate: null,
                    itbh_createduser: txt(filters.userid),
                 itsv_uom_purchase: defaultUom
                });
            });
            if (items.length == 0) {
                alert("Please Add Item");
                return false;
            }
            if (missingItem) {
                alert("Item id missing for one or more rows. Please re-add the items.");
                return false;
            }

            var request = {
                purchase_filters: filters,
                purchase_items: items,
                time_zone: $.cookie("invntryTimeZone")
            };

            bootbox.confirm("Do you want to continue?", function (result) {
                if (result) {
                    loading();
                    $.ajax({
                        type: "POST",
                        url: "purchaseentry.aspx/SavePurchaseEntryNew",
                        data: JSON.stringify({ request: request }),
                        contentType: "application/json; charset=utf-8",
                        dataType: "json",
                        success: function (msg) {
                            Unloading();
                            var res = JSON.parse(msg.d);
                            if (res.status) {
                                alert("Entry saved successfully");
                                window.location = 'listPurchaseEntries.aspx';
                            } else {
                                alert(res.message || "Error!.. Please Try Again...");
                            }
                        },
                        error: function (xhr, status) {
                            Unloading();
                            console.log(xhr);
                            console.log(status);
                            alert("Error!.. Please Try Again...");
                        }
                    });
                } else {
                    bootbox.hideAll();
                }
            });
        }

        //search Vendors: shows in popup
        function resetVendorlist() {
            for (var i = 1; i <= 2; i++) {
                $("#searchVendortext" + i).val('');
            }
            searchVendors(1);
        }

        function searchVendors(page) {
            if ($("#warehousediv").val() == 0) {
                alert("Select a warehouse");
                return;
            }
            var filters = {};

            if ($("#searchVendortext2").val() !== undefined && $("#searchVendortext2").val() != "") {
                filters.vendorname = $("#searchVendortext2").val();
            }

            //  alert(itemcode);
            if ($("#searchVendortext1").val() !== undefined && $("#searchVendortext1").val() != "") {
                filters.vendorid = $("#searchVendortext1").val();
            }

            var perpage = $("#txtvendorpageno").val();
            console.log(JSON.stringify(filters));
            //    alert("{ 'page': " + page + ", 'searchResult1': '" + searchResult + "', 'perpage': '" + perpage + "', 'customertype': '" + customertype + "' }");
            // alert(searchResult);
            loading();

            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/searchVendors",
                data: "{'page':" + page + ",'filters':" + JSON.stringify(filters) + ",'perpage':" + perpage + "}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    Unloading();
                    // alert(msg.d);
                    if (msg.d == "N") {
                        $("#lblvendorsTotalrecords").text(0);
                        $('#tableVendorlist tbody').html('<td colspan="6" style="background:#ebebeb; padding:5px;font-weight:bold;"><div style="width:100%;text-align:center"><div style="display:inline-block">Nothing Found...</div></div></td>');
                        $("#paginateVendordiv").html("");
                        $("#popupVendors").modal('show');
                        return;
                    }
                    else {
                        var obj = JSON.parse(msg.d);
                        //  console.log(obj);
                        $("#lblvendorsTotalrecords").text(obj.count);
                        var htm = "";
                        //   htm += "<tr class='overeffect' style='font-size:12px;'><td style='padding:5px; text-align:center; overflow:hidden; border-right:none;' colspan='7' class='nonheadtext'><div><span style='margin-left:0px;float:right;margin-top:4px;text-align:right;font-size:14px;color:#660000;'>Total Records: " + obj.count + "</span></div></td> </tr>";
                        $.each(obj.data, function (i, row) {
                            htm += "<tr ";
                            htm += " onclick=javascript:vendorData('" + row.vn_id + "'); style='cursor:pointer;'><td>" + getHighlightedValue(filters.vendorid, row.vn_id.toString()) + "</td><td>" + getHighlightedValue(filters.vendorname, row.vn_name.toString()) + "</td><td>" + row.vn_phone1 + "</td></tr>";

                        });
                        htm += '<tr>';
                        htm += '<td colspan="6">';
                        htm += '<div  id="paginateVendordiv" style="text-align: center;">';
                        htm += '</div>';
                        htm += '</td>';
                        htm += '</tr>';

                        //   alert(htm);
                        $('#tableVendorlist tbody').html(htm);
                        $("#popupVendors").modal('show');
                        $("#paginateVendordiv").html(paginate(obj.count, perpage, page, "searchVendors"));


                        return;
                    }


                },
                error: function (xhr, status) {
                    Unloading();
                    console.log(xhr);
                    console.log(status);
                    var msgObj = JSON.parse(xhr.responseJSON.d);
                    alert(msgObj.message);
                }
            });

        }

        function vendorData(id) {
            vendorid = id;
            popupclose("popupVendors");
            selectVendor();
        }

        function changevendor() {
            $("#vendorNames").val("");
            $("#divVendorDetails").hide();
            $("#btnAddvendor").show();
            $("#txtvendorId").text("");
            $("#divVendorField").show();
        }

        function showAddItemPopUp(itemId, Name) {
            alert("Please add the item " + Name + " on warehousemanagement page..after that you can select the item");
            return;
            // alert($('select[name="warehousediv"] option:selected').val());
        }

        //function for add branch stock details
        function addBranchStockdetail() {
            //  alert($("#hdnItem").val());
            var branch = $("#warehousediv").val();
            //var item = $("#txtItemAutoPopulate").val();
            var item = itm_id;
            var taxcode = $("#selTaxcode").val();
            if (taxcode == -1 || taxcode == "") {
                alert("choose item tax code");
                return;
            }
            var purchasePrice = $("#txtPurchasePrice").val();
            if (purchasePrice == "" || purchasePrice == 0) {
                alert("choose purchase price");
                return;
            }
            var pricegroup_one = $("#txtClasAprice").val();
            var pricegroup_two = $("#txtClasBprice").val();
            var pricegroup_three = $("#txtClasCprice").val();
            var itm_mrp = 0;
            if (isNaN(purchasePrice)) {
                alert("Purchase Price should be in number only");
                $("#txtPurchasePrice").focus();
                return;
            }
            if (isNaN($("#txtClasAprice").val())) {
                alert("Price should be in number only");
                $("#txtClasAprice").focus();
                return;
            }
          
            if (isNaN($("#txtClasBprice").val())) {
                alert("Price should be in number only");
                $("#txtClasBprice").focus();
                return;
            }
            if (isNaN($("#txtClasCprice").val())) {
                alert("Price should be in number only");
                $("#txtClasCprice").focus();
                return;
            }

            loading();
            $.ajax({
                type: "POST",
                url: "purchaseentry.aspx/addBranchStockDetails",
                data: "{'branch':'" + branch + "','item':'" + item + "','pricegroup_one':'" + pricegroup_one + "','pricegroup_two':'" + pricegroup_two + "','pricegroup_three':'" + pricegroup_three + "','taxcode':'" + taxcode + "','purchasePrice':'" + purchasePrice + "'}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {

                    Unloading();
                    // alert(msg.d);
                    if (msg.d == "E") {
                        alert("already exist");
                    }
                    if (msg.d == "Y") {
                        alert("Item Added Successfully");
                        popupclose('popupAddNewItem');
                        searchOrderitems(1);
                        return;
                    }


                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem");
                }
            });


        }

        function popupclose(divId) {
            $("#" + divId + "").modal('hide');
        }

    </script>

    <style>
        .modal {
            overflow: auto !important;
        }
    </style>
</head>
<body class="nav-md">
    <div class="container body">
        <div class="main_container">
            <div class="col-md-3 left_col">
                <div class="left_col scroll-view">
                    <div class="navbar nav_title" style="border: 0;">
                        <a href="../index.html" class="site_title"><i class="fa fa-file-text"></i><span>Invoice Me</span></a>
                    </div>

                    <div class="clearfix"></div>

                    <!-- menu profile quick info -->
                    <div class="profile clearfix">
                        <div class="profile_pic">
                            <img src="../images/img.jpg" alt="..." class="img-circle profile_img">
                        </div>
                        <div class="profile_info">
                            <span>Welcome,</span>
                            <h2>John Doe</h2>
                        </div>
                    </div>
                    <!-- /menu profile quick info -->

                    <br />

                    <!-- sidebar menu -->
                    <div id="sidebar-menu" class="main_menu_side hidden-print main_menu">
                    </div>
                    <!-- /sidebar menu -->

                    <!-- /menu footer buttons -->
                    <div class="sidebar-footer hidden-small">
                        <a data-toggle="tooltip" data-placement="top" title="Settings">
                            <span class="glyphicon glyphicon-cog" aria-hidden="true"></span>
                        </a>
                        <a data-toggle="tooltip" data-placement="top" title="FullScreen">
                            <span class="glyphicon glyphicon-fullscreen" aria-hidden="true"></span>
                        </a>
                        <a data-toggle="tooltip" data-placement="top" title="Lock">
                            <span class="glyphicon glyphicon-eye-close" aria-hidden="true"></span>
                        </a>
                        <a data-toggle="tooltip" data-placement="top" title="Logout" href="../login.html">
                            <span class="glyphicon glyphicon-off" aria-hidden="true"></span>
                        </a>
                    </div>
                    <!-- /menu footer buttons -->
                </div>
            </div>

            <!-- top navigation -->
            <div class="top_nav">
                <div class="nav_menu">
                    <nav>

                        <div class="navbar-header" style="width: 100%; display: flex; align-items: center">
                            <div class="nav toggle" style="padding: 5px;">
                                <a id="menu_toggle"><i class="fa fa-bars"></i></a>
                            </div>
                            <label style="font-weight: bold; font-size: 16px;">Purchase Entry</label>

                        </div>

                    </nav>
                </div>
            </div>
            <!-- /top navigation -->

            <!-- page content -->
            <div class="right_col" role="main">
                <div class="clearfix"></div>
                <div class="row">
                    <div class="col-md-12 col-sm-12 col-xs-12">
                        <div class="x_panel">
                            <div class="col-md-6 col-sm-12 col-xs-12 form-group">
                                <label>Warehouse</label>
                                <div id="showbranchdiv">
                                    <select id="warehousediv" class="form-control" style="width: 100%; text-overflow: ellipsis;" onchange="loadTaxes(-1);">
                                        <option value="0" selected="selected" taxtype="-1">--Warehouse--</option>
                                        <option value="1" taxtype="0">Five star</option>
                                        <option value="2" taxtype="0">YANA SOLA</option>

                                    </select>
                                </div>
                            </div>

                            <div class="col-md-3 col-sm-6 col-xs-6 form-group has-feedback">
                                <label>Date of Purchase</label>
                                <input class="form-control has-feedback-left ui-autocomplete-input" placeholder="" id="txtpurchaseDate" style="padding-right: 10px;" />
                                <span class="fa fa-calendar form-control-feedback left" aria-hidden="true"></span>

                                <%--   <span id="txtpurchaseDate" style="font-size: 16px; font-weight: bold">07-Aug-2017</span>--%>
                            </div>

                            <div class="col-md-3 col-sm-6 col-xs-12 form-group has-feedback">
                                <label>Invoice Number</label>
                                <input class="form-control ui-autocomplete-input" placeholder="Invoice Number" id="txtinvoiceId" style="padding-right: 20px;" />
                            </div>

                            <div class="col-md-3 col-sm-6 col-xs-12 form-group has-feedback">
                                <label>Tax Method</label>
                                <select class="form-control" style="text-indent: 25px;" id="selTaxType" onchange="javascript:checkBranch();">
                                    <%--<option value="-1">Select</option>
                                    <option value="0">NO TAX</option>
                                    <option value="1">VAT</option>--%>
                                    <option value="2" selected="selected">GST</option>
                                </select>
                                <span class="fa fa-file-text-o form-control-feedback left" aria-hidden="true"></span>
                            </div>

                            <div class="col-md-3 col-sm-6 col-xs-12 form-group has-feedback">
                                <label>Inclusive/Exclusive</label>
                                <select class="form-control" style="text-indent: 25px;" id="selInclusive" onchange="javascript:checkBranch();">
                                    <option value="-1">Select</option>
                                    <option value="0">Exclusive</option>
                                    <option value="1">Inclusive</option>
                                </select>
                                <span class="fa fa-file-text-o form-control-feedback left" aria-hidden="true"></span>
                            </div>
                        </div>
                    </div>
                </div>
                <div class="row">
                    <div class="col-md-6 col-sm-12 col-xs-12">
                        <div class="x_panel">
                            <div id="divVendorField">
                                <label style="margin-bottom: 5px;">Supplier</label>
                                <div class="input-group" style="display: flex; align-items: stretch; width: 100%;">
                                    <input type="text" class="form-control" style="flex: 1 1 auto; min-width: 0;" placeholder="Search Supplier" id="vendorNames" autocomplete="off" />
                                    <span class="input-group-btn" style="display: flex; width: auto;">
                                        <button type="button" class="btn" title="Search Suppliers" onclick="searchVendors(1)" style="background: #fff; border: 1px solid #ccc; color: #0e9cff; padding: 0 16px; margin-left: -1px; border-radius: 0 3px 3px 0;"><i class="fa fa-search" style="font-size: 15px;"></i></button>
                                    </span>
                                </div>
                            </div>
                            <div class="row invoice-info" id="divVendorDetails" style="display: none; font-size: 12px; font-weight: normal;">
                                <div class="col-sm-12 invoice-col">
                                    <div class="pull-left">
                                        <b style="font-size: 14px;">#<a id="txtvendorId" style="color: inherit; cursor: pointer;" onclick="gotoVendor()"></a></b>
                                        <label id="textName" style="font-size: 14px; padding-bottom: 5px;"></label>
                                    </div>
                                    <button type="button" class="btn btn-warning pull-right" style="font-size: 11px; padding: 4px; font-weight: bold; margin: 0;" onclick="changevendor()">Change Supplier</button>
                                    <div class="clearfix"></div>
                                </div>
                                <div class="col-sm-6 invoice-col">
                                    <b>Phone: </b><label id="txtPhone" style="font-weight: normal;"></label>
                                    <br />
                                    <b>Email: </b><label id="txtEmail" style="font-weight: normal;"></label>
                                </div>
                                <div class="col-sm-3 invoice-col">
                                    <b>GST:</b> <label id="txtVendorGst" style="font-weight: normal;"></label>
                                    <br />
                                    <b>PAN:</b> <label id="txtVendorPan" style="font-weight: normal;"></label>
                                </div>
                                <div class="col-sm-3 invoice-col">
                                    <b>A/C Balance:</b> <label id="txtVendorBalance" style="font-size: 14px; font-weight: bold; color: red;">0</label>
                                </div>
                                <div class="col-sm-12 invoice-col">
                                    <b>Address:</b> <label id="txtVendorAddress" style="font-weight: normal;"></label>
                                </div>
                            </div>
                            <div class="col-md-2 col-sm-6 col-xs-4 pull-right" style="padding-right: 0px;" id="btnAddvendor">
                                <div class="" style="font-size: 24px;" title="Add Supplier">

                                    <%--<label class="fa fa-user" style="color: #ff6a00; cursor: pointer;"></label>
                                    <label class="fa fa-plus-circle" style="font-size: 20px; cursor: pointer; position: relative; margin-left: -12px;"></label>--%>
                                </div>

                            </div>
                            <%-- start show popup for vendor --%>
                            <div class="container">


                                <div class="modal fade" id="popupVendors" role="dialog">
                                    <div class="modal-dialog modal-md" style="">

                                        <!-- Modal content-->
                                        <div class="modal-content">
                                            <div class="modal-header">
                                                <button type="button" class="close" onclick="javascript:popupclose('popupVendors');">&times;</button>
                                                <div class="col-md-3 col-sm-6 col-xs-6">
                                                    <h4 class="modal-title">Suppliers<span class="badge" style="color: #fff; margin-left: 5px; background: #d00101; padding-left: 5px; padding-right: 5px;" id="lblvendorsTotalrecords">0</span></h4>
                                                </div>

                                                <div class="col-md-6 col-sm-4 col-xs-12 pull-right">


                                                    <div class="col-md-8 col-sm-12 col-xs-12">
                                                        <div class="" onclick="javascript:searchVendors(1);">
                                                            <button type="button" class="btn btn-success mybtnstyl">
                                                                <li class="fa fa-search" style="margin-right: 5px;"></li>
                                                                Search
                                                            </button>
                                                        </div>
                                                        <div class="" onclick="javascript:resetVendorlist();">
                                                            <button class="btn btn-primary mybtnstyl" type="reset">
                                                                <li class="fa fa-refresh" style="margin-right: 5px;"></li>
                                                                Reset
                                                            </button>
                                                        </div>
                                                    </div>
                                                    <div class="col-md-2 col-sm-12 col-xs-3">
                                                        <select id="txtvendorpageno" onchange="javascript:searchVendors(1);" name="datatable-checkbox_length" aria-controls="datatable-checkbox" class=" input-sm">
                                                            <option value="50">50</option>
                                                            <option value="100">100</option>
                                                            <option value="250">250</option>
                                                            <option value="500">500</option>
                                                        </select>
                                                    </div>
                                                </div>
                                            </div>
                                            <div class="col-md-12 col-sm-12 col-xs-12" style="overflow-x: auto;">
                                                <div class="x_content">

                                                    <table id="tableVendorlist" class="table table-striped table-bordered" style="table-layout: auto;">
                                                        <thead>
                                                            <tr>
                                                                <th>Id</th>
                                                                <th>Name
                                                                    <div class="btn btn-success btn-xs pull-right" style="background-color: #d86612; border-color: #d86612;" onclick="javascript:addNewSupplier();"><span class="fa fa-plus-square" style="color: #fff; margin-right: 5px; font-size: 14px;"></span>New Supplier</div>
                                                                </th>
                                                                <th>Number</th>


                                                            </tr>


                                                            <tr>
                                                                <td>
                                                                    <input type="text" id="searchVendortext1" placeholder="search" /></td>
                                                                <td>
                                                                    <input type="text" id="searchVendortext2" placeholder="search" /></td>

                                                                <td></td>
                                                            </tr>
                                                        </thead>
                                                        <tbody>
                                                        </tbody>
                                                    </table>
                                                </div>
                                            </div>
                                            <div class="clearfix"></div>
                                        </div>

                                    </div>
                                </div>

                            </div>
                            <%-- end show popup for vendor --%>
                        </div>
                    </div>
                    <div class="col-md-6 col-sm-12 col-xs-12">
                        <div class="x_panel">
                            <label style="margin-bottom: 5px;">Search Item</label>
                            <div class="input-group" style="display: flex; align-items: stretch; width: 100%;">
                                <input type="text" class="form-control" style="flex: 1 1 auto; min-width: 0;" placeholder="Search Item" id="itemNames" autocomplete="off" />
                                <span class="input-group-btn" style="display: flex; width: auto;">
                                    <button type="button" class="btn" title="Search Items" onclick="javascript:resetItemlist();" style="background: #fff; border: 1px solid #ccc; color: #0e9cff; padding: 0 16px; margin-left: -1px; border-radius: 0 3px 3px 0;"><i class="fa fa-search" style="font-size: 15px;"></i></button>
                                </span>
                            </div>
                        </div>
                    </div>
                </div>



                <div class="row" style="display: none;">
                    <div class="col-md-6 col-sm-12 col-xs-12">
                        <div class="x_panel" style="background: #FFFBE5">

                            <div class="x_title" style="margin-bottom: 5px;">
                                <label>Navigation</label>
                                <ul class="nav navbar-right panel_toolbox">
                                    <li><a class="collapse-link"><i class="fa fa-chevron-up"></i></a>
                                    </li>
                                </ul>
                            </div>
                            <ul class="nav navbar-right panel_toolbox" onclick="fuctnHidediv()">
                                <li><a><i class="fa fa-chevron-up"></i></a>
                                </li>
                            </ul>
                            <div class="x_content" id="divVendordata">
                                <!-- info row -->


                                
                            </div>

                        </div>
                    </div>


                    <div class="clearfix"></div>




                </div>

                <div class="clearfix"></div>

                <div class="clearfix"></div>

                                                                                            <div id="itemSpecDiv">
    <div class="x_panel" style=" margin-bottom: 20px;">
        <div class="x_title" style="margin-bottom: 15px;">
            <label>Item Specification</label>
            <ul class="nav navbar-right panel_toolbox">
                <li><a class="collapse-link"><i class="fa fa-chevron-up"></i></a></li>
            </ul>
        </div>
        <div class="x_content">
            <div class="row">
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>Item Code</label><div><label id="itemSpec_Code" style="font-weight: bold;color:#1e99c7"></label></div></div>
                <div class="col-md-4 col-sm-6 col-xs-12 form-group"><label>Item Name</label><div><label id="itemSpec_Name" style="font-weight: bold;color:#1e99c7"></label></div></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>UOM</label><div><label id="itemSpec_DefUom" style="font-weight: bold;color:#1e99c7"></label></div></div>
                                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>HSN Code</label><div><label id="itemSpec_Hsn" style="font-weight: bold;color:#1e99c7"></label></div></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>Tax Percentage</label><div><label id="itemSpec_TaxPerc" style="font-weight: bold;color:#1e99c7"></label></div></div>
            </div>
            <div class="row">
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>Item Type</label><div><label id="itemSpec_Type" style="font-weight: bold;color:#1e99c7"></label></div></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>Default Width</label><div><label id="itemSpec_DefWidth" style="font-weight: bold;color:#1e99c7"></label></div></div>
            </div>
            <hr />
            <div class="row">
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_Qty">No Of Pieces</label><input type="text" class="form-control itemspec-decimal itemspec-calc" id="itemSpec_Qty" /></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group">
                    <label for="itemSpec_Uom">UOM</label>
                    <select class="form-control" id="itemSpec_Uom"><option value="-1">Select</option></select>
                </div>                
                <div class="col-md-2 col-sm-4 col-xs-12 form-group"><label for="itemSpec_Length">Length/Unit</label><input type="text" class="form-control itemspec-decimal" id="itemSpec_Length" /></div>
                <div class="col-md-2 col-sm-4 col-xs-12 form-group"><label for="itemSpec_Width">Width/Unit</label><input type="text" class="form-control itemspec-decimal" id="itemSpec_Width" /></div>
                <div class="col-md-2 col-sm-4 col-xs-12 form-group"><label for="itemSpec_TotalKg">Total KG</label><input type="text" class="form-control itemspec-decimal" id="itemSpec_TotalKg" /></div>
                <div class="col-md-2 col-sm-4 col-xs-12 form-group"><label for="itemSpec_FinalQty">Final Quantity<span id="itemSpec_FinalQtyUom"></span></label><input type="text" class="form-control" id="itemSpec_FinalQty" readonly="readonly" /><small id="itemSpec_FinalQtyErr" class="text-danger"></small></div>
            </div>
            <div class="row">
                
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_Price">Purchase Price</label><input type="text" class="form-control itemspec-amount itemspec-calc" id="itemSpec_Price" /></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_Discount">Discount (%)</label><input type="number" class="form-control itemspec-amount itemspec-calc" id="itemSpec_Discount" /></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_DiscountAmt">Discount Amount</label><input type="text" class="form-control" id="itemSpec_DiscountAmt" readonly="readonly" /></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_Taxable">Taxable Value</label><input type="text" class="form-control" id="itemSpec_Taxable" readonly="readonly" /></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>Tax Amount</label><input type="text" class="form-control" id="itemSpec_TaxAmount" readonly="readonly" /></div>
<div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_Net">Net Amount</label><input type="text" class="form-control" id="itemSpec_Net" readonly="readonly" /></div>
            </div>
            <div class="row">
                
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_VendorBatch">Supplier Batch No.</label><input type="text" class="form-control" id="itemSpec_VendorBatch" maxlength="50" /></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label>System Batch No.</label><input type="text" class="form-control" id="itemSpec_SyatemBatchNo" readonly="readonly" /></div>
           
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_CostWith">Cost With Invoice / Unit</label><input type="text" class="form-control itemspec-amount itemspec-calc" id="itemSpec_CostWith" /></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_CostWithout">Cost Without Invoice</label><input type="text" class="form-control itemspec-amount itemspec-calc" id="itemSpec_CostWithout" /></div>
                <div class="col-md-2 col-sm-6 col-xs-12 form-group"><label for="itemSpec_NetCost">Net Purchase Cost</label><input type="text" class="form-control" id="itemSpec_NetCost" readonly="readonly" /></div>
                <div id="specButtons" class="col-md-2 col-xs-12 form-group" style="white-space:nowrap;">
                    <br />
                                    <button type="button" id="btnSpecSave" class="btn btn-success" style="display:inline-block;" data-action="Add">Add</button>
                                    <button type="button" id="btnSpecCancel" class="btn btn-default" style="display:inline-block;">Cancel</button>
                                </div>
            </div>      
        </div>
    </div>
</div>

                <div class="clearfix"></div>
                <div class="row">
                    <div class="col-md-12 col-sm-12 col-xs-12">
                        <div class="x_panel">
                            <div class="x_title" style="margin-bottom: 5px;">
                                <label>Items</label>
                                <ul class="nav navbar-right panel_toolbox">
                                    <li><a class="collapse-link"><i class="fa fa-chevron-up"></i></a>
                                    </li>
                                </ul>
                            </div>
                            <div class="x_content">
                                <div class="row" style="margin-bottom: 5px;">

                                   
                                    <div class="col-md-6 col-sm-6 col-xs-12 pull-right" style="padding-right: 0px;">


                                           
                                        </div>

                                    <div class="col-lg-12 col-md-6 col-sm-6 col-xs-12 pull-right" style="padding-right: 0px;">

                                                                          

                                     
                                        <%-- pop up for show  items --%>
                                        <div class="container">


                                            <div class="modal fade" id="popupItems" role="dialog" style="z-index: 1400;">
                                                <div class="modal-dialog modal-lg" style="">

                                                    <!-- Modal content-->
                                                    <div class="modal-content">
                                                        <div class="modal-header">
                                                            <button type="button" class="close" onclick="javascript:popupclose('popupItems');">&times;</button>
                                                            <div class="col-md-2 col-sm-6 col-xs-6">
                                                                <h4 class="modal-title">Items<span class="badge" style="color: #fff; margin-left: 5px; background: #d00101; padding-left: 5px; padding-right: 5px;" id="lblItemTotalrecords">0</span></h4>
                                                            </div>

                                                            <div class="col-md-9 col-sm-4 col-xs-12 pull-right">
                                                                <div class="col-md-4 col-sm-12 col-xs-12">
                                                                      <div class="pull-right" onclick="javascript:resetItemlist();">
                                                                        <button class="btn btn-primary mybtnstyl" type="reset">
                                                                            <li class="fa fa-refresh" style="margin-right: 5px;"></li>
                                                                            Reset
                                                                        </button>
                                                                    </div>
                                                                    <div class="pull-right" onclick="javascript:searchOrderitems(1);">
                                                                        <button type="button" class="btn btn-success mybtnstyl">
                                                                            <li class="fa fa-search" style="margin-right: 5px;"></li>
                                                                            Search
                                                                        </button>
                                                                    </div>
                                                                  
                                                                </div>
                                                                    <div class="col-md-2 col-sm-12 col-xs-3 pull-right">
                                                                    <select id="txtpospageno" onchange="javascript:searchOrderitems(1);" name="datatable-checkbox_length" aria-controls="datatable-checkbox" class=" input-sm">
                                                                        <option value="10">10</option>
                                                                        <option value="25" selected="selected">25</option>
                                                                        <option value="50">50</option>
                                                                        <option value="100">100</option>
                                                                        <option value="250">250</option>
                                                                        <option value="500">500</option>
                                                                    </select>
                                                                </div>
                                                            

                                                    
                                                            </div>
                                                        </div>
                                                        <div class="col-md-12 col-sm-12 col-xs-12" style="overflow-x: auto;">
                                                            <div class="x_content">

                                                                <table id="tableItemlist" class="table table-striped table-bordered" style="table-layout: auto;">
                                                                    <thead>
                                                                        <tr>
                                                                            <th>Code</th>
                                                                            <th>Name
                                        <div onclick="javascript:addNewItem();" class="btn btn-success btn-xs pull-right" style="background-color: #d86612; border-color: #d86612;"><span style="color: #fff; margin-right: 5px; font-size: 14px;" class="fa fa-plus-square"></span>New Item</div>
                                                                            </th>
                                                                            <th>Current Stock</th>


                                                                        </tr>


                                                                        <tr>
                                                                            <td>
                                                                                <input type="text" id="searchposContent1" style="width: 80px; padding-right: 2px;" /></td>
                                                                            <td>
                                                                                <input type="text" id="searchposContent2" /></td>
                                                                            <td></td>

                                                                        </tr>
                                                                    </thead>
                                                                    <tbody>
                                                                    </tbody>
                                                                </table>
                                                            </div>
                                                        </div>
                                                        <div class="clearfix"></div>
                                                    </div>

                                                </div>
                                            </div>

                                        </div>

                                        <%-- pop up for add new item to item branch stock --%>
                                        <div class="container">


                                            <div class="modal fade" id="popupAddNewItem" role="dialog" style="z-index: 1600;">
                                                <div class="modal-dialog modal-md">
                                                    <div class="modal-content">
                                                        <div class="modal-header">
                                                            <button type="button" class="close" onclick="javascript:popupclose('popupAddNewItem');">&times;</button>
                                                            <div class="col-md-6 col-sm-6 col-xs-8">
                                                                <h4 class="modal-title">Add Item</h4>
                                                            </div>

                                                        </div>
                                                        <div class="modal-body">
                                                            <div class="row">
                                                                <div class="col-md-12">
                                                                    <form role="form" class="form-horizontal">
                                                                        <div class="form-group">
                                                                            <label class="control-label col-md-3 col-sm-3 col-xs-12">
                                                                                Item<span class="required">*</span>
                                                                            </label>
                                                                            <div class="col-md-6 col-sm-6 col-xs-12">
                                                                                <input type="text" id="txtItemName" placeholder="Enter Item name" required="required" class="form-control col-md-7 col-xs-12" disabled />
                                                                            </div>
                                                                        </div>

                                                                        <div class="form-group">
                                                                            <label class="control-label col-md-3 col-sm-3 col-xs-12">
                                                                                Warehouse<span class="required">*</span>
                                                                            </label>
                                                                            <div class="col-md-6 col-sm-6 col-xs-12">
                                                                                <input type="text" id="txtWarehouseName" placeholder="Enter Item name" required="required" class="form-control col-md-7 col-xs-12" disabled />
                                                                            </div>
                                                                        </div>



                                                                        <div class="form-group">
                                                                            <label class="control-label col-md-3 col-sm-3 col-xs-12" for="last-name">
                                                                                Tax code<span class="required">*</span>
                                                                            </label>
                                                                            <div class="col-md-6 col-sm-6 col-xs-12">
                                                                                <select id="selTaxcode" class="form-control" style="padding-right: 2px;">
                                                                                    <option value="-1" selected="selected">--Tax Code--</option>
                                                                                </select>
                                                                            </div>
                                                                        </div>
                                                                        <div class="form-group">
                                                                            <label class="control-label col-md-3 col-sm-3 col-xs-12" for="last-name">
                                                                                Purchase Price<span class="required">*</span>
                                                                            </label>
                                                                            <div class="col-md-6 col-sm-6 col-xs-12">
                                                                                <input type="number" id="txtPurchasePrice" value="0" style="padding: 0px; text-indent: 3px;" placeholder="Enter price" name="last-name" min="0" required="required" class="form-control col-md-7 col-xs-12" />
                                                                            </div>
                                                                        </div>
                                                                        <div class="form-group">
                                                                            <label class="control-label col-md-3 col-sm-3 col-xs-12" for="last-name">
                                                                                Class A
                                                                            </label>
                                                                            <div class="col-md-6 col-sm-6 col-xs-12">
                                                                                <input type="number" id="txtClasAprice" value="0" style="padding: 0px; text-indent: 3px;" placeholder="Enter price" name="last-name" min="0" required="required" class="form-control col-md-7 col-xs-12" />
                                                                            </div>
                                                                        </div>


                                                                        <div class="form-group">
                                                                            <label class="control-label col-md-3 col-sm-3 col-xs-12" for="last-name">
                                                                                Class B
                                                                            </label>
                                                                            <div class="col-md-6 col-sm-6 col-xs-12">
                                                                                <input type="number" id="txtClasBprice" value="0" style="padding: 0px; text-indent: 3px;" placeholder="Enter price" name="last-name" min="0" required="required" class="form-control col-md-7 col-xs-12" />
                                                                            </div>
                                                                        </div>


                                                                        <div class="form-group">
                                                                            <label class="control-label col-md-3 col-sm-3 col-xs-12" for="last-name">
                                                                                Class C
                                                                            </label>
                                                                            <div class="col-md-6 col-sm-6 col-xs-12">
                                                                                <input type="number" id="txtClasCprice" value="0" style="padding: 0px; text-indent: 3px;" placeholder="Enter price" name="last-name" min="0" required="required" class="form-control col-md-7 col-xs-12" />
                                                                            </div>
                                                                        </div>
                                                                    </form>
                                                                    <div class="clearfix"></div>

                                                                    <div class="ln_solid"></div>
                                                                    <div class="form-group" style="padding-bottom: 40px;">
                                                                        <div class="col-md-6 col-sm-6 col-xs-12 col-md-offset-3">
                                                                            <div id="btnSave">
                                                                                <div class="btn btn-success mybtnstyl" onclick="javascript:addBranchStockdetail();">SAVE</div>
                                                                            </div>

                                                                            <div id="btnDelete" style="display: =;">
                                                                                <div class="btn btn-danger mybtnstyl" onclick="javascript:popupclose('popupAddNewItem');">CANCEL</div>
                                                                            </div>
                                                                            <%--<div onclick="javascript:clearUsertype();" class="btn btn-danger mybtnstyl" id="btnCancel">CANCEL</div>--%>
                                                                            <%--<button  id="btnUserDetailsUpdate" style="display:none" class="btn btn-success" onclick="javascript:updateUserDetails();" type="reset">Update</button>--%>
                                                                        </div>
                                                                    </div>

                                                                </div>

                                                            </div>
                                                        </div>
                                                    </div>
                                                </div>
                                            </div>

                                        </div>
                                    </div>

                                    <div class="col-md-12 col-sm-12 col-xs-12" style="overflow-x: auto;">
                                        <table id="tblPurchaseItems" class="table table-striped table-bordered" style="table-layout: auto;">
                                            <tbody>
                                                <tr>
                                                    <td>Item Code</td>
                                                    <td style="width: 300px;">Name</td>
                                                    <td>Input Qty</td>
                                                    <td>Input UOM</td>
                                                    <td>Purchase Qty</td>
                                                    <td>Purchase UOM</td>
                                                    <td>Unit Price</td>
                                                    
                                                    <td>Amount</td>
                                                    <td>Dis %</td>
                                                    <td>Dis Amt</td>
                                                    <td>Taxable Value</td>
                                                    <td>Tax %</td>
                                                    <td>Tax Amount</td>
                                                    <td>Net Amount</td>
                                                    <td></td>
                                                </tr>
                                                <tr id="TrSum">
                                                    <td style="border-right: none;"></td>
                                                    <td style="border-right: none;"></td>
                                                    <td style="border-right: none;"></td>
                                                    <td style="border-right: none;"></td>
                                                    <td style="border-right: none;"></td>
                                                    <td style="border-right: none;"></td>
                                                    <td style="text-align: right;"><b>Total</b></td>
                                                    <td id="txtposTotalCost"></td>
                                                    <td id="txtTotalDiscountRate"></td>
                                                    <td id="txtTotalDiscountAmount"></td>
                                                    <td id="txtTotalTaxexcludedAmt"></td>
                                                     <td></td>
                                                    <td id="txtTotalTaxamt"></td>
                                                    <td id="txtTotalNetAmount"></td>
                                                    <td></td>
                                                </tr>
                                                <tr>
                                                    <td colspan="6" style="text-align: right;">
                                                        <label for="txtRoundOff" style="margin: 0 4px 0 0;">Round Off</label>
                                                        <input type="number" id="txtRoundOff" class="textwidth" step="any" value="0" oninput="finalCalculation(2);" style="width: 100px; text-align: right;" />
                                                        <label for="txtCarryForwardAmt" style="margin: 0 4px 0 12px;">Carry Forward Amount</label>
                                                        <input type="number" id="txtCarryForwardAmt" class="textwidth" step="any" value="0" oninput="finalCalculation(2);" style="width: 100px; text-align: right;" />
                                                    </td>
                                                    <td></td>
                                                    <td></td>
                                                    <td></td>
                                                    <td></td>
                                                    <td></td>
                                                    <td></td>
                                                    <td></td>
                                                    <td>
                                                        <label id="txtTotalGrossamount"></label>
                                                    </td>                                                    
                                                    <td></td>

                                                </tr>

                                            </tbody>
                                        </table>

                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>
                    <div class="clearfix"></div>


                </div>
                <div class="clearfix"></div>

                <div class="x_panel" style="background: #eeeeee;">
                    <div class="col-md-12 col-sm-12 col-xs-12" style="padding-left: 0px; padding-right: 0px;">
                        <div class="col-md-3 col-sm-6 col-xs-12" style="padding-left: 0px; padding-right: 0px;">
                            <div class="col-md-2 col-sm-1 col-xs-2" style="padding-right: 0px;">
                                <div class="checkbox">
                                    <label style="font-size: 1.3em">
                                        <input type="checkbox" value="" id="cbCashPayment" onclick="javascript: paymentMethod();" disabled="">
                                        <span class="cr"><i class="cr-icon fa fa-check"></i></span>
                                    </label>
                                </div>

                            </div>

                            <div class="col-md-4 col-sm-4 col-xs-4" style="line-height: 3; padding-left: 0px;"><b>CASH</b> </div>
                            <div class="clearfix"></div>
                            <div class="col-md-4 col-sm-6 col-xs-12">Cash Amt</div>
                            <div class="col-md-8 col-sm-6 col-xs-12">
                                <input type="text" id="txtCashAmount" class="form-control" style="height: 25px;" placeholder="Enter amt." onkeyup="javascript:paymentMethod();" value="0" disabled="">
                            </div>
                            <%--<div class="clearfix"></div>
                            <div class="col-md-2 col-sm-1 col-xs-2" style="padding-right: 0px;">
                                <div class="checkbox">
                                    <label style="font-size: 1.3em">
                                        <input type="checkbox" value="" id="walletPayment" disabled="">
                                        <span class="cr"><i class="cr-icon fa fa-check"></i></span>
                                    </label>
                                </div>

                            </div>
                            <div class="col-md-4 col-sm-4 col-xs-4" style="line-height: 3; padding-left: 0px;"><b>WALLET</b> </div>
                            <div class="clearfix"></div>
                            <div class="col-md-4 col-sm-6 col-xs-12">Wallet Amt</div>
                            <div class="col-md-8 col-sm-6 col-xs-12">
                                <input type="text" id="textwalletamt" class="form-control" style="height: 25px;" onkeyup="javascript:paymentMethod();" value="0" disabled="">
                            </div>--%>
                        </div>

                        <div class="col-md-3 col-sm-6 col-xs-12" style="padding-left: 0px; padding-right: 0px; display: none;">
                            <div class="col-md-2 col-sm-1 col-xs-2" style="padding-right: 0px;">
                                <div class="checkbox">
                                    <label style="font-size: 1.3em">
                                        <input type="checkbox" value="" id="cbCardPayment" onclick="javascript: paymentMethod();" disabled="">
                                        <span class="cr"><i class="cr-icon fa fa-check"></i></span>
                                    </label>
                                </div>

                            </div>
                            <div class="col-md-4 col-sm-4 col-xs-4" style="line-height: 3; padding-left: 0px;"><b>CARD</b> </div>
                            <div class="clearfix"></div>
                            <div class="col-md-5 col-sm-6 col-xs-12">Card Amt</div>
                            <div class="col-md-7 col-sm-6 col-xs-12">
                                <input type="text" id="txtCardAmount" class="form-control" style="height: 25px; margin-bottom: 5px;" placeholder="Enter amt." onkeyup="javascript:paymentMethod();" value="0" disabled="">
                            </div>
                            <div class="clearfix"></div>
                            <div class="col-md-5 col-sm-6 col-xs-12">Card No</div>
                            <div class="col-md-7 col-sm-6 col-xs-12">
                                <input type="text" id="txtCardNo" class="form-control" style="height: 25px; margin-bottom: 5px;" placeholder="Enter No" disabled="">
                            </div>
                            <div class="clearfix"></div>
                            <div class="col-md-5 col-sm-6 col-xs-12">Card Type</div>
                            <div class="col-md-7 col-sm-6 col-xs-12">
                                <input type="text" id="txtCardType" class="form-control" style="height: 25px; margin-bottom: 5px;" placeholder="Enter Type" disabled="">
                            </div>
                            <div class="clearfix"></div>
                            <div class="col-md-5 col-sm-6 col-xs-12">Bank</div>
                            <div class="col-md-7 col-sm-6 col-xs-12">
                                <input type="text" id="txtCardBank" class="form-control" style="height: 25px; margin-bottom: 5px;" placeholder="Enter Bank" disabled="">
                            </div>
                            <div class="clearfix"></div>
                        </div>

                        <div class="col-md-3 col-sm-6 col-xs-12" style="padding-left: 0px; padding-right: 0px">
                            <div class="col-md-2 col-sm-1 col-xs-2" style="padding-right: 0px;">
                                <div class="checkbox">
                                    <label style="font-size: 1.3em">
                                        <input type="checkbox" value="" id="cbChequePayment" onclick="javascript: paymentMethod();" disabled="">
                                        <span class="cr"><i class="cr-icon fa fa-check"></i></span>
                                    </label>
                                </div>

                            </div>
                            <div class="col-md-4 col-sm-4 col-xs-4" style="line-height: 3; padding-left: 0px;"><b>CHEQUE</b> </div>
                            <div class="clearfix"></div>
                            <div class="col-md-5 col-sm-6 col-xs-12">Cheque Amt.</div>
                            <div class="col-md-7 col-sm-6 col-xs-12">
                                <input type="text" id="txtChequeAmount" class="form-control" style="height: 25px; margin-bottom: 5px;" placeholder="Enter amt." onkeyup="javascript:paymentMethod();" disabled="">
                            </div>
                            <div class="clearfix"></div>
                            <div class="col-md-5 col-sm-6 col-xs-12">Cheque No.</div>
                            <div class="col-md-7 col-sm-6 col-xs-12">
                                <input type="text" id="txtChequeNo" class="form-control" style="height: 25px; margin-bottom: 5px;" placeholder="Enter No." disabled="">
                            </div>
                            <div class="clearfix"></div>
                            <div class="col-md-5 col-sm-6 col-xs-12">Date</div>
                            <div class="col-md-7 col-sm-6 col-xs-12">
                                <input type="text" id="txtChequeDate" class="form-control" style="height: 25px; margin-bottom: 5px;" placeholder="Enter Date" disabled="" readonly="">
                            </div>
                            <div class="clearfix"></div>
                            <div class="col-md-5 col-sm-6 col-xs-12">Bank</div>
                            <div class="col-md-7 col-sm-6 col-xs-12">
                                <input type="text" id="txtBankName" class="form-control" style="height: 25px; margin-bottom: 5px;" placeholder="Enter Bank" disabled="">
                            </div>
                            <div class="clearfix"></div>
                        </div>

                        <div class="col-md-6 col-sm-6 col-xs-12" style="padding-left: 0px; padding-right: 0px">

                            <div class="col-md-8 col-sm-6 col-xs-12"><b>Special Notes</b> </div>
                            <div class="clearfix"></div>

                            <div class="col-md-12 col-sm-12 col-xs-12">
                                <textarea id="txtSpecialNote" class="form-control" style="resize: none;"></textarea>
                            </div>
                            <div class="clearfix"></div>

                            <div class="col-md-12 col-sm-12 col-xs-12" style="text-align: right; margin-top: 10px;">
                                <span id="divsaveorder" style="display: inline-block;" onclick="javascript:savePurchaseEntry();">
                                    <button class="btn btn-primary" type="button" style="min-width: 200px; font-size: 16px; font-weight: bold;">Save Purchase</button>
                                </span>
                                <span id="divprintorder" style="display: none; margin-left: 10px;" onclick="javascript:saveAndPrintPurchase(true);">
                                    <button class="btn btn-primary" type="button">Save &amp; Print</button>
                                </span>
                            </div>
                            <div class="clearfix"></div>

                        </div>
                    </div>

                </div>

            </div>
            <!-- page content -->
        </div>
        <!-- footer content -->
        <footer>
            <div class="pull-right">
                <div class="footerDiv">
                    <div class="footerDivContent">
                        Copyright 2014 Â©
                    </div>
                </div>
            </div>
            <div class="clearfix"></div>
        </footer>
        <!-- /footer content -->
    </div>

    <!-- Bootstrap -->
    <script src="../js/bootstrap/bootstrap.min.js"></script>
    <!-- FastClick -->
    <script src="../js/bootstrap/fastclick.js"></script>
    <!-- NProgress -->
    <script src="../js/bootstrap/nprogress.js"></script>
    <!-- iCheck -->
    <script src="../js/bootstrap/icheck.min.js"></script>
    <!-- Custom Theme Scripts -->
    <script src="../js/bootstrap/custom.min.js"></script>
    <script src="../js/bootbox.min.js"></script>
</body>
</html>
