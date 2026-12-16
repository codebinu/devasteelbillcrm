using System.Collections.Generic;
using Newtonsoft.Json;

public class PurchasePayment
{
    public decimal? paid_amount { get; set; }
    public decimal? cash_amount { get; set; }
    public decimal? cheque_amount { get; set; }
    public string cheque_no { get; set; }
    public string cheque_date { get; set; }
    public string cheque_bank { get; set; }
}

public class PurchaseFilters
{
    public int? pm_id { get; set; }
    public string pm_ref_no { get; set; }
    public string invoiceno { get; set; }
    public string vendorId { get; set; }
    public string userid { get; set; }
    public string purchasedate { get; set; }
    public string note { get; set; }
    public string warehouse { get; set; }
    public int? pm_status { get; set; }
    public string pm_cancelled_date { get; set; }
    public string branch_tax_method { get; set; }
    public string branch_tax_inclusive { get; set; }
    public string pm_sessionid { get; set; }
    // Manual round off and carry forward amount (either may be negative; both are added to the net amount). null = 0.
    public decimal? roundoff { get; set; }
    public decimal? carry_forward_amt { get; set; }
    public PurchasePayment payment { get; set; }
}

public class PurchaseItem
{
    public int? pi_id { get; set; }
    public int? row_no { get; set; }
    public int? itm_id { get; set; }
    public string itm_code { get; set; }
    public string itm_name { get; set; }
    public decimal? pi_org_price { get; set; }
    public decimal? pi_price { get; set; }
    public decimal? pi_qty { get; set; }
    public decimal? pi_discount_rate { get; set; }
    public decimal? pi_item_tax { get; set; }
    public decimal? pi_item_cess { get; set; }
    public decimal? pi_carton_count { get; set; }
    public decimal? pi_item_per_carton { get; set; }
    public string itbh_custbatchid { get; set; }
    public int? tum_id { get; set; }
    public decimal? itbh_no_piece { get; set; }
    public decimal? itbh_length { get; set; }
    public decimal? itbh_width { get; set; }
    // The width in metres (itbh_width_m); itbh_width above stays in the linear unit of tum_id. Saved after the purchase procedure, so it is not part of the procedure's JSON.
    [JsonIgnore]
    public decimal? width_m { get; set; }
    public decimal? itbh_kg { get; set; }
    public decimal? itbh_kgmeter { get; set; }
    public decimal? itbh_sqmt { get; set; }
    public int? itbh_status { get; set; }
    public decimal? itbh_cost { get; set; }
    public decimal? itbh_costwithinvoice { get; set; }
    public decimal? itbh_costwithoutinvoice { get; set; }
    public decimal? itbh_costotal { get; set; }
    public string itbh_createddate { get; set; }
    public string itbh_createduser { get; set; }
	public int? itsv_uom_purchase { get; set; }
}

public class PurchaseSaveRequest
{
    public PurchaseFilters purchase_filters { get; set; }
    public List<PurchaseItem> purchase_items { get; set; }
    public string time_zone { get; set; }
}
