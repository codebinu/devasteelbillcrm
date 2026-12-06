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
