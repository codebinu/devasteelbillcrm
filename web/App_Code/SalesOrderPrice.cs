using System;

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

    // The price as the order pages store and read it (sio_price): exclusive, or inclusive for a branch whose prices include tax.
    public static decimal BranchPrice(decimal salesExcl, int taxMethod, int branchInclusive, decimal tax, decimal cess)
    {
        if (taxMethod != 0 && branchInclusive == 1)
            return Math.Round(salesExcl * TaxFactor(tax, cess), 6, MidpointRounding.AwayFromZero);
        return salesExcl;
    }
}
