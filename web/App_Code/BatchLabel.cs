using System;

// How a batch is shown wherever its system-generated number (tbl_item_batch.itbh_no) is displayed: the system number, followed by the manually entered
// batch number (tbl_item_batch.itbh_custbatchid) when the batch has one. Keys the system itself writes into itbh_custbatchid (PUR-<id>-<id>, PRO-<id>-<id>,
// the same ones BatchTrace treats as "system") are not manual numbers and are never shown. The result is for display only; batch lookups stay on itbh_id.
public static class BatchLabel
{
    public const string SystemKeyPattern = "^(PUR|PRO)-[0-9]+-[0-9]+$";

    // SQL expression for the label of the batch in table alias "alias" (the alias must expose itbh_no and itbh_custbatchid, so it is NULL-safe for outer joins).
    public static string Sql(string alias)
    {
        string c = alias + ".itbh_custbatchid";
        return "concat(ifnull(" + alias + ".itbh_no,''),case when ifnull(trim(" + c + "),'')='' or trim(" + c + ") regexp '" + SystemKeyPattern + "' or trim(" + c
            + ")=trim(ifnull(" + alias + ".itbh_no,'')) then '' else concat(' (Manual: ',trim(" + c + "),')') end)";
    }

    // The same label for values already read.
    public static string Of(object systemNo, object manualNo)
    {
        string no = Text(systemNo);
        string manual = Text(manualNo);
        if (manual.Length == 0 || manual == no || System.Text.RegularExpressions.Regex.IsMatch(manual, SystemKeyPattern))
            return no;
        return no + " (Manual: " + manual + ")";
    }

    static string Text(object o)
    {
        return o == null || o == DBNull.Value ? "" : Convert.ToString(o).Trim();
    }
}
