using commonfunction;
using System;
using System.Web;

// The PRN file (TSPL label data for the TVS LP 46 DLite) of one print of a QR batch: qr_print_download.aspx?id=<tbl_qr_code_print id>. The same print can be downloaded again for a reprint.
public partial class web_inventory_qr_print_download : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(QrManager.PageId);

        if (BatchTrace.AuthorizedStaffId(QrManager.PageId) == 0)
        {
            Response.StatusCode = 403;
            Response.End();
            return;
        }

        int id;
        if (!int.TryParse(Request.QueryString["id"], out id) || id <= 0)
        {
            Response.StatusCode = 400;
            Response.End();
            return;
        }

        byte[] file;
        string fileName;
        try
        {
            file = QrManager.BuildPrintFile(id, out fileName);
        }
        catch (QrException ex)
        {
            Response.StatusCode = 404;
            Response.ContentType = "text/plain";
            Response.Write(ex.Message);
            HttpContext.Current.ApplicationInstance.CompleteRequest();
            return;
        }
        catch (Exception ex)
        {
            new LogClass("qrmanagererror").write(ex);
            Response.StatusCode = 500;
            Response.ContentType = "text/plain";
            Response.Write("The PRN file could not be created. Please try again.");
            HttpContext.Current.ApplicationInstance.CompleteRequest();
            return;
        }

        Response.Clear();
        Response.ClearContent();
        Response.ClearHeaders();
        Response.Buffer = true;
        Response.ContentType = "application/octet-stream";
        Response.AddHeader("content-disposition", "attachment; filename=\"" + fileName + "\"");
        Response.BinaryWrite(file);
        Response.Flush();
        Response.SuppressContent = true;
        HttpContext.Current.ApplicationInstance.CompleteRequest();
    }
}
