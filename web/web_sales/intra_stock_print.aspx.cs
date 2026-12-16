using commonfunction;
using System;
using System.Globalization;
using System.Web;

// Delivery Challan (?stioId=) of an Intra Out, or the Delivery Receipt of its Intra In (?stioId=&type=receipt). The data comes from App_Code\IntraStockTransferPrint.cs.
public partial class web_sales_intra_stock_print : System.Web.UI.Page
{
    protected IntraPrintDoc Doc;
    protected string ErrorMessage = "";

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(IntraStockTransfer.PageId);
        try
        {
            int id;
            if (!int.TryParse(Request.QueryString["stioId"], NumberStyles.None, CultureInfo.InvariantCulture, out id) || id <= 0)
                throw new IntraException("The transfer was not found.");
            Doc = IntraStockTransfer.PrintDocument(IntraStockTransfer.Staff(), id, Request.QueryString["type"] == "receipt");
        }
        catch (IntraException ex)
        {
            ErrorMessage = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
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

    protected string Money(decimal v)
    {
        return v.ToString("N2", CultureInfo.InvariantCulture);
    }

    protected string Qty(decimal v)
    {
        return v.ToString("0.###", CultureInfo.InvariantCulture);
    }
}
