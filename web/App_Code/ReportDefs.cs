using System;
using System.Collections.Generic;

// Definitions of the operational reports (see ReportEngine.cs for how they are run). All of them are read-only and follow the existing data rules:
//  - Invoices: tbl_sales_master rows with an invoice number that are not cancelled / rejected (sm_delivery_status 4 / 5) and not inter-stock transfers.
//    The warehouse of an invoice is sm.branch_id (the dispatch warehouse); the date is sm.sm_date.
//  - Orders: tbl_sales_master_order, number = smo_invoice_no, warehouse = smo.branch_id, date = smo.smo_date. Open statuses 2 Approved, 3 Processed,
//    9 Partially Delivered; 10 Fully Delivered.
//  - ASM = the user assigned to the customer (tbl_customer.user_id); Route Code = the district of the customer's location (tbl_location -> tbl_district).
//  - Item weight = quantity x Item Master "Spec Weight KG" (itsv_spec_weight_kg, kg per sales unit); quantities in a Weight UOM (KGS) are the weight themselves.
//  - A production job is tied to its order line through its finished batch (itbh_custbatchid = 'PRO-<itpm_id>-<sio_id>'), as everywhere else.
public static class ReportDefs
{
    const string SalesPage = "../web_sales/manageorders.aspx?orderId={oid}";
    const string OrderPage = "../web_sales/view_sales_order.aspx?smoId={oid}";

    // A real invoice (sm alias).
    const string InvoiceWhere = "sm.sm_delivery_status not in (4,5) and ifnull(sm.sm_is_inter_stock_transfer_invoice,0)=0 and ifnull(sm.sm_invoice_no,'')<>''";

    const string Asm = "nullif(trim(concat(ifnull(asm.first_name,''),' ',ifnull(asm.last_name,''))),'')";

    // ---------- SQL fragments ----------
    // Order number as shown on the order screens: the saved number, otherwise #<order id> (orders created before numbering have none).
    static string SoNo() { return "ifnull(nullif(smo.smo_invoice_no,''),concat('#',smo.smo_id))"; }

    // A date column as 'yyyy-MM-dd' (NULL for an empty or zero date).
    static string Dt(string expr) { return "if(year(" + expr + ")>0,date_format(" + expr + ",'%Y-%m-%d'),null)"; }

    // Customer of a document with the ASM and the route (district) of the customer.
    static string CustJoin(string doc)
    {
        return " left join tbl_customer c on c.cust_id=" + doc + ".cust_id left join tbl_user_details asm on asm.user_id=c.user_id "
            + "left join tbl_location loc on loc.location_id=c.location_id left join tbl_district dist on dist.dis_id=loc.dist_id ";
    }

    static string BranchJoin(string doc) { return " left join tbl_branch b on b.branch_id=" + doc + ".branch_id "; }

    static string Spec(string alias, string im, string column)
    {
        return " left join tbl_item_master_spe_values " + alias + " on " + alias + ".itsv_id=" + im + "." + column + " ";
    }

    // Weight of one unit of the item in the UOM u: the UOM's own factor for a Weight UOM, otherwise the Item Master weight (0 when it is not a number).
    static string Wt(string im, string u)
    {
        return "if(" + u + ".tum_type_id=3,ifnull(" + u + ".tum_convertion_fac,1),if(trim(ifnull(" + im + ".itsv_spec_weight_kg,'')) regexp '^[0-9]+([.][0-9]+)?$',"
            + "cast(trim(" + im + ".itsv_spec_weight_kg) as decimal(18,6)),0))";
    }

    // Same rule as StockView.Factor / SalesOrderStock.Conv: between UOMs of the same type, otherwise no conversion.
    static string Factor(string from, string to)
    {
        return "if(" + from + ".tum_type_id=" + to + ".tum_type_id and " + from + ".tum_convertion_fac>0 and " + to + ".tum_convertion_fac>0,"
            + from + ".tum_convertion_fac/" + to + ".tum_convertion_fac,1)";
    }

    // Total weight of the lines of invoice sm.
    static string InvoiceWeight()
    {
        return "(select ifnull(sum(w_si.si_qty*" + Wt("w_im", "w_u") + "),0) from tbl_sales_items w_si left join tbl_itembranch_stock w_t on w_t.itbs_id=w_si.itbs_id "
            + "left join tbl_item_master w_im on w_im.itm_id=w_t.itm_id left join tbl_sales_items_order w_so on w_so.sio_id=w_si.sio_id "
            + "left join tbl_item_uom w_u on w_u.tum_id=if(ifnull(w_so.tum_id,0)>0,w_so.tum_id,w_im.itsv_uom_sales) where w_si.sm_id=sm.sm_id)";
    }

    // Total weight of the lines of order smo.
    static string OrderWeight()
    {
        return "(select ifnull(sum(w_so.sio_finalqty*" + Wt("w_im", "w_u") + "),0) from tbl_sales_items_order w_so left join tbl_item_master w_im on w_im.itm_id=w_so.itm_id "
            + "left join tbl_item_uom w_u on w_u.tum_id=if(ifnull(w_so.tum_id,0)>0,w_so.tum_id,w_im.itsv_uom_sales) where w_so.smo_id=smo.smo_id)";
    }

    // The machines of the items of order smo.
    static string OrderMachines()
    {
        return "(select group_concat(distinct m_v.itsv_name order by m_v.itsv_name separator ', ') from tbl_sales_items_order m_so "
            + "inner join tbl_item_master m_im on m_im.itm_id=m_so.itm_id inner join tbl_item_master_spe_values m_v on m_v.itsv_id=m_im.itsv_spec_machine where m_so.smo_id=smo.smo_id)";
    }

    // Finished batches made by production, one row per production job with the order line it was made for.
    const string ProducedLines = "(select pi.itpm_id,pi.itbh_id,pi.itpi_quantity as out_qty,cast(substring_index(pb.itbh_custbatchid,'-',-1) as unsigned) as sio_id "
        + "from tbl_item_pro_items pi inner join tbl_item_batch pb on pb.itbh_id=pi.itbh_id where pi.itpi_inputoutput=2 and pb.itbh_custbatchid like 'PRO-%')";

    // ---------- filters ----------
    static ReportFilter AsmFilter()
    {
        return new ReportFilter
        {
            Key = "asm", Label = "ASM", Cond = "c.user_id=@v",
            OptionsSql = "select u.user_id,trim(concat(ifnull(u.first_name,''),' ',ifnull(u.last_name,''))) as n from tbl_user_details u "
                + "where u.user_id in (select distinct user_id from tbl_customer) order by n"
        };
    }

    static ReportFilter RouteFilter()
    {
        return new ReportFilter
        {
            Key = "route", Label = "Route Code", Cond = "dist.dis_id=@v",
            OptionsSql = "select d.dis_id,d.dis_name from tbl_district d where d.dis_id in (select distinct dist_id from tbl_location) order by d.dis_name"
        };
    }

    static ReportFilter SpecFilter(string key, string label, string specType, string imColumn)
    {
        return new ReportFilter
        {
            Key = key, Label = label, Cond = "im." + imColumn + "=@v",
            OptionsSql = "select v.itsv_id,v.itsv_name from tbl_item_master_spe_values v where v.itst_name='" + specType + "' order by v.itsv_name"
        };
    }

    static ReportFilter Choice(string key, string label, params string[] valueLabelCond)
    {
        var f = new ReportFilter { Key = key, Label = label, Choices = new List<ReportChoice>() };
        for (int i = 0; i + 2 < valueLabelCond.Length; i += 3)
            f.Choices.Add(new ReportChoice { Value = valueLabelCond[i], Label = valueLabelCond[i + 1], Cond = valueLabelCond[i + 2] });
        return f;
    }

    static void Cols(ReportDef d, params ReportCol[] cols)
    {
        d.Cols.AddRange(cols);
    }

    public static List<ReportDef> Build()
    {
        return new List<ReportDef>
        {
            DailySales(), AsmItemSales(), Dispatch(), LoadingPlan(), ProductionList(), SalesOrderStatus(), PendingOrders(), Manufacturing(), Profitability(),
            SalesRegister(), PurchaseRegister()
        };
    }

    // CGST / SGST (UTGST is counted with SGST) / IGST amount of a line: the line's tax amount split by the line's tax rates.
    static string TaxPart(string amount, string rates, string part)
    {
        string total = "(ifnull(" + rates + "cgst,0)+ifnull(" + rates + "sgst,0)+ifnull(" + rates + "utgst,0)+ifnull(" + rates + "igst,0)+ifnull(" + rates + "cess,0))";
        string share = part == "cgst" ? "ifnull(" + rates + "cgst,0)" : part == "sgst" ? "(ifnull(" + rates + "sgst,0)+ifnull(" + rates + "utgst,0))" : "ifnull(" + rates + "igst,0)";
        return "if(" + total + ">0,ifnull(" + amount + ",0)*" + share + "/" + total + ",0)";
    }

    // ================= 10. Sales register =================
    static ReportDef SalesRegister()
    {
        string tax = "(select t_si.sm_id,sum(" + TaxPart("t_si.si_tax_amount", "t_si.si_item_", "cgst") + ") as cgst,sum(" + TaxPart("t_si.si_tax_amount", "t_si.si_item_", "sgst") + ") as sgst,"
            + "sum(" + TaxPart("t_si.si_tax_amount", "t_si.si_item_", "igst") + ") as igst from tbl_sales_items t_si group by t_si.sm_id)";
        var d = new ReportDef
        {
            Key = "sales-register", Title = "Detailed Sales Register Report",
            Description = "Every invoice with its taxable value, CGST / SGST / IGST, loading charge, round off and net amount.",
            PageId = 27, DateLabel = "Invoice date",
            WhExpr = "sm.branch_id", DateExpr = "sm.sm_date", Where = InvoiceWhere,
            Select = "sm.sm_id as id, sm.sm_id as oid, " + Dt("sm.sm_date") + " as inv_date, b.branch_name as unit, sm.sm_invoice_no as inv_no, c.cust_name as customer, "
                + "ifnull(sm.sm_tax_excluded_amt,0) as taxable, ifnull(tx.cgst,0) as cgst, ifnull(tx.sgst,0) as sgst, ifnull(tx.igst,0) as igst, "
                + "cast(null as decimal(18,2)) as freight, ifnull(sm.sm_loading_charge,0) as loading, cast(null as decimal(18,2)) as tcs, ifnull(sm.sm_roundoff,0) as roundoff, "
                + "ifnull(sm.sm_netamount,0) as net, " + Asm + " as asm, dist.dis_name as route, "
                + "coalesce((select replace(replace(sa.sosa_address,char(13),''),char(10),', ') from tbl_sales_order_shp_address sa where sa.sm_id=sm.sm_id limit 1),"
                + "(select replace(replace(sa.sosa_address,char(13),''),char(10),', ') from tbl_sales_order_shp_address sa where sa.smo_id=sm.sm_refid and sa.sm_id=0 and ifnull(sm.sm_refid,0)>0 limit 1)) as site",
            From = "tbl_sales_master sm" + CustJoin("sm") + BranchJoin("sm") + " left join " + tax + " tx on tx.sm_id=sm.sm_id",
            SearchExprs = new[] { "sm.sm_invoice_no", "c.cust_name" }, SearchHint = "Invoice no. or customer",
            DefaultSort = "inv_date", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("inv_date", "Date"), ReportCol.Text("unit", "Business Unit"), ReportCol.Ref("inv_no", "Invoice No.", SalesPage),
            ReportCol.Text("customer", "Customer Ac. Name"), ReportCol.Money("taxable", "Taxable Value", true), ReportCol.Money("cgst", "CGST", true), ReportCol.Money("sgst", "SGST", true),
            ReportCol.Money("igst", "IGST", true), ReportCol.Money("freight", "Freight Value", true).Hint("Freight is not recorded on invoices."), ReportCol.Money("loading", "Loading Charges", true),
            ReportCol.Money("tcs", "TCS Value", true).Hint("TCS is not recorded on invoices."), ReportCol.Money("roundoff", "Round Off", true), ReportCol.Money("net", "Net Amount", true),
            ReportCol.Text("asm", "ASM"), ReportCol.Text("route", "Route"), ReportCol.Text("site", "Delivery Site"));
        d.Cards.Add(new ReportCard("Invoices", "count(*)", "int", "Invoices in the period (cancelled and rejected excluded)."));
        d.Cards.Add(new ReportCard("Taxable Value", "sum(x.taxable)", "money", "Total taxable value."));
        d.Cards.Add(new ReportCard("CGST", "sum(x.cgst)", "money", "Total CGST."));
        d.Cards.Add(new ReportCard("SGST", "sum(x.sgst)", "money", "Total SGST."));
        d.Cards.Add(new ReportCard("IGST", "sum(x.igst)", "money", "Total IGST."));
        d.Cards.Add(new ReportCard("Loading Charges", "sum(x.loading)", "money", "Total loading charges."));
        d.Cards.Add(new ReportCard("Round Off", "sum(x.roundoff)", "money", "Total round off."));
        d.Cards.Add(new ReportCard("Net Amount", "sum(x.net)", "money", "Total invoice value."));
        return d;
    }

    // ================= 11. Purchase register =================
    static ReportDef PurchaseRegister()
    {
        const string first = "pi.pi_id=(select min(f_pi.pi_id) from tbl_purchase_items f_pi where f_pi.pm_id=pm.pm_id)";
        var d = new ReportDef
        {
            Key = "purchase-register", Title = "Detailed Purchase Register Report",
            Description = "Every purchase line with its bill, vendor, batch, taxable value and taxes. Round off and other charges are shown once per bill, on its first line.",
            PageId = 39, DateLabel = "Bill date",
            WhExpr = "pm.branch_id", DateExpr = "pm.pm_date", Where = "pm.pm_status=1",
            Select = "pi.pi_id as id, pm.pm_id as oid, pm.pm_ref_no as doc_no, " + Dt("pm.pm_date") + " as bill_date, pm.pm_invoice_no as bill_no, vn.vn_name as vendor, b.branch_name as warehouse, "
                + "concat(" + BatchLabel.Sql("bt") + ",ifnull(concat(' ',nullif(" + ItemDimension.Batch("bt", "bdu") + ",'')),'')) as batch_no, pi.itm_name as item_name, pi.itm_code as item_code, "
                + "ifnull(pi.pi_qty,0) as qty, u.tum_name as uom, ifnull(pi.pi_price,0) as rate, ifnull(pi.pi_tax_excluded_total,0) as taxable, "
                + TaxPart("pi.pi_tax_amount", "pi.pi_item_", "cgst") + " as cgst, " + TaxPart("pi.pi_tax_amount", "pi.pi_item_", "sgst") + " as sgst, " + TaxPart("pi.pi_tax_amount", "pi.pi_item_", "igst") + " as igst, "
                + "cast(null as decimal(18,2)) as freight, if(" + first + ",ifnull(pm.pm_carry_forward_amt,0),0) as other, ifnull(pi.pi_discount_amount,0) as discount, "
                + "if(" + first + ",ifnull(pm.pm_roundoff,0),0) as roundoff, ifnull(pi.pi_net_amount,0)+if(" + first + ",ifnull(pm.pm_roundoff,0)+ifnull(pm.pm_carry_forward_amt,0),0) as net, "
                + "nullif(trim(sv.sm_vehicle_no),'') as vehicle",
            From = "tbl_purchase_items pi inner join tbl_purchase_master pm on pm.pm_id=pi.pm_id left join tbl_vendor vn on vn.vn_id=pm.vn_id left join tbl_branch b on b.branch_id=pm.branch_id "
                + "left join tbl_item_batch bt on bt.itbh_id=pi.itbh_id and ifnull(pi.itbh_id,0)>0" + ItemDimension.BatchJoin("bt", "bdu")
                + " left join tbl_item_uom u on u.tum_id=pi.itsv_uom_purchase left join tbl_sales_master sv on sv.sm_id=pm.sm_id and ifnull(pm.sm_id,0)>0",
            SearchExprs = new[] { "pm.pm_invoice_no", "cast(pm.pm_ref_no as char)", "vn.vn_name", "pi.itm_name", "pi.itm_code", "bt.itbh_no" }, SearchHint = "Bill / doc no., vendor, item or batch",
            DefaultSort = "bill_date", DefaultDir = "asc"
        };
        d.Filters.Add(new ReportFilter
        {
            Key = "vendor", Label = "Vendor", Cond = "pm.vn_id=@v",
            OptionsSql = "select v.vn_id,v.vn_name from tbl_vendor v where v.vn_id in (select distinct vn_id from tbl_purchase_master) order by v.vn_name"
        });
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Ref("doc_no", "Doc No", "../web_purchase/managepurchase.aspx?purchaseId={oid}"), ReportCol.Date("bill_date", "Bill Date"),
            ReportCol.Text("bill_no", "Bill No."), ReportCol.Text("vendor", "Vendor Ac. Name"), ReportCol.Text("warehouse", "Warehouse"), ReportCol.Text("batch_no", "Batch No."),
            ReportCol.Text("item_name", "Item Name"), ReportCol.Text("item_code", "Item Code"), ReportCol.Qty("qty", "Quantity", false).Hint("Quantities are in each line's own unit, so the column is not added up."),
            ReportCol.Text("uom", "Unit"), ReportCol.Money("rate", "Rate"), ReportCol.Money("taxable", "Taxable Value", true), ReportCol.Money("cgst", "CGST", true), ReportCol.Money("sgst", "SGST", true),
            ReportCol.Money("igst", "IGST", true), ReportCol.Money("freight", "Freight Value", true).Hint("Freight is not recorded on purchases."),
            ReportCol.Money("other", "Other Charges", true).Hint("The bill's carry forward amount, on its first line."), ReportCol.Money("discount", "Discount", true),
            ReportCol.Money("roundoff", "Round Off", true).Hint("The bill's round off, on its first line."), ReportCol.Money("net", "Net Amount", true).Hint("Line net amount; the first line of a bill also carries the bill's round off and other charges, so the column adds up to the bills' net amounts."),
            ReportCol.Text("vehicle", "Vehicle No.").Hint("From the sales invoice of an inter-stock transfer purchase."));
        d.Cards.Add(new ReportCard("Purchase Bills", "count(distinct x.oid)", "int", "Distinct purchase bills."));
        d.Cards.Add(new ReportCard("Lines", "count(*)", "int", "Purchase lines."));
        d.Cards.Add(new ReportCard("Taxable Value", "sum(x.taxable)", "money", "Total taxable value."));
        d.Cards.Add(new ReportCard("CGST", "sum(x.cgst)", "money", "Total CGST."));
        d.Cards.Add(new ReportCard("SGST", "sum(x.sgst)", "money", "Total SGST."));
        d.Cards.Add(new ReportCard("IGST", "sum(x.igst)", "money", "Total IGST."));
        d.Cards.Add(new ReportCard("Round Off", "sum(x.roundoff)", "money", "Total round off."));
        d.Cards.Add(new ReportCard("Net Amount", "sum(x.net)", "money", "Total of the bills' net amounts."));
        return d;
    }

    // ================= 1. Daily Sales Register =================
    static ReportDef DailySales()
    {
        var d = new ReportDef
        {
            Key = "daily-sales-register", Title = "Daily Sales Register",
            Description = "Every invoice of the period with its taxable and net value.",
            PageId = 27, DateLabel = "Invoice date",
            WhExpr = "sm.branch_id", DateExpr = "sm.sm_date", Where = InvoiceWhere,
            Select = "sm.sm_id as id, sm.sm_id as oid, " + Dt("sm.sm_date") + " as inv_date, sm.sm_invoice_no as inv_no, c.cust_name as party, b.branch_name as warehouse, "
                + "ifnull(sm.sm_tax_excluded_amt,0) as taxable, ifnull(sm.sm_tax_amount,0) as tax, ifnull(sm.sm_netamount,0) as net, " + Asm + " as asm, dist.dis_name as route",
            From = "tbl_sales_master sm" + CustJoin("sm") + BranchJoin("sm"),
            SearchExprs = new[] { "sm.sm_invoice_no", "c.cust_name" }, SearchHint = "Invoice no. or customer",
            DefaultSort = "inv_date", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("inv_date", "Date"), ReportCol.Ref("inv_no", "Inv No.", SalesPage),
            ReportCol.Text("party", "Particulars"), ReportCol.Text("warehouse", "Warehouse"),
            ReportCol.Money("taxable", "Taxable Value", true), ReportCol.Money("tax", "Tax", true), ReportCol.Money("net", "Net Value", true),
            ReportCol.Text("asm", "ASM"), ReportCol.Text("route", "Route Code"));
        d.Cards.Add(new ReportCard("Invoices", "count(*)", "int", "Invoices in the period (cancelled and rejected invoices are excluded)."));
        d.Cards.Add(new ReportCard("Customers", "count(distinct x.party)", "int", "Distinct customers invoiced."));
        d.Cards.Add(new ReportCard("Taxable Value", "sum(x.taxable)", "money", "Total taxable value (before tax)."));
        d.Cards.Add(new ReportCard("Tax", "sum(x.tax)", "money", "Total tax."));
        d.Cards.Add(new ReportCard("Net Value", "sum(x.net)", "money", "Total invoice value (after tax, loading charge and round off)."));
        return d;
    }

    // ================= 2. ASM wise stock item sales =================
    static ReportDef AsmItemSales()
    {
        var d = new ReportDef
        {
            Key = "asm-item-sales", Title = "ASM Wise Stock Item Sales",
            Description = "Invoice lines with the item specification, ASM, route, quantity, rate and amount.",
            PageId = 28, DateLabel = "Invoice date",
            WhExpr = "sm.branch_id", DateExpr = "sm.sm_date", Where = InvoiceWhere,
            Select = "si.si_id as id, sm.sm_id as oid, " + Dt("sm.sm_date") + " as inv_date, sm.sm_invoice_no as inv_no, b.branch_name as unit, c.cust_name as customer, "
                + "s_item.itsv_name as item, s_pitch.itsv_name as pitch, s_crust.itsv_name as crust, s_brand.itsv_name as brand, s_thick.itsv_name as thickness, "
                + "s_colour.itsv_name as colour, s_coat.itsv_name as coating, s_yield.itsv_name as yield, s_width.itsv_name as width, s_mach.itsv_name as machine, "
                + "si.itm_name as item_name, " + Asm + " as asm, dist.dis_name as route, ifnull(si.si_qty,0) as qty, u.tum_name as uom, "
                + "if(si.si_qty>0,(ifnull(si.si_net_amount,0)-ifnull(si.si_tax_amount,0))/si.si_qty,0) as rate, "
                + "ifnull(si.si_net_amount,0)-ifnull(si.si_tax_amount,0) as taxable, ifnull(si.si_net_amount,0) as total, ifnull(si.si_qty,0)*" + Wt("im", "u") + " as weight",
            From = "tbl_sales_items si inner join tbl_sales_master sm on sm.sm_id=si.sm_id" + CustJoin("sm") + BranchJoin("sm")
                + " left join tbl_itembranch_stock tis on tis.itbs_id=si.itbs_id left join tbl_item_master im on im.itm_id=tis.itm_id "
                + "left join tbl_sales_items_order sio on sio.sio_id=si.sio_id left join tbl_item_uom u on u.tum_id=if(ifnull(sio.tum_id,0)>0,sio.tum_id,im.itsv_uom_sales)"
                + Spec("s_item", "im", "itsv_spec_item") + Spec("s_pitch", "im", "itsv_spec_pitch") + Spec("s_crust", "im", "itsv_spec_crust") + Spec("s_brand", "im", "itsv_spec_brand")
                + Spec("s_thick", "im", "itsv_spec_thickness") + Spec("s_colour", "im", "itsv_spec_colour") + Spec("s_coat", "im", "itsv_spec_coating")
                + Spec("s_yield", "im", "itsv_spec_yield_strength") + Spec("s_width", "im", "itsv_spec_width") + Spec("s_mach", "im", "itsv_spec_machine"),
            SearchExprs = new[] { "sm.sm_invoice_no", "c.cust_name", "si.itm_name" }, SearchHint = "Invoice no., customer or item",
            DefaultSort = "inv_date", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        d.Filters.Add(SpecFilter("brand", "Brand", "brand", "itsv_spec_brand"));
        d.Filters.Add(SpecFilter("thickness", "Thickness", "thickness", "itsv_spec_thickness"));
        d.Filters.Add(SpecFilter("machine", "Machine", "machine", "itsv_spec_machine"));
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("inv_date", "Date"), ReportCol.Ref("inv_no", "Invoice No.", SalesPage),
            ReportCol.Text("unit", "Business Unit"), ReportCol.Text("customer", "Customer Name"), ReportCol.Text("item", "Item"), ReportCol.Text("pitch", "Pitch"),
            ReportCol.Text("crust", "Crust"), ReportCol.Text("brand", "Brand"), ReportCol.Text("thickness", "Thickness"), ReportCol.Text("colour", "Colour"),
            ReportCol.Text("coating", "Coating"), ReportCol.Text("yield", "Yield/Strength"), ReportCol.Text("width", "Width"), ReportCol.Text("machine", "Machine"),
            ReportCol.Text("item_name", "Item Name"), ReportCol.Text("asm", "ASM"), ReportCol.Text("route", "Route"),
            ReportCol.Qty("qty", "Qty", false).Hint("Quantities are in each line's own unit, so the column is not added up."), ReportCol.Text("uom", "Unit"),
            ReportCol.Money("rate", "Rate").Hint("Taxable amount / quantity."), ReportCol.Money("taxable", "Taxable Amt", true), ReportCol.Money("total", "Total Amount", true),
            ReportCol.Qty("weight", "Weight (kg)", true).Hint("Quantity x the Item Master Spec Weight KG."));
        d.Cards.Add(new ReportCard("Invoice Lines", "count(*)", "int", "Invoice lines in the period."));
        d.Cards.Add(new ReportCard("Invoices", "count(distinct x.inv_no)", "int", "Distinct invoices."));
        d.Cards.Add(new ReportCard("Taxable Amount", "sum(x.taxable)", "money", "Total taxable amount."));
        d.Cards.Add(new ReportCard("Total Amount", "sum(x.total)", "money", "Total amount including tax."));
        d.Cards.Add(new ReportCard("Weight (kg)", "sum(x.weight)", "qty", "Quantity x Spec Weight KG; items without a weight in the Item Master count as 0."));
        d.Cards.Add(new ReportCard("Qty (SQMT)", "sum(if(x.uom='SQMT',x.qty,0))", "qty", "Quantity sold in SQMT."));
        d.Cards.Add(new ReportCard("Qty (KGS)", "sum(if(x.uom='KGS',x.qty,0))", "qty", "Quantity sold in KGS."));
        d.Cards.Add(new ReportCard("Qty (NOS)", "sum(if(x.uom='NOS',x.qty,0))", "qty", "Quantity sold in NOS."));
        return d;
    }

    // ================= 3. Dispatch consolidated =================
    static ReportDef Dispatch()
    {
        var d = new ReportDef
        {
            Key = "dispatch-consolidated", Title = "Dispatch Consolidated Report",
            Description = "Invoices dispatched in the period with their order, vehicle, driver, weight and route.",
            PageId = 27, DateLabel = "Invoice date",
            WhExpr = "sm.branch_id", DateExpr = "sm.sm_date", Where = InvoiceWhere,
            Select = "sm.sm_id as id, sm.sm_id as oid, " + Dt("sm.sm_date") + " as inv_date, sm.sm_invoice_no as inv_no, " + Dt("smo.smo_date") + " as so_date, " + SoNo() + " as so_no, "
                + "b.branch_name as unit, c.cust_name as customer, " + Asm + " as asm, ifnull(sm.sm_netamount,0) as amount, "
                + "if(ifnull(sm.sm_vehicle_no,'') not in ('','0'),sm.sm_vehicle_no,nullif(trim(concat(ifnull(veh.first_name,''),' ',ifnull(veh.last_name,''))),'')) as vehicle, "
                + "nullif(trim(concat(ifnull(drv.first_name,''),' ',ifnull(drv.last_name,''))),'') as driver, nullif(drv.phone,'') as driver_phone, "
                + InvoiceWeight() + " as weight, dist.dis_name as route, case sm.sm_delivery_status when 2 then 'Delivered' else 'Dispatched' end as status",
            From = "tbl_sales_master sm" + CustJoin("sm") + BranchJoin("sm")
                + " left join tbl_sales_master_order smo on smo.smo_id=sm.sm_refid and ifnull(sm.sm_refid,0)>0 "
                + "left join tbl_user_details veh on veh.user_id=sm.sm_delivery_vehicle_id left join tbl_user_details drv on drv.user_id=sm.sm_delivered_id",
            SearchExprs = new[] { "sm.sm_invoice_no", "smo.smo_invoice_no", "cast(smo.smo_id as char)", "c.cust_name", "sm.sm_vehicle_no" }, SearchHint = "Invoice / order no., customer or vehicle",
            DefaultSort = "route", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        d.Filters.Add(Choice("status", "Status", "1", "Dispatched (not yet delivered)", "sm.sm_delivery_status=1", "2", "Delivered", "sm.sm_delivery_status=2"));
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("inv_date", "Date"), ReportCol.Ref("inv_no", "Sales Inv. No.", SalesPage),
            ReportCol.Date("so_date", "SO Date"), ReportCol.Text("so_no", "SO No."), ReportCol.Text("unit", "Business Unit"), ReportCol.Text("customer", "Customer Name"),
            ReportCol.Text("asm", "ASM"), ReportCol.Money("amount", "Amount", true), ReportCol.Text("vehicle", "Vehicle No."), ReportCol.Text("driver", "Driver Name"),
            ReportCol.Text("driver_phone", "Driver Contact No."), ReportCol.Qty("weight", "Item Weight (kg)", true).Hint("Quantity x the Item Master Spec Weight KG."),
            ReportCol.Text("route", "Route Code"), ReportCol.Text("status", "Status"));
        d.Cards.Add(new ReportCard("Invoices", "count(*)", "int", "Invoices dispatched in the period."));
        d.Cards.Add(new ReportCard("Customers", "count(distinct x.customer)", "int", "Distinct customers."));
        d.Cards.Add(new ReportCard("Amount", "sum(x.amount)", "money", "Total invoice value."));
        d.Cards.Add(new ReportCard("Weight (kg)", "sum(x.weight)", "qty", "Quantity x Spec Weight KG."));
        d.Cards.Add(new ReportCard("Vehicles", "count(distinct nullif(x.vehicle,''))", "int", "Distinct vehicles."));
        d.Cards.Add(new ReportCard("Delivered", "sum(x.status='Delivered')", "int", "Invoices already delivered."));
        return d;
    }

    // ================= 4. Loading plan =================
    static ReportDef LoadingPlan()
    {
        var d = new ReportDef
        {
            Key = "loading-plan", Title = "Loading Plan Report",
            Description = "Approved orders to load, with the customer place, delivery site, machines, weight and route.",
            PageId = 27, DateLabel = "Order date",
            WhExpr = "smo.branch_id", DateExpr = "smo.smo_date", Where = "smo.smo_delivery_status in (2,3,9,10)",
            Select = "smo.smo_id as id, smo.smo_id as oid, " + Dt("smo.smo_date") + " as so_date, " + SoNo() + " as so_no, b.branch_name as unit, c.cust_name as customer, "
                + "c.cust_city as place, (select replace(replace(sa.sosa_address,char(13),''),char(10),', ') from tbl_sales_order_shp_address sa where sa.smo_id=smo.smo_id and sa.sm_id=0 limit 1) as site, "
                + "(select group_concat(distinct nullif(trim(n_so.sio_item_note),'') separator '; ') from tbl_sales_items_order n_so where n_so.smo_id=smo.smo_id) as remarks, "
                + "nullif(trim(smo.smo_specialnote),'') as narration, " + OrderMachines() + " as machines, " + OrderWeight() + " as weight, dist.dis_name as route, " + Asm + " as asm, "
                + "case smo.smo_delivery_status when 10 then 'YES' when 9 then 'PARTIAL' else 'NO' end as dispatched",
            From = "tbl_sales_master_order smo" + CustJoin("smo") + BranchJoin("smo"),
            SearchExprs = new[] { "smo.smo_invoice_no", "cast(smo.smo_id as char)", "c.cust_name", "c.cust_city" }, SearchHint = "Order no., customer or place",
            DefaultSort = "route", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        d.Filters.Add(Choice("dispatched", "Dispatched", "no", "No", "smo.smo_delivery_status in (2,3)", "partial", "Partial", "smo.smo_delivery_status=9", "yes", "Yes", "smo.smo_delivery_status=10"));
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("so_date", "Date"), ReportCol.Ref("so_no", "S.O. No.", OrderPage), ReportCol.Text("unit", "Business Unit"),
            ReportCol.Text("customer", "Customer Name"), ReportCol.Text("place", "Customer Place"), ReportCol.Text("site", "Delivery Site"), ReportCol.Text("remarks", "Remarks"),
            ReportCol.Text("narration", "Narration"), ReportCol.Text("machines", "Item Machine"), ReportCol.Qty("weight", "Item Weight (kg)", true).Hint("Quantity x the Item Master Spec Weight KG."),
            ReportCol.Text("route", "Route Code"), ReportCol.Text("asm", "ASM"), ReportCol.Text("dispatched", "Dispatched"));
        d.Cards.Add(new ReportCard("Orders", "count(*)", "int", "Approved, processed, partially and fully delivered orders in the period."));
        d.Cards.Add(new ReportCard("Customers", "count(distinct x.customer)", "int", "Distinct customers."));
        d.Cards.Add(new ReportCard("Weight (kg)", "sum(x.weight)", "qty", "Quantity x Spec Weight KG."));
        d.Cards.Add(new ReportCard("Not Dispatched", "sum(x.dispatched='NO')", "int", "Orders with nothing delivered yet."));
        d.Cards.Add(new ReportCard("Partly Dispatched", "sum(x.dispatched='PARTIAL')", "int", "Partially delivered orders."));
        d.Cards.Add(new ReportCard("Dispatched", "sum(x.dispatched='YES')", "int", "Fully delivered orders."));
        return d;
    }

    // ================= 5. Production list =================
    static ReportDef ProductionList()
    {
        var d = new ReportDef
        {
            Key = "production-list", Title = "Production List",
            Description = "Order lines that must be manufactured (items with a bill of material) on open orders.",
            PageId = 27, DateLabel = "Order date",
            WhExpr = "smo.branch_id", DateExpr = "smo.smo_date",
            Where = "smo.smo_delivery_status in (2,3,9) and im.itsv_bom_enabled=1 and exists(select 1 from tbl_item_master_bom bo where bo.itm_id_output=sio.itm_id and bo.itmbi_type=1)",
            Select = "sio.sio_id as id, smo.smo_id as oid, " + Dt("smo.smo_date") + " as so_date, " + SoNo() + " as so_no, b.branch_name as unit, c.cust_name as customer, "
                + "sio.itm_name as item_name, im.itm_code as item_code, s_yield.itsv_name as yield, s_coat.itsv_name as coating, s_brand.itsv_name as brand, s_thick.itsv_name as thickness, "
                + "s_colour.itsv_name as colour, s_pitch.itsv_name as pitch, s_mach.itsv_name as machine, "
                + "round(ifnull(sio.sio_length,0)*case u.tum_type_id when 2 then sqrt(ifnull(u.tum_convertion_fac,1)) when 1 then ifnull(u.tum_convertion_fac,1) else 1 end,3) as length_m, "
                + "ifnull(sio.sio_no_piece,0) as pieces, ifnull(sio.sio_finalqty,0) as qty, u.tum_name as uom, ifnull(sio.sio_finalqty,0)*" + Wt("im", "u") + " as weight, "
                + "ifnull(nullif(trim(sio.sio_print_name),''),nullif(trim(im.itsv_printing_name),'')) as remarks, nullif(trim(smo.smo_specialnote),'') as narration, " + Asm + " as asm, "
                + Dt("smo.smo_approved_date") + " as auth_date, nullif(trim(concat(ifnull(apr.first_name,''),' ',ifnull(apr.last_name,''))),'') as auth_by, dist.dis_name as route, "
                + "(select group_concat(distinct r_im.itm_name order by r_im.itm_name separator ', ') from tbl_item_master_bom r_bo inner join tbl_item_master r_im on r_im.itm_id=r_bo.itm_id_input "
                + "where r_bo.itm_id_output=sio.itm_id and r_bo.itmbi_type=1) as rm_name, "
                + "(select group_concat(distinct r_b.itbh_no order by r_b.itbh_no separator ', ') from tbl_item_batchstock_reserve r_r inner join tbl_item_batch r_b on r_b.itbh_id=r_r.itbh_id "
                + "inner join tbl_itembranch_stock r_t on r_t.itbs_id=r_b.itbs_id where r_r.sio_id=sio.sio_id and r_r.itbsr_qty>0 and r_t.itm_id<>sio.itm_id) as rm_batch",
            From = "tbl_sales_items_order sio inner join tbl_sales_master_order smo on smo.smo_id=sio.smo_id inner join tbl_item_master im on im.itm_id=sio.itm_id"
                + CustJoin("smo") + BranchJoin("smo") + " left join tbl_item_uom u on u.tum_id=if(ifnull(sio.tum_id,0)>0,sio.tum_id,im.itsv_uom_sales) "
                + "left join tbl_user_details apr on apr.user_id=smo.smo_approved_id"
                + Spec("s_yield", "im", "itsv_spec_yield_strength") + Spec("s_coat", "im", "itsv_spec_coating") + Spec("s_brand", "im", "itsv_spec_brand")
                + Spec("s_thick", "im", "itsv_spec_thickness") + Spec("s_colour", "im", "itsv_spec_colour") + Spec("s_pitch", "im", "itsv_spec_pitch") + Spec("s_mach", "im", "itsv_spec_machine"),
            SearchExprs = new[] { "smo.smo_invoice_no", "cast(smo.smo_id as char)", "c.cust_name", "sio.itm_name", "im.itm_code" }, SearchHint = "Order no., customer or item",
            DefaultSort = "so_date", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        d.Filters.Add(SpecFilter("brand", "Brand", "brand", "itsv_spec_brand"));
        d.Filters.Add(SpecFilter("thickness", "Thickness", "thickness", "itsv_spec_thickness"));
        d.Filters.Add(SpecFilter("machine", "Machine", "machine", "itsv_spec_machine"));
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("so_date", "Date"), ReportCol.Ref("so_no", "Order No.", OrderPage), ReportCol.Text("unit", "Business Unit"),
            ReportCol.Text("customer", "Customer Name"), ReportCol.Text("item_name", "Item Name"), ReportCol.Text("item_code", "Item Code"), ReportCol.Text("yield", "Yield/Strength"),
            ReportCol.Text("coating", "Coating"), ReportCol.Text("brand", "Brand"), ReportCol.Text("thickness", "Thickness"), ReportCol.Text("colour", "Colour"), ReportCol.Text("pitch", "Pitch"),
            ReportCol.Text("machine", "Machine"), ReportCol.Qty("length_m", "Mtr/Pcs", false).Hint("Line length in metres."),
            ReportCol.Qty("pieces", "No. of Pieces", false), ReportCol.Qty("qty", "Quantity", false).Hint("Quantities are in each line's own unit, so the column is not added up."),
            ReportCol.Text("uom", "Unit"), ReportCol.Qty("weight", "Item Weight (kg)", true).Hint("Quantity x the Item Master Spec Weight KG."),
            ReportCol.Text("remarks", "Remarks").Hint("The line's print name."), ReportCol.Text("narration", "Narration"), ReportCol.Text("asm", "ASM"),
            ReportCol.Date("auth_date", "Authorize Date"), ReportCol.Text("auth_by", "Authorize By"), ReportCol.Text("route", "Route Code"),
            ReportCol.Text("rm_name", "Raw Material Name"), ReportCol.Text("rm_batch", "Batch No.").Hint("Raw-material batches reserved for the line."));
        d.Cards.Add(new ReportCard("Lines", "count(*)", "int", "Lines to manufacture."));
        d.Cards.Add(new ReportCard("Orders", "count(distinct x.so_no)", "int", "Distinct orders."));
        d.Cards.Add(new ReportCard("Weight (kg)", "sum(x.weight)", "qty", "Quantity x Spec Weight KG."));
        d.Cards.Add(new ReportCard("Qty (SQMT)", "sum(if(x.uom='SQMT',x.qty,0))", "qty", "Quantity in SQMT."));
        d.Cards.Add(new ReportCard("Qty (MTR)", "sum(if(x.uom='MTR',x.qty,0))", "qty", "Quantity in MTR."));
        d.Cards.Add(new ReportCard("Qty (NOS)", "sum(if(x.uom='NOS',x.qty,0))", "qty", "Quantity in NOS."));
        d.Cards.Add(new ReportCard("No Raw Material Reserved", "sum(x.rm_batch is null)", "int", "Lines without a reserved raw-material batch."));
        return d;
    }

    // ================= 6. Sales order status =================
    static ReportDef SalesOrderStatus()
    {
        string uomBatch = " left join tbl_item_uom bu on bu.tum_id=rb.tum_id ";
        string reserve = "from tbl_item_batchstock_reserve r inner join tbl_item_batch rb on rb.itbh_id=r.itbh_id inner join tbl_itembranch_stock rt on rt.itbs_id=rb.itbs_id" + uomBatch
            + "where r.sio_id=sio.sio_id and r.itbsr_qty>0 and ";
        var d = new ReportDef
        {
            Key = "sales-order-status", Title = "Sales Order Status Report",
            Description = "Order lines with the quantity dispatched and the finished goods, work in progress and raw material behind them.",
            PageId = 27, DateLabel = "Order date",
            WhExpr = "smo.branch_id", DateExpr = "smo.smo_date", Where = "smo.smo_delivery_status in (2,3,9,10)",
            Select = "sio.sio_id as id, smo.smo_id as oid, " + Dt("smo.smo_date") + " as so_date, " + SoNo() + " as so_no, b.branch_name as unit, sio.itm_name as item_name, u.tum_name as uom, "
                + Asm + " as asm, c.cust_id as cust_code, c.cust_name as bill_to, c.cust_name as ship_to, ifnull(dist.dis_name,c.cust_city) as destination, s_brand.itsv_name as brand, "
                + "s_thick.itsv_name as thickness, ifnull(sio.sio_finalqty,0) as qty, ifnull(sio.sio_finalqty,0)*" + Wt("im", "u") + " as weight, "
                + "(select ifnull(sum(i_si.si_qty),0) from tbl_sales_items i_si inner join tbl_sales_master i_sm on i_sm.sm_id=i_si.sm_id where i_si.sio_id=sio.sio_id "
                + "and i_sm.sm_refid=sio.smo_id and i_sm.sm_delivery_status not in (4,5) and ifnull(i_sm.sm_is_inter_stock_transfer_invoice,0)=0) as dispatched, "
                + "(select ifnull(sum(r.itbsr_qty*" + Factor("bu", "u") + "),0) " + reserve + "rt.itm_id=sio.itm_id) as fg, "
                + "(select ifnull(sum(r.itbsr_qty),0) " + reserve + "rt.itm_id<>sio.itm_id) as rm",
            From = "tbl_sales_items_order sio inner join tbl_sales_master_order smo on smo.smo_id=sio.smo_id left join tbl_item_master im on im.itm_id=sio.itm_id"
                + CustJoin("smo") + BranchJoin("smo") + " left join tbl_item_uom u on u.tum_id=if(ifnull(sio.tum_id,0)>0,sio.tum_id,im.itsv_uom_sales)"
                + Spec("s_brand", "im", "itsv_spec_brand") + Spec("s_thick", "im", "itsv_spec_thickness"),
            Outer = "b.id, b.oid, b.so_date, b.so_no, b.unit, b.item_name, b.uom, b.asm, b.cust_code, b.bill_to, b.ship_to, b.destination, b.brand, b.thickness, b.qty, b.weight, b.dispatched, b.fg, "
                + "if(b.rm>0,greatest(0,b.qty-b.dispatched-b.fg),0) as wip, b.rm, "
                + "case when b.qty>0 and b.dispatched>=b.qty-0.0005 then 'Dispatched' when b.fg>0 and b.fg>=b.qty-b.dispatched-0.0005 then 'Ready to dispatch' "
                + "when b.rm>0 then 'In production (RM reserved)' when b.fg>0 then 'Partly ready' else 'Pending' end as status",
            SearchExprs = new[] { "smo.smo_invoice_no", "cast(smo.smo_id as char)", "c.cust_name", "sio.itm_name" }, SearchHint = "Order no., customer or item",
            DefaultSort = "so_date", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        d.Filters.Add(SpecFilter("brand", "Brand", "brand", "itsv_spec_brand"));
        d.Filters.Add(Choice("orderStatus", "Order status", "2", "Approved", "smo.smo_delivery_status=2", "3", "Processed", "smo.smo_delivery_status=3",
            "9", "Partially Delivered", "smo.smo_delivery_status=9", "10", "Fully Delivered", "smo.smo_delivery_status=10"));
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Ref("so_no", "SO No.", OrderPage), ReportCol.Date("so_date", "Date"), ReportCol.Text("item_name", "SO Item"),
            ReportCol.Text("unit", "Business Unit"), ReportCol.Text("uom", "Unit"), ReportCol.Text("asm", "ASM"), ReportCol.Int("cust_code", "Customer Code", false),
            ReportCol.Text("bill_to", "Bill To Party"), ReportCol.Text("ship_to", "Ship To Party"), ReportCol.Text("destination", "Destination"), ReportCol.Text("brand", "Brand"),
            ReportCol.Text("thickness", "Thickness"), ReportCol.Qty("qty", "Qty", false).Hint("Quantities are in each line's own unit, so the column is not added up."),
            ReportCol.Qty("weight", "Weight (kg)", true).Hint("Quantity x the Item Master Spec Weight KG."),
            ReportCol.Qty("dispatched", "Dispatched", false).Hint("Quantity on valid invoices of the order (cancelled and rejected invoices excluded)."),
            ReportCol.Qty("fg", "FG", false).Hint("Finished goods reserved for the line (in the line's unit)."),
            ReportCol.Qty("wip", "WIP", false).Hint("Quantity still to be produced while raw material is reserved for the line."),
            ReportCol.Qty("rm", "RM", false).Hint("Raw material reserved for the line (in the batch's unit, normally KGS)."), ReportCol.Text("status", "Status"));
        d.Cards.Add(new ReportCard("Order Lines", "count(*)", "int", "Lines of the orders in the period."));
        d.Cards.Add(new ReportCard("Orders", "count(distinct x.so_no)", "int", "Distinct orders."));
        d.Cards.Add(new ReportCard("Weight (kg)", "sum(x.weight)", "qty", "Quantity x Spec Weight KG."));
        d.Cards.Add(new ReportCard("Dispatched", "sum(x.status='Dispatched')", "int", "Lines fully dispatched."));
        d.Cards.Add(new ReportCard("Ready to Dispatch", "sum(x.status='Ready to dispatch')", "int", "Lines whose remaining quantity is reserved as finished goods."));
        d.Cards.Add(new ReportCard("In Production", "sum(x.status='In production (RM reserved)')", "int", "Lines with raw material reserved and still to be produced."));
        d.Cards.Add(new ReportCard("Pending", "sum(x.status in ('Pending','Partly ready'))", "int", "Lines with nothing or only part of the stock reserved."));
        return d;
    }

    // ================= 7. Customer wise pending sales orders =================
    static ReportDef PendingOrders()
    {
        var d = new ReportDef
        {
            Key = "pending-sales-orders", Title = "Customer Wise Pending Sales Order Report",
            Description = "Orders that are approved, reserved, produced or partly delivered and not yet fully delivered.",
            PageId = 27, DateLabel = "Order date",
            WhExpr = "smo.branch_id", DateExpr = "smo.smo_date", Where = "smo.smo_delivery_status in (2,3,9)",
            Select = "smo.smo_id as id, smo.smo_id as oid, " + Dt("smo.smo_date") + " as so_date, " + SoNo() + " as so_no, b.branch_name as unit, c.cust_name as customer, "
                + OrderMachines() + " as machines, ifnull(smo.smo_netamount,0) as amount, nullif(trim(concat(ifnull(cu.first_name,''),' ',ifnull(cu.last_name,''))),'') as created_by, "
                + "cast(null as char) as modified_by, " + Asm + " as asm, dist.dis_name as route, "
                + "case when pr.smo_id is not null then 'Produced' when smo.smo_delivery_status=9 then 'Partially Delivered' when smo.smo_delivery_status=3 then 'Reserved' else 'Approved' end as stage",
            From = "tbl_sales_master_order smo" + CustJoin("smo") + BranchJoin("smo") + " left join tbl_user_details cu on cu.user_id=smo.smo_userid "
                + "left join (select distinct s2.smo_id from " + ProducedLines + " p2 inner join tbl_sales_items_order s2 on s2.sio_id=p2.sio_id) pr on pr.smo_id=smo.smo_id",
            SearchExprs = new[] { "smo.smo_invoice_no", "cast(smo.smo_id as char)", "c.cust_name" }, SearchHint = "Order no. or customer",
            DefaultSort = "so_date", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        d.Filters.Add(Choice("stage", "Status", "approved", "Approved", "smo.smo_delivery_status=2 and pr.smo_id is null", "reserved", "Reserved", "smo.smo_delivery_status=3 and pr.smo_id is null",
            "produced", "Produced", "pr.smo_id is not null", "partial", "Partially Delivered", "smo.smo_delivery_status=9 and pr.smo_id is null"));
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("so_date", "Date"), ReportCol.Ref("so_no", "Order No.", OrderPage), ReportCol.Text("unit", "Business Unit"),
            ReportCol.Text("customer", "Customer Name"), ReportCol.Text("machines", "Machine"), ReportCol.Money("amount", "Amount", true), ReportCol.Text("created_by", "Created User"),
            ReportCol.Text("modified_by", "Modified User").Hint("The order does not record who modified it yet."), ReportCol.Text("asm", "ASM"), ReportCol.Text("route", "Route Code"),
            ReportCol.Text("stage", "Status"));
        d.Cards.Add(new ReportCard("Pending Orders", "count(*)", "int", "Orders not yet fully delivered."));
        d.Cards.Add(new ReportCard("Customers", "count(distinct x.customer)", "int", "Distinct customers."));
        d.Cards.Add(new ReportCard("Order Value", "sum(x.amount)", "money", "Total net amount of the pending orders."));
        d.Cards.Add(new ReportCard("Approved", "sum(x.stage='Approved')", "int", "Approved, nothing reserved yet."));
        d.Cards.Add(new ReportCard("Reserved", "sum(x.stage='Reserved')", "int", "Orders holding a reservation."));
        d.Cards.Add(new ReportCard("Produced", "sum(x.stage='Produced')", "int", "Orders with a production entry."));
        d.Cards.Add(new ReportCard("Partially Delivered", "sum(x.stage='Partially Delivered')", "int", "Orders with a delivered invoice and more to deliver."));
        return d;
    }

    // ================= 8. Manufacturing report =================
    static ReportDef Manufacturing()
    {
        var d = new ReportDef
        {
            Key = "manufacturing-report", Title = "Manufacturing Report",
            Description = "Production entries with the raw material consumed and the finished goods made.",
            PageId = 27, DateLabel = "Production date",
            WhExpr = "fb.branch_id", DateExpr = "pm.itpm_docdate",
            Select = "pm.itpm_id as id, smo.smo_id as oid, " + Dt("pm.itpm_docdate") + " as m_date, " + SoNo() + " as so_no, pm.itpm_doc_no as entry_no, c.cust_name as customer, "
                + "(select group_concat(distinct r_im.itm_name order by r_im.itm_name separator ', ') from tbl_item_pro_items r_pi inner join tbl_item_batch r_b on r_b.itbh_id=r_pi.itbh_id "
                + "left join tbl_item_master r_im on r_im.itm_id=r_b.itm_id where r_pi.itpm_id=pm.itpm_id and r_pi.itpi_inputoutput=1) as rm_name, fim.itm_name as fg_name, "
                + "(select group_concat(distinct " + BatchLabel.Sql("r_b") + " order by r_b.itbh_no separator ', ') from tbl_item_pro_items r_pi inner join tbl_item_batch r_b on r_b.itbh_id=r_pi.itbh_id "
                + "where r_pi.itpm_id=pm.itpm_id and r_pi.itpi_inputoutput=1) as rm_batch, "
                + "concat(" + BatchLabel.Sql("fb") + ",ifnull(concat(' ',nullif(" + ItemDimension.Batch("fb", "fdu") + ",'')),'')) as fg_batch, "
                + "(select ifnull(sum(r_pi.itpi_quantity),0) from tbl_item_pro_items r_pi where r_pi.itpm_id=pm.itpm_id and r_pi.itpi_inputoutput=1) as rm_qty, "
                + "(select group_concat(distinct r_u.tum_name order by r_u.tum_name separator ', ') from tbl_item_pro_items r_pi inner join tbl_item_batch r_b on r_b.itbh_id=r_pi.itbh_id "
                + "left join tbl_item_uom r_u on r_u.tum_id=r_b.tum_id where r_pi.itpm_id=pm.itpm_id and r_pi.itpi_inputoutput=1) as rm_unit, "
                + "ifnull(po.out_qty,0) as fg_qty, fu.tum_name as fg_unit, cast(null as decimal(18,3)) as scrap",
            From = "tbl_item_pro_master pm inner join " + ProducedLines + " po on po.itpm_id=pm.itpm_id inner join tbl_item_batch fb on fb.itbh_id=po.itbh_id "
                + "left join tbl_sales_items_order sio on sio.sio_id=po.sio_id left join tbl_sales_master_order smo on smo.smo_id=sio.smo_id"
                + CustJoin("smo") + " left join tbl_item_master fim on fim.itm_id=fb.itm_id left join tbl_item_uom fu on fu.tum_id=fb.tum_id" + ItemDimension.BatchJoin("fb", "fdu"),
            SearchExprs = new[] { "pm.itpm_doc_no", "smo.smo_invoice_no", "cast(smo.smo_id as char)", "c.cust_name", "fim.itm_name", "fb.itbh_no" }, SearchHint = "Entry / order no., customer or item",
            DefaultSort = "m_date", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("m_date", "Date"), ReportCol.Ref("so_no", "SO No.", OrderPage), ReportCol.Text("entry_no", "Production Entry No."),
            ReportCol.Text("customer", "Customer Name"), ReportCol.Text("rm_name", "RM Name"), ReportCol.Text("fg_name", "FG Name"), ReportCol.Text("rm_batch", "Raw Material Batch No."),
            ReportCol.Text("fg_batch", "FG Batch No. & Size"), ReportCol.Qty("rm_qty", "Raw Mat. Qty", false).Hint("In the raw-material batch's unit (normally KGS), so the column is not added up."),
            ReportCol.Text("rm_unit", "Unit"), ReportCol.Qty("fg_qty", "FG Qty", false).Hint("In the finished unit, so the column is not added up."), ReportCol.Text("fg_unit", "Finished Goods Unit"),
            ReportCol.Qty("scrap", "Scrap Weight", true).Hint("Scrap is not recorded on a production entry yet."));
        d.Cards.Add(new ReportCard("Production Entries", "count(*)", "int", "Production entries in the period."));
        d.Cards.Add(new ReportCard("Orders", "count(distinct x.so_no)", "int", "Distinct orders produced for."));
        d.Cards.Add(new ReportCard("RM Consumed (KGS)", "sum(if(x.rm_unit='KGS',x.rm_qty,0))", "qty", "Raw material consumed, in KGS."));
        d.Cards.Add(new ReportCard("FG Made (SQMT)", "sum(if(x.fg_unit='SQMT',x.fg_qty,0))", "qty", "Finished goods made, in SQMT."));
        d.Cards.Add(new ReportCard("FG Made (MTR)", "sum(if(x.fg_unit='MTR',x.fg_qty,0))", "qty", "Finished goods made, in MTR."));
        d.Cards.Add(new ReportCard("FG Made (NOS)", "sum(if(x.fg_unit='NOS',x.fg_qty,0))", "qty", "Finished goods made, in NOS."));
        d.Cards.Add(new ReportCard("Scrap (kg)", "sum(x.scrap)", "qty", "Scrap is not recorded yet."));
        return d;
    }

    // ================= 9. Profitability (invoice wise) =================
    static ReportDef Profitability()
    {
        var d = new ReportDef
        {
            Key = "profitability-invoice-wise", Title = "Profitability - Invoice Wise",
            Description = "Profit per invoice line and batch: sales rate against the batch's purchase rate (all rates before tax).",
            PageId = 45, DateLabel = "Invoice date",
            WhExpr = "sm.branch_id", DateExpr = "sm.sm_date", Where = InvoiceWhere,
            Select = "si.si_id as id, sm.sm_id as oid, " + Dt("sm.sm_date") + " as inv_date, sm.sm_invoice_no as inv_no, c.cust_name as customer, " + Asm + " as asm, "
                + "s_brand.itsv_name as brand, s_thick.itsv_name as thickness, s_mach.itsv_name as machine, si.itm_name as item_name, "
                + "concat(" + BatchLabel.Sql("bt") + ",ifnull(concat(' ',nullif(" + ItemDimension.Batch("bt", "bdu") + ",'')),'')) as batch_name, "
                + "ifnull(si.si_qty,0) as qty, u.tum_name as uom, ifnull(si.si_net_amount,0)-ifnull(si.si_tax_amount,0) as taxable, "
                + "if(bt.itbh_cost is not null,bt.itbh_cost/" + Factor("bu", "u") + ",ifnull(tis.itbs_purchase_price,0)) as cost_rate",
            From = "tbl_sales_items si inner join tbl_sales_master sm on sm.sm_id=si.sm_id" + CustJoin("sm")
                + " left join tbl_itembranch_stock tis on tis.itbs_id=si.itbs_id left join tbl_item_master im on im.itm_id=tis.itm_id "
                + "left join tbl_sales_items_order sio on sio.sio_id=si.sio_id left join tbl_item_uom u on u.tum_id=if(ifnull(sio.tum_id,0)>0,sio.tum_id,im.itsv_uom_sales) "
                + "left join tbl_item_batch bt on bt.itbh_id=si.itbh_id and ifnull(si.itbh_id,0)>0 left join tbl_item_uom bu on bu.tum_id=bt.tum_id" + ItemDimension.BatchJoin("bt", "bdu")
                + Spec("s_brand", "im", "itsv_spec_brand") + Spec("s_thick", "im", "itsv_spec_thickness") + Spec("s_mach", "im", "itsv_spec_machine"),
            Outer = "b.id, b.oid, b.inv_date, b.inv_no, b.customer, b.asm, b.brand, b.thickness, b.machine, b.item_name, b.batch_name, b.qty, b.uom, "
                + "b.cost_rate as purc_rate, 0 as exp1, 0 as exp2, b.cost_rate as total_rate, if(b.qty>0,b.taxable/b.qty,0) as sales_rate, "
                + "if(b.taxable<>0,(b.taxable-b.qty*b.cost_rate)/b.taxable*100,0) as profit_pct, b.taxable-b.qty*b.cost_rate as profit, b.taxable as sales_amt, b.qty*b.cost_rate as cost_amt",
            SearchExprs = new[] { "sm.sm_invoice_no", "c.cust_name", "si.itm_name" }, SearchHint = "Invoice no., customer or item",
            DefaultSort = "inv_date", DefaultDir = "asc"
        };
        d.Filters.Add(AsmFilter());
        d.Filters.Add(RouteFilter());
        d.Filters.Add(SpecFilter("brand", "Brand", "brand", "itsv_spec_brand"));
        d.Filters.Add(SpecFilter("thickness", "Thickness", "thickness", "itsv_spec_thickness"));
        d.Filters.Add(SpecFilter("machine", "Machine", "machine", "itsv_spec_machine"));
        d.Filters.Add(Choice("result", "Result", "profit", "Profit", "si.si_net_amount-ifnull(si.si_tax_amount,0)>=ifnull(si.si_qty,0)*if(bt.itbh_cost is not null,bt.itbh_cost/" + Factor("bu", "u") + ",ifnull(tis.itbs_purchase_price,0))",
            "loss", "Loss", "si.si_net_amount-ifnull(si.si_tax_amount,0)<ifnull(si.si_qty,0)*if(bt.itbh_cost is not null,bt.itbh_cost/" + Factor("bu", "u") + ",ifnull(tis.itbs_purchase_price,0))"));
        Cols(d, ReportCol.Hidden("id"), ReportCol.Hidden("oid"), ReportCol.Date("inv_date", "Date"), ReportCol.Ref("inv_no", "Sales Inv. No.", SalesPage), ReportCol.Text("customer", "Customer Name"),
            ReportCol.Text("asm", "ASM"), ReportCol.Text("brand", "Brand"), ReportCol.Text("thickness", "Thickness"), ReportCol.Text("machine", "Machine"), ReportCol.Text("item_name", "Item Name"),
            ReportCol.Text("batch_name", "Batch Name"), ReportCol.Qty("qty", "Qty", false).Hint("Quantities are in each line's own unit, so the column is not added up."), ReportCol.Text("uom", "Unit"),
            ReportCol.Money("purc_rate", "Purc Rate").Hint("The batch cost per sales unit (the item's purchase price when the line has no batch)."),
            ReportCol.Money("exp1", "-Addt Exp1").Hint("Additional expenses are not recorded yet."), ReportCol.Money("exp2", "-Addt Exp2").Hint("Additional expenses are not recorded yet."),
            ReportCol.Money("total_rate", "Total Purc Rate"), ReportCol.Money("sales_rate", "Sales Rate").Hint("Taxable amount / quantity."), ReportCol.Pct("profit_pct", "Profit Perc"),
            ReportCol.Money("profit", "Profit Amount", true), ReportCol.Money("sales_amt", "Sales Amount", true), ReportCol.Money("cost_amt", "Cost Amount", true));
        d.Cards.Add(new ReportCard("Invoice Lines", "count(*)", "int", "Invoice lines (one per batch) in the period."));
        d.Cards.Add(new ReportCard("Sales (before tax)", "sum(x.sales_amt)", "money", "Total taxable sales."));
        d.Cards.Add(new ReportCard("Cost", "sum(x.cost_amt)", "money", "Quantity x total purchase rate."));
        d.Cards.Add(new ReportCard("Profit", "sum(x.profit)", "money", "Sales less cost."));
        d.Cards.Add(new ReportCard("Profit %", "if(sum(x.sales_amt)<>0,sum(x.profit)/sum(x.sales_amt)*100,0)", "pct", "Profit as a percentage of sales."));
        d.Cards.Add(new ReportCard("Loss-making Lines", "sum(x.profit<0)", "int", "Lines sold below cost."));
        return d;
    }
}
