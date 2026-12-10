<%@ Page Language="C#" AutoEventWireup="true" CodeFile="managevendor.aspx.cs" Inherits="web_purchase_managevendor" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta http-equiv="Content-Type" content="text/html; charset=UTF-8" />
    <!-- Meta, title, CSS, favicons, etc. -->
    <meta charset="utf-8" />
    <meta http-equiv="X-UA-Compatible" content="IE=edge" />
    <!--    <meta name="viewport" content="width=device-width, initial-scale=1">-->

    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Manage Supplier  | Invoice Me</title>
    <script src="../js/common.js"></script>
    <script src="../js/jquery-2.0.3.js"></script>
    <script src="../js/pagination.js"></script>
    <script src="../js/jquery.cookie.js"></script>


    <!-- Bootstrap -->
    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <!-- Font Awesome -->
    <link href="../css/bootstrap/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <!-- NProgress -->
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <!-- iCheck -->
    <link href="../css/bootstrap/green.css" rel="stylesheet" />
    <!-- bootstrap-wysiwyg -->
    <link href="../css/bootstrap/prettify.min.css" rel="stylesheet" />
    <!-- Select2 -->
    <link href="../css/bootstrap/select2.min.css" rel="stylesheet" />
    <!-- Switchery -->
    <link href="../css/bootstrap/switchery.min.css" rel="stylesheet" />
    <!-- starrr -->
    <link href="../css/bootstrap/starrr.css" rel="stylesheet" />
    <!-- bootstrap-daterangepicker -->
    <link href="../css/bootstrap/daterangepicker.css" rel="stylesheet" />

    <!-- Custom Theme Style -->
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />
    <!--My Style-->
    <link href="../css/bootstrap/mystyle.css" rel="stylesheet" type="text/css" />

    <style type="text/css">
        .right_col .page-title { clear: both; padding: 6px 0 0; }
        .cl-card { background: #fff; border: 1px solid #e6e9ed; border-radius: 6px; box-shadow: 0 1px 2px rgba(0,0,0,.04); margin-bottom: 10px; }
        .cl-card-head { display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 8px; padding: 8px 14px; border-bottom: 1px solid #eef0f3; }
        .cl-card-title { font-size: 14px; font-weight: 600; color: #2a3f54; margin: 0; }
        .cl-count { display: inline-block; min-width: 24px; padding: 1px 8px; margin-left: 8px; border-radius: 10px; background: #eaf1fb; color: #26599b; font-size: 12px; font-weight: 600; text-align: center; }
        .cl-count label { margin: 0; font-weight: 600; }
        .cl-tools { display: flex; align-items: center; gap: 8px; flex-wrap: wrap; }
        .cl-tools .btn { border-radius: 4px; padding: 4px 12px; font-size: 12px; font-weight: 600; }
        .cl-perpage select { height: 28px; border: 1px solid #d5dbe1; border-radius: 4px; background: #fff; font-size: 12px; }
        .cl-search { display: flex; }
        .cl-search .form-control { height: 28px !important; width: 190px; border-radius: 4px 0 0 4px; box-shadow: none; border-color: #dde2e8; font-size: 13px; }
        .cl-search .btn { border-radius: 0 4px 4px 0; padding: 0 10px; height: 28px; }

        /* Profile */
        .vd-profile { padding: 12px 14px; display: flex; flex-wrap: wrap; gap: 12px 24px; align-items: center; }
        .vd-id { display: flex; align-items: center; flex: 1 1 300px; min-width: 260px; }
        .vd-avatar { flex: 0 0 44px; width: 44px; height: 44px; border-radius: 50%; background: #e8f0fb; color: #26599b; font-size: 18px; line-height: 44px; text-align: center; margin-right: 12px; }
        .vd-name { font-size: 16px; font-weight: 600; color: #2a3f54; }
        .vd-name a { color: inherit; }
        .vd-ref { font-size: 12px; color: #8a97a6; }
        .vd-tags span { display: inline-block; margin: 3px 6px 0 0; padding: 1px 8px; border-radius: 10px; background: #f1f3f6; color: #526273; font-size: 11px; font-weight: 600; }
        .vd-tags label { margin: 0; font-weight: 600; }
        .vd-info { display: flex; flex-wrap: wrap; gap: 8px 28px; flex: 2 1 420px; }
        .vd-item { min-width: 130px; }
        .vd-item small { display: block; font-size: 10px; font-weight: 600; color: #8a97a6; text-transform: uppercase; letter-spacing: .4px; }
        .vd-item span, .vd-item a, .vd-item label { font-size: 13px; color: #3d4b5c; font-weight: 500; margin: 0; }
        .vd-item.wide { flex: 1 1 100%; }
        .vd-balance { text-align: right; min-width: 110px; }
        .vd-balance label { font-size: 18px !important; font-weight: 700 !important; margin: 0; }

        /* Table */
        .cl-table { width: 100%; margin: 0; border-collapse: separate; border-spacing: 0; }
        .cl-table > thead > tr > th { background: #f7f9fb; color: #73879c; font-size: 11px; font-weight: 600; text-transform: uppercase; letter-spacing: .4px; padding: 8px 14px; border-bottom: 1px solid #e6e9ed; border-top: 0; }
        .cl-table > tbody > tr > td { padding: 8px 14px; vertical-align: middle; border-top: 0; border-bottom: 1px solid #f0f2f5; color: #3d4b5c; font-size: 13px; }
        .cl-table > tbody > tr:hover > td { background: #f8fbff; }
        .cl-link { font-weight: 600; color: #26599b; }
        .cl-amt { font-weight: 600; text-align: right; white-space: nowrap; }
        .cl-muted { color: #b0bac5; }
        .cl-empty { text-align: center; color: #8a97a6; padding: 26px 0 !important; }
        .cl-pager { text-align: center; padding: 6px 0; }

        /* Edit popup */
        #popupVendor .modal-header { padding: 10px 16px; }
        #popupVendor .modal-body { padding: 12px 16px 4px; }
        #popupVendor .modal-body .col-md-12 { display: flex; flex-wrap: wrap; align-items: flex-end; padding: 0; }
        #popupVendor form { display: contents; }
        #popupVendor .col-md-12 > .clearfix { display: none; }
        #popupVendor .form-group { width: 50%; padding: 0 8px; margin: 0 0 10px; box-sizing: border-box; }
        #popupVendor .form-group:nth-child(6) { width: 100%; }
        #popupVendor .form-group > [class*="col-"] { float: none; width: 100%; padding: 0; margin: 0; }
        #popupVendor .control-label { float: none; width: 100%; display: block; text-align: left !important; padding: 0 !important; margin-bottom: 2px; font-size: 11px; font-weight: 600; color: #73879c; text-transform: uppercase; letter-spacing: .3px; }
        #popupVendor .required { color: #e74c3c; margin-left: 2px; }
        #popupVendor .form-control { float: none !important; width: 100% !important; height: 32px; padding: 4px 10px !important; text-indent: 0 !important; font-size: 13px; border-radius: 4px; box-shadow: none; border-color: #dde2e8; }
        #popupVendor textarea.form-control { height: 52px !important; }
        #popupVendor .ln_solid { width: 100%; margin: 0; }
        #vnModalActions { width: 100% !important; margin: 0 !important; padding: 10px 8px 12px !important; text-align: right; }
        #vnModalActions > div { width: 100%; margin: 0 !important; float: none; padding: 0; }
        #vnModalActions #btnUserDetailsAction { display: inline-block; }
        #vnModalActions .mybtnstyl { float: none !important; display: inline-block; min-width: 100px; margin: 0 0 0 8px; padding: 5px 12px; font-size: 12px; border-radius: 4px; font-weight: 600; }
        @media (max-width: 767px) {
            #popupVendor .form-group { width: 100%; }
            .vd-balance { text-align: left; }
        }
    </style>

    <script type="text/javascript">
        var vendorid = 0;
        var BranchId;
        $(document).ready(function () {
            BranchId = $.cookie("invntrystaffBranchId");
            vendorid = getQueryString('vendorId');
            //  alert(BillNo);
            //  alert(BillNo);
            if (vendorid == undefined) {
                location.href = "vendors.aspx";
                return;
            }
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

            $('.footerDivContent').html("Copyright " + new Date().getFullYear() + " ©");
            $("#txtSearch").on("keydown", function (e) {
                if (e.keyCode === 13) {
                    e.preventDefault();
                    showpurchaseEntries(1);
                }
            });
            showVendorDetails();
        });

        // for select All Check boxes
        function checkAll(chboxSelectAllElements) {
            var chboxEmailsArray = document.getElementsByClassName("haschecked");
            var currentRows = $('#TBLshowAssignCustomers >tbody >tr').length;;
            console.log(currentRows);
            if (chboxSelectAllElements.checked) {
                $(".haschecked").prop("checked", "true");
            }

            else {
                $(".haschecked").removeAttr('checked');
            }

        }//end
        //function for user detrails
        function showVendorDetails() {
            $("#txtSearch").val('');
            loading();

            $.ajax({
                type: "POST",
                url: "managevendor.aspx/showVendorDetails",
                data: "{'vendorid':'" + vendorid + "'}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    Unloading();
                    var obj = JSON.parse(msg.d);
                    console.log(obj);
                    $("#txtvendorId").text(vendorid);
                    $("#textName").text(obj[0].vn_name);
                    $("#txtCity").text(obj[0].vn_city);
                    $("#txtCity").text(obj[0].vn_city);
                    $("#txtPhone").text(obj[0].vn_phone1);
                    $("#txtEmail").text(obj[0].vn_email);
                    $("#txtaddress").text(obj[0].vn_address);
                    $("#txtcountry").text(obj[0].vn_country);
                   // alert(obj[0].vn_gst);
                    if (obj[0].vn_gst != "") {
                        $("#spnGst").show();
                        $("#txtGstNo").text(obj[0].vn_gst);
                    } else {
                        $("#spnGst").hide();
                        $("#txtGstNo").text("");
                    }
                    $("#txtEditGstNo").val(obj[0].vn_gst);
                    $("#txtEditPan").val(obj[0].vn_pan || "");
                    $("#txtEditPin").val(obj[0].vn_pin || "");
                    if (obj[0].vn_pan != null && obj[0].vn_pan != "") {
                        $("#spnPan").show();
                        $("#lblPan").text(obj[0].vn_pan);
                    } else {
                        $("#spnPan").hide();
                        $("#lblPan").text("");
                    }
                    if (obj[0].vn_pin != null && obj[0].vn_pin != "") {
                        $("#spnPin").show();
                        $("#lblPin").text(obj[0].vn_pin);
                    } else {
                        $("#spnPin").hide();
                        $("#lblPin").text("");
                    }
                    $("#txtEditName").val(obj[0].vn_name);
                    $("#txtEditPhone1").val(obj[0].vn_phone1);
                    $("#txtEditPhone2").val(obj[0].vn_phone2);
                    $("#txtEditEmailid").val(obj[0].vn_email);
                    $("#txtEditAddress").val(obj[0].vn_address);
                    $("#txtEditCity").val(obj[0].vn_city);
                    $("#txtEditState").val(obj[0].vn_state);
                    $("#txtEditCountry").val(obj[0].vn_country);
                  //  alert(obj[0].vn_balance);
                    if (obj[0].vn_balance <= 0) {
                        $("#txtBalance").text(obj[0].vn_balance);
                        $("#txtBalance").css("color", "green");
                    } else {
                        $("#txtBalance").text(obj[0].vn_balance);
                        $("#txtBalance").css("color", "red");
                    }
                    showpurchaseEntries(1);

                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem..!");
                }
            });
        }

        //show purchase entries
        function showpurchaseEntries(page) {
            var filters = {};
            var perpage = $("#slPerpage").val();
            if ($("#txtSearch").val() != "" && $("#txtSearch").val() != undefined) {
                filters.search = $("#txtSearch").val();
            }
            loading();

            $.ajax({
                type: "POST",
                url: "managevendor.aspx/showpurchaseEntries",
                data: "{'vendorid':'" + vendorid + "','page':" + page + ",'filters':" + JSON.stringify(filters) + ",'perpage':'" + perpage + "'}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    Unloading();
                    var obj = JSON.parse(msg.d);
                    console.log(obj);
                    var html = "";
                    var count = obj.count;
                    $("#lbltotalRecors").text(count);
                    $.each(obj.data || [], function (i, row) {
                        html += '<tr>';
                        html += '<td><a class="cl-link" href="../web_purchase/managepurchase.aspx?purchaseId=' + row.pm_id + '">#' + getHighlightedValue(filters.search, row.pm_invoice_no.toString()) + '</a></td>';
                        html += '<td>' + (row.name ? $("<div>").text(row.name.toString()).html() : '<span class="cl-muted">-</span>') + '</td>';
                        html += '<td style="white-space:nowrap;">' + (row.entryDate || '') + '</td>';
                        html += '<td class="cl-amt">' + row.pm_netamount + '</td>';
                        html += '<td class="cl-amt">' + row.pm_balance + '</td>';
                        html += '</tr>';
                    });
                    if (html === "") {
                        $("#tblPurchaseEntry tbody").html('<tr><td colspan="5" class="cl-empty">No purchase entries found</td></tr>');
                        return;
                    }
                    html += '<tr><td colspan="5" class="cl-pager"><div id="divPagination"></div></td></tr>';
                    $("#tblPurchaseEntry tbody").html(html);
                    $('#divPagination').html(paginate(obj.count, perpage, page, "showpurchaseEntries"));
                  //  Unloading();

                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem..!");
                }
            });
        }


        //popupclose
        function popupclose(divid) {
            $("#" + divid).modal('hide');
        }



        //function for cancel in popup
        function cancelUserPopup(popupId) {
            popupclose(popupId);
           // showUserDetails(userid);

        }

        //update userdetails
        function updateVendorDetails() {
            sqlInjection();
            var Name = $("#txtEditName").val();
            var mobile = $("#txtEditPhone1").val();
            var telephone = $("#txtEditPhone2").val();
            var Emailid = $("#txtEditEmailid").val();
            var Address = $("#txtEditAddress").val();
            var City = $("#txtEditCity").val();
            var State = $("#txtEditState").val();
            var Country = $("#txtEditCountry").val();
            var gstNumber = $("#txtEditGstNo").val();
            var panNumber = $("#txtEditPan").val();
            var pinNumber = $("#txtEditPin").val();
            if (Name == "") {
                alert("Enter Name");
                $("#txtEditName").focus();
                return false;
            }
            if (mobile == "") {
                alert("Enter phone number");
                $("#txtEditPhone1").focus();
                return false;
            }
            if (Address == "") {
                alert("Enter Address");
                $("#txtEditAddress").focus();
                return false;
            }
            if (City == "") {
                alert("Enter city");
                $("#txtEditCity").focus();
                return false;
            }
            if (Country == "") {
                alert("Enter country");
                $("#txtEditCountry").focus();
                return false;
            }
            loading();
            $.ajax({
                type: "POST",
                url: "managevendor.aspx/updateVendorDetails",
                data: "{'vendor_id':'" + vendorid + "','Name':'" + Name + "','mobile':'" + mobile + "','telephone':'" + telephone + "','Emailid':'" + Emailid + "','Address':'" + Address + "','City':'" + City + "','State':'" + State + "','Country':'" + Country + "','gst':'" + gstNumber + "','pan':'" + panNumber + "','pin':'" + pinNumber + "','vn_gst':'" + gstNumber + "','vn_pan':'" + panNumber + "','vn_pin':'" + pinNumber + "'}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    //alert(msg.d);
                    //alert("Success");
                    Unloading();
                    //return;
                    if (msg.d == "E") {
                        alert("Updation Failed...");
                        return false;
                    }
                    if (msg.d == "Y") {
                        alert("Updated Successfully");
                        showVendorDetails();
                        cancelUserPopup('popupVendor');

                        return false;
                    }
                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem..!");
                    return false;
                }
            });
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
       
        function gotoPurchaseEntry() {
            window.location = '../web_purchase/purchaseentry.aspx?vendorId=' + vendorid;
        }

        function gotoPurchaseReturn() {
            window.location.href = "../web_purchase/purchasereturn.aspx?vendorId=" + vendorid;
        }
      
    </script>
</head>

<body class="nav-md">
    <div class="container body">
        <div class="main_container">
            <div class="col-md-3 left_col">
                <div class="left_col scroll-view">
                    <div class="navbar nav_title" style="border: 0;">
                        <a href="#" class="site_title">
                            <!--<i class="fa fa-paw"></i> -->
                            <span>Invoice Me</span></a>
                    </div>

                    <div class="clearfix"></div>

                    <!-- menu profile quick info -->
                    <div class="profile clearfix">
                        <div class="profile_pic">
                            <%--<img src="../images/img.jpg" alt="..." class="img-circle profile_img">--%>
                        </div>
                        <div class="profile_info">
                            <%--<span>Welcome,</span>
                <h2>John Doe</h2>--%>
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
                        <a data-toggle="tooltip" data-placement="top" title="Logout" href="">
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
                            <label style="font-weight: bold; font-size: 16px;">Manage Supplier</label>

                        </div>

                    </nav>
                </div>
            </div>
            <!-- /top navigation -->

            <!-- page content -->
            <div class="right_col" role="main">
                <div class="">
                    <%--<div class="page-title">
                        <div class="title_left" style="width: 100%;">
                            <label style="font-size: 16px; font-weight: bold;">Manage User</label>
                        </div>
                    </div>--%>

                    <div class="clearfix"></div>
                    <div class="row">
                        <div class="col-md-12 col-sm-12 col-xs-12" id="DivUserDetails">
                            <div class="cl-card">
                                <div class="cl-card-head">
                                    <h2 class="cl-card-title">Profile</h2>
                                    <div class="cl-tools">
                                        <div data-toggle="modal" data-target="#popuppurRTN" class="btn btn-default" onclick="javascript:gotoPurchaseReturn();" target="_blank">Purchase Return</div>
                                        <div data-toggle="modal" data-target="#popupVendor" class="btn btn-primary"><span class="fa fa-pencil" style="margin-right: 5px;"></span>Edit</div>
                                    </div>
                                </div>
                                <div class="vd-profile">
                                    <div class="vd-id">
                                        <div class="vd-avatar"><i class="fa fa-building-o"></i></div>
                                        <div>
                                            <div class="vd-name"><a id="textName"></a></div>
                                            <div class="vd-ref">Supplier ID: <a id="txtvendorId" style="color: inherit;"></a></div>
                                            <div class="vd-tags">
                                                <span id="spnGst" style="display:none">GST: <label id="txtGstNo"></label></span><span id="spnPan" style="display:none">PAN: <label id="lblPan"></label></span><span id="spnPin" style="display:none">PIN: <label id="lblPin"></label></span>
                                            </div>
                                        </div>
                                    </div>
                                    <div class="vd-info">
                                        <div class="vd-item"><small>Phone</small><span class="fa fa-mobile myicons" title="Phone Number"></span> <a id="txtPhone"></a></div>
                                        <div class="vd-item"><small>Email</small><span class="fa fa-envelope-o" title="Email"></span> <a id="txtEmail"></a></div>
                                        <div class="vd-item"><small>City</small><span class="fa fa-map-marker myicons" title="City"></span> <a id="txtCity"></a></div>
                                        <div class="vd-item"><small>Country</small><span class="fa fa-globe" title="Country"></span> <label id="txtcountry"></label></div>
                                        <div class="vd-item wide"><small>Address</small><span class="fa fa-address-book"></span> <label id="txtaddress"></label></div>
                                    </div>
                                    <div class="vd-balance vd-item">
                                        <small>Balance</small>
                                        <label id="txtBalance" style="color:black">0</label>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <%-- start popup starts for add new user --%>
                        <div class="modal fade" id="popupVendor" role="dialog">
                            <div class="modal-dialog modal-lg" style="">
                                <div class="modal-content">
                                    <div class="modal-header">
                                        <button type="button" class="close" onclick="javascript:popupclose('popupVendor');">&times;</button>
                                        <div class="col-md-6 col-sm-6 col-xs-8">
                                            <h4 class="modal-title">Edit Profile</h4>
                                        </div>

                                    </div>
                                    <div class="modal-body">
                                        <div class="row">
                                            <div class="col-md-12">
                                                <form role="form" class="form-horizontal">

                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            Name<span class="required">*</span>
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="text" id="txtEditName" placeholder="Enter Name" required="required" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>
                                                    
                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            GST No<%--<span class="required">*</span>--%>
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="text" id="txtEditGstNo" placeholder="Enter Gst Number" required="required" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>
                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            Mobile<span class="required">*</span>
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="number" id="txtEditPhone1" placeholder="Enter Mobile Number" required="required" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>
                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            Telephone
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="number" id="txtEditPhone2" style="padding: 0px; text-indent: 3px;" placeholder="Enter Telephone Number" required="required" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>
                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            Email
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="text" id="txtEditEmailid" placeholder="Enter Email" required="required" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>
                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            Address<span class="required">*</span>
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <textarea class="form-control" rows="3" placeholder="Enter Address" id="txtEditAddress" style="margin: 0px -0.375px 0px 0px; width: 100%; height: 70px; resize: none"></textarea>
                                                        </div>
                                                    </div>

                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            City
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="text" id="txtEditCity" placeholder="Enter City" required="required" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>

                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            State
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="text" id="txtEditState" style="padding: 0px; text-indent: 3px;" placeholder="Enter State" required="required" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>
                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                            Country<span class="required">*</span>
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="text" id="txtEditCountry" placeholder="Enter Country" required="required" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>
                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="txtEditPan">
                                                            PAN
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="text" id="txtEditPan" placeholder="Enter PAN Number" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>
                                                    <div class="form-group">
                                                        <label class="control-label col-md-3 col-sm-3 col-xs-12" for="txtEditPin">
                                                            PIN
                                                        </label>
                                                        <div class="col-md-6 col-sm-6 col-xs-12">
                                                            <input type="text" id="txtEditPin" placeholder="Enter PIN Code" class="form-control col-md-7 col-xs-12" />
                                                        </div>
                                                    </div>


                                                </form>
                                                <div class="clearfix"></div>

                                                <div class="ln_solid"></div>
                                                <div class="form-group" id="vnModalActions">
                                                    <div class="col-md-6 col-sm-6 col-xs-12 col-md-offset-3">
                                                        <div id="btnUserDetailsAction">
                                                            <div class="btn btn-success mybtnstyl" onclick="javascript:updateVendorDetails();">UPDATE</div>
                                                        </div>
                                                        <div onclick="javascript:cancelUserPopup('popupVendor');" class="btn btn-danger mybtnstyl">CANCEL</div>
                                                        <%--<button  id="btnUserDetailsUpdate" style="display:none" class="btn btn-success" onclick="javascript:updateUserDetails();" type="reset">Update</button>--%>
                                                    </div>
                                                </div>

                                            </div>

                                        </div>
                                    </div>
                                </div>
                            </div>
                        </div>
                        <%-- end popup starts for add new user --%>
                    </div>
                    <div class="clearfix"></div>
                    <div class="row">
                        <div class="col-md-12 col-sm-12 col-xs-12">

                            <div class="x_content">
                                <div class="row">
                                    <div class="col-md-12 col-sm-12 col-xs-12">
                                        <div class="cl-card">
                                            <div class="cl-card-head">
                                                <h2 class="cl-card-title">Purchase Entries<span class="cl-count"><label id="lbltotalRecors">0</label></span></h2>
                                                <div class="cl-tools">
                                                    <div class="cl-search">
                                                        <input type="text" class="form-control" id="txtSearch" placeholder="Invoice number" />
                                                        <button type="button" class="btn btn-primary" onclick="showpurchaseEntries(1)" title="Search">
                                                            <i class="fa fa-search"></i>
                                                        </button>
                                                    </div>
                                                    <div class="cl-perpage">
                                                        <select id="slPerpage" onchange="javascript:showpurchaseEntries(1);">
                                                            <option value="50">50</option>
                                                            <option value="100">100</option>
                                                            <option value="200">200</option>
                                                        </select>
                                                    </div>
                                                    <div class="btn btn-success" onclick="gotoPurchaseEntry();"><span class="fa fa-plus" style="margin-right: 5px;"></span>Purchase Entry</div>
                                                </div>
                                            </div>
                                            <div style="overflow-x: auto;">
                                                    <table id="tblPurchaseEntry" class="table cl-table">
                                                        <thead>
                                                            <tr>
                                                                <th>Invoice</th>
                                                                <th>Entered By</th>
                                                                <th>Date</th>
                                                                <th style="text-align: right;">Net Amount</th>
                                                                <th style="text-align: right;">Balance</th>
                                                            </tr>
                                                        </thead>
                                                        <tbody></tbody>
                                                    </table>
                                            </div>
                                        </div>
                                    </div>

                                    <%-- start popup starts for showing customers --%>
                                    <div class="modal fade" id="popupAssgncustomer" role="dialog">
                                        <div class="modal-dialog modal-lg" style="width: 95%;">

                                            <!-- Modal content-->
                                            <div class="modal-content">
                                                <div class="modal-header">
                                                    <button type="button" class="close" onclick="javascript:popupclose('popupAssgncustomer');">&times;</button>
                                                    <div class="col-md-9 col-sm-6 col-xs-8">
                                                        <div class="input-group">
                                                            <input type="text" class="form-control" id="txtAssgnSearch" placeholder="Customer/SalesMan ID/Name" style="height: 33px; padding-right: 2px;" />
                                                            <span class="input-group-btn">
                                                                <button type="button" class="btn btn-default" onclick="addAssignCustomer(1)">
                                                                    <i class="fa fa-search" title="search"></i>
                                                                </button>
                                                            </span>
                                                        </div>

                                                        <%--  <input type="text" class="form-control has-feedback-left" id="txtAssgnSearch" placeholder="Customer ID/Name">
                                                        <span class="fa fa-search form-control-feedback left" aria-hidden="true"></span>--%>
                                                    </div>



                                                    <div class="col-md-2 col-sm-12 col-xs-3">

                                                        <button class="btn btn-primary mybtnstyl" type="button" style="float: right;" onclick="javascript:ResetAssignCustomer();">
                                                            <li class="fa fa-refresh" style="margin-right: 5px;"></li>
                                                            Reset
                                                        </button>


                                                    </div>




                                                </div>
                                                <div class="col-md-12 col-sm-12 col-xs-12" style="overflow-x: auto;">
                                                    <div class="x_content">
                                                        <table id="TBLshowAssignCustomers" class="table table-striped table-bordered" style="table-layout: auto;">
                                                            <thead>
                                                                <tr>
                                                                    <td colspan="3">
                                                                        <select id="txtpageno" onchange="javascript:addAssignCustomer(1);" name="datatable-checkbox_length" aria-controls="datatable-checkbox" class="pull-right input-sm">
                                                                            <option value="50">50</option>
                                                                            <option value="100">100</option>
                                                                            <option value="250">250</option>
                                                                            <option value="500">500</option>
                                                                        </select>
                                                                        <button class="btn btn-success mybtnstyl" type="button" style="float: right;" onclick="javascript:updateAssignCustomer();">
                                                                            <li class="fa fa-list" style="margin-right: 5px;"></li>
                                                                            Update
                                                                        </button>

                                                                    </td>
                                                                </tr>
                                                                <tr>
                                                                    <th style="width: 30px;">
                                                                        <div class="checkbox" style="margin-bottom: 0px; margin-top: 0px;">
                                                                            <label style="font-size: 1em">
                                                                                <input id="chkbxAll" onchange="checkAll(this)" name="chk[]" class="" type="checkbox">
                                                                                <span class="cr"><i class="cr-icon fa fa-check"></i></span>
                                                                            </label>
                                                                            All
                                                                        </div>
                                                                    </th>
                                                                    <th>Customers(Total:<label id="lblCustTotalrecords">20</label>)</th>
                                                                    <th>Sales Persons</th>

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
                                    <%-- end popup starts for showing customers --%>
                                </div>


                            </div>

                        </div>



                    </div>
                    <div class="clearfix"></div>


                </div>
            </div>
            <!-- /page content -->

            <!-- footer content -->
            <footer>
                <div class="pull-right">
                    <div class="footerDiv">
                        <div class="footerDivContent">
                            Copyright 2017 ©
                        </div>
                    </div>
                </div>
                <div class="clearfix"></div>
            </footer>
            <!-- /footer content -->
        </div>
    </div>

    <!-- jQuery -->
    <%--<script src="../js/bootstrap/jquery.min.js"></script>--%>
    <!-- Bootstrap -->
    <script src="../js/bootstrap/bootstrap.min.js"></script>
    <!-- FastClick -->
    <script src="../js/bootstrap/fastclick.js"></script>
    <!-- NProgress -->
    <script src="../js/bootstrap/nprogress.js"></script>
    <!-- bootstrap-progressbar -->
    <script src="../js/bootstrap/bootstrap-progressbar.min.js"></script>
    <!-- iCheck -->
    <script src="../js/bootstrap/icheck.min.js"></script>
    <!-- bootstrap-daterangepicker -->
    <script src="../js/bootstrap/moment.min.js"></script>
    <script src="../js/bootstrap/daterangepicker.js"></script>
    <!-- bootstrap-wysiwyg -->
    <script src="../js/bootstrap/bootstrap-wysiwyg.min.js"></script>
    <script src="../js/bootstrap/jquery.hotkeys.js"></script>
    <script src="../js/bootstrap/prettify.js"></script>
    <!-- jQuery Tags Input -->
    <script src="../js/bootstrap/jquery.tagsinput.js"></script>
    <!-- Switchery -->
    <script src="../js/bootstrap/switchery.min.js"></script>
    <!-- Select2 -->
    <script src="../js/bootstrap/select2.full.min.js"></script>
    <!-- Parsley -->
    <script src="../js/bootstrap/parsley.min.js"></script>
    <!-- Autosize -->
    <script src="../js/bootstrap/autosize.min.js"></script>
    <!-- jQuery autocomplete -->
    <script src="../js/bootstrap/jquery.autocomplete.min.js"></script>
    <!-- starrr -->
    <script src="../js/bootstrap/starrr.js"></script>
    <!-- Custom Theme Scripts -->
    <script src="../js/bootstrap/custom.min.js"></script>
    <script src="../js/bootbox.min.js"></script>
    <%-- edited --%>

    <%-- end --%>
</body>
</html>
