using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Text.RegularExpressions;

// Print document of a purchase return (printPurchaseReturn.aspx): the Purchase Return / Debit Note sent to the vendor with the goods. Read-only; a user prints the returns of
// their own warehouses. The amounts are the stored ones, so an edit before receipt is reflected and a cancelled return is marked as cancelled.
public class PrPartyInfo
{
    public string name, address, city, state, country, regId, pan, phone, email;
}

public class PrPrintLine
{
    public string code, item, batch, uom, reason;
    public decimal qty, price, discountAmount, taxable, taxRate, cess, taxAmount, total;
}

public class PrPrintDoc
{
    public string number, date, status, purchaseInvoice, purchaseDate, note, preparedBy;
    public bool cancelled;
    public PrPartyInfo from, vendor;
    public List<PrPrintLine> lines = new List<PrPrintLine>();
    public decimal totalQty, totalDiscount, totalTaxable, totalTax, total;
}

public static partial class PurchaseReturn
{
    public static string ReasonName(int type)
    {
        switch (type)
        {
            case 0: return "Damaged";
            case 1: return "Expired";
            case 2: return "Good condition";
            default: return "";
        }
    }

    // Warehouse and vendor addresses may be stored as HTML from their forms: shown as plain text with the line breaks kept.
    static string PlainText(string html)
    {
        if (string.IsNullOrWhiteSpace(html))
            return "";
        string t = Regex.Replace(html, @"<\s*(br\s*/?|/p|/div|/li|/tr|/h[1-6])\s*>", "\n", RegexOptions.IgnoreCase);
        t = Regex.Replace(t, "<[^>]*>", "");
        t = System.Net.WebUtility.HtmlDecode(t).Replace('\u00A0', ' ');
        return string.Join("\n", t.Replace("\r", "").Split('\n').Select(x => Regex.Replace(x, @"\s+", " ").Trim()).Where(x => x != ""));
    }

    public static PrPrintDoc PrintDocument(int staffId, int prmId)
    {
        DataTable h = Q("select prm.prm_id,prm.prm_invoice_no,date_format(prm.prm_date,'%d-%b-%Y') as d,prm.prm_status,prm.prm_description,pm.pm_invoice_no,date_format(pm.pm_date,'%d-%b-%Y') as pm_date,"
            + "br.branch_name,br.branch_address,br.branch_reg_id,br.branch_phone1,br.branch_email,(select s.state_name from tbl_state s where s.state_id=br.branch_state_id) as branch_state,"
            + "v.vn_name,v.vn_address,v.vn_city,v.vn_state,v.vn_country,v.vn_phone1,v.vn_email,v.vn_gst,v.vn_pan,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=prm.prm_userid) as user_name"
            + ListFrom + "where prm.prm_id=@id and " + ScopeSql, P("@id", prmId), P("@staff", staffId));
        if (h.Rows.Count == 0)
            throw new PurchaseReturnException("The purchase return was not found.");
        DataRow r = h.Rows[0];
        int status = I(r["prm_status"]);

        var doc = new PrPrintDoc
        {
            number = NumberOf(r["prm_invoice_no"], I(r["prm_id"])),
            date = S(r["d"]),
            status = StatusName(status),
            cancelled = status == Cancelled,
            purchaseInvoice = S(r["pm_invoice_no"]),
            purchaseDate = S(r["pm_date"]),
            note = S(r["prm_description"]),
            preparedBy = S(r["user_name"]),
            from = new PrPartyInfo { name = S(r["branch_name"]), address = PlainText(S(r["branch_address"])), state = S(r["branch_state"]), regId = S(r["branch_reg_id"]).Trim(), phone = S(r["branch_phone1"]).Trim(), email = S(r["branch_email"]).Trim() },
            vendor = new PrPartyInfo
            {
                name = S(r["vn_name"]), address = PlainText(S(r["vn_address"])), city = S(r["vn_city"]), state = S(r["vn_state"]), country = S(r["vn_country"]),
                regId = S(r["vn_gst"]).Trim(), pan = S(r["vn_pan"]).Trim(), phone = S(r["vn_phone1"]).Trim(), email = S(r["vn_email"]).Trim()
            }
        };

        DataTable lt = Q("select pri.itm_code,pri.itm_name," + BatchLabel.Sql("b") + " as itbh_no,u.tum_name,pri.pri_qty,pri.pi_price,pri.pri_discount_amount,pri.pri_tax_percentage,pri.pri_cess,pri.pri_tax_amount,pri.pri_total,pri.pri_type "
            + "from tbl_purchase_return_items pri left join tbl_item_batch b on b.itbh_id=pri.itbh_id left join tbl_itembranch_stock tis on tis.itbs_id=pri.itbs_id "
            + "left join tbl_item_master m on m.itm_id=tis.itm_id left join tbl_item_uom u on u.tum_id=m.itsv_uom_purchase where pri.prm_id=@id order by pri.row_no,pri.pri_id", P("@id", prmId));
        doc.lines = lt.Rows.Cast<DataRow>().Select(x =>
        {
            decimal qty = D(x["pri_qty"]), price = D(x["pi_price"]), discount = D(x["pri_discount_amount"]);
            return new PrPrintLine
            {
                code = S(x["itm_code"]), item = S(x["itm_name"]), batch = S(x["itbh_no"]), uom = S(x["tum_name"]), reason = ReasonName(I(x["pri_type"])), qty = qty, price = price,
                discountAmount = discount, taxable = price * qty - discount, taxRate = D(x["pri_tax_percentage"]), cess = D(x["pri_cess"]), taxAmount = D(x["pri_tax_amount"]), total = D(x["pri_total"])
            };
        }).ToList();
        doc.totalQty = doc.lines.Sum(l => l.qty);
        doc.totalDiscount = doc.lines.Sum(l => l.discountAmount);
        doc.totalTaxable = doc.lines.Sum(l => l.taxable);
        doc.totalTax = doc.lines.Sum(l => l.taxAmount);
        doc.total = doc.lines.Sum(l => l.total);
        return doc;
    }
}
