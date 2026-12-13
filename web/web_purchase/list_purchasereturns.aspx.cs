using commonfunction;
using System;
using System.Collections.Generic;
using System.Web.Services;

// Purchase Returns: one row per return. All queries live in App_Code\PurchaseReturnList.cs.
public partial class web_purchase_list_purchasereturns : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(PurchaseReturn.PageId);
    }

    [WebMethod]
    public static string getOptions()
    {
        return PurchaseReturn.ApiOptions();
    }

    [WebMethod]
    public static string searchReturns(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return PurchaseReturn.ApiSearch(page, filters, perpage, sortBy, sortDir);
    }

    [WebMethod]
    public static string getDetail(int prmId)
    {
        return PurchaseReturn.ApiDetail(prmId, false);
    }
}
