using commonfunction;
using System;
using System.Globalization;
using System.Web.Services;

// One purchase return: its details, lines and the actions the user may take (receive, approve, cancel, edit, print). All logic is in App_Code\PurchaseReturn*.cs.
public partial class web_purchase_manage_purchasereturns : System.Web.UI.Page
{
    protected int ReturnId = 0;

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(PurchaseReturn.PageId);
        int.TryParse(Request.QueryString["returnId"], NumberStyles.None, CultureInfo.InvariantCulture, out ReturnId);
        if (ReturnId <= 0)
            Response.Redirect("list_purchasereturns.aspx");
    }

    [WebMethod]
    public static string getReturn(int prmId)
    {
        return PurchaseReturn.ApiDetail(prmId, false);
    }

    [WebMethod]
    public static string changeStatus(PrStatusRequest request)
    {
        return PurchaseReturn.ApiStatus(request);
    }
}
