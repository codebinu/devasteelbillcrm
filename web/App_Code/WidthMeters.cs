using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;

// The Item Specification width always means metres, whatever UOM the line is entered in:
//   tbl_sales_items_order.sio_width_m   width of an order line, in metres
//   tbl_item_batch.itbh_width_m         width of a purchase / production batch, in metres
// The older columns (sio_width_cust_fraction, sio_width, itbh_width) are still written and keep the width in the linear unit of the line's UOM
// (SQMT = metre, SQFT = 0.305 m, SQINCH = 0.0254 m; the square root of the UOM factor for any other Area UOM). They are kept for the production
// procedure and older readers: the quantity of an order line is calculated from the width in metres (see SalesOrderEdit.CalcFinal).
// A NULL metre column (a row saved before item-width-meters.sql) is read as: older width x metres in one unit of its UOM.
public static class WidthMeters
{
    public const int Decimals = 6;
    // Metres per foot used for lengths and widths typed in feet (the FEET UOM holds the same value).
    public const decimal FootInMetres = 0.305m;

    // Metres in one linear unit of an Area UOM; 0 when the UOM takes no width or has no default UOM to compare with.
    // Same rule as widthUnitMetres in uom-conversion.js.
    public static decimal UnitMetres(EditUom u)
    {
        if (u == null || !string.Equals(u.TypeName, "Area", StringComparison.OrdinalIgnoreCase) || u.Factor <= 0 || u.BaseFactor <= 0) return 0m;
        string n = (u.Name ?? "").ToUpperInvariant().Trim();
        if (n.StartsWith("SQ")) n = n.Substring(2);
        n = n.Replace(" ", "").Replace(".", "");
        switch (n)
        {
            case "M": case "MT": case "MTR": case "MTRS": case "METER": case "METERS": case "METRE": case "METRES": return 1m;
            case "FT": case "FEET": case "FOOT": return FootInMetres;
            case "IN": case "INCH": case "INCHES": return SalesOrderEdit.InchInMetres;
        }
        return (decimal)Math.Sqrt((double)(u.Factor / u.BaseFactor));
    }

    // A width in the UOM's linear unit -> metres; 0 when it cannot be converted.
    public static decimal FromUnit(decimal unitWidth, EditUom u)
    {
        decimal k = UnitMetres(u);
        return unitWidth > 0m && k > 0m ? Math.Round(unitWidth * k, Decimals, MidpointRounding.AwayFromZero) : 0m;
    }

    // The metres to keep for a line: the width the user typed (metres), else the one derived from the UOM-unit width (mobile app, older clients).
    // null when the line's UOM takes no width.
    public static decimal? ForLine(decimal? typedMetres, decimal unitWidth, EditUom u)
    {
        if (UnitMetres(u) <= 0m) return null;
        if (typedMetres.HasValue && typedMetres.Value > 0m) return Math.Round(typedMetres.Value, Decimals, MidpointRounding.AwayFromZero);
        decimal derived = FromUnit(unitWidth, u);
        return derived > 0m ? derived : (decimal?)null;
    }

    // Writes sio_width_m of the saved order lines (by row_no, after the order procedure). A failure does not undo the saved order; the column then
    // stays NULL and the width is read from the older columns.
    public static void SaveOrderLines(mySqlConnection db, int smoId, List<SalesOrderItem> items)
    {
        foreach (SalesOrderItem it in items)
        {
            if (it.width_m == null || it.row_no == null) continue;
            try
            {
                db.ExecuteQuery("update tbl_sales_items_order set sio_width_m=@m where smo_id=@o and row_no=@r",
                    new MySqlParameter[] { new MySqlParameter("@m", it.width_m.Value), new MySqlParameter("@o", smoId), new MySqlParameter("@r", it.row_no.Value) });
            }
            catch (Exception ex)
            {
                new LogClass("salesordererror").write(ex);
            }
        }
    }

    // Copies the width in metres of the order line onto the batch produced for it. A failure (for example the column is missing) does not stop the production;
    // the batch width is then read from itbh_width.
    public static void StampProducedBatch(mySqlConnection db, bool inTransaction, int batchId, int sioId)
    {
        if (batchId <= 0 || sioId <= 0) return;
        const string sql = "update tbl_item_batch b inner join tbl_sales_items_order s on s.sio_id=@s set b.itbh_width_m=s.sio_width_m where b.itbh_id=@b and s.sio_width_m is not null";
        var ps = new MySqlParameter[] { new MySqlParameter("@s", sioId), new MySqlParameter("@b", batchId) };
        try
        {
            if (inTransaction) db.ExecuteQueryForTransaction(sql, ps); else db.ExecuteQuery(sql, ps);
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
        }
    }

    // Writes itbh_width_m of the batches of a saved purchase (by the purchase line's row_no), in the purchase's own transaction.
    // A failure (for example the column is missing) does not undo the purchase; the width is then read from itbh_width.
    public static void SavePurchaseBatches(MySqlConnection con, MySqlTransaction trans, int purchaseId, List<PurchaseItem> items)
    {
        for (int i = 0; i < items.Count; i++)
        {
            PurchaseItem it = items[i];
            if (it == null) continue;
            try
            {
                using (MySqlCommand c = new MySqlCommand("update tbl_item_batch ib inner join tbl_purchase_items pi on pi.itbh_id=ib.itbh_id "
                    + "set ib.itbh_width_m=@m where pi.pm_id=@p and pi.row_no=@r", con, trans))
                {
                    c.Parameters.AddWithValue("@m", it.width_m > 0m ? (object)Math.Round(it.width_m.Value, Decimals, MidpointRounding.AwayFromZero) : DBNull.Value);
                    c.Parameters.AddWithValue("@p", purchaseId);
                    c.Parameters.AddWithValue("@r", it.row_no ?? (i + 1));
                    c.ExecuteNonQuery();
                }
            }
            catch (Exception ex)
            {
                new LogClass("purchaseerror").write(ex);
            }
        }
    }
}
