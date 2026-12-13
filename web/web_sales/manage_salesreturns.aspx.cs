using commonfunction;
using System;
using System.Globalization;
using System.Web.Services;

// One sales return: its details, lines and the actions the user may take (receive, approve, cancel, edit, print). All logic is in App_Code\SalesReturn*.cs.
public partial class web_sales_manage_salesreturns : System.Web.UI.Page
{
    protected int ReturnId = 0;

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(SalesReturn.PageId);
        int.TryParse(Request.QueryString["returnId"], NumberStyles.None, CultureInfo.InvariantCulture, out ReturnId);
        if (ReturnId <= 0)
            Response.Redirect("list_salesreturns.aspx");
    }

    [WebMethod]
    public static string getReturn(int srmId)
    {
        return SalesReturn.ApiDetail(srmId, false);
    }

    [WebMethod]
    public static string changeStatus(SrStatusRequest request)
    {
        return SalesReturn.ApiStatus(request);
    }
}
