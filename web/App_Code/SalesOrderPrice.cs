using System;
using System.Collections.Generic;
using System.Data;
using System.Globalization;

// Price entry of a sales order line (new_sales_order.aspx, edit_sales_order.aspx).
// The user enters a price per "Price UOM", either tax-inclusive or tax-exclusive. It is converted to the tax-exclusive price per
// sales UOM of the item (6 decimals, so that a price entered tax-inclusive is not shifted by rounding; screens show 2) and then stored in the form the order pages and the invoice read sio_price:
// the exclusive price, or - when the branch prices include tax - that exclusive price plus tax.
// The entered price, its UOM and its tax mode are kept on the line (sio_price_entered, sio_price_tum_id, sio_price_tax_inclusive)
// so the line can be edited as it was entered.
public static class SalesOrderPrice
{
    const int PriceDecimals = 2;
    const int SalesPriceDecimals = 6;

    // Same divisor the order pages use for a tax-inclusive price (tax, plus cess on the tax).
    public static decimal TaxFactor(decimal tax, decimal cess)
    {
        return 1m + tax / 100m * (1m + cess / 100m);
    }

    // Rounds the entered price like the sio_price_entered column (2 decimals).
    public static decimal Entered(decimal v)
    {
        return Math.Round(v, PriceDecimals, MidpointRounding.AwayFromZero);
    }

    // Tax-exclusive price per sales UOM, rounded to 6 decimals. tax / cess must already be zero when the branch has no tax.
    // Returns an error text, or null when salesExcl was calculated.
    public static string ToSalesExclusive(decimal entered, bool taxInclusive, decimal tax, decimal cess,
        decimal priceUomFactor, int priceUomType, decimal salesUomFactor, int salesUomType, out decimal salesExcl)
    {
        salesExcl = 0m;
        if (entered < 0) return "Enter a valid price.";
        if (priceUomFactor <= 0) return "The conversion factor of the price unit of measure is missing or invalid.";
        if (salesUomFactor <= 0) return "The conversion factor of the sales unit of measure is missing or invalid.";
        if (priceUomType != salesUomType) return "The price unit of measure cannot be converted to the sales unit of measure.";
        decimal excl = taxInclusive ? Entered(entered) / TaxFactor(tax, cess) : Entered(entered);
        salesExcl = Math.Round(excl * salesUomFactor / priceUomFactor, SalesPriceDecimals, MidpointRounding.AwayFromZero);
        return null;
    }

    // The unit price of a saved line as a reader should see it: the price as it was entered (its UOM and tax mode) when the line kept it,
    // otherwise sio_price in the line's UOM with the order's tax mode. The stored sio_price has 2 decimals while the line amounts use the
    // exact price, so the entered price is the one that multiplies out to the line amount.
    public static void LineUnitPrice(DataRow r, DataTable cols, Dictionary<int, string> uomNames, int taxMethod, int orderInclusive, out string amount, out string note)
    {
        bool kept = cols.Columns.Contains("sio_price_entered") && cols.Columns.Contains("sio_price_tum_id") && cols.Columns.Contains("sio_price_tax_inclusive")
            && r["sio_price_entered"] != DBNull.Value && r["sio_price_tum_id"] != DBNull.Value && r["sio_price_tax_inclusive"] != DBNull.Value;
        decimal value;
        int uomId;
        bool inclusive;
        if (kept)
        {
            value = Num(r["sio_price_entered"]);
            uomId = (int)Num(r["sio_price_tum_id"]);
            inclusive = Num(r["sio_price_tax_inclusive"]) == 1m;
        }
        else
        {
            value = Num(r["sio_price"]);
            uomId = cols.Columns.Contains("tum_id") ? (int)Num(r["tum_id"]) : 0;
            inclusive = taxMethod != 0 && orderInclusive == 1;
        }
        amount = value.ToString("0.00", CultureInfo.InvariantCulture);
        string uom;
        var parts = new List<string>();
        if (taxMethod != 0)
            parts.Add(inclusive ? "incl. tax" : "excl. tax");
        if (uomNames.TryGetValue(uomId, out uom) && uom != "")
            parts.Add("per " + uom);
        note = string.Join(", ", parts);
    }

    static decimal Num(object o)
    {
        // TINYINT(1) columns come back from the driver as Boolean
        if (o is bool) return (bool)o ? 1m : 0m;
        decimal d;
        return o == null || o == DBNull.Value || !decimal.TryParse(Convert.ToString(o, CultureInfo.InvariantCulture), NumberStyles.Any, CultureInfo.InvariantCulture, out d) ? 0m : d;
    }

    // The price as the order pages store and read it (sio_price): exclusive, or inclusive for a branch whose prices include tax.
    public static decimal BranchPrice(decimal salesExcl, int taxMethod, int branchInclusive, decimal tax, decimal cess)
    {
        if (taxMethod != 0 && branchInclusive == 1)
            return Math.Round(salesExcl * TaxFactor(tax, cess), 6, MidpointRounding.AwayFromZero);
        return salesExcl;
    }
}
