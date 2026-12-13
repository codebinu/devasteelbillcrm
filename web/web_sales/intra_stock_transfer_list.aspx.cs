using commonfunction;
using System;
using System.Collections.Generic;
using System.Web.Services;

// Intra Stock Transfers: one row per Intra Out with its Intra In (when received) linked to the same transfer. All queries live in App_Code\IntraStockTransferList.cs.
public partial class web_sales_intra_stock_transfer_list : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(IntraStockTransfer.PageId);
    }

    [WebMethod]
    public static string getOptions()
    {
        return IntraStockTransfer.ApiOptions();
    }

    [WebMethod]
    public static string searchTransfers(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return IntraStockTransfer.ApiSearch(page, filters, perpage, sortBy, sortDir);
    }

    [WebMethod]
    public static string getDetail(int stioId)
    {
        return IntraStockTransfer.ApiDetail(stioId, false);
    }
}
