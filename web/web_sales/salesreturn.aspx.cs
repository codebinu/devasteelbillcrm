using commonfunction;
using System;
using System.Collections.Generic;
using System.Globalization;
using System.Web;
using System.Web.Services;

// New sales return, or the edit of an Initiated one (?srmId=). ?orderId= opens the page for that delivered invoice, ?customerid= with that customer selected (from the invoice and customer
// pages). All logic is in App_Code\SalesReturn*.cs.
public partial class web_sales_salesreturn : System.Web.UI.Page
{
    protected List<SrBranch> Branches = new List<SrBranch>();
    protected string ErrorMessage = "";
    protected string SessionToken = "";
    protected int EditId = 0;
    protected int CustomerId = 0;
    protected int InvoiceId = 0;

    static int Id(string value)
    {
        int n;
        return int.TryParse(value, NumberStyles.None, CultureInfo.InvariantCulture, out n) && n > 0 ? n : 0;
    }

    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(SalesReturn.PageId);

        try
        {
            EditId = Id(Request.QueryString["srmId"]);
            CustomerId = Id(Request.QueryString["customerid"]);
            InvoiceId = Id(Request.QueryString["orderId"]);
            int staffId = BatchTrace.AuthorizedStaffId(SalesReturn.PageId);
            if (staffId <= 0)
            {
                ErrorMessage = "Session expired. Please login again.";
                return;
            }
            Branches = SalesReturn.LoadBranches(staffId);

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
            new LogClass("salesreturnerror").write(ex);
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
        return SalesReturn.ApiContext(branchId);
    }

    [WebMethod]
    public static string searchCustomers(string term)
    {
        return SalesReturn.ApiCustomers(term);
    }

    [WebMethod]
    public static string getCustomer(int customerId)
    {
        return SalesReturn.ApiCustomer(customerId);
    }

    [WebMethod]
    public static string getInvoices(int branchId, int customerId)
    {
        return SalesReturn.ApiInvoices(branchId, customerId);
    }

    [WebMethod]
    public static string getInvoiceLines(int branchId, int customerId, int smId)
    {
        return SalesReturn.ApiInvoiceLines(branchId, customerId, smId);
    }

    [WebMethod]
    public static string getInvoiceInfo(int smId)
    {
        return SalesReturn.ApiInvoiceInfo(smId);
    }

    [WebMethod]
    public static string saveReturn(SrSaveRequest request)
    {
        return SalesReturn.ApiSave(request);
    }

    [WebMethod]
    public static string getReturn(int srmId)
    {
        return SalesReturn.ApiDetail(srmId, true);
    }

    [WebMethod]
    public static string updateReturn(SrEditRequest request)
    {
        return SalesReturn.ApiEdit(request);
    }
}
