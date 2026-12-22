using System;
using System.Collections.Generic;
using System.Web.Services;

// Daily Sales Register. The report is defined in App_Code\ReportDefs.cs (key below); the screen is ReportShell.ascx + js\report-view.js.
public partial class web_reports_daily_sales_register : System.Web.UI.Page
{
    const string Key = "daily-sales-register";

    protected void Page_Load(object sender, EventArgs e)
    {
        ReportPage.Open(this, Key);
    }

    [WebMethod]
    public static string getOptions()
    {
        return ReportPage.Options(Key);
    }

    [WebMethod]
    public static string searchReport(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return ReportPage.Search(Key, page, filters, perpage, sortBy, sortDir);
    }
}
