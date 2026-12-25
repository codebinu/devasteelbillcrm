using System;
using System.Web.Services;

// The page itself reads nothing from the database (so it opens at once after login); its page methods only forward to DashboardData.
public partial class dashboard : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
    }

    [WebMethod]
    public static string init()
    {
        return DashboardData.Init();
    }

    [WebMethod]
    public static string summary(int branchId)
    {
        return DashboardData.Summary(branchId);
    }

    [WebMethod]
    public static string extras(int branchId)
    {
        return DashboardData.Extras(branchId);
    }
}
