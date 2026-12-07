using commonfunction;
using System;
using System.Web.Services;

// Stock Transfer Details: read-only view of one transfer. All queries live in App_Code\StockTransferList.cs.
public partial class web_sales_stock_transfer_details : System.Web.UI.Page
{
    protected int StId;

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(StockTransferList.PageId);

        if (!int.TryParse(Request.QueryString["stId"], out StId) || StId <= 0)
            Response.Redirect("stock_transfer_list.aspx");
    }

    [WebMethod]
    public static string createInvoice(int stId)
    {
        return CreateDocument(stId, true);
    }

    [WebMethod]
    public static string createPurchase(int stId)
    {
        return CreateDocument(stId, false);
    }

    static string CreateDocument(int stId, bool invoice)
    {
        try
        {
            int staff = BatchTrace.AuthorizedStaffId(StockTransferList.PageId);
            if (staff == 0)
                return Newtonsoft.Json.JsonConvert.SerializeObject(new StockTransferDocResult { message = "You do not have permission to create this document." });
            return Newtonsoft.Json.JsonConvert.SerializeObject(invoice ? StockTransferList.CreateInvoice(staff, stId) : StockTransferList.CreatePurchase(staff, stId));
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            return "E";
        }
    }

    // "null" when the transfer does not exist or is not visible to the user.
    [WebMethod]
    public static string getDetails(int stId)
    {
        try
        {
            int staff = BatchTrace.AuthorizedStaffId(StockTransferList.PageId);
            if (staff == 0)
                return "null";
            return StockTransferList.Details(staff, stId) ?? "null";
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            return "E";
        }
    }
}
