using commonfunction;
using System;
using System.Collections.Generic;
using System.Web.Services;

// QR Manager: the QR code batches and the generator. All queries live in App_Code\QrManager.cs.
public partial class web_inventory_qr_manager : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(QrManager.PageId);
    }

    [WebMethod]
    public static string getOptions()
    {
        return QrManager.ApiOptions();
    }

    [WebMethod]
    public static string searchBatches(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return QrManager.ApiSearch(page, filters, perpage, sortBy, sortDir);
    }

    [WebMethod]
    public static string getNextSerial()
    {
        return QrManager.ApiNextSerial();
    }

    [WebMethod]
    public static string generate(int count)
    {
        return QrManager.ApiGenerate(count);
    }

    // The Print modal lists the QR codes of the chosen batch.
    [WebMethod]
    public static string searchQrs(int headerId, int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return QrManager.ApiSearchQrs(headerId, page, filters, perpage, sortBy, sortDir);
    }

    [WebMethod]
    public static string getPrints(int headerId)
    {
        return QrManager.ApiPrints(headerId);
    }

    [WebMethod]
    public static string createPrint(int headerId, string selection)
    {
        return QrManager.ApiCreatePrint(headerId, selection);
    }

    [WebMethod]
    public static string confirmPrint(int printId)
    {
        return QrManager.ApiConfirmPrint(printId);
    }
}
