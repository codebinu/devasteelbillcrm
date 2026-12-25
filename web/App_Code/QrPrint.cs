using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;
using System.Linq;
using System.Text;

// QR label printing (the Print option of web_inventory/qr_manager.aspx, the file comes from qr_print_download.aspx). Part of QrManager.cs; the schema is in qr-print-history.sql.
//  - Printing never creates or changes a QR code: the PRN is built from the serials already in tbl_qr_code_details.
//  - Every PRN that is generated is one tbl_qr_code_print row (batch-wise print history). It stores the selected serials as ranges, so a reprint / re-download rebuilds the same file.
//  - A web page cannot know that a label really came out of the printer, so the user confirms it (ConfirmPrint). Only a confirmed print of EVERY QR code of the batch sets
//    tbl_qr_code_header.is_printed = 1; a partial selection never does.
//  - The PRN is TSPL (the language of the TVS LP 46 DLite, 203 dpi = 8 dots/mm), see BuildPrn.
public static partial class QrManager
{
    // ---------- TVS LP 46 DLite label ----------
    // Label 110 x 50 mm, gap 3 mm (so the feed pitch is 53 mm, which the printer takes from SIZE + GAP). 203 dpi = 8 dots/mm: 880 x 400 dots.
    // The printable width is 108 mm (864 dots), so the content keeps at least 8 dots (1 mm) away from either side.
    const int DotsPerMm = 8;
    const int LabelWidthMm = 110, LabelHeightMm = 50, GapMm = 3;
    const int LabelWidth = LabelWidthMm * DotsPerMm, LabelHeight = LabelHeightMm * DotsPerMm;
    const int PrintableWidth = 108 * DotsPerMm, SideMargin = (LabelWidth - PrintableWidth) / 2;
    // A serial is at most 19 digits: a numeric QR code of that size is always version 1 (21 x 21 modules), so every QR code of a file has the same size and position.
    const int QrModules = 21, QrCell = 10, QrSize = QrModules * QrCell;
    const int QrX = 80, QrY = (LabelHeight - QrSize) / 2;
    const int TextX = QrX + QrSize + 60;
    // TSPL font "5" is 32 x 48 dots per character.
    const int FontWidth = 32, FontHeight = 48;
    const int MaxSelectionLength = 400000;

    const string PrintFrom = " from tbl_qr_code_print p ";

    public static string ApiCreatePrint(int headerId, string selection) { return Respond(() => CreatePrint(Staff(), headerId, selection)); }

    public static string ApiConfirmPrint(int printId) { return Respond(() => ConfirmPrint(Staff(), printId)); }

    public static string ApiPrints(int headerId) { return Respond(() => new { ok = true, rows = Prints(headerId) }); }

    // ---------- selection ----------
    // "100001-100010,100015" -> sorted, merged ranges inside [min, max].
    static List<long[]> ParseSelection(string selection, long min, long max)
    {
        if (string.IsNullOrWhiteSpace(selection))
            throw new QrException("Select at least one QR code to print.");
        if (selection.Length > MaxSelectionLength)
            throw new QrException("The selection is too large.");
        var ranges = new List<long[]>();
        foreach (string part in selection.Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries))
        {
            string[] ends = part.Trim().Split('-');
            long from, to;
            if (ends.Length > 2 || !long.TryParse(ends[0], NumberStyles.None, CultureInfo.InvariantCulture, out from)
                || !long.TryParse(ends[ends.Length - 1], NumberStyles.None, CultureInfo.InvariantCulture, out to) || to < from)
                throw new QrException("The selection is not valid.");
            if (from < min || to > max)
                throw new QrException("The selection has serial numbers that are not in this batch (" + min + " - " + max + ").");
            ranges.Add(new[] { from, to });
        }
        ranges.Sort((a, b) => a[0].CompareTo(b[0]));
        var merged = new List<long[]>();
        foreach (long[] r in ranges)
        {
            if (merged.Count > 0 && r[0] <= merged[merged.Count - 1][1] + 1)
                merged[merged.Count - 1][1] = Math.Max(merged[merged.Count - 1][1], r[1]);
            else
                merged.Add(new[] { r[0], r[1] });
        }
        return merged;
    }

    static string SelectionText(IEnumerable<long[]> ranges)
    {
        return string.Join(",", ranges.Select(r => r[0] == r[1] ? r[0].ToString(CultureInfo.InvariantCulture) : r[0].ToString(CultureInfo.InvariantCulture) + "-" + r[1].ToString(CultureInfo.InvariantCulture)));
    }

    // The serials of the batch that fall in the selection. total = QR codes in the batch.
    static List<long> ResolveSerials(MySqlConnection con, int headerId, string selection, out string normalized, out int total)
    {
        long start = 0, end = 0;
        using (var cmd = new MySqlCommand("select start_series,end_series from tbl_qr_code_header where id=@h", con))
        {
            cmd.Parameters.Add(P("@h", headerId));
            using (MySqlDataReader r = cmd.ExecuteReader())
            {
                if (!r.Read())
                    throw new QrException("The QR batch was not found.");
                start = L(r[0]);
                end = L(r[1]);
            }
        }
        List<long[]> ranges = ParseSelection(selection, start, end);
        normalized = SelectionText(ranges);

        var all = new List<long>();
        using (var cmd = new MySqlCommand("select series_number from tbl_qr_code_details where header_id=@h order by series_number", con))
        {
            cmd.CommandTimeout = 60;
            cmd.Parameters.Add(P("@h", headerId));
            using (MySqlDataReader r = cmd.ExecuteReader())
                while (r.Read())
                    all.Add(L(r[0]));
        }
        total = all.Count;

        var picked = new List<long>();
        int ri = 0;
        foreach (long s in all)
        {
            while (ri < ranges.Count && ranges[ri][1] < s) ri++;
            if (ri == ranges.Count) break;
            if (s >= ranges[ri][0]) picked.Add(s);
        }
        return picked;
    }

    // ---------- PRN ----------
    // One TSPL file: the label setup once, then per QR code: the QR code (content = the serial number) on the left and the serial number, large, on the right.
    // Every label uses the same positions, so the file prints consistently; nothing is closer than SideMargin dots to the edges.
    public static string BuildPrn(IList<long> serials)
    {
        int digits = serials.Count == 0 ? 1 : serials.Max(s => s.ToString(CultureInfo.InvariantCulture).Length);
        int mul = 2;
        if (TextX + digits * FontWidth * mul > LabelWidth - SideMargin - 8)
            mul = 1;
        int textY = (LabelHeight - FontHeight * mul) / 2;

        var sb = new StringBuilder();
        sb.Append("SIZE ").Append(LabelWidthMm).Append(" mm,").Append(LabelHeightMm).Append(" mm\r\n");
        sb.Append("GAP ").Append(GapMm).Append(" mm,0 mm\r\n");
        sb.Append("DIRECTION 1,0\r\n");
        sb.Append("REFERENCE 0,0\r\n");
        sb.Append("OFFSET 0 mm\r\n");
        foreach (long s in serials)
        {
            string text = s.ToString(CultureInfo.InvariantCulture);
            sb.Append("CLS\r\n");
            sb.Append("QRCODE ").Append(QrX).Append(',').Append(QrY).Append(",M,").Append(QrCell).Append(",A,0,\"").Append(text).Append("\"\r\n");
            sb.Append("TEXT ").Append(TextX).Append(',').Append(textY).Append(",\"5\",0,").Append(mul).Append(',').Append(mul).Append(",\"").Append(text).Append("\"\r\n");
            sb.Append("PRINT 1,1\r\n");
        }
        return sb.ToString();
    }

    // For qr_print_download.aspx: the PRN of a history row, rebuilt from the QR codes of its batch.
    public static byte[] BuildPrintFile(int printId, out string fileName)
    {
        using (MySqlConnection con = Open())
        {
            int headerId;
            string selection;
            using (var cmd = new MySqlCommand("select header_id,selection from tbl_qr_code_print where id=@id", con))
            {
                cmd.Parameters.Add(P("@id", printId));
                using (MySqlDataReader r = cmd.ExecuteReader())
                {
                    if (!r.Read())
                        throw new QrException("The print was not found.");
                    headerId = I(r[0]);
                    selection = S(r[1]);
                }
            }
            string normalized;
            int total;
            List<long> serials = ResolveSerials(con, headerId, selection, out normalized, out total);
            if (serials.Count == 0)
                throw new QrException("The selected QR codes no longer exist.");
            fileName = "QR_Batch" + headerId + "_Print" + printId + "_" + serials[0] + "-" + serials[serials.Count - 1] + ".prn";
            return Encoding.ASCII.GetBytes(BuildPrn(serials));
        }
    }

    // ---------- history ----------
    // Records the print (nothing is printed yet); the page then downloads the file of the returned printId.
    static object CreatePrint(int staffId, int headerId, string selection)
    {
        using (MySqlConnection con = Open())
        {
            string normalized;
            int total;
            List<long> serials = ResolveSerials(con, headerId, selection, out normalized, out total);
            if (serials.Count == 0)
                throw new QrException("Select at least one QR code to print.");
            bool full = serials.Count == total;
            DateTime now = BranchNow(con, staffId);
            long id;
            using (var cmd = new MySqlCommand("insert into tbl_qr_code_print (header_id,qr_count,selection,is_full_batch,status,created_by,created_at) values (@h,@c,@s,@f,0,@u,@t)", con))
            {
                cmd.Parameters.Add(P("@h", headerId));
                cmd.Parameters.Add(P("@c", serials.Count));
                cmd.Parameters.Add(P("@s", normalized));
                cmd.Parameters.Add(P("@f", full ? 1 : 0));
                cmd.Parameters.Add(P("@u", staffId));
                cmd.Parameters.Add(P("@t", now));
                cmd.ExecuteNonQuery();
                id = cmd.LastInsertedId;
            }
            return new { ok = true, printId = id, count = serials.Count, full = full };
        }
    }

    // The user confirms that the labels of a print came out of the printer. Only then can the batch become printed, and only when the print covered the whole batch.
    static object ConfirmPrint(int staffId, int printId)
    {
        using (MySqlConnection con = Open())
        {
            DateTime now = BranchNow(con, staffId);
            MySqlTransaction tx = con.BeginTransaction();
            try
            {
                int headerId, full;
                using (var cmd = new MySqlCommand("select header_id,is_full_batch from tbl_qr_code_print where id=@id for update", con, tx))
                {
                    cmd.Parameters.Add(P("@id", printId));
                    using (MySqlDataReader r = cmd.ExecuteReader())
                    {
                        if (!r.Read())
                            throw new QrException("The print was not found.");
                        headerId = I(r[0]);
                        full = I(r[1]);
                    }
                }
                using (var cmd = new MySqlCommand("update tbl_qr_code_print set status=1,confirmed_by=ifnull(confirmed_by,@u),confirmed_at=ifnull(confirmed_at,@t) where id=@id", con, tx))
                {
                    cmd.Parameters.Add(P("@u", staffId));
                    cmd.Parameters.Add(P("@t", now));
                    cmd.Parameters.Add(P("@id", printId));
                    cmd.ExecuteNonQuery();
                }
                if (full == 1)
                {
                    using (var cmd = new MySqlCommand("update tbl_qr_code_header set is_printed=1 where id=@h", con, tx))
                    {
                        cmd.Parameters.Add(P("@h", headerId));
                        cmd.ExecuteNonQuery();
                    }
                }
                tx.Commit();
                return new { ok = true, batchPrinted = full == 1 };
            }
            catch
            {
                Rollback(tx);
                throw;
            }
            finally
            {
                tx.Dispose();
            }
        }
    }

    // The latest prints of a batch, newest first.
    static List<object> Prints(int headerId)
    {
        DataTable dt = Q("select p.id,p.qr_count,p.is_full_batch,p.status,date_format(p.created_at," + DateFmt + ") as created_at,date_format(p.confirmed_at," + DateFmt + ") as confirmed_at,"
            + "left(p.selection,80) as selection,length(p.selection)>80 as cut,"
            + "(select concat_ws(' ',u.first_name,u.last_name) from tbl_user_details u where u.user_id=p.created_by) as user_name"
            + PrintFrom + "where p.header_id=@h order by p.id desc limit 20", P("@h", headerId));
        return dt.Rows.Cast<DataRow>().Select(r => (object)new
        {
            id = I(r["id"]),
            count = I(r["qr_count"]),
            full = I(r["is_full_batch"]) == 1,
            confirmed = I(r["status"]) == 1,
            created = S(r["created_at"]),
            confirmedAt = S(r["confirmed_at"]),
            user = S(r["user_name"]),
            selection = S(r["selection"]) + (I(r["cut"]) == 1 ? "..." : "")
        }).ToList();
    }
}
