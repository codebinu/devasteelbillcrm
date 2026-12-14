<%@ Page Language="C#" AutoEventWireup="true" CodeFile="normalBillreceipt.aspx.cs" Inherits="sales_normalBillreceipt" %>

<!DOCTYPE html>

<html xmlns="http://www.w3.org/1999/xhtml">

<head id="Head1" runat="server">
    <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
    <title>Invoice Me</title>
    <script src="../js/common.js" type="text/javascript"></script>
    <script type="text/javascript" src="../js/jquery-2.0.3.js"></script>
    <script type="text/javascript" src="../js/jquery.cookie.js"></script>
    <!-- Bootstrap -->
    <link href="../css/bootstrap/bootstrap.min.css" rel="stylesheet" />
    <!-- Font Awesome -->
    <link href="../css/font-awesome/css/font-awesome.min.css" rel="stylesheet" />
    <!-- NProgress -->
    <link href="../css/bootstrap/nprogress.css" rel="stylesheet" />
    <!-- Custom Theme Style -->
    <link href="../css/bootstrap/custom.min.css" rel="stylesheet" />
    <!--My Styles-->
    <link href="../css/bootstrap/mystyle.css" type="text/css" rel="stylesheet" />

    <style media="print">
        @page
        {
            size: auto;
            margin: 0;
        }
        thead {display: table-header-group;}
        #tblOrderDetails {
            border-collapse: collapse !important;
            border: 1px solid #000000 !important;
        }
        #tblOrderDetails th,
        #tblOrderDetails td {
            border: 1px solid #000000 !important;
        }
        #tblOrderDetails table {
            border-collapse: collapse !important;
            border: none !important;
        }
        #tblOrderDetails table td {
            border-top: none !important;
            border-bottom: none !important;
            border-left: none !important;
            border-right: 1px solid #000000 !important;
        }
        #tblOrderDetails table td:last-child {
            border-right: none !important;
        }
    </style>

    <script type="text/javascript">

        $(document).ready(function () {
            showBillReceipt();
        });

        function sendPdfmail(billno) {
            //var jSon = JSON.stringify({ htm: $("#divReceiptDetails").html() });
            //,'mailid': 'fredpjoseph@yahoo.com'
            //billreceipt.aspx/SendPDFAttchedMail

            //alert(jSon);
            $.ajax({
                type: "POST",
                url: "../wm/sendpdfmail.asmx/sendmail",
                data: "{'billno':'" + billno + "','email':'testp7741@gmail.com'}",
                contentType: "application/json; charset=utf-8",
                datatype: "json",
                success: function (msg) {
                    //alert(msg.d)
                },
                error: function (xhr, status) {
                    alert(status);
                }

            });
        }

        function showBillReceipt() {
            var billno = getQueryString("orderId");
            // alert(billno);
            if (!billno || billno == "" || billno == 0) {
                location.href = "../login.aspx";
                return false;
            }

            loading();
            $.ajax({
                type: "POST",
                url: "normalBillreceipt.aspx/showBillReceipt",
                data: "{'billno':'" + billno + "'}",
                contentType: "application/json; charset=utf-8",
                datatype: "json",
                success: function (msg) {

                    var htm = "";
                    //showing div
                    $("#divReceiptDetails").show();
                    Unloading();
                    // console.log(msg.d);
                    var obj = JSON.parse(msg.d);
                    var docTitle = obj.order[0].is_transfer == 1 ? "Stock Transfer Invoice" : "Tax Invoice";
                    $("#lblDocTitle").text(docTitle.toUpperCase());
                    // console.log(obj);
                    // setting order details

                    // adding order items
                    var sl_no = 0;
                    $.each(obj.items, function (i, row) {
                        htm = "";
                        if (sl_no % 29 == 0 && sl_no != 0) {
                            htm += "<tr><td colspan='13' style='text-align:right; font-weight:bold;'></br></br>Continue...</br></br></td></tr>";
                            htm += "<tr><td colspan='13' style='text-align:right; font-weight:bold;border-left:1px solid #fff;border-right:1px solid #fff;padding-top:30px;'><div style='width: 150px; margin: auto; font-weight: bold; font-size: 16px;'>" + docTitle + "</div></td></tr>";
                            htm += "<tr><td colspan='13' style='border-top:none;'><div style='width: 100%; border: 1px solid #73879c; border-left:none;border-right:none;border-bottom:none;border-top:none;'><div style='width: 50%; float: left;'><div style='width: 100%; float: left; padding: 10px; border-right: 1px solid #73879c; border-bottom: 1px solid #73879c;'><div style='font-weight: bold;'>" + obj.branch[0].branch_name + "</div><div>" + obj.branch[0].branch_address + "</div>";
                            htm += '<div>' + obj.branch[0].branch_country_name + '</div><div>Email:<span>' + obj.branch[0].branch_email + '</span></div></div>';
                            htm += '<div style="width: 100%; padding: 10px; border-right: 1px solid #73879c;">';
                            htm += '<div>Buyer</div><div><label for="">' + obj.order[0].cust_name + '</label></div><div>' + obj.order[0].address + '</div><div><span>' + obj.order[0].city + '</span>&nbsp&nbsp<span>' + obj.order[0].state + '</span></div>';
                            htm += '<div style="display: none;" id="spanemail">Email:<span>' + obj.order[0].email + '</span></div></div></div>';
                            htm += '<div style="float: left; width: 50%; border-left: none; padding: 10px;"><table style="width: 100%;"><tr style="border-bottom: 1px solid #73879c;"><td>Invoice No.<br /><label id="lblOrderId' + sl_no + '">' + obj.order[0].sm_refno + '</label></td><td>Dated<br /><label>' + obj.order[0].sm_date + '</label></td></tr>';
                            htm += '<tr style="border-bottom: 1px solid #73879c;"><td>Delivery Note<br /></td><td>Mode/Term of Payments<br /></td></tr>';
                            htm += '<tr style="border-bottom: 1px solid #73879c;"><td>Suppliers Ref.<br/></td><td>Other Ref.<br /></td></tr>';
                            htm += '<tr style="border-bottom: 1px solid #73879c;"><td>Buyers Order No.<br /></td><td>Dated<br /></td></tr>';
                            htm += '<tr><td colspan="2">Terms of Delivery<br /></td></tr></table></div><div style="clear: both;"></div></div></td></tr>';
                            htm += "<tr><td colspan='13' style='height:20px;border-left:1px solid #fff;border-right:1px solid #fff;'></td></tr>";

                            htm += '<tr>';
							  htm += '<td style="font-weight: bold; font-size: 12px; text-align: center;"class="tablefonthead">Slno</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; text-align: center;" class="tablefonthead">ItemCode</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; text-align: center;" class="tablefonthead">Item Name</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; text-align: center;" class="tablefonthead">Qty</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; text-align: center;" class="tablefonthead">Price</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; text-align: center;" class="tablefonthead">Foc</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; text-align: center;" class="tablefonthead">Amt</td>';
                            htm += '<td style="text-align: center; font-size: 12px;" class=""><span style="font-weight: bold;">Disc</span>';
                            htm += '<table width="100%" cellspacing="0" cellpadding="0">';
                            htm += '<tbody>';
                            htm += '<tr>';
                            htm += '<td style="width: 50%;" class="tablefonthead bordertopbot">%</td>';
                            htm += '<td class="tablefonthead bodertopleft">Amt</td>';
                            htm += '</tr>';
                            htm += '</tbody>';
                            htm += '</table>';
                            htm += '</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; width: 70px; text-align: center" class="tablefonthead">Taxable</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; width: 70px; text-align: center" class="tablefonthead">Tax Amt</td>';
                            htm += '<td style="font-weight: bold; font-size: 12px; width: 70px; text-align: center" class="tablefonthead">Net Amt</td>';
                            htm += '</tr>';


                        }
                        sl_no++;

                        htm += '<tr>';
                        htm += '<td class="tablefont" style="text-align:center;">' + sl_no + '</td>';
						htm += '<td class="tablefont" style="text-align:center;">' + row.itm_code + '</td>';
                        htm += '<td class="tablefont" style="text-align:left; padding-left:5px;">' + row.itm_name + '</td>';
    
                        htm += '<td class="tablefont" style="text-align:center;">' + row.qty + '</td>';
                        htm += '<td class="tablefont" style="text-align:center;">' + (row.taxableValue / row.qty).toFixed(2) + '</td>';
                        htm += '<td class="tablefont" style="text-align:center;">' + row.foc + '</td>';
                        htm += '<td class="tablefont" style="text-align:center;">' + row.si_total + '</td>';
                        htm += '<td>';
                        htm += '<table cellspacing="0" cellpadding="0" width="100%">';
                        htm += '<tbody>';
                        htm += '<tr>';
                        htm += '<td class="tablefont" style="text-align:center;border-right:1px solid #000;width:50%;">' + row.dis_rate + '</td>';
                        htm += '<td class="tablefont" style="text-align:center;width:50%;">' + row.dis_amount + '</td>';
                        htm += '</tr>';
                        htm += '</tbody>';
                        htm += '</table>';
                        htm += '<td class="tablefont" style="text-align:center;">' + row.taxableValue + '</td>';
                        htm += '<td class="tablefont" style="text-align:center;">' + row.si_tax_amount + '</td>';
                        htm += '<td class="tablefont" style="text-align:center;">' + row.net_amount + '</td>';
                        htm += '</tr>';

                        $("#tblOrderDetailsTbody").append(htm);

                    });
                    // adding payment details
                    $.each(obj.payment_details, function (i, row) {
                        htm = "";
                        htm += '<tr>';
                        htm += '<td class="tablefont" style="text-align:center">' + row.date + '</td>';
                        htm += '<td class="tablefont" style="text-align:center">' + row.orderid + '</td>';
                        htm += '<td class="tablefont" style="text-align:center">' + row.cash_amt + '</td>';
                        htm += '<td class="tablefont" style="text-align:center">' + row.card_amt + '</td>';
                        htm += '<td class="tablefont" style="text-align:center">' + row.chk_amt + '</td>';
                        htm += '<td class="tablefont" style="text-align:center">' + row.wlt_amt + '</td>';
                        htm += '<td class="tablefont" style="text-align:center">' + row.paid + '</td>';
                        htm += '<td class="tablefont" style="text-align:center">' + row.balance + '</td>';
                        htm += '</tr>';
                        $("#tblPaymentDetails > tbody").append(htm);
                    });
                    //adding return details
                    if (obj.return_details.length == 0) {
                        $("#divReturnDetails").hide();
                    }
                    // console.log(obj.return_details);
                    sl_no = 0;
                    $.each(obj.return_details, function (i, row) {
                        console.log(row);
                        htm = "";
                        $.each(row.items, function (k, item) {
                            sl_no++;
                            htm += '<tr>';
                            htm += '<td class="tablefonthead" style="font-weight:bold; font-size:12px;">' + sl_no + '</td>';
						    htm += '<td class="tablefont" style="text-align:center;">' + row.itm_code + '</td>';
                            htm += '<td class="tablefonthead" style="font-weight:bold; font-size:12px;">' + item.itm_code + '</td>';
                            htm += '<td class="tablefonthead" style="font-weight:bold; font-size:12px;">' + item.itm_name + '</td>';
                            htm += '<td class="tablefonthead" style="font-weight:bold; font-size:12px;">' + item.qty + '</td>';

                            htm += '<td class="tablefonthead" style="font-weight:bold; font-size:12px;">' + item.price + '</td>';
                            htm += '<td class="tablefonthead" style="font-weight:bold; font-size:12px;">' + item.discount + '</td>';
                            htm += '<td class="tablefonthead" style="font-weight:bold; font-size:12px;">' + item.total + '</td>';
                            htm += '</tr>';
                        });
                        htm += '<tr>';
                        htm += '<td colspan="8">';
                        htm += '<div style="width:100%;">';
                        htm += '<div style="display:inline-block;margin-left:10px;float:left">';
                        htm += '<span style="font-weight:bold;">Date : </span><label for="" id="">' + row.date + '</label><br/>';
                        htm += '</div>';
                        htm += '<div style="display:inline-block;margin-rght:10px;float:right">';
                        htm += '<span style="font-weight:bold;">Net Amount : </span><label for="" id="">' + row.amount + '</label><br/>';
                        htm += '</div>';
                        htm += '</div>';
                        htm += '<div class="space cl"></div>';
                        htm += '</td>';
                        htm += '</tr>';
                        $("#tblReturnDetails > tbody").append(htm);




                    });
                    if ((obj.branch[0].branch_declaration) != "") {
                        $("#tblDeclaration").show();
                        $("#divDeclaration").html(obj.branch[0].branch_declaration);
                    }
                    $("#lblCusId").text(obj.order[0].cust_id);
                    $("#lblCusName").text(obj.order[0].cust_name);
                    $("#lblAddress").text(obj.order[0].address);
                    $("#spanCity").text(obj.order[0].city);
					$("#spanTaxNo").text("TRN: "+obj.order[0].gst);
                    //$("#spanState").text(obj.order[0].state);


                    //    $("#spanCountry").text(obj.order[0].country);
                    if (obj.order[0].sm_payment_type == "" || obj.order[0].sm_payment_type == 0) {
                        $("#spanPaymentMode").hide();
                        $("#lblPaymentMode").text("");
                    } else {
                        $("#spanPaymentMode").show();
                    }
                    if (obj.order[0].sm_payment_type == 1) {
                        $("#lblPaymentMode").text("Cash");
                    } else if (obj.order[0].sm_payment_type == 2) {
                        $("#lblPaymentMode").text("Credit");
                    } else if (obj.order[0].sm_payment_type == 3) {
                        $("#lblPaymentMode").text("Bill to bill");
                    }

                    if (obj.order[0].phone != "") {
                        $("#spanmob").show();
                        $("#lblMobilenum").text(obj.order[0].phone);
                    } else {
                        $("#spanmob").hide();
                        $("#lblMobilenum").text("");
                    }
                    if (obj.order[0].email != "") {
                        $("#spanemail").show();
                        $("#lblEmailId").text(obj.order[0].email);
                    } else {
                        $("#spanemail").hide();
                        $("#lblEmailId").text("");
                    }

                    if (obj.order[0].sm_refno != "") {
                        $("#lblOrderId").text("(" + obj.order[0].sm_refno + ")");
                    }
                    if (obj.order[0].invoiceNum != "") {
                        $("#lblInvoiceNum").text("#" + obj.order[0].invoiceNum + "");
                    }
                    $("#lblOrderDate").text(obj.order[0].sm_date);
                    $("#lblWarehouse").text(obj.branch[0].branch_name);
                    $("#lblBillDisclosure").html(obj.branch[0].branch_bill_disclosure);
                    $("#divBranchAddress").html(obj.branch[0].branch_address);
                    $("#divBranchCountry").html(obj.branch[0].branch_country_name);
                    $("#divBranchEmail").html(obj.branch[0].branch_email);
                    $("#lblStaffNam").text(obj.order[0].staff_name);
                    $("#lblNetAmount").text(obj.order[0].net_amount);
                    $("#lblTotalAmount").text(obj.order[0].total);
                    $("#lblTotalTaxAmount").text(obj.order[0].tax);
                    $("#lblTotalTaxExAmount").text(obj.order[0].taxExcluded);
                    $("#lblTotalDiscAmount").text(obj.order[0].discAmt);
                    $("#lblPaidAmount").text(obj.order[0].total_paid);
                    $("#lblBalanceAmount").text(obj.order[0].total_balance);
                    $("#imgLogo").attr("src", "../logoImage/" + obj.branch[0].branch_image);
                    //  sendPdfmail(billno);
                },
                error: function (xhr, status) {
                    Unloading();
                    alert("Internet Problem..!");
                    return false;
                }

            });
        }

        function printInvoice() {
            var billno = getQueryString("orderId");
            // alert(billno);
            if (!billno || billno == "" || billno == 0) {
                location.href = "../login.aspx";
                return false;
            }

            loading();
            $.ajax({
                type: "POST",
                url: "normalBillreceipt.aspx/createInvoicePDF",
                data: "{'billno':'" + billno + "'}",
                contentType: "application/json; charset=utf-8",
                datatype: "json",
                success: function (msg) {

                    //location.href = "/sales/invoices/Invoice.pdf";
                    if (msg.d == "Y") {

                        location.href = "DownloadInvoicePDF.aspx";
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

        function printReceipt() {
            $("#divBack").hide();
            $("#divPrint").hide();
            $("#divPayment").hide();
            $("#divPaymentDetails").hide();
            $("#divReturnDetails").hide();
            $("#lblOrderId").hide();
            window.print();
            $("#divBack").show();
            $("#divPrint").show();
            $("#divPayment").show();
            $("#divPaymentDetails").show();
            $("#divReturnDetails").show();
            $("#lblOrderId").show();
        }

        function backPressed() {
            window.history.back();

        }
    </script>
    <style type="text/css">
        body
        {
            background: #ffffff;
        }
        #tblOrderDetails {
            border-collapse: collapse !important;
            border: 1px solid #000000 !important;
        }
        #tblOrderDetails th,
        #tblOrderDetails td {
            border: 1px solid #000000 !important;
        }
        #tblOrderDetails table {
            border-collapse: collapse !important;
            border: none !important;
        }
        #tblOrderDetails table td {
            border-top: none !important;
            border-bottom: none !important;
            border-left: none !important;
            border-right: 1px solid #000000 !important;
        }
        #tblOrderDetails table td:last-child {
            border-right: none !important;
        }
    </style>

</head>

<body>

    <form id="form1" runat="server">

        <!-- Start div For loading image-->

        <div id="loading" style="background-repeat: no-repeat; margin: auto; height: 100%; display: none">
            <div align="center" style="margin: auto">
                <img id="loading-image" src="../images/loader.gif" alt="Loading..." />
            </div>
        </div>

        <!-- End div For loading image-->

        <!--Main Div Starts Here-->

        <div class="mainDiv" style="padding: 10px; padding-left:20px; padding-right:20px;">

            <!----Start Logo Div Here--->
            <div class="cl"></div>
            <div class="space1"></div>
            <div style="height: 20px">
                <div id="divBack" class="recbtn fl" onclick="javascript:backPressed();" style="cursor: pointer">
                    <img src="../images/backreceipt.png" width="20" height="16" class="fl" style="margin-right: 3px;" />
                    <div class="backbtntext fl" style="line-height: 18px;">Back</div>
                </div>
                
                <div id="divPrint" class="recbtn fr" onclick="javascript:printReceipt();" style="cursor: pointer;">
                    <img src="../images/print.png" width="20" height="20" class="fl" style="margin-left: 8px; margin-right: 3px;" />
                    <div class="backbtntext fl">PRINT</div>
                </div>

                 <%--  <div id="div1" class="recbtn fr" onclick="javascript:printInvoice();" style="cursor: pointer;">
                    <img src="../images/print.png" width="20" height="20" class="fl" style="margin-left: 8px; margin-right: 3px;" />
                    <div class="backbtntext fl">Print Invoice</div>
                </div>--%>

            </div>
            <%--     <div class="logoDiv" style="width:100%;">
                <div style="margin:auto;width:100px; ">
                <img src="" style="width:100px; height:64px;" id="imgLogo" /></div></div>
            <div class="cl"></div>
            <div class="spaceDiv"></div>--%>
            <!----End Logo Div Here--->
            <div style="width:100%">
                <div>
                    <table style="width:100%;">
                        <tr>
                        <td style="width:50%;text-align:left">
                    <div>                            
                        <h4 style="padding-bottom:0px;margin-bottom:0px;color:#000000;font-weight:800">TRUE LINE</h4>
                        <h4 style="font-weight:600;margin-top:0px;padding-top:0px">GENERAL TRADING LLC</h4>
                        <div style="padding-top:0px;margin-top:5px" id="divBranchAddress"></div>                                                     
                        <div>Email:<span id="divBranchEmail"></span></div>
                    </div>
                        </td>

                        <td style="width:50%;text-align:right">
                            <img src="../images/LOGO1.png" style="height:150px" />
                        </td>
                        </tr>

                    </table>
                    <div id="lblDocTitle" style="text-align:center; margin: auto; font-weight: bold; font-size: 18px;">TAX INVOICE</div>
                </div>
                <div style="width: 100%; border: 1px solid #73879c;">
                    <div style="width: 50%; float: left;">
                        
                        <div style="width: 100%; padding: 10px; border-right: 1px solid #73879c;">
                            <div>Billed To</div>
                            <div>
                                <label for="" id="lblCusName"></label>
                            </div>
                            <div id="lblAddress"></div>
                            <div><span id="spanCity"></span>&nbsp&nbsp<span id="spanState"></span> <br/><span id="spanTaxNo"></span>&nbsp&nbsp
							</div>
                           
                            <div style="display: none;" id="spanemail">Email:<span id="lblEmailId"></span></div>
                        </div>
                    </div>
                    <div style="float: left; width: 50%; border-left: none; padding: 10px;">
                        <table style="width: 100%;">
                            <tr style="border-bottom: 1px solid #73879c;">
                                <td>Invoice No.<br />
                                    <label id="lblInvoiceNum"></label><label id="lblOrderId"></label></td>
                                <td>Dated<br />
                                    <label id="lblOrderDate"></label></td>
                            </tr>
                            <tr style="border-bottom: 1px solid #73879c;">
                                <td>Delivery Note<br />
                                </td>
                                <td>Mode/Term of Payments<br />
                                </td>
                            </tr>
                            <tr style="border-bottom: 1px solid #73879c;">
                                <td>Supplier's Ref.<br />
                                </td>
                                <td>Other Ref.<br />
                                </td>
                            </tr>
                            <tr style="border-bottom: 1px solid #73879c;">
                                <td>Buyer's Order No.<br />
                                </td>
                                <td>Dated<br />
                                </td>
                            </tr>

                            <tr>
                                <td colspan="2">Terms of Delivery<br />
                                </td>

                            </tr>
                            <tr>
                                <td colspan="2">Location : <span style="font-weight: bold;" id="lblWarehouse"></span></td>
                            </tr>
                            <tr>
                                <td colspan="2">Salesman : <span style="font-weight: bold;" id="lblStaffNam"></span></td>
                                    
                                </tr>
                        </table>
                    </div>
                    <div style="clear: both;"></div>
                </div>
                <div style="clear: both;"></div>

                <div style="width: 100%;" id="divReceiptDetails">

                    <div class="details" style="margin-top: 15px; display: ;">


                        <div style="clear: both;"></div>
                        <table id="tblOrderDetails" style="margin-top: 8px; margin-bottom: 8px;" cellspacing="0" cellpadding="0" border="1" width="100%">
                                <tr>
									    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; text-align:center;">Slno</td>
                                    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; text-align: center;">ItemCode</td>
                                    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; text-align: center;">Item Name</td>
                                    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; text-align: center;">Qty</td>
                                    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; text-align: center;">Price</td>
                                    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; text-align: center;">Foc</td>
                                    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; text-align: center;">Amt</td>
                                    <td class="" style="text-align: center; font-size: 12px;"><span style="font-weight: bold;">Disc</span>
                                        <table cellspacing="0" cellpadding="0" width="100%">
                                            <tbody>
                                                <tr>
                                                    <td class="tablefonthead bordertopbot" style="width: 50%;">%</td>
                                                    <td class="tablefonthead bodertopleft">Amt</td>
                                                </tr>
                                            </tbody>
                                        </table>
                                    </td>
                            <td class="tablefonthead" style="font-weight: bold; font-size: 12px; width: 70px; text-align: center">Taxable</td>
                                    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; width: 70px; text-align: center">Tax Amt</td>
                                    <td class="tablefonthead" style="font-weight: bold; font-size: 12px; width: 70px; text-align: center">Net Amt</td>
                                    <!-- <td class='tablefonthead'>Paid.Amt</td>-->
                                </tr>

                       
                            <tbody id="tblOrderDetailsTbody">
                            </tbody>

                            <tbody id="tbodyPayments">


                                <tr>
                                    <td style="text-align: right; padding-right: 10px;" colspan="6"><b>Total amount in AED</b></td>

                                    <td style="text-align: center">
                                        <label id="lblTotalAmount">250</label></td>
                                    <td style="text-align: center">
                                        <label id="lblTotalDiscAmount">--</label></td>
                                     <td style="text-align: center">     
                                        <label id="lblTotalTaxExAmount">--</label></td>
                                     <td style="text-align: center">
                                        <label id="lblTotalTaxAmount">--</label></td>
                                  
                                    <td style="text-align: center">
                                        <label id="lblNetAmount">--</label></td>
                                </tr>

                            </tbody>
                        </table>

           


                        <div class="cl"></div>
                        <div style="width: 100%;"></div>
                        <table style="width:100%;display:none;" id="tblDeclaration">
                            <tr>
                                <td>
                                      <div style="width: 100%; border: 1px solid #000000; padding:5px;">
                                          <div style="width:50%;float:left;"><u>Declaration</u>
                                                <div id="divDeclaration">

                                          </div>
                                          </div>
                                        
                                      
 <%--<div style="width:50%;float:left; text-align:right;"><strong> VJ CXKLVJXCV CXKJVCX </strong>
     <br /><br />
     Authorised Signatory
 </div>--%>
                                          <div class="clearfix"></div>
                                      </div>
                                </td>
                            </tr>
                        </table>
                        <table class="fl">
                            <tbody>
                                <tr>
                                      <td style="font-weight: bold">SD:<br />
                                        <div for="" id="lblBillDisclosure"></div></td>
                                </tr>
                                <%--<tr>
                                    <td style="font-weight: bold">SS:
                                <label for="" id="lblStaffNam"></label>
                                    </td>
                                </tr>--%>
                                <tr></tr>
                               
                                
                            </tbody>
                        </table>

                                                        <table style="width:100%">
                                                            <tbody style="width:100%">
                                   <tr style="width:100%">
    <td style="font-weight: bold;width:50%">Client's Signature____________  </td><td style="font-weight: bold;width:50%">                                                     Authorized Signature____________</td>
</tr>
                                                                </tbody>
                                </table>
                     
                        <br />

                    <hr />
                <div for="" id="lblBillFooter">A/C Holder Name : True Line General Trading LLC
                    <br /> Bank Name : Mashreq
                    <br /> A/C No : 019101371316
                    <br /> IBAN No : AE260330000019101371316
                    <br /> SWIFT Code : BOMLAED
                    <br /> Branch: Dubai
               </div>
   
        
                        <%--<table class="fr">
                    <tbody>
                       
                    </tbody>
                </table>
                <div class="cl"></div>
                <table style="width: 100%; font-size: 10px; margin-top: 15px; text-align: center;">
                    <tbody>
                        <tr>
                            <td></td>
                        </tr>
                    </tbody>
                </table>--%>
                    </div>

                </div>
            </div>
            <!--Main Div Starts Here-->
    </form>
    <script src="../js/bootstrap/bootstrap.min.js"></script>
    <!-- FastClick -->
    <script src="../js/bootstrap/fastclick.js"></script>
    <!-- NProgress -->
    <script src="../js/bootstrap/nprogress.js"></script>

</body>

</html>
