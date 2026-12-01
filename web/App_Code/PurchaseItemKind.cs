using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using commonfunction;

// Classifies an item for the purchase screens so the UOM rules can follow it:
//   finished = output of an enabled BOM (Finished Good), raw = component of a BOM, other = everything else.
// Same rule as StockView.ItemsSql.
public static class PurchaseItemKind
{
    // SQL expression (aliased item_kind) for an item master alias such as "itm".
    public static string Sql(string itemMasterAlias)
    {
        string a = itemMasterAlias;
        return "case when " + a + ".itsv_bom_enabled=1 and exists(select 1 from tbl_item_master_bom bo where bo.itm_id_output=" + a + ".itm_id and bo.itmbi_type=1) then 'finished' "
            + "when exists(select 1 from tbl_item_master_bom bi where bi.itm_id_input=" + a + ".itm_id and bi.itmbi_type=1) then 'raw' else 'other' end as item_kind";
    }

    // Server-side twin of the purchase screens' rule for BOM components (uom-conversion.js getPurchaseRequirements):
    // in a Weight UOM (KG) pieces, Length and Total KG are mandatory. Finished Goods need none of them.
    // Returns an error message, or null when the items are acceptable.
    public static string Validate(List<PurchaseItem> items)
    {
        List<int> ids = items.Where(i => i != null && i.itm_id != null && i.itm_id > 0).Select(i => i.itm_id.Value).Distinct().ToList();
        if (ids.Count == 0) return null;
        mySqlConnection db = new mySqlConnection();
        HashSet<int> rawItems = new HashSet<int>();
        foreach (DataRow r in db.SelectQuery("select itm.itm_id," + Sql("itm") + " from tbl_item_master itm where itm.itm_id in (" + string.Join(",", ids) + ")").Rows)
            if (Convert.ToString(r["item_kind"]) == "raw") rawItems.Add(Convert.ToInt32(r["itm_id"]));
        if (rawItems.Count == 0) return null;
        HashSet<int> weightUoms = new HashSet<int>();
        foreach (DataRow r in db.SelectQuery("select u.tum_id from tbl_item_uom u inner join tbl_item_uom_type t on t.tumt_id=u.tum_type_id where lower(trim(t.tumt_name))='weight'").Rows)
            weightUoms.Add(Convert.ToInt32(r["tum_id"]));

        foreach (PurchaseItem it in items)
        {
            if (it == null || it.itm_id == null || !rawItems.Contains(it.itm_id.Value)) continue;
            if (it.tum_id == null || !weightUoms.Contains(it.tum_id.Value)) continue;
            string name = string.IsNullOrWhiteSpace(it.itm_name) ? it.itm_code : it.itm_name;
            if (!(it.itbh_no_piece > 0))
                return "No Of Pieces is required for BOM component " + name + ".";
            if (!(it.itbh_length > 0))
                return "Length is required for BOM component " + name + ".";
            if (!(it.itbh_kg > 0))
                return "Total KG is required for BOM component " + name + ".";
        }
        return null;
    }
}
