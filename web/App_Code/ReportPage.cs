using commonfunction;
using System;
using System.Collections.Generic;

// What every report page's code-behind does: check the page permission, and forward its two page methods to the report engine.
// The page methods themselves must live on each page class (ASP.NET page methods are static members of the page), so each report page declares them in a few lines.
public static class ReportPage
{
    public static void Open(System.Web.UI.Page page, string key)
    {
        ReportDef d = ReportEngine.Find(key);
        if (d == null)
        {
            page.Response.Redirect("~/dashboard.aspx");
            return;
        }
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(d.PageId);
        page.Title = d.Title + " | Invoice Me";
    }

    public static string Options(string key)
    {
        try
        {
            ReportDef d = ReportEngine.Find(key);
            if (d == null)
                return "E";
            int staff = BatchTrace.AuthorizedStaffId(d.PageId);
            return staff == 0 ? "E" : ReportEngine.Options(staff, d);
        }
        catch (Exception ex)
        {
            new LogClass("reporterror").write(ex);
            return "E";
        }
    }

    public static string Search(string key, int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        try
        {
            ReportDef d = ReportEngine.Find(key);
            if (d == null)
                return "E";
            int staff = BatchTrace.AuthorizedStaffId(d.PageId);
            return staff == 0 ? "E" : ReportEngine.Search(staff, d, page, perpage, filters, sortBy, sortDir);
        }
        catch (Exception ex)
        {
            new LogClass("reporterror").write(ex);
            return "E";
        }
    }
}
