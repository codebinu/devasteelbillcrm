using commonfunction;
using System;
using System.Web.Services;

// Intra In: lists the dispatches waiting for receipt at the user's warehouses and receives one (?stioId= opens it directly). All logic is in App_Code\IntraStockTransfer*.cs.
public partial class web_sales_intra_stock_receive : System.Web.UI.Page
{
    protected int OpenId = 0;

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(IntraStockTransfer.PageId);
        int.TryParse(Request.QueryString["stioId"], out OpenId);
        if (OpenId < 0)
            OpenId = 0;
    }

    [WebMethod]
    public static string getPending()
    {
        return IntraStockTransfer.ApiPendingReceipts();
    }

    [WebMethod]
    public static string getTransfer(int stioId)
    {
        return IntraStockTransfer.ApiDetail(stioId, false);
    }

    [WebMethod]
    public static string receiveTransfer(IntraReceiveRequest request)
    {
        return IntraStockTransfer.ApiReceive(request);
    }
}
