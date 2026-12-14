using System;

// Manual Round Off (tbl_purchase_master.pm_roundoff) and Carry Forward Amount (pm_carry_forward_amt) of a purchase entry.
// Both may be negative and are added to pm_netamount (item net amounts + round off + carry forward amount).
// Both columns are DECIMAL(10,2).
public static class PurchaseAdjustments
{
    public const decimal Max = 99999999.99m;

    // Error message for the amounts of a save request, or null when they are valid (null amounts count as 0).
    public static string Validate(PurchaseFilters h)
    {
        decimal round = h.roundoff ?? 0m;
        decimal carry = h.carry_forward_amt ?? 0m;
        if (Math.Abs(round) > Max || Math.Round(round, 2, MidpointRounding.AwayFromZero) != round)
            return "Enter a valid round off (up to 2 decimal places).";
        if (Math.Abs(carry) > Max || Math.Round(carry, 2, MidpointRounding.AwayFromZero) != carry)
            return "Enter a valid carry forward amount (up to 2 decimal places).";
        return null;
    }
}
