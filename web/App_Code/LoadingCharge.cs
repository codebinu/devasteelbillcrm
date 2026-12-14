using System;
using System.Collections.Generic;
using System.Globalization;

// Loading charge of a sales invoice (tbl_sales_master.sm_loading_charge, default 0). It is added to the invoice's sm_netamount
// after the item amounts are rounded; sm_total, discount and tax are not affected.
public static class LoadingCharge
{
    public const decimal Max = 99999999.99m; // column is DECIMAL(10,2)

    // Blank means 0. False for text that is not a number, a negative amount, an amount above Max or more than 2 decimal places.
    public static bool TryParse(string text, out decimal value)
    {
        value = 0m;
        if (string.IsNullOrWhiteSpace(text))
            return true;
        decimal d;
        if (!decimal.TryParse(text.Trim(), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out d))
            return false;
        if (d < 0m || d > Max || Math.Round(d, 2, MidpointRounding.AwayFromZero) != d)
            return false;
        value = d;
        return true;
    }

    // The loading charge sent by a page (key "loading_charge"); a missing key means 0.
    public static bool TryRead(IDictionary<string, string> data, out decimal value)
    {
        string text;
        value = 0m;
        return !data.TryGetValue("loading_charge", out text) || TryParse(text, out value);
    }

    // Text for the SQL of the shared savers, which concatenate their statements.
    public static string Sql(decimal value)
    {
        return value.ToString("0.00", CultureInfo.InvariantCulture);
    }
}
