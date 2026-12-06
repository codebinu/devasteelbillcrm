using commonfunction;
using System;
using System.Collections.Generic;
using System.Web.Services;

// Stock Transfer List: read-only list of all stock transfers (inter-state and intra-state). All queries live in App_Code\StockTransferList.cs.
public partial class web_sales_stock_transfer_list : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(StockTransferList.PageId);
    }

    [WebMethod]
    public static string getOptions()
    {
        try
        {
            int staff = BatchTrace.AuthorizedStaffId(StockTransferList.PageId);
            return staff == 0 ? "{\"branches\":[],\"users\":[]}" : StockTransferList.Options(staff);
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            return "E";
        }
    }

    [WebMethod]
    public static string searchTransfers(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        try
        {
            int staff = BatchTrace.AuthorizedStaffId(StockTransferList.PageId);
            if (staff == 0)
                return "{\"count\":0,\"totalAmount\":0,\"rows\":[]}";
            return StockTransferList.Search(staff, page, perpage, filters, sortBy, sortDir);
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            return "E";
        }
    }

    [WebMethod]
    public static string getLines(int stId)
    {
        try
        {
            int staff = BatchTrace.AuthorizedStaffId(StockTransferList.PageId);
            return staff == 0 ? "[]" : StockTransferList.Lines(staff, stId);
        }
        catch (Exception ex)
        {
            new LogClass("stocktransfererror").write(ex);
            return "E";
        }
    }
}
