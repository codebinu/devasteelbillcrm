using commonfunction;
using System;
using System.Globalization;
using System.Web;

// Sales return document (?id=): the Sales Return / Credit Note for the customer. The data comes from App_Code\SalesReturnPrint.cs.
public partial class web_sales_PrintSalesReturn : System.Web.UI.Page
{
    protected SrPrintDoc Doc;
    protected string ErrorMessage = "";

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(SalesReturn.PageId);
        try
        {
            int id;
            if (!int.TryParse(Request.QueryString["id"], NumberStyles.None, CultureInfo.InvariantCulture, out id) || id <= 0)
                throw new SalesReturnException("The sales return was not found.");
            Doc = SalesReturn.PrintDocument(SalesReturn.Staff(), id);
        }
        catch (SalesReturnException ex)
        {
            ErrorMessage = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass("salesreturnerror").write(ex);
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
    protected string Rate(SrPrintLine l)
    {
        return Qty(l.taxRate) + "%" + (l.cess > 0m ? " + " + Qty(l.cess) + "% cess" : "");
    }
}
