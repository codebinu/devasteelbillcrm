using commonfunction;
using System;
using System.Collections.Generic;
using System.Web.Services;

// Sales Returns: one row per return. All queries live in App_Code\SalesReturnList.cs.
public partial class web_sales_list_salesreturns : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(SalesReturn.PageId);
    }

    [WebMethod]
    public static string getOptions()
    {
        return SalesReturn.ApiOptions();
    }

    [WebMethod]
    public static string searchReturns(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return SalesReturn.ApiSearch(page, filters, perpage, sortBy, sortDir);
    }

    [WebMethod]
    public static string getDetail(int srmId)
    {
        return SalesReturn.ApiDetail(srmId, false);
    }
}
