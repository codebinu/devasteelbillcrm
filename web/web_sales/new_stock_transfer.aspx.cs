using commonfunction;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Web;
using System.Web.Services;

public partial class web_sales_new_stock_transfer : System.Web.UI.Page
{
    protected StockTransferWarehouseList Warehouses = new StockTransferWarehouseList();
    protected string WarehousesJson = "{}";
    protected string ErrorMessage = "";
    protected string SessionToken = "";
    protected int Accuracy = 2;

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(7);

        try
        {
            int staffId;
            var c = Request.Cookies["invntrystaffId"];
            if (c == null || !int.TryParse(c.Value, out staffId) || staffId <= 0)
            {
                ErrorMessage = "Session expired. Please login again.";
                return;
            }
            Warehouses = SalesOrderStock.LoadStockTransferWarehouses();
            WarehousesJson = JsonConvert.SerializeObject(Warehouses.targets, new JsonSerializerSettings { StringEscapeHandling = StringEscapeHandling.EscapeHtml });
            int acc;
            if (int.TryParse(new mySqlConnection().SelectScalar("select ss_decimal_accuracy from tbl_system_settings"), out acc) && acc >= 0 && acc <= 6)
                Accuracy = acc;

            // One token per page load, so one submission of this page can be told apart from another.
            SessionToken = DateTime.Now.ToString("yyyyMMddHHmmss", CultureInfo.InvariantCulture)
                + new Random(Guid.NewGuid().GetHashCode()).Next(0, 1000000).ToString("000000", CultureInfo.InvariantCulture);
        }
        catch (HttpException)
        {
            throw;
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            ErrorMessage = "Unable to load the warehouses. Please try again.";
        }
    }

    protected string Enc(object o)
    {
        return o == null || o == DBNull.Value ? "" : HttpUtility.HtmlEncode(Convert.ToString(o));
    }

    [WebMethod]
    public static string getContext(int sourceBranchId, int targetBranchId)
    {
        return JsonConvert.SerializeObject(SalesOrderStock.LoadStockTransferContext(sourceBranchId, targetBranchId));
    }

    [WebMethod]
    public static string getItems(int sourceBranchId)
    {
        return JsonConvert.SerializeObject(SalesOrderStock.LoadStockTransferRows(sourceBranchId));
    }

    [WebMethod]
    public static string reviewTransfer(StockTransferRequest request)
    {
        return JsonConvert.SerializeObject(SalesOrderStock.ReviewStockTransfer(request));
    }

    [WebMethod]
    public static string saveTransfer(StockTransferRequest request)
    {
        return JsonConvert.SerializeObject(SalesOrderStock.SaveStockTransfer(request));
    }
}
