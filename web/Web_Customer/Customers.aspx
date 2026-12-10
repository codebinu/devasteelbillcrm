<%@ Page Language="C#" AutoEventWireup="true" CodeFile="Customers.aspx.cs" Inherits="Web_Customer_Customers" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Customers | Invoice Me</title>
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
    <!-- Custom Theme Style -->
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />

    <style type="text/css">
        .cl-card { background: #fff; border: 1px solid #e6e9ed; border-radius: 6px; box-shadow: 0 1px 2px rgba(0,0,0,.04); margin-bottom: 15px; }
        .cl-card-head { display: flex; align-items: center; justify-content: space-between; padding: 12px 16px; border-bottom: 1px solid #eef0f3; }
        .cl-card-title { font-size: 15px; font-weight: 600; color: #2a3f54; margin: 0; }
        .cl-count { display: inline-block; min-width: 24px; padding: 2px 8px; margin-left: 8px; border-radius: 10px; background: #eaf1fb; color: #26599b; font-size: 12px; font-weight: 600; text-align: center; }
        .cl-filter { padding: 14px 16px; }
        .cl-filter-bar { display: flex; align-items: center; gap: 8px; }
        .cl-search { position: relative; flex: 1 1 auto; }
        .cl-search .fa { position: absolute; left: 14px; top: 14px; color: #9aa7b4; pointer-events: none; }
        .cl-filter .form-control { height: 40px; border-radius: 6px; box-shadow: none; border-color: #dde2e8; }
        .cl-filter .form-control:focus { border-color: #26b99a; box-shadow: 0 0 0 3px rgba(38,185,154,.12); }
        .cl-search .form-control { padding-left: 38px; background: #f7f9fb; }
        .cl-search .form-control:focus { background: #fff; }
        .cl-filter .btn { height: 40px; margin: 0; border-radius: 6px; padding: 0 18px; }
        .cl-filter-fields { display: flex; flex-wrap: wrap; gap: 12px; margin-top: 12px; padding-top: 12px; border-top: 1px dashed #e6e9ed; }
        .cl-field { flex: 1 1 180px; min-width: 160px; }
        .cl-field label { display: block; font-size: 11px; font-weight: 600; color: #8a97a6; margin-bottom: 4px; text-transform: uppercase; letter-spacing: .4px; }
        .cl-field label .fa { width: 14px; margin-right: 4px; color: #9aa7b4; }
        .cl-field .form-control { height: 36px; font-size: 13px; }
        .cl-perpage { display: flex; align-items: center; font-size: 12px; color: #73879c; }
        .cl-perpage select { margin-left: 6px; height: 28px; border: 1px solid #d5dbe1; border-radius: 4px; background: #fff; }

        .cl-table { width: 100%; margin: 0; border-collapse: separate; border-spacing: 0; }
        .cl-table > thead > tr > th { background: #f7f9fb; color: #73879c; font-size: 12px; font-weight: 600; text-transform: uppercase; letter-spacing: .4px; padding: 10px 16px; border-bottom: 1px solid #e6e9ed; border-top: 0; }
        .cl-table > tbody > tr > td { padding: 12px 16px; vertical-align: middle; border-top: 0; border-bottom: 1px solid #f0f2f5; color: #3d4b5c; }
        .cl-table > tbody > tr:hover > td { background: #f8fbff; }
        .cl-cust { display: flex; align-items: center; }
        .cl-avatar { flex: 0 0 38px; width: 38px; height: 38px; border-radius: 50%; background: #e8f0fb; color: #26599b; font-weight: 700; font-size: 15px; line-height: 38px; text-align: center; margin-right: 12px; }
        .cl-name { font-size: 14px; font-weight: 600; color: #2a3f54; }
        .cl-name:hover { color: #26b99a; text-decoration: none; }
        .cl-sub { font-size: 12px; color: #8a97a6; margin-top: 2px; }
        .cl-tag { display: inline-block; padding: 1px 8px; margin-left: 6px; border-radius: 10px; font-size: 11px; font-weight: 600; vertical-align: middle; }
        .cl-tag-danger { background: #fdecea; color: #c0392b; }
        .cl-tag-warn { background: #fff4e0; color: #b9770e; }
        .cl-addr { min-width: 180px; max-width: 280px; font-size: 13px; }
        .cl-muted { color: #b0bac5; }
        .cl-group { display: inline-block; padding: 2px 10px; border-radius: 4px; background: #f1f3f6; color: #526273; font-size: 12px; font-weight: 600; }
        .cl-balance { font-size: 14px; font-weight: 600; text-align: right; white-space: nowrap; }
        .cl-balance.due { color: #c0392b; }
        .cl-balance.clear { color: #1e9e6a; }
        .cl-table .btn-view { border-radius: 4px; padding: 4px 10px; font-size: 12px; }
        .cl-empty { text-align: center; color: #8a97a6; padding: 30px 0 !important; }
        .cl-pager { text-align: center; padding: 8px 0; }
        @media (max-width: 767px) {
            .cl-filter-bar { flex-wrap: wrap; }
            .cl-search { flex-basis: 100%; }
            .cl-filter-bar .btn { flex: 1 1 0; }
        }
    </style>


    <script type="text/javascript">

        var htm = "";
        var queryParams = {};
        var searchTimer;
        var searchXhr;

        //alert($.cookie("invntrystaffBranchId") + "branchid@customer");
        //alert($.cookie("invntrystaffCountryId") + "cvvcb");

        var BranchId;

        $(document).ready(function () {
            BranchId = $.cookie("invntrystaffBranchId");
            if (!BranchId) {
                location.href = "../dashboard.aspx";
                return false;
            }

            $("#txtSearch").focus();

            $("#txtSearch").on("keydown", function (e) {
                if (e.keyCode === 13) {
                    e.preventDefault();
                    clearTimeout(searchTimer);
                    searchCustomers(1);
                }
            });

            // Live search: wait for a short pause in typing, then search
            $("#txtSearch").on("input", function () {
                clearTimeout(searchTimer);
                searchTimer = setTimeout(function () { searchCustomers(1); }, 400);
            });

            getBranches();
        });

        function getQueryString(key) {
            if (typeof queryParams !== 'undefined' && queryParams && queryParams[key] !== undefined) {
                return queryParams[key];
            }
            var match = new RegExp('[?&]' + key + '=([^&]*)').exec(window.location.search);
            return match ? decodeURIComponent(match[1].replace(/\+/g, ' ')) : undefined;
        }

        // Safe function to highlight matched search terms without regex/null errors
        function getHighlightedValue(searchQuery, value) {
            if (value === null || value === undefined) return "";
            var str = value.toString();
            if (!searchQuery || !searchQuery.toString().trim()) return str;
            var escaped = searchQuery.toString().trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
            try {
                var regex = new RegExp('(' + escaped + ')', 'gi');
                return str.replace(regex, "<span style='color:#a94442;font-weight:bold;'>$1</span>");
            } catch (e) {
                return str;
            }
        }




        // Start loading branches

        function getBranches() {
            $.ajax({
                type: "POST",
                url: "Customers.aspx/getBranches",
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    try {
                        var obj = (typeof msg.d === "string") ? JSON.parse(msg.d) : msg.d;
                        var htm = '<option value="-1" selected="selected">--All Warehouses--</option>';
                        if (Array.isArray(obj)) {
                            $.each(obj, function (i, row) {
                                htm += '<option value="' + row.branch_id + '">' + row.branch_name + '</option>';
                            });
                        }
                        $("#slBranch").html(htm);
                    } catch (e) {
                        console.error("Error parsing branches:", e);
                    }
                    resetFilters();
                    Unloading();
                },
                error: function (xhr, status) {
                    Unloading();
                    console.error("Failed to load branches:", status);
                    resetFilters();
                }
            });
        }
        //end
        // start search customers
        function searchCustomers(page) {
            var filters = {};
            var perpage = $("#slPerpage").val();
            var branchId = $.cookie("invntrystaffBranchId");
            var CountryId = $.cookie("invntrystaffCountryId");

            if ((!branchId || branchId == "undefined" || branchId == "" || branchId == "null") || (!CountryId || CountryId == "undefined" || CountryId == "" || CountryId == "null")) {
                location.href = "../dashboard.aspx";
                return false;
            }
            if ($("#txtSearch").val() != "" && $("#txtSearch").val() != undefined) {
                filters.search = $("#txtSearch").val();
            }
            //if ($("#slBranch").val() != -1) {
            //    if ($("#slBranch").val() != undefined) {
            //        filters.branch = $("#slBranch").val();
            //    } else {
            //        filters.branch = branchId;
            //    }

            //}

            if ($("#SelectLocation").val() != -1 && $("#SelectLocation").val() != undefined) {
                filters.location_id = $("#SelectLocation").val();
            }

            if ($("#selConfirm").val() != -1 && $("#selConfirm").val() != undefined) {
                filters.istoConfirm = $("#selConfirm").val();
            }
            if ($("#slAccountStatus").val() != -1 && $("#slAccountStatus").val() != undefined) {
                filters.account_status = $("#slAccountStatus").val();
            }
            if ($("#slCustomertype").val() != -1 && $("#slCustomertype").val() != undefined) {
                filters.cus_type = $("#slCustomertype").val();
            }
            if (getQueryString("sellerId") != undefined && getQueryString("sellerId") != "" && getQueryString("sellerId") != "0") {
                filters.seller_id = getQueryString("sellerId");
            }

            // alert(JSON.stringify(filters));
            loading();
            if (searchXhr) { searchXhr.abort(); }
            searchXhr = $.ajax({
                type: "POST",
                url: "Customers.aspx/searchCustomers",
                data: JSON.stringify({ page: page, filters: filters, perpage: perpage }),
                contentType: "application/json; charset=utf-8",
                dataType: "json",
                success: function (msg) {
                    try {
                        var obj = (typeof msg.d === "string") ? JSON.parse(msg.d) : msg.d;
                        var count = parseInt(obj.count, 10) || 0;
                        $("#lbltotalRecors").text(count);

                        if (!obj.data || obj.data.length === 0) {
                            $("#tblCustomers tbody").html('<tr><td colspan="8" class="cl-empty">No customers found</td></tr>');
                            Unloading();
                            return;
                        }

                        var rowsHtml = [];
                        var searchQuery = filters.search || "";

                        $.each(obj.data, function (i, row) {
                            var regId = row.cust_reg_id ? row.cust_reg_id.toString() : "";
                            var dispId = regId !== "" ? regId : ("#" + row.cust_id);
                            var custName = row.cust_name ? row.cust_name.toString() : "";
                            var custPhone = row.cust_phone ? row.cust_phone.toString() : "";
                            var custPhone1 = row.cust_phone1 ? row.cust_phone1.toString() : "";
                            var custAddr = row.cust_address ? row.cust_address.toString().trim() : "";
                            var custCity = row.cust_city ? row.cust_city.toString().trim() : "";
                            var custState = row.cust_state ? row.cust_state.toString().trim() : "";
                            var dash = '<span class="cl-muted">-</span>';
                            var outstanding = parseFloat(row.outstanding_amount) || 0;

                            var initial = (custName.trim().charAt(0) || "#").toUpperCase();
                            var viewUrl = 'managecustomers.aspx?cusId=' + row.cust_id;

                            var htm = '<tr><td><div class="cl-cust"><div class="cl-avatar">' + $("<div>").text(initial).html() + '</div><div>';
                            htm += '<a class="cl-name" href="' + viewUrl + '" target="_blank">' + getHighlightedValue(searchQuery, custName) + '</a>';
                            if (outstanding > 0) {
                                htm += '<span class="cl-tag cl-tag-danger">Outstanding</span>';
                            }
                            if (row.is_to_confirm == 1 || row.is_to_confirm === true || row.is_to_confirm === "1") {
                                htm += '<span class="cl-tag cl-tag-warn">To be confirmed</span>';
                            }
                            htm += '<div class="cl-sub">ID: ' + getHighlightedValue(searchQuery, dispId) + '</div>';
                            htm += '</div></div></td>';

                            var phones = [];
                            if (custPhone) { phones.push(getHighlightedValue(searchQuery, custPhone)); }
                            if (custPhone1) { phones.push(getHighlightedValue(searchQuery, custPhone1)); }
                            htm += '<td style="white-space:nowrap;">' + (phones.length ? phones.join('<br />') : dash) + '</td>';
                            htm += '<td class="cl-addr">' + (custAddr ? getHighlightedValue(searchQuery, custAddr) : dash) + '</td>';
                            htm += '<td>' + (custCity ? getHighlightedValue(searchQuery, custCity) : dash) + '</td>';
                            htm += '<td>' + (custState ? custState : dash) + '</td>';

                            htm += '<td>';
                            htm += row.class ? '<span class="cl-group">' + row.class + '</span>' : '<span class="cl-muted">-</span>';
                            htm += '<div class="cl-sub"><span class="fa fa-user" style="margin-right:4px;"></span>' + (row.seller_name ? row.seller_name : '-') + '</div>';
                            htm += '</td>';

                            htm += '<td class="cl-balance ' + (outstanding > 0 ? 'due' : 'clear') + '">' + outstanding.toFixed(2) + '</td>';
                            htm += '<td style="text-align:center;">';
                            htm += '<a href="' + viewUrl + '" class="btn btn-primary btn-view" target="_blank" title="View Details"><i class="fa fa-eye"></i> View</a>';
                            htm += '</td></tr>';

                            rowsHtml.push(htm);
                        });

                        rowsHtml.push('<tr><td colspan="8" class="cl-pager"><div id="divPagination"></div></td></tr>');
                        $('#tblCustomers > tbody').html(rowsHtml.join(""));
                        $('#divPagination').html(paginate(count, perpage, page, "searchCustomers"));
                    } catch (e) {
                        console.error("Error rendering customers table:", e);
                        $("#tblCustomers tbody").html('<tr><td colspan="8" class="cl-empty" style="color:#c0392b;">Error displaying customer list</td></tr>');
                    }
                    Unloading();
                },
                error: function (xhr, status) {
                    if (status === "abort") { return; }
                    Unloading();
                    console.error("Customer search request failed:", status, xhr);
                    $("#tblCustomers tbody").html('<tr><td colspan="8" class="cl-empty" style="color:#c0392b;">Failed to load customer list. Please check your connection.</td></tr>');
                }
            });
        }//end

        function addnewuser() {
            window.location.href = "managecustomers.aspx";
        }



        function resetFilters() {
            var accountStatus = getQueryString("accountStatus");
            var cusType = getQueryString("cusType");
            var confirmCust = getQueryString("cusConfirm");

            if (accountStatus === undefined || accountStatus === null) {
                accountStatus = -1;
            }
            if (cusType === undefined || cusType === null) {
                cusType = -1;
            }
            if (confirmCust === undefined || confirmCust === null) {
                confirmCust = -1;
            }

            $("#txtSearch").val("");
            $("#SelectLocation").val(-1);
            $("#slAccountStatus").val(accountStatus);
            $("#slCustomertype").val(cusType);
            $("#selConfirm").val(confirmCust);
            searchCustomers(1);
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
                                    <label style="font-weight: bold; font-size: 16px;">Customers</label>
                                </div>

                                <div class="col-md-6 col-xs-5">



                                    <div onclick="javascript:addnewuser();" class="btn btn-primary btn-xs pull-right" style=" margin-top:5px"><label style="color: #fff; margin-right: 5px; font-size: 16px;" class="fa fa-plus-square"></label>New Customer</div>
                                  
                                </div>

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
                                <%-- <label style="font-size:16px; font-weight:bold;">Customers</label--%>
                                <%-- <div class="col-xs-12 col-centered col-max">
                                    <button type="button" class="btn btn-warning pull-right" style="font-size: 11px; padding: 4px; font-weight: bold;" onclick="javascript:addnewuser();">
                                        <li class="fa fa-star-o" style="margin-right: 5px;"></li>
                                        New
                                    </button>
                                </div>--%>
                            </div>
                        </div>
                        <div class="clearfix"></div>
                        <div class="row" >
                            <div class="col-md-12 col-sm-12 col-xs-12" >
                                <div class="cl-card cl-filter">
                                    <div class="cl-filter-bar">
                                        <div class="cl-search">
                                            <span class="fa fa-search" aria-hidden="true"></span>
                                            <input type="text" class="form-control" id="txtSearch" placeholder="Search by ID, name, phone, reg id, address or city" autocomplete="off" />
                                        </div>
                                        <button type="button" class="btn btn-success" onclick="javascript:searchCustomers(1);">
                                            <i class="fa fa-search" style="margin-right: 5px;"></i>Search
                                        </button>
                                        <button class="btn btn-default" type="button" onclick="javascript:resetFilters();">
                                            <i class="fa fa-refresh" style="margin-right: 5px;"></i>Reset
                                        </button>
                                    </div>
                                    <div class="cl-filter-fields">
                                        <div class="cl-field">
                                            <label><i class="fa fa-map-marker"></i>Location</label>
                                            <select id="SelectLocation" class="form-control" onchange="searchCustomers(1);" runat="server"></select>
                                        </div>
                                        <div class="cl-field">
                                            <label><i class="fa fa-check-circle-o"></i>Approval Status</label>
                                            <select id="selConfirm" class="form-control" onchange="searchCustomers(1);">
                                                <option value="-1" selected="selected">All customers</option>
                                                <option value="1">Customers to confirm</option>
                                            </select>
                                        </div>
                                        <div class="cl-field">
                                            <label><i class="fa fa-money"></i>Outstanding</label>
                                            <select id="slAccountStatus" class="form-control" onchange="searchCustomers(1);">
                                                <option value="-1" selected="selected">All</option>
                                                <option value="0">No outstanding</option>
                                                <option value="1">Have outstanding</option>
                                            </select>
                                        </div>
                                        <div class="cl-field">
                                            <label><i class="fa fa-users"></i>Price Group</label>
                                            <select class="form-control" id="slCustomertype" onchange="searchCustomers(1);" runat="server"></select>
                                        </div>
                                    </div>
                                </div>
                            </div>
                        </div>
                        <div class="clearfix"></div>

                        <div class="row">
                            <div class="col-md-12 col-sm-12 col-xs-12">
                                <div class="cl-card">
                                    <div class="cl-card-head">
                                        <h2 class="cl-card-title">Customer List<span class="cl-count" id="lbltotalRecors">0</span></h2>
                                        <div class="cl-perpage">
                                            Rows
                                            <select id="slPerpage" onchange="javascript:searchCustomers(1);">
                                                <option value="50">50</option>
                                                <option value="100">100</option>
                                                <option value="200">200</option>
                                            </select>
                                        </div>
                                    </div>
                                    <div style="overflow-x: auto;">
                                            <table id="tblCustomers" class="table cl-table">
                                                <thead>
                                                    <tr>
                                                        <th>Customer</th>
                                                        <th>Phone</th>
                                                        <th>Address</th>
                                                        <th>City</th>
                                                        <th>State</th>
                                                        <th>Group / Sales Rep</th>
                                                        <th style="text-align: right;">Balance</th>
                                                        <th style="text-align: center;">Action</th>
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
