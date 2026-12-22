using commonfunction;
using OfficeOpenXml;
using OfficeOpenXml.Style;
using System;
using System.Collections.Generic;
using System.Data;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.Web;

// Excel export of a report (report_view.aspx): every row that matches the filters of the screen (not just the current page), in the screen's sort order,
// with the report title, warehouse and period above the table and a total row for the money / quantity columns that can be added up.
public partial class web_reports_report_export : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        ReportDef d = ReportEngine.Find(Request.QueryString["r"]);
        if (d == null)
        {
            Response.StatusCode = 404;
            Response.End();
            return;
        }
        LoginAuthentication bill = new LoginAuthentication();
        bill.userAuthentication();
        bill.checkPageAcess(d.PageId);

        int staff = BatchTrace.AuthorizedStaffId(d.PageId);
        if (staff == 0)
        {
            Response.StatusCode = 403;
            Response.End();
            return;
        }

        var filters = new Dictionary<string, string>();
        var keys = new List<string> { "wh", "from", "to", "search" };
        keys.AddRange(d.Filters.Select(f => f.Key));
        foreach (string k in keys)
        {
            string v = Request.QueryString[k];
            if (!string.IsNullOrEmpty(v))
                filters[k] = v;
        }

        DataTable src;
        string warehouse;
        DateTime from, to;
        try
        {
            src = ReportEngine.Export(staff, d, filters, Request.QueryString["sortBy"], Request.QueryString["sortDir"], out warehouse, out from, out to);
        }
        catch (ReportException ex)
        {
            Response.StatusCode = 400;
            Response.ContentType = "text/plain";
            Response.Write(ex.Message);
            Response.End();
            return;
        }
        catch (Exception ex)
        {
            new LogClass("reporterror").write(ex);
            Response.StatusCode = 500;
            Response.ContentType = "text/plain";
            Response.Write("The report could not be exported.");
            Response.End();
            return;
        }

        List<ReportCol> cols = d.Cols.Where(c => c.Type != "hidden").ToList();
        const int headerRow = 5;

        using (ExcelPackage pck = new ExcelPackage())
        {
            ExcelWorksheet ws = pck.Workbook.Worksheets.Add(d.Title.Length > 31 ? d.Title.Substring(0, 31) : d.Title);
            ws.Cells[1, 1].Value = d.Title;
            ws.Cells[1, 1].Style.Font.Bold = true;
            ws.Cells[1, 1].Style.Font.Size = 14;
            ws.Cells[2, 1].Value = "Warehouse: " + warehouse;
            ws.Cells[3, 1].Value = d.DateLabel + ": " + from.ToString("dd-MMM-yy", CultureInfo.InvariantCulture) + " to " + to.ToString("dd-MMM-yy", CultureInfo.InvariantCulture);

            for (int c = 0; c < cols.Count; c++)
                ws.Cells[headerRow, c + 1].Value = cols[c].Title;
            using (ExcelRange rng = ws.Cells[headerRow, 1, headerRow, cols.Count])
            {
                rng.Style.Font.Bold = true;
                rng.Style.Fill.PatternType = ExcelFillStyle.Solid;
                rng.Style.Fill.BackgroundColor.SetColor(Color.FromArgb(79, 129, 189));
                rng.Style.Font.Color.SetColor(Color.White);
                rng.Style.HorizontalAlignment = ExcelHorizontalAlignment.Center;
            }

            int r = headerRow + 1;
            foreach (DataRow row in src.Rows)
            {
                for (int c = 0; c < cols.Count; c++)
                    ws.Cells[r, c + 1].Value = CellValue(cols[c], row[cols[c].Key]);
                r++;
            }

            for (int c = 0; c < cols.Count; c++)
            {
                string fmt = cols[c].Type == "date" ? "dd-mmm-yy" : cols[c].Type == "money" || cols[c].Type == "pct" ? "#,##0.00" : cols[c].Type == "qty" ? "#,##0.000" : cols[c].Type == "int" ? "#,##0" : null;
                if (fmt != null && src.Rows.Count > 0)
                    ws.Cells[headerRow + 1, c + 1, r - 1, c + 1].Style.Numberformat.Format = fmt;
            }

            if (cols.Any(c => c.Total))
            {
                ws.Cells[r, 1].Value = "TOTAL";
                for (int c = 0; c < cols.Count; c++)
                {
                    if (!cols[c].Total)
                        continue;
                    decimal sum = 0m;
                    foreach (DataRow row in src.Rows)
                        if (row[cols[c].Key] != DBNull.Value)
                            sum += Convert.ToDecimal(row[cols[c].Key], CultureInfo.InvariantCulture);
                    ws.Cells[r, c + 1].Value = Math.Round(sum, cols[c].Type == "qty" ? 3 : 2);
                    ws.Cells[r, c + 1].Style.Numberformat.Format = cols[c].Type == "qty" ? "#,##0.000" : "#,##0.00";
                }
                using (ExcelRange rng = ws.Cells[r, 1, r, cols.Count])
                {
                    rng.Style.Font.Bold = true;
                    rng.Style.Border.Top.Style = ExcelBorderStyle.Thin;
                }
            }
            if (src.Rows.Count >= ReportEngine.MaxExportRows)
                ws.Cells[4, 1].Value = "Only the first " + ReportEngine.MaxExportRows + " rows are exported; narrow the filters.";

            ws.View.FreezePanes(headerRow + 1, 1);
            if (ws.Dimension != null)
                ws.Cells[headerRow, 1, Math.Max(r, headerRow), cols.Count].AutoFitColumns(8, 60);

            Response.Clear();
            Response.ClearContent();
            Response.ClearHeaders();
            Response.Buffer = true;
            Response.ContentType = "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet";
            Response.AddHeader("content-disposition", "attachment; filename=\"" + d.Key + "_" + DateTime.Now.ToString("yyyyMMdd_HHmm") + ".xlsx\"");
            Response.BinaryWrite(pck.GetAsByteArray());
            Response.Flush();
            Response.SuppressContent = true;
            HttpContext.Current.ApplicationInstance.CompleteRequest();
        }
    }

    static object CellValue(ReportCol c, object v)
    {
        if (v == null || v == DBNull.Value)
            return null;
        switch (c.Type)
        {
            case "date":
                DateTime dt;
                return DateTime.TryParseExact(Convert.ToString(v), "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out dt) ? (object)dt : Convert.ToString(v);
            case "int":
                return Math.Round(Convert.ToDecimal(v, CultureInfo.InvariantCulture), 0);
            case "qty":
                return Math.Round(Convert.ToDecimal(v, CultureInfo.InvariantCulture), 3);
            case "money":
            case "pct":
                return Math.Round(Convert.ToDecimal(v, CultureInfo.InvariantCulture), 2);
            default:
                return Convert.ToString(v, CultureInfo.InvariantCulture);
        }
    }
}
