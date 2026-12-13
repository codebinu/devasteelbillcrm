using commonfunction;
using Newtonsoft.Json;
using System;
using System.Globalization;
using System.Web;
using System.Web.Services;

// Intra Out: dispatches stock to another warehouse of the same state (new transfer) or edits a dispatch that is not received yet (?stioId=). All logic is in App_Code\IntraStockTransfer*.cs.
public partial class web_sales_intra_stock_transfer : System.Web.UI.Page
{
    protected IntraWarehouseList Warehouses = new IntraWarehouseList();
    protected string TargetsJson = "[]";
    protected string ErrorMessage = "";
    protected string SessionToken = "";
    protected int EditId = 0;

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(IntraStockTransfer.PageId);

        try
        {
            int.TryParse(Request.QueryString["stioId"], out EditId);
            if (EditId < 0)
                EditId = 0;
            int staffId = BatchTrace.AuthorizedStaffId(IntraStockTransfer.PageId);
            if (staffId <= 0)
            {
                ErrorMessage = "Session expired. Please login again.";
                return;
            }
            Warehouses = IntraStockTransfer.LoadWarehouses(staffId);
            TargetsJson = JsonConvert.SerializeObject(Warehouses.targets, new JsonSerializerSettings { StringEscapeHandling = StringEscapeHandling.EscapeHtml });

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
        return IntraStockTransfer.ApiContext(sourceBranchId, targetBranchId);
    }

    [WebMethod]
    public static string searchItems(int sourceBranchId, string term)
    {
        return IntraStockTransfer.ApiItems(sourceBranchId, term);
    }

    [WebMethod]
    public static string getBatches(int sourceBranchId, int itmId)
    {
        return IntraStockTransfer.ApiBatches(sourceBranchId, itmId);
    }

    [WebMethod]
    public static string saveTransfer(IntraOutRequest request)
    {
        return IntraStockTransfer.ApiSaveOut(request);
    }

    [WebMethod]
    public static string getTransfer(int stioId)
    {
        return IntraStockTransfer.ApiDetail(stioId, true);
    }

    [WebMethod]
    public static string updateTransfer(IntraEditRequest request)
    {
        return IntraStockTransfer.ApiEditOut(request);
    }
}
