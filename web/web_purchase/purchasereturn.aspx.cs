using commonfunction;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Web;
using System.Web.Services;

// New purchase return, or the edit of an Initiated one (?prmId=). ?vendorId= opens the page with that vendor selected (from the vendor page). All logic is in App_Code\PurchaseReturn*.cs.
public partial class web_purchase_purchasereturn : System.Web.UI.Page
{
    protected List<PrBranch> Branches = new List<PrBranch>();
    protected string ErrorMessage = "";
    protected string SessionToken = "";
    protected int EditId = 0;
    protected int VendorId = 0;

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(PurchaseReturn.PageId);

        try
        {
            int.TryParse(Request.QueryString["prmId"], out EditId);
            if (EditId < 0)
                EditId = 0;
            int.TryParse(Request.QueryString["vendorId"], out VendorId);
            if (VendorId < 0)
                VendorId = 0;
            int staffId = BatchTrace.AuthorizedStaffId(PurchaseReturn.PageId);
            if (staffId <= 0)
            {
                ErrorMessage = "Session expired. Please login again.";
                return;
            }
            Branches = PurchaseReturn.LoadBranches(staffId);

            // One token per page load (18 digits: the column holds 18), so one submission of this page can be told apart from another.
            SessionToken = DateTime.Now.ToString("yyyyMMddHHmmss", CultureInfo.InvariantCulture)
                + new Random(Guid.NewGuid().GetHashCode()).Next(0, 10000).ToString("0000", CultureInfo.InvariantCulture);
        }
        catch (HttpException)
        {
            throw;
        }
        catch (Exception ex)
        {
            new LogClass("purchasereturnerror").write(ex);
            ErrorMessage = "Unable to load the page. Please try again.";
        }
    }

    protected string Enc(object o)
    {
        return o == null || o == DBNull.Value ? "" : HttpUtility.HtmlEncode(Convert.ToString(o));
    }

    [WebMethod]
    public static string getContext(int branchId)
    {
        return PurchaseReturn.ApiContext(branchId);
    }

    [WebMethod]
    public static string searchVendors(string term)
    {
        return PurchaseReturn.ApiVendors(term);
    }

    [WebMethod]
    public static string getVendor(int vendorId)
    {
        return PurchaseReturn.ApiVendor(vendorId);
    }

    [WebMethod]
    public static string getPurchases(int branchId, int vendorId)
    {
        return PurchaseReturn.ApiPurchases(branchId, vendorId);
    }

    [WebMethod]
    public static string getPurchaseLines(int branchId, int vendorId, int pmId)
    {
        return PurchaseReturn.ApiPurchaseLines(branchId, vendorId, pmId);
    }

    [WebMethod]
    public static string saveReturn(PrSaveRequest request)
    {
        return PurchaseReturn.ApiSave(request);
    }

    [WebMethod]
    public static string getReturn(int prmId)
    {
        return PurchaseReturn.ApiDetail(prmId, true);
    }

    [WebMethod]
    public static string updateReturn(PrEditRequest request)
    {
        return PurchaseReturn.ApiEdit(request);
    }
}
