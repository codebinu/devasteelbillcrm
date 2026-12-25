using commonfunction;
using System;
using System.Web.Services;

// QR Item Mapping: scan a QR code (camera) and map it to an item batch, or look up the batch it is already mapped to. All queries live in App_Code\QrMapping.cs.
public partial class web_inventory_qr_mapping : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(QrManager.PageId);
    }

    [WebMethod]
    public static string scan(string serial)
    {
        return QrManager.ApiScan(serial);
    }

    [WebMethod]
    public static string getItems(string search, int page)
    {
        return QrManager.ApiItems(search, page);
    }

    [WebMethod]
    public static string getBatches(int itemId, string search, string status, int page, int excludeBatchId)
    {
        return QrManager.ApiBatches(itemId, search, status, page, excludeBatchId);
    }

    [WebMethod]
    public static string mapQr(string serial, int batchId, bool remap)
    {
        return QrManager.ApiMap(serial, batchId, remap);
    }

    [WebMethod]
    public static string getMappingHistory(string search, string status, int page)
    {
        return QrManager.ApiMappingHistory(search, status, page);
    }

    [WebMethod]
    public static string getBatchHistory(int batchId)
    {
        return QrManager.ApiBatchHistory(batchId);
    }
}
