<%@ Control Language="C#" ClassName="web_reports_ReportShell" %>
<%-- Shared markup of the report pages (one .aspx per report in web/web_reports). The page supplies the report key (var REPORT_KEY) and its own page methods. --%>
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
                        <div class="col-md-8 col-xs-8">
                            <label style="font-weight: bold; font-size: 16px;" id="lblTitle">Report</label>
                        </div>
                    </div>
                </nav>
            </div>
        </div>

        <div class="right_col" role="main">
            <div class="clearfix"></div>

            <%-- Mandatory filters: warehouse and date range --%>
            <div class="x_panel">
                <div class="x_content">
                    <div class="rv-desc tb-muted" id="lblDesc"></div>
                    <div class="rv-main">
                        <div class="rv-field rv-wh">
                            <label for="slWarehouse">Warehouse <span class="rv-req">*</span></label>
                            <select id="slWarehouse" class="form-control">
                                <option value="all">All Warehouses</option>
                            </select>
                        </div>
                        <div class="rv-field">
                            <label for="txtFrom"><span id="lblDateFrom">Date</span> from <span class="rv-req">*</span></label>
                            <input type="date" class="form-control" id="txtFrom" />
                        </div>
                        <div class="rv-field">
                            <label for="txtTo">to <span class="rv-req">*</span></label>
                            <input type="date" class="form-control" id="txtTo" />
                        </div>
                        <div class="rv-field rv-actions">
                            <button type="button" class="btn btn-success" onclick="RV.run();"><i class="fa fa-search"></i> Search</button>
                            <button type="button" class="btn btn-primary" id="btnExport" onclick="RV.exportExcel();"><i class="fa fa-file-excel-o"></i> Export to Excel</button>
                        </div>
                    </div>
                    <div class="alert alert-danger rv-msg" id="divMsg" style="display: none"></div>
                </div>
            </div>

            <%-- Summary of everything that matches the filters --%>
            <div class="sv-cards" id="divCards"></div>

            <%-- Other filters --%>
            <div class="x_panel sv-filter">
                <div class="x_content">
                    <div class="row" id="divFilters">
                        <div class="col-md-4 col-sm-12 col-xs-12 form-group">
                            <label for="txtSearch">Search</label>
                            <div class="input-group">
                                <span class="input-group-addon"><i class="fa fa-search"></i></span>
                                <input type="text" class="form-control" id="txtSearch" />
                            </div>
                        </div>
                    </div>
                    <div class="row">
                        <div class="col-md-12" style="text-align: right;">
                            <button type="button" class="btn btn-default" onclick="RV.clear();"><i class="fa fa-times"></i> Clear Filters</button>
                            <button type="button" class="btn btn-default" onclick="RV.reload();"><i class="fa fa-refresh"></i> Refresh</button>
                        </div>
                    </div>
                </div>
            </div>

            <%-- Result --%>
            <div class="x_panel">
                <div class="x_title" style="margin-bottom: 0;">
                    <div class="col-md-6 col-sm-6 col-xs-12">
                        <strong>Results</strong>
                        <span class="badge" style="background: #d00101; margin-left: 5px;" id="txtTotal"></span>
                        <span class="tb-muted tb-small" id="lblScope" style="margin-left: 8px;"></span>
                    </div>
                    <div class="col-md-6 col-sm-6 col-xs-12" style="text-align: right;">
                        <span class="tb-muted tb-small">Rows per page</span>
                        <select id="slPerpage" onchange="RV.changePerPage();" class="input-sm">
                            <option value="25" selected="selected">25</option>
                            <option value="50">50</option>
                            <option value="100">100</option>
                        </select>
                    </div>
                    <div class="clearfix"></div>
                </div>
                <div class="x_content sv-scroll">
                    <table id="tblReport" class="table table-hover tb-table sv-table rv-table">
                        <thead></thead>
                        <tbody></tbody>
                    </table>
                </div>
                <div class="tb-pager" style="padding: 10px 14px;">
                    <div class="tb-muted tb-small" id="divRange"></div>
                    <div id="divPagination"></div>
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
