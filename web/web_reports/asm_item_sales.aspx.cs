using System;
using System.Collections.Generic;
using System.Web.Services;

// ASM Wise Stock Item Sales. The report is defined in App_Code\ReportDefs.cs (key below); the screen is ReportShell.ascx + js\report-view.js.
public partial class web_reports_asm_item_sales : System.Web.UI.Page
{
    const string Key = "asm-item-sales";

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
