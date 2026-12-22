<%@ Page Language="C#" AutoEventWireup="true" CodeFile="pending_sales_orders.aspx.cs" Inherits="web_reports_pending_sales_orders" %>
<%@ Register Src="~/web_reports/ReportShell.ascx" TagPrefix="rpt" TagName="Shell" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">
<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Customer Wise Pending Sales Order Report | Invoice Me</title>
    <script type="text/javascript">var REPORT_KEY = "pending-sales-orders";</script>
    <script src="../js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="../js/jquery-2.0.3.js"></script>
    <script type="text/javascript" src="../js/jquery.cookie.js"></script>
    <script src="../js/pagination.js" type="text/javascript"></script>
    <script src="../js/track-batch.js" type="text/javascript"></script>
    <script src="../js/report-view.js" type="text/javascript"></script>

    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <link href="../css/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />
    <link href="../css/bootstrap/mystyle.css" type="text/css" rel="stylesheet" />
    <link href="../css/track-batch.css" type="text/css" rel="stylesheet" />
    <link href="../css/stock-view.css" type="text/css" rel="stylesheet" />
    <link href="../css/report-view.css" type="text/css" rel="stylesheet" />
</head>

<body class="nav-md">
    <form id="form1" runat="server" autocomplete="off">
        <rpt:Shell ID="shell" runat="server" />
    </form>

    <script src="../js/bootstrap/bootstrap.min.js"></script>
    <script src="../js/bootstrap/fastclick.js"></script>
    <script src="../js/bootstrap/nprogress.js"></script>
    <script src="../js/bootstrap/icheck.min.js"></script>
    <script src="../js/bootstrap/custom.min.js"></script>
</body>
</html>
