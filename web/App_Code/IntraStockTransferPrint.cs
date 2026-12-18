using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Text.RegularExpressions;

// Print documents of an Intra Stock Transfer (web_sales/intra_stock_print.aspx). Read-only; a user sees the documents of the transfers of their own warehouses.
//  - Delivery Challan (Intra Out): what was dispatched, as it stands now (an edit before receipt is reflected). Available for every transfer. It shows the rate and amount of each line (the transfer value, no tax).
//  - Delivery Receipt (Intra In): what the receiving warehouse received against the challan, at the challan's rate. Available only once the transfer is received.
public class IntraPartyInfo
{
    public string name, state, regId, phone, email, address;
}

public class IntraPrintLine
{
    public string code, item, batch, uom;
    public decimal qty, receivedQty, rate, amount;
}

public class IntraPrintDoc
{
    public bool isReceipt;
    public string title, number, challanNo, receiptNo, date, dispatchDate, receiptDate, dispatchedBy, receivedBy, status;
    public IntraPartyInfo from, to;
    public decimal totalAmount;
    public List<IntraPrintLine> lines = new List<IntraPrintLine>();
}

public static partial class IntraStockTransfer
{
    // Warehouse addresses are stored as HTML from the warehouse form: shown as plain text with the line breaks kept.
    static string PlainText(string html)
    {
        if (string.IsNullOrWhiteSpace(html))
            return "";
        string t = Regex.Replace(html, @"<\s*(br\s*/?|/p|/div|/li|/tr|/h[1-6])\s*>", "\n", RegexOptions.IgnoreCase);
        t = Regex.Replace(t, "<[^>]*>", "");
        t = System.Net.WebUtility.HtmlDecode(t).Replace('\u00A0', ' ');
        return string.Join("\n", t.Replace("\r", "").Split('\n').Select(x => Regex.Replace(x, @"\s+", " ").Trim()).Where(x => x != ""));
    }

    static IntraPartyInfo Party(DataRow r, string p)
    {
        return new IntraPartyInfo
        {
            name = S(r[p + "_name"]), state = S(r[p + "_state"]), regId = S(r[p + "_reg"]).Trim(), phone = S(r[p + "_phone"]).Trim(),
            email = S(r[p + "_email"]).Trim(), address = PlainText(S(r[p + "_addr"]))
        };
    }

    public static IntraPrintDoc PrintDocument(int staffId, int stioId, bool receipt)
    {
        DataTable h = Q("select h.stio_id,date_format(h.stio_date,'%d-%b-%Y') as d,"
            + "fb.branch_name as f_name,fb.branch_reg_id as f_reg,fb.branch_phone1 as f_phone,fb.branch_email as f_email,fb.branch_address as f_addr,"
            + "(select s.state_name from tbl_state s where s.state_id=fb.branch_state_id) as f_state,"
            + "tb.branch_name as t_name,tb.branch_reg_id as t_reg,tb.branch_phone1 as t_phone,tb.branch_email as t_email,tb.branch_address as t_addr,"
            + "(select s.state_name from tbl_state s where s.state_id=tb.branch_state_id) as t_state,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=h.user_id) as user_name,"
            + "i.stii_id,date_format(i.stii_date,'%d-%b-%Y') as stii_date,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=i.user_id) as in_user"
            + ListFrom + "where h.stio_id=@id and " + ScopeSql, P("@id", stioId), P("@staff", staffId));
        if (h.Rows.Count == 0)
            throw new IntraException("The transfer was not found.");
        DataRow r = h.Rows[0];
        int stiiId = I(r["stii_id"]);
        if (receipt && stiiId <= 0)
            throw new IntraException("Intra Out #" + stioId + " has not been received yet, so it has no Delivery Receipt.");

        var doc = new IntraPrintDoc
        {
            isReceipt = receipt,
            title = receipt ? "Delivery Receipt" : "Delivery Challan",
            number = receipt ? "DR-" + stiiId : "DC-" + stioId,
            challanNo = "DC-" + stioId,
            receiptNo = stiiId > 0 ? "DR-" + stiiId : "",
            dispatchDate = S(r["d"]),
            receiptDate = S(r["stii_date"]),
            date = receipt ? S(r["stii_date"]) : S(r["d"]),
            dispatchedBy = S(r["user_name"]),
            receivedBy = S(r["in_user"]),
            status = stiiId > 0 ? "Received" : "Dispatched - awaiting receipt",
            from = Party(r, "f"),
            to = Party(r, "t")
        };

        DataTable lt = Q("select im.itm_code,im.itm_name," + BatchLabel.Sql("bt") + " as itbh_no,u.tum_name,oi.stioi_quantity,oi.stioi_rate,oi.stioi_amount,ii.stiii_quantity "
            + "from tbl_stock_transfer_intra_out_items oi left join tbl_item_master im on im.itm_id=oi.itm_id left join tbl_item_batch bt on bt.itbh_id=oi.itbh_id "
            + "left join tbl_item_uom u on u.tum_id=im.itsv_uom_purchase left join tbl_stock_transfer_intra_in_items ii on ii.stioi_id=oi.stioi_id and ii.stii_id=@in "
            + "where oi.stio_id=@id order by oi.stioi_id", P("@id", stioId), P("@in", stiiId));
        // The rate is the one fixed on the dispatched line, so the Receipt always shows the Challan's rate; the amount follows the quantity the document shows.
        doc.lines = lt.Rows.Cast<DataRow>().Select(x =>
        {
            decimal qty = D(x["stioi_quantity"]), received = D(x["stiii_quantity"]), rate = D(x["stioi_rate"]);
            return new IntraPrintLine
            {
                code = S(x["itm_code"]), item = S(x["itm_name"]), batch = S(x["itbh_no"]), uom = S(x["tum_name"]), qty = qty, receivedQty = received, rate = rate,
                amount = !receipt || received == qty ? D(x["stioi_amount"]) : received * rate
            };
        }).ToList();
        doc.totalAmount = doc.lines.Sum(l => l.amount);
        return doc;
    }
}
