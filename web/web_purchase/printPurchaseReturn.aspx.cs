using commonfunction;
using System;
using System.Globalization;
using System.Web;

// Purchase return document (?id=): the Purchase Return / Debit Note for the vendor. The data comes from App_Code\PurchaseReturnPrint.cs.
public partial class web_purchase_printPurchaseReturn : System.Web.UI.Page
{
    protected PrPrintDoc Doc;
    protected string ErrorMessage = "";

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(PurchaseReturn.PageId);
        try
        {
            int id;
            if (!int.TryParse(Request.QueryString["id"], NumberStyles.None, CultureInfo.InvariantCulture, out id) || id <= 0)
                throw new PurchaseReturnException("The purchase return was not found.");
            Doc = PurchaseReturn.PrintDocument(PurchaseReturn.Staff(), id);
        }
        catch (PurchaseReturnException ex)
        {
            ErrorMessage = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass("purchasereturnerror").write(ex);
            ErrorMessage = "The document could not be loaded. Please try again.";
        }
    }

    protected string Enc(object o)
    {
        return o == null || o == DBNull.Value ? "" : HttpUtility.HtmlEncode(Convert.ToString(o));
    }

    // Multi-line text (addresses) with the line breaks kept.
    protected string EncLines(string s)
    {
        return Enc(s).Replace("\n", "<br />");
    }

    protected string Qty(decimal v)
    {
        return v.ToString("0.###", CultureInfo.InvariantCulture);
    }

    protected string Money(decimal v)
    {
        return v.ToString("#,##0.00", CultureInfo.InvariantCulture);
    }

    // "18%" or "18% + 1% cess".
    protected string Rate(PrPrintLine l)
    {
        return Qty(l.taxRate) + "%" + (l.cess > 0m ? " + " + Qty(l.cess) + "% cess" : "");
    }
}
