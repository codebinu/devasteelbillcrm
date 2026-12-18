using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Text.RegularExpressions;

// Print document of a sales return (PrintSalesReturn.aspx): the Sales Return / Credit Note issued to the customer for the goods that came back. Read-only; a user prints the returns of
// their own warehouses. The amounts are the stored ones, so an edit before receipt is reflected and a cancelled return is marked as cancelled.
public class SrPartyInfo
{
    public string name, address, city, state, country, regId, pan, phone, email;
}

public class SrPrintLine
{
    public string code, item, batch, uom, reason;
    public decimal qty, price, discountAmount, taxable, taxRate, cess, taxAmount, total;
}

public class SrPrintDoc
{
    public string number, date, status, invoiceNumber, invoiceDate, note, preparedBy;
    public bool cancelled;
    public SrPartyInfo from, customer;
    public List<SrPrintLine> lines = new List<SrPrintLine>();
    public decimal totalQty, totalDiscount, totalTaxable, totalTax, total;
}

public static partial class SalesReturn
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

    // Warehouse and customer addresses may be stored as HTML from their forms: shown as plain text with the line breaks kept.
    static string PlainText(string html)
    {
        if (string.IsNullOrWhiteSpace(html))
            return "";
        string t = Regex.Replace(html, @"<\s*(br\s*/?|/p|/div|/li|/tr|/h[1-6])\s*>", "\n", RegexOptions.IgnoreCase);
        t = Regex.Replace(t, "<[^>]*>", "");
        t = System.Net.WebUtility.HtmlDecode(t).Replace('\u00A0', ' ');
        return string.Join("\n", t.Replace("\r", "").Split('\n').Select(x => Regex.Replace(x, @"\s+", " ").Trim()).Where(x => x != ""));
    }

    public static SrPrintDoc PrintDocument(int staffId, int srmId)
    {
        DataTable h = Q("select srm.srm_id,srm.srm_invoice_no,date_format(srm.srm_date,'%d-%b-%Y') as d,ifnull(srm.srm_status,1) as srm_status,srm.srm_description,"
            + "ifnull(sm.sm_invoice_no,srm.srm_refInvoiceNo) as ref_invoice,date_format(sm.sm_date,'%d-%b-%Y') as sm_date,"
            + "br.branch_name,br.branch_address,br.branch_reg_id,br.branch_phone1,br.branch_email,(select s.state_name from tbl_state s where s.state_id=br.branch_state_id) as branch_state,"
            + "c.cust_name,c.cust_address,c.cust_city,(select s2.state_name from tbl_state s2 where s2.state_id=c.cust_state) as cust_state_name,c.cust_phone,c.cust_phone1,c.cust_email,c.cust_tax_reg_id,c.cust_pan,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=srm.srm_userid) as user_name"
            + ListFrom + "where srm.srm_id=@id and " + ScopeSql, P("@id", srmId), P("@staff", staffId));
        if (h.Rows.Count == 0)
            throw new SalesReturnException("The sales return was not found.");
        DataRow r = h.Rows[0];
        int status = I(r["srm_status"]);
        string custPhone = S(r["cust_phone1"]).Trim() != "" ? S(r["cust_phone1"]).Trim() : S(r["cust_phone"]).Trim();

        var doc = new SrPrintDoc
        {
            number = NumberOf(r["srm_invoice_no"], I(r["srm_id"])),
            date = S(r["d"]),
            status = StatusName(status),
            cancelled = status == Cancelled,
            invoiceNumber = S(r["ref_invoice"]),
            invoiceDate = S(r["sm_date"]),
            note = S(r["srm_description"]),
            preparedBy = S(r["user_name"]),
            from = new SrPartyInfo { name = S(r["branch_name"]), address = PlainText(S(r["branch_address"])), state = S(r["branch_state"]), regId = S(r["branch_reg_id"]).Trim(), phone = S(r["branch_phone1"]).Trim(), email = S(r["branch_email"]).Trim() },
            customer = new SrPartyInfo
            {
                name = S(r["cust_name"]), address = PlainText(S(r["cust_address"])), city = S(r["cust_city"]), state = S(r["cust_state_name"]),
                regId = S(r["cust_tax_reg_id"]).Trim(), pan = S(r["cust_pan"]).Trim(), phone = custPhone, email = S(r["cust_email"]).Trim()
            }
        };

        DataTable lt = Q("select sri.itm_code,sri.itm_name," + BatchLabel.Sql("b") + " as itbh_no,u.tum_name,sri.sri_qty,sri.si_price,sri.sri_discount_amount,sri.sri_tax_percentage,sri.sri_cess,sri.sri_tax_amount,sri.sri_total,sri.sri_type "
            + "from tbl_salesreturn_items sri left join tbl_item_batch b on b.itbh_id=sri.itbh_id " + LineUomJoin + "where sri.srm_id=@id order by sri.row_no,sri.sri_id", P("@id", srmId));
        doc.lines = lt.Rows.Cast<DataRow>().Select(x =>
        {
            decimal qty = D(x["sri_qty"]), price = D(x["si_price"]), discount = D(x["sri_discount_amount"]);
            return new SrPrintLine
            {
                code = S(x["itm_code"]), item = S(x["itm_name"]), batch = S(x["itbh_no"]), uom = S(x["tum_name"]), reason = ReasonName(I(x["sri_type"])), qty = qty, price = price,
                discountAmount = discount, taxable = price * qty - discount, taxRate = D(x["sri_tax_percentage"]), cess = D(x["sri_cess"]), taxAmount = D(x["sri_tax_amount"]), total = D(x["sri_total"])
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
