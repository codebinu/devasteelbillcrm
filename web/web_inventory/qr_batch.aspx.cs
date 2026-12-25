using commonfunction;
using System;
using System.Collections.Generic;
using System.Web.Services;

// QR Manager - the QR codes of one generated batch (qr_batch.aspx?id=<header id>). All queries live in App_Code\QrManager.cs.
public partial class web_inventory_qr_batch : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(QrManager.PageId);
    }

    [WebMethod]
    public static string getBatch(int headerId)
    {
        return QrManager.ApiBatch(headerId);
    }

    [WebMethod]
    public static string searchQrs(int headerId, int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return QrManager.ApiSearchQrs(headerId, page, filters, perpage, sortBy, sortDir);
    }
}
