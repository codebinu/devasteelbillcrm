using System;
using System.Collections.Generic;
using System.Web.Services;

// Production List. The report is defined in App_Code\ReportDefs.cs (key below); the screen is ReportShell.ascx + js\report-view.js.
public partial class web_reports_production_list : System.Web.UI.Page
{
    const string Key = "production-list";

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
