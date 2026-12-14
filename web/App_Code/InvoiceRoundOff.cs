using System;
using System.Collections.Generic;
using System.Globalization;

// Manual round off of a sales invoice (tbl_sales_master.sm_roundoff, default 0). It may be negative and is added to
// sm_netamount (items + loading charge + round off), the same sign convention as the Tally export (net = total + round off).
public static class InvoiceRoundOff
{
    public const decimal Max = 99999999.99m; // column is DECIMAL(10,2)

    // Blank means 0. False for text that is not a number, an absolute value above Max or more than 2 decimal places.
    public static bool TryParse(string text, out decimal value)
    {
        value = 0m;
        if (string.IsNullOrWhiteSpace(text))
            return true;
        decimal d;
        if (!decimal.TryParse(text.Trim(), NumberStyles.AllowLeadingSign | NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out d))
            return false;
        if (Math.Abs(d) > Max || Math.Round(d, 2, MidpointRounding.AwayFromZero) != d)
            return false;
        value = d;
        return true;
    }

    // Text for the SQL of the shared savers, which concatenate their statements.
    public static string Sql(decimal value)
    {
        return value.ToString("0.00", CultureInfo.InvariantCulture);
    }

    // The round off sent by a page (key "roundoff"); a missing key means 0 and is reported through present.
    public static bool TryRead(IDictionary<string, string> data, out decimal value, out bool present)
    {
        string text;
        value = 0m;
        present = data.TryGetValue("roundoff", out text);
        return !present || TryParse(text, out value);
    }
}
