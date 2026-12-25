<%@ Page Language="C#" AutoEventWireup="true" CodeFile="dashboard.aspx.cs" Inherits="dashboard" EnableSessionState="false" %>
<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Dashboard | Invoice Me</title>
    <script src="js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="js/jquery-2.0.3.js"></script>
    <script type="text/javascript" src="js/jquery.cookie.js"></script>
    <%-- Starts asking for the figures at once, while the rest of the page is still loading. --%>
    <script type="text/javascript" src="js/dashboard.js"></script>

    <link href="css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <link href="css/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <link href="css/bootstrap/nprogress.css" rel="stylesheet" />
    <link href="css/bootstrap/custom.min.css" rel="stylesheet" />
    <link href="css/dashboard.css" rel="stylesheet" />
</head>

<body class="nav-md">
    <div class="container body">
        <div class="main_container">
            <div class="col-md-3 left_col">
                <div class="left_col scroll-view">
                    <div class="navbar nav_title" style="border: 0;"></div>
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
                            <div class="col-md-6 col-xs-6">
                                <label style="font-weight: bold; font-size: 16px;">Dashboard</label>
                            </div>
                        </div>
                    </nav>
                </div>
            </div>

            <div class="right_col db-page" role="main">

                <%-- Hero: greeting, warehouse and the quick actions used most --%>
                <div class="db-hero">
                    <div class="db-hero-text">
                        <div class="db-hello"><span id="dbGreeting">Welcome</span><span id="dbUser"></span></div>
                        <div class="db-sub"><i class="fa fa-calendar-o"></i> <span id="dbToday"></span><span class="db-dot">&middot;</span><span id="dbAsOf" class="db-muted">Loading figures&hellip;</span></div>
                    </div>
                    <div class="db-hero-wh">
                        <label for="comboBranchName">Warehouse</label>
                        <div class="db-wh-row">
                            <select class="form-control" id="comboBranchName"></select>
                            <button type="button" class="btn btn-default" id="btnRefresh" title="Refresh the figures"><i class="fa fa-refresh"></i></button>
                        </div>
                    </div>
                    <div class="db-hero-actions">
                        <a class="db-btn db-btn-primary" href="web_sales/new_sales_order.aspx"><i class="fa fa-plus"></i> New Sales Order</a>
                        <a class="db-btn" href="web_sales/sales_order_list.aspx"><i class="fa fa-list-alt"></i> Sales Orders</a>
                        <a class="db-btn" href="web_production/start_production.aspx"><i class="fa fa-industry"></i> Production Queue</a>
                        <a class="db-btn" href="web_reports/stock_view.aspx" data-perm="13"><i class="fa fa-cubes"></i> Stock View</a>
                    </div>
                </div>

                <div id="dbNotice" class="alert alert-warning db-notice" style="display: none;"></div>

                <%-- Key figures of the selected warehouse --%>
                <div class="db-cards">
                    <a class="db-card c-blue" id="cardOrdersMonth" href="web_sales/sales_order_list.aspx">
                        <div class="db-card-ico"><i class="fa fa-clipboard"></i></div>
                        <div class="db-card-l">Sales orders this month</div>
                        <div class="db-card-v" id="vOrdersMonth"><span class="db-skel"></span></div>
                        <div class="db-card-s" id="sOrdersMonth">&nbsp;</div>
                    </a>
                    <a class="db-card c-green" id="cardInvToday" href="web_sales/orders.aspx">
                        <div class="db-card-ico"><i class="fa fa-file-text-o"></i></div>
                        <div class="db-card-l">Invoiced today</div>
                        <div class="db-card-v" id="vInvToday"><span class="db-skel"></span></div>
                        <div class="db-card-s" id="sInvToday">&nbsp;</div>
                    </a>
                    <a class="db-card c-teal" id="cardInvMonth" href="web_sales/orders.aspx">
                        <div class="db-card-ico"><i class="fa fa-line-chart"></i></div>
                        <div class="db-card-l">Invoiced this month</div>
                        <div class="db-card-v" id="vInvMonth"><span class="db-skel"></span></div>
                        <div class="db-card-s" id="sInvMonth">&nbsp;</div>
                    </a>
                    <a class="db-card c-amber" id="cardAwaiting" href="web_sales/orders.aspx">
                        <div class="db-card-ico"><i class="fa fa-truck"></i></div>
                        <div class="db-card-l">Invoices awaiting delivery</div>
                        <div class="db-card-v" id="vAwaiting"><span class="db-skel"></span></div>
                        <div class="db-card-s">Dispatched, not yet delivered</div>
                    </a>
                    <a class="db-card c-red" id="cardOutstanding" href="web_sales/orders.aspx?paymentStatus=2">
                        <div class="db-card-ico"><i class="fa fa-inr"></i></div>
                        <div class="db-card-l">Outstanding to collect</div>
                        <div class="db-card-v" id="vOutstanding"><span class="db-skel"></span></div>
                        <div class="db-card-s" id="sOutstanding">&nbsp;</div>
                    </a>
                    <a class="db-card c-purple" id="cardPurchases" href="web_purchase/listPurchaseEntries.aspx" data-perm="4">
                        <div class="db-card-ico"><i class="fa fa-shopping-basket"></i></div>
                        <div class="db-card-l">Purchases this month</div>
                        <div class="db-card-v" id="vPurchases"><span class="db-skel"></span></div>
                        <div class="db-card-s" id="sPurchases">&nbsp;</div>
                    </a>
                    <a class="db-card c-orange" id="cardLow" href="web_inventory/warehousemanagement.aspx?stock=2" data-perm="13">
                        <div class="db-card-ico"><i class="fa fa-level-down"></i></div>
                        <div class="db-card-l">Low stock items</div>
                        <div class="db-card-v" id="vLow"><span class="db-skel"></span></div>
                        <div class="db-card-s">Below the reorder level</div>
                    </a>
                    <a class="db-card c-indigo" id="cardIntra" href="web_sales/intra_stock_receive.aspx" data-perm="7">
                        <div class="db-card-ico"><i class="fa fa-random"></i></div>
                        <div class="db-card-l">Transfers to receive</div>
                        <div class="db-card-v" id="vIntra"><span class="db-skel"></span></div>
                        <div class="db-card-s">Intra stock, in transit to this warehouse</div>
                    </a>
                    <a class="db-card c-cyan" id="cardQr" href="web_inventory/qr_manager.aspx" data-perm="12">
                        <div class="db-card-ico"><i class="fa fa-qrcode"></i></div>
                        <div class="db-card-l">QR codes mapped</div>
                        <div class="db-card-v" id="vQr"><span class="db-skel"></span></div>
                        <div class="db-card-s" id="sQr">&nbsp;</div>
                    </a>
                </div>

                <%-- Order pipeline and the latest orders --%>
                <div class="db-grid-2">
                    <div class="db-panel">
                        <div class="db-panel-h"><i class="fa fa-tasks"></i> Sales order pipeline <a class="db-more" href="web_sales/sales_order_list.aspx" id="lnkAllOrders">All orders <i class="fa fa-angle-right"></i></a></div>
                        <div class="db-panel-b" id="dbPipeline"><div class="db-empty"><span class="db-skel db-skel-block"></span></div></div>
                    </div>
                    <div class="db-panel">
                        <div class="db-panel-h"><i class="fa fa-clock-o"></i> Latest sales orders <a class="db-more" href="web_sales/sales_order_list.aspx">View all <i class="fa fa-angle-right"></i></a></div>
                        <div class="db-panel-b db-nopad" id="dbRecent"><div class="db-empty"><span class="db-skel db-skel-block"></span></div></div>
                    </div>
                </div>

                <%-- Quick links, grouped like the menu --%>
                <div class="db-section-h"><i class="fa fa-th-large"></i> Quick access</div>
                <div class="db-grid-3">
                    <div class="db-panel">
                        <div class="db-panel-h"><i class="fa fa-bar-chart"></i> Reports</div>
                        <div class="db-links">
                            <a href="web_reports/daily_sales_register.aspx" data-perm="27"><i class="fa fa-calendar-check-o"></i> Daily Sales Register</a>
                            <a href="web_reports/sales_register.aspx" data-perm="27"><i class="fa fa-file-text-o"></i> Sales Register</a>
                            <a href="web_reports/purchase_register.aspx" data-perm="39"><i class="fa fa-file-text"></i> Purchase Register</a>
                            <a href="web_reports/asm_item_sales.aspx" data-perm="28"><i class="fa fa-user"></i> ASM Wise Item Sales</a>
                            <a href="web_reports/dispatch_consolidated.aspx" data-perm="27"><i class="fa fa-truck"></i> Dispatch Consolidated</a>
                            <a href="web_reports/loading_plan.aspx" data-perm="27"><i class="fa fa-th-list"></i> Loading Plan</a>
                            <a href="web_reports/production_list.aspx" data-perm="27"><i class="fa fa-industry"></i> Production List</a>
                            <a href="web_reports/sales_order_status_report.aspx" data-perm="27"><i class="fa fa-tasks"></i> Sales Order Status</a>
                            <a href="web_reports/pending_sales_orders.aspx" data-perm="27"><i class="fa fa-hourglass-half"></i> Pending Sales Orders</a>
                            <a href="web_reports/manufacturing_report.aspx" data-perm="27"><i class="fa fa-cogs"></i> Manufacturing Report</a>
                            <a href="web_reports/profitability_report.aspx" data-perm="45"><i class="fa fa-percent"></i> Profitability (Invoice Wise)</a>
                        </div>
                    </div>
                    <div class="db-panel">
                        <div class="db-panel-h"><i class="fa fa-sitemap"></i> Stock &amp; inventory</div>
                        <div class="db-links">
                            <a href="web_reports/stock_view.aspx" data-perm="13"><i class="fa fa-cubes"></i> Stock View</a>
                            <a href="web_reports/track_batch.aspx" data-perm="4"><i class="fa fa-search"></i> Track Batch</a>
                            <a href="web_inventory/warehousemanagement.aspx" data-perm="13"><i class="fa fa-archive"></i> Items Management</a>
                            <a href="web_inventory/itemmaster.aspx"><i class="fa fa-tag"></i> Item Master</a>
                            <a href="web_inventory/batchmastermanagement.aspx"><i class="fa fa-barcode"></i> Batch Master Management</a>
                            <a href="web_inventory/billofmaterial.aspx"><i class="fa fa-sitemap"></i> Bill of Material</a>
                            <a href="web_inventory/warehouse.aspx"><i class="fa fa-home"></i> Warehouses</a>
                            <a href="web_sales/stock_transfer_list.aspx" data-perm="7"><i class="fa fa-exchange"></i> Inter-warehouse Transfers</a>
                            <a href="web_sales/intra_stock_transfer_list.aspx" data-perm="7"><i class="fa fa-random"></i> Intra Stock Transfers</a>
                            <a href="web_inventory/qr_manager.aspx" data-perm="12"><i class="fa fa-qrcode"></i> QR Manager</a>
                        </div>
                    </div>
                    <div class="db-panel">
                        <div class="db-panel-h"><i class="fa fa-users"></i> People, purchase &amp; setup</div>
                        <div class="db-links">
                            <a href="Web_Customer/Customers.aspx"><i class="fa fa-users"></i> Customers</a>
                            <a href="Web_Customer/managecustomers.aspx"><i class="fa fa-user-plus"></i> New Customer</a>
                            <a href="web_purchase/vendors.aspx"><i class="fa fa-building-o"></i> Suppliers</a>
                            <a href="web_purchase/purchaseentry.aspx"><i class="fa fa-plus-square-o"></i> New Purchase Entry</a>
                            <a href="web_purchase/listPurchaseEntries.aspx" data-perm="4"><i class="fa fa-shopping-basket"></i> Purchases</a>
                            <a href="web_purchase/PurchasePaymentOverview.aspx"><i class="fa fa-money"></i> Payment Against Purchase</a>
                            <a href="web_opcenter/users.aspx"><i class="fa fa-user"></i> Users</a>
                            <a href="web_reports/import_SalesVouchers.aspx"><i class="fa fa-upload"></i> Export to Tally</a>
                            <a href="web_inventory/manageTax.aspx"><i class="fa fa-percent"></i> Manage Tax</a>
                            <a href="settings.aspx"><i class="fa fa-gears"></i> Settings</a>
                        </div>
                    </div>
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

    <script src="js/bootstrap/bootstrap.min.js"></script>
    <script src="js/bootstrap/fastclick.js"></script>
    <script src="js/bootstrap/nprogress.js"></script>
    <script src="js/bootstrap/custom.min.js"></script>
</body>
</html>
