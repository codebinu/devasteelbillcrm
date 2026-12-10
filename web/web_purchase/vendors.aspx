<%@ Page Language="C#" AutoEventWireup="true" CodeFile="vendors.aspx.cs" Inherits="web_purchase_vendors" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>vendors | Invoice Me</title>
    <script src="../js/common.js" type="text/javascript"></script>
    <script src="../js/jquery-2.0.3.js" type="text/javascript"></script>

    <script type="text/javascript" src="../js/pagination.js"></script>
    <script type="text/javascript" src="../js/jquery.cookie.js"></script>


    <!--My Styles-->
    <link href="../css/bootstrap/mystyle.css" rel="stylesheet" />

    <!-- Bootstrap -->
    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <!-- Font Awesome -->
    <link href="../css/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <!-- NProgress -->
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <!-- bootstrap-daterangepicker -->
    <link href="../css/bootstrap/daterangepicker.css" rel="stylesheet" />
    <link href="../css/bootstrap/mystyle.css" rel="stylesheet" />
    <!-- Custom Theme Style -->
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />

    <style type="text/css">
        .cl-card { background: #fff; border: 1px solid #e6e9ed; border-radius: 6px; box-shadow: 0 1px 2px rgba(0,0,0,.04); margin-bottom: 10px; }
        .cl-card-head { display: flex; align-items: center; justify-content: space-between; padding: 8px 14px; border-bottom: 1px solid #eef0f3; }
        .cl-card-title { font-size: 14px; font-weight: 600; color: #2a3f54; margin: 0; }
        .cl-count { display: inline-block; min-width: 24px; padding: 1px 8px; margin-left: 8px; border-radius: 10px; background: #eaf1fb; color: #26599b; font-size: 12px; font-weight: 600; text-align: center; }
        .cl-filter { padding: 10px 14px; }
        .cl-filter-bar { display: flex; align-items: center; gap: 8px; }
        .cl-search { position: relative; flex: 1 1 auto; }
        .cl-search .fa { position: absolute; left: 12px; top: 10px; color: #9aa7b4; pointer-events: none; }
        .cl-filter .form-control { height: 34px; border-radius: 4px; box-shadow: none; border-color: #dde2e8; }
        .cl-filter .form-control:focus { border-color: #26b99a; box-shadow: 0 0 0 3px rgba(38,185,154,.12); }
        .cl-search .form-control { padding-left: 34px; background: #f7f9fb; }
        .cl-search .form-control:focus { background: #fff; }
        .cl-filter .btn { height: 34px; margin: 0; border-radius: 4px; padding: 0 16px; }
        .cl-perpage { display: flex; align-items: center; font-size: 12px; color: #73879c; }
        .cl-perpage select { margin-left: 6px; height: 26px; border: 1px solid #d5dbe1; border-radius: 4px; background: #fff; }

        .cl-table { width: 100%; margin: 0; border-collapse: separate; border-spacing: 0; }
        .cl-table > thead > tr > th { background: #f7f9fb; color: #73879c; font-size: 11px; font-weight: 600; text-transform: uppercase; letter-spacing: .4px; padding: 8px 14px; border-bottom: 1px solid #e6e9ed; border-top: 0; }
        .cl-table > tbody > tr > td { padding: 8px 14px; vertical-align: middle; border-top: 0; border-bottom: 1px solid #f0f2f5; color: #3d4b5c; font-size: 13px; }
        .cl-table > tbody > tr:hover > td { background: #f8fbff; }
        .cl-cust { display: flex; align-items: center; }
        .cl-avatar { flex: 0 0 34px; width: 34px; height: 34px; border-radius: 50%; background: #e8f0fb; color: #26599b; font-weight: 700; font-size: 14px; line-height: 34px; text-align: center; margin-right: 10px; }
        .cl-name { font-size: 14px; font-weight: 600; color: #2a3f54; }
        .cl-name:hover { color: #26b99a; text-decoration: none; }
        .cl-sub { font-size: 12px; color: #8a97a6; margin-top: 1px; }
        .cl-tag { display: inline-block; padding: 1px 8px; margin-left: 6px; border-radius: 10px; font-size: 11px; font-weight: 600; vertical-align: middle; }
        .cl-tag-danger { background: #fdecea; color: #c0392b; }
        .cl-muted { color: #b0bac5; }
        .cl-amt { font-size: 13px; font-weight: 600; text-align: right; white-space: nowrap; }
        .cl-amt.due { color: #c0392b; }
        .cl-amt.ok { color: #1e9e6a; }
        .cl-amt.zero { color: #b0bac5; }
        .cl-actions { white-space: nowrap; text-align: center; }
        .cl-actions .btn { border-radius: 4px; padding: 3px 9px; font-size: 12px; }
        .cl-empty { text-align: center; color: #8a97a6; padding: 26px 0 !important; }
        .cl-pager { text-align: center; padding: 6px 0; }
        @media (max-width: 767px) {
            .cl-filter-bar { flex-wrap: wrap; }
            .cl-search { flex-basis: 100%; }
            .cl-filter-bar .btn { flex: 1 1 0; }
        }

        /* Add supplier popup */
        #popupVendor .modal-header { padding: 10px 16px; }
        #popupVendor .modal-body { padding: 12px 16px 4px; }
        #popupVendor .modal-body .col-md-12 { display: flex; flex-wrap: wrap; align-items: flex-end; padding: 0; }
        #popupVendor form { display: contents; }
        #popupVendor .col-md-12 > .clearfix { display: none; }
        #popupVendor .form-group { width: 50%; padding: 0 8px; margin: 0 0 10px; box-sizing: border-box; }
        #popupVendor .form-group:nth-child(5) { width: 100%; }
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
        }
    </style>


    <script type="text/javascript">

        var htm = "";
        var queryParams = {};
        var BranchId;
        var searchTimer;
        var searchXhr;
        var CountryId = $.cookie("invntrystaffCountryId");
        $(document).ready(function () {
            BranchId = $.cookie("invntrystaffBranchId");
            if (!BranchId) {
                location.href = "dashboard.aspx";
                return false;
            }

            $("#txtSearch").on("keydown", function (e) {
                if (e.keyCode === 13) {
                    e.preventDefault();
                    clearTimeout(searchTimer);
                    searchSuppliers(1);
                }
            });
            // Live search: wait for a short pause in typing, then search
            $("#txtSearch").on("input", function () {
                clearTimeout(searchTimer);
                searchTimer = setTimeout(function () { searchSuppliers(1); }, 400);
            });
            resetFilters();
        });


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

        // start search vendors
        function searchSuppliers(page) {
            var filters = {};
            var perpage = $("#slPerpage").val();
            if ((!BranchId || BranchId == "undefined" || BranchId == "" || BranchId == "null") || (!CountryId || CountryId == "undefined" || CountryId == "" || CountryId == "null")) {
                location.href = "../dashboard.aspx";
                return false;
            }
            if ($("#txtSearch").val() != "" && $("#txtSearch").val() != undefined) {
                filters.search = $("#txtSearch").val();
            }

            // alert(JSON.stringify(filters));
            loading();
            if (searchXhr) { searchXhr.abort(); }
            searchXhr = $.ajax({
                type: "POST",
                url: "vendors.aspx/searchSuppliers",
                data: "{'page':" + page + ",'filters':" + JSON.stringify(filters) + ",'perpage':'" + perpage + "'}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    Unloading();
                    var obj = JSON.parse(msg.d);
                    var count = obj.count;
                    $("#lbltotalRecors").text(count);
                    var rowsHtml = [];
                    var q = filters.search;
                    var dash = '<span class="cl-muted">-</span>';
                    var amt = function (v, cls) { return '<td class="cl-amt ' + (v > 0 ? cls : 'zero') + '">' + (v > 0 ? v : '0') + '</td>'; };
                    $.each(obj.data || [], function (i, row) {
                        var name = row.vn_name ? row.vn_name.toString() : "";
                        var balance = parseFloat(row.vn_balance) || 0;
                        var phones = [];
                        if (row.vn_phone1) { phones.push(getHighlightedValue(q, row.vn_phone1.toString())); }
                        if (row.vn_phone2) { phones.push(getHighlightedValue(q, row.vn_phone2.toString())); }
                        var viewUrl = 'managevendor.aspx?vendorId=' + row.vn_id;
                        var htm = '<tr><td><div class="cl-cust"><div class="cl-avatar">' + $("<div>").text((name.trim().charAt(0) || "#").toUpperCase()).html() + '</div><div>';
                        htm += '<a class="cl-name" href="' + viewUrl + '">' + getHighlightedValue(q, name) + '</a>';
                        if (balance > 0) {
                            htm += '<span class="cl-tag cl-tag-danger">Outstanding</span>';
                        }
                        htm += '<div class="cl-sub">ID: ' + getHighlightedValue(q, row.vn_id.toString()) + '</div></div></div></td>';
                        htm += '<td style="white-space:nowrap;">' + (phones.length ? phones.join('<br />') : dash) + '</td>';
                        htm += '<td>' + (row.vn_city ? getHighlightedValue(q, row.vn_city.toString()) : dash) + '</td>';
                        htm += '<td>' + (row.vn_state ? $("<div>").text(row.vn_state).html() : dash) + '</td>';
                        htm += '<td>' + (row.vn_gst ? $("<div>").text(row.vn_gst).html() : dash) + '</td>';
                        htm += amt(balance < 0 ? -balance : 0, 'ok');
                        htm += amt(balance > 0 ? balance : 0, 'due');
                        htm += '<td class="cl-actions">';
                        htm += '<a href="' + viewUrl + '" class="btn btn-primary" title="View"><i class="fa fa-eye"></i></a> ';
                        htm += '<a href="javascript:void(0);" class="btn btn-danger" title="Delete" onclick="deleteVendor(' + row.vn_id + ')"><i class="fa fa-trash-o"></i></a>';
                        htm += '</td></tr>';
                        rowsHtml.push(htm);
                    });
                    if (rowsHtml.length === 0) {
                        $("#tblvendors > tbody").html('<tr><td colspan="8" class="cl-empty">No suppliers found</td></tr>');
                        return;
                    }
                    rowsHtml.push('<tr><td colspan="8" class="cl-pager"><div id="divPagination"></div></td></tr>');
                    $('#tblvendors > tbody').html(rowsHtml.join(""));
                    $('#divPagination').html(paginate(obj.count, perpage, page, "searchSuppliers"));
                  

                },
                error: function (xhr, status) {
                    if (status === "abort") { return; }
                    Unloading();
                    // alert("fail" + status + ":::" + xhr.d);
                    alert("Internet Problem..!");
                }
            });
        }//end


        function resetFilters() {
            $("#txtSearch").val("");
            searchSuppliers(1);
        }

        //Add vendor
        function addVendorDetails() {
            sqlInjection();
            var Name = $("#txtName").val();
            var mobile = $("#txtPhone1").val();
            var gstNumber = $("#vn_gst").length ? $("#vn_gst").val() : $("#txtGstNo").val();
            var panNumber = $("#vn_pan").val();
            var pinNumber = $("#vn_pin").val();
            var telephone = $("#txtPhone2").val();
            var Emailid = $("#txtEmailid").val();
            var Address = $("#txtAddress").val();
            var City = $("#txtCity").val();
            var State = $("#txtState").val();
            var Country = $("#txtCountry").val();

            if (Name == "") {
                alert("Enter Name");
                $("#txtName").focus();
                return false;
            }
            if (mobile == "") {
                alert("Enter phone number");
                $("#txtPhone1").focus();
                return false;
            }
            if (Address == "") {
                alert("Enter Address");
                $("#txtAddress").focus();
                return false;
            }
            if (City == "") {
                alert("Enter city");
                $("#txtCity").focus();
                return false;
            }
            if (Country == "") {
                alert("Enter country");
                $("#txtCountry").focus();
                return false;
            }
           
            loading();
            $.ajax({
                type: "POST",
                url: "vendors.aspx/addVendorDetails",
                data: "{'Name':'" + Name + "','mobile':'" + mobile + "','telephone':'" + telephone + "','Emailid':'" + Emailid + "','Address':'" + Address + "','City':'" + City + "','State':'" + State + "','Country':'" + Country + "','gst':'" + gstNumber + "','pan':'" + panNumber + "','pin':'" + pinNumber + "','vn_gst':'" + gstNumber + "','vn_pan':'" + panNumber + "','vn_pin':'" + pinNumber + "'}",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    // alert(msg.d);
                    //alert("Success");
                    Unloading();
                    //return;
                    
                    if (msg.d == "Y") {
                        alert("Supplier has been saved");
                        clearVendorDetails();
                        popupclose('popupVendor');
                        searchSuppliers(1);
                        return false;
                    } else {
                        alert("There is an error...");
                    }

                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem..!");
                    return false;
                }
            });

        }
        //popupclose
        function popupclose(divid) {
            $("#" + divid).modal('hide');
        }

        function clearVendorDetails() {
            $("#txtName").val("");
            $("#txtPhone1").val("");
            $("#txtPhone2").val("");
            $("#txtEmailid").val("");
            //$("#comboUsertype").val("1");
            $("#txtAddress").val("");
            $("#txtCity").val("");
            $("#txtState").val("");
            $("#txtCountry").val("");
            $("#vn_gst").val("");
            $("#vn_pan").val("");
            $("#vn_pin").val("");
          //  $("#popupVendor").modal('hide');
        }

        function deleteVendor(id) {
            var r;  //confirm("Do you want to deacvtivate the member or not?");
            r = confirm("Do You want to Delete the vendor?");
            if (r == true) {

                sqlInjection();

                loading();

                $.ajax({
                    type: "POST",
                    url: "vendors.aspx/deleteVendor",
                    data: "{'vendor_id':'" + id + "'}",
                    contentType: "application/json; charset=utf-8",
                    dataType: "json",
                    success: function (msg) {
                        // alert(msg.d);
                        //alert("Success");
                        Unloading();
                        //return;
                        if (msg.d == "Y") {
                           bootbox. alert("Supplier Deleted Successfully");
                           searchSuppliers(1);

                        }
                        else if (msg.d == "E") {
                            alert("Supplier Reference Found,Can't Delete");
                            return false;
                        }
                        else {
                            alert("Supplier Deletion Failed");

                        }

                    },
                    error: function (xhr, status) {
                        Unloading();
                        alert("Internet Problem");
                    }
                });
            }
            else {

                return;
            }
        }

    </script>
</head>
<body class="nav-md">
    <form id="form1" runat="server">
        <div class="container body">
            <div class="main_container">
                <div class="col-md-3 left_col">
                    <div class="left_col scroll-view">
                        <div class="navbar nav_title" style="border: 0;">
                            <a href="../index.html" class="site_title">
                                <!--<i class="fa fa-paw"></i>-->
                                <span>Invoice</span></a>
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
                            <a data-toggle="tooltip" data-placement="top" title="Logout">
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
                                <div class="col-md-6 col-xs-6">
                                    <label style="font-weight: bold; font-size: 16px;">Suppliers</label>
                                </div>
                                  <div class="col-md-6 col-xs-6" data-toggle="modal" data-target="#popupVendor" onclick="clearVendorDetails();">
                                <div class="btn btn-primary btn-sm pull-right" style="margin-top:5px"><i class="fa fa-plus" style="margin-right: 5px;"></i>Add Supplier</div>
                                      </div>
                                <%--<div class="col-md-6 col-xs-5" >
                                    <label class="fa fa-plus-square pull-right" style="text-align: right; font-size: 12px; color: green; cursor: pointer;">
                                        <label style="margin-left: 4px; cursor: pointer;">Add Supplier</label></label>
                                </div>--%>

                            </div>

                        </nav>
                    </div>
                </div>
                <!-- /top navigation -->


                <!-- page content -->
                <div class="right_col" role="main">
                    <div class="">
                        <div class="page-title">
                            <div class="title_left" style="width: 100%;">
                            </div>
                        </div>
                        <div class="clearfix"></div>
                        <div class="row">
                            <div class="col-md-12 col-sm-12 col-xs-12">
                                <div class="cl-card cl-filter">
                                    <div class="cl-filter-bar">
                                        <div class="cl-search">
                                            <span class="fa fa-search" aria-hidden="true"></span>
                                            <input type="text" class="form-control" id="txtSearch" placeholder="Search by supplier ID, name, phone or city" autocomplete="off" />
                                        </div>
                                        <button type="button" class="btn btn-success" onclick="javascript:searchSuppliers(1);">
                                            <i class="fa fa-search" style="margin-right: 5px;"></i>Search
                                        </button>
                                        <button class="btn btn-default" type="button" onclick="javascript:resetFilters();">
                                            <i class="fa fa-refresh" style="margin-right: 5px;"></i>Reset
                                        </button>
                                    </div>
                                </div>
                            </div>
                        </div>
                        <div class="clearfix"></div>

                        <div class="row">
                            <div class="col-md-12 col-sm-12 col-xs-12">
                                <div class="cl-card">
                                    <div class="cl-card-head">
                                        <h2 class="cl-card-title">Suppliers<span class="cl-count" id="lbltotalRecors">0</span></h2>
                                        <div class="cl-perpage">
                                            Rows
                                            <select id="slPerpage" onchange="javascript:searchSuppliers(1);">
                                                <option value="50">50</option>
                                                <option value="100">100</option>
                                                <option value="200">200</option>
                                            </select>
                                        </div>
                                    </div>
                                    <div style="overflow-x: auto;">
                                        <table id="tblvendors" class="table cl-table">
                                            <thead>
                                                <tr>
                                                    <th>Supplier</th>
                                                    <th>Phone</th>
                                                    <th>City</th>
                                                    <th>State</th>
                                                    <th>GST No</th>
                                                    <th style="text-align: right;">Wallet</th>
                                                    <th style="text-align: right;">Outstanding</th>
                                                    <th style="text-align: center;">Actions</th>
                                                </tr>
                                            </thead>
                                            <tbody></tbody>
                                        </table>
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>
                    <!-- /page content -->

                    <%-- start popup starts for add new user --%>
                    <div class="modal fade" id="popupVendor" role="dialog">
                        <div class="modal-dialog modal-md" >
                            <div class="modal-content">
                                <div class="modal-header">
                                    <button type="button" class="close" onclick="javascript:popupclose('popupVendor');">&times;</button>
                                    <div class="col-md-6 col-sm-6 col-xs-8">
                                        <h4 class="modal-title">Add Supplier</h4>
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
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="text" id="txtName" placeholder="Enter Name" required="required" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>



                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                        Mobile<span class="required">*</span>
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="number" id="txtPhone1" placeholder="Enter Mobile Number" required="required" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>
                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                        Telephone
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="number" id="txtPhone2" style="padding: 0px; text-indent: 3px;" placeholder="Enter Telephone Number" required="required" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>
                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                        Email
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="text" id="txtEmailid" placeholder="Enter Email" required="required" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>
                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                        Address<span class="required">*</span>
                                                    </label>
                                                  <div class="col-md-7 col-sm-6 col-xs-12">
                                                                <textarea class="form-control" rows="3" placeholder="Enter Address" id="txtAddress" style="margin: 0px -0.375px 0px 0px; width: 100%; height: 70px; resize: none"></textarea>
                                                            </div>
                                                </div>

                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                        City<span class="required">*</span>
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="text" id="txtCity" placeholder="Enter City" required="required" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>

                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                        State
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="text" id="txtState" style="padding: 0px; text-indent: 3px;" placeholder="Enter State" required="required" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>
                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="first-name">
                                                        Country<span class="required">*</span>
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="text" id="txtCountry" placeholder="Enter Country" required="required" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>
                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="vn_gst">
                                                        GST No
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="text" id="vn_gst" placeholder="Enter GST Number" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>
                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="vn_pan">
                                                        PAN
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="text" id="vn_pan" placeholder="Enter PAN Number" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>
                                                <div class="form-group">
                                                    <label class="control-label col-md-3 col-sm-3 col-xs-12" for="vn_pin">
                                                        PIN
                                                    </label>
                                                    <div class="col-md-7 col-sm-6 col-xs-12">
                                                        <input type="text" id="vn_pin" placeholder="Enter PIN Code" class="form-control col-md-7 col-xs-12" />
                                                    </div>
                                                </div>

                                                
                                            </form>
                                            <div class="clearfix"></div>

                                            <div class="ln_solid"></div>
                                            <div class="form-group" id="vnModalActions">
                                                <div class="col-md-6 col-sm-6 col-xs-12 col-md-offset-3">
                                                    <div id="btnUserDetailsAction">
                                                        <div class="btn btn-success mybtnstyl" onclick="javascript:addVendorDetails();">SAVE</div>
                                                    </div>
                                                    <div onclick="javascript:clearVendorDetails();" class="btn btn-danger mybtnstyl">CANCEL</div>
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
                <!-- footer content -->
                <footer>
                    <div class="pull-right">
                        Copyright 2017 ©
                    </div>
                    <div class="clearfix"></div>
                </footer>
                <!-- /footer content -->

            </div>
        </div>
    </form>

    <!-- jQuery -->
    <%--<script src="js/bootstrap/jquery.min.js"></script>--%>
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
