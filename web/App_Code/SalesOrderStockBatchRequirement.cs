using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;

// One selected raw-material batch and the finished quantity (sales UOM) it is to cover.
public class BatchRequirementQuery
{
    public int batchId;
    public decimal finishedQty;
}

// Result of usp_CalculateBOMRequiredQty for one batch. AUTO: required is the quantity to reserve, in uom (the BOM item's UOM), rounded UP to the
// 3 decimals a reservation holds. MANUAL: the user enters the quantity in uom. Otherwise ok is false and message says why.
public class BatchRequirement
{
    public int batchId;
    public decimal finishedQty;
    public bool ok;
    public string mode;
    public decimal required;
    // Unrounded requirement (what the batch really needs); required is this rounded up to what a reservation can hold.
    public decimal exact;
    public string uom;
    public decimal meterKg;
    public string message;
}

public class BatchRequirementResult
{
    public bool ok;
    public string message;
    public string uom;
    public List<BatchRequirement> items = new List<BatchRequirement>();
}

// Batch-based requirement of a raw material for production. The calculation itself lives only in the stored procedure usp_CalculateBOMRequiredQty
// (see usp_CalculateBOMRequiredQty.sql); this file calls it and validates the batch, never repeats its formulas.
public static partial class SalesOrderStock
{
    const string RequirementProcedure = "usp_CalculateBOMRequiredQty";
    const string BatchMethodName = "Calculated from the selected batch";

    // Finished goods in these UOMs take the BOM quantity straight from tbl_item_master_bom.itmbi_qty (done inside usp_CalculateBOMRequiredQty).
    static bool UsesBomQty(string finishedUomName)
    {
        string n = (finishedUomName ?? "").Trim();
        return n.Equals("KGS", StringComparison.OrdinalIgnoreCase) || n.Equals("NOS", StringComparison.OrdinalIgnoreCase);
    }

    public static BatchRequirementResult CalculateRequirements(int smoId, int branchId, int staffId, int sioId, int compItmId, decimal planQty, List<BatchRequirementQuery> queries)
    {
        var result = new BatchRequirementResult();
        var db = new mySqlConnection();
        try
        {
            if (compItmId <= 0)
                throw new StockException("The requirement is calculated for raw materials only.");
            if (queries == null || queries.Count == 0)
                throw new StockException("Select a batch to calculate the requirement.");
            Snapshot s = LoadSnapshot(db, smoId, branchId, sioId, false);
            Line l = RequireLine(s);
            Calc c = Compute(s, l, planQty);
            if (c.Error != null)
                throw new StockException(c.Error);
            Target t = ResolveTarget(c, compItmId);
            result.uom = t.UomName;

            var ids = queries.Where(q => q != null && q.batchId > 0).Select(q => q.batchId).Distinct().OrderBy(x => x).ToList();
            var usable = new Dictionary<int, string>();
            if (ids.Count > 0)
            {
                var ps = new List<MySqlParameter> { new MySqlParameter("@m", t.ItmId), new MySqlParameter("@u", staffId) };
                string inList = InList("b", ids, ps);
                foreach (DataRow r in db.SelectQueryForTransaction("select b.itbh_id," + BatchLabel.Sql("b") + " as itbh_no from tbl_item_batch b inner join tbl_itembranch_stock tis on tis.itbs_id=b.itbs_id "
                    + "where tis.itm_id=@m and ifnull(b.itbh_status,1)=1 and b.itbh_id in (" + inList + ") "
                    + "and (b.branch_id in (select branch_id from tbl_user_branches where user_id=@u) "
                    + "or exists (select 1 from tbl_item_batchbranch bb where bb.itbh_id=b.itbh_id and bb.branch_id in (select branch_id from tbl_user_branches where user_id=@u)))", ps.ToArray()).Rows)
                    usable[I(r["itbh_id"])] = S(r["itbh_no"]);
            }

            foreach (BatchRequirementQuery q in queries)
            {
                if (q == null)
                    continue;
                string no;
                if (!usable.TryGetValue(q.batchId, out no))
                {
                    result.items.Add(new BatchRequirement { batchId = q.batchId, finishedQty = q.finishedQty, uom = t.UomName, message = "The selected batch is not an available batch of " + t.Name + "." });
                    continue;
                }
                result.items.Add(RequirementFor(q.batchId, no, l.ItmId, q.finishedQty, t.UomName, t.Mult));
            }
            result.ok = true;
        }
        catch (StockException ex)
        {
            result.message = ex.Message;
        }
        catch (Exception ex)
        {
            new LogClass("salesorderstockerror").write(ex);
            result.message = "The requirement could not be calculated. Please try again.";
        }
        finally
        {
            Close(db);
        }
        return result;
    }

    // Calls the procedure for one batch. Problems with the batch or the setup are returned in the result (ok = false), not thrown, so that one bad batch
    // does not hide the others. mult scales the result for BOM lines that use the raw material more than once per finished unit.
    static BatchRequirement RequirementFor(int batchId, string batchNo, int finishedItemId, decimal finishedQty, string bomUom, decimal mult)
    {
        BatchRequirement r = RawRequirement(batchId, finishedItemId, finishedQty, bomUom, mult);
        if (r.ok && r.mode == "AUTO" && r.required <= 0)
        {
            r.ok = false;
            r.mode = null;
            r.message = "The calculated quantity for batch " + batchNo + " is too small to reserve.";
        }
        return r;
    }

    static BatchRequirement RawRequirement(int batchId, int finishedItemId, decimal finishedQty, string bomUom, decimal mult)
    {
        var r = new BatchRequirement { batchId = batchId, finishedQty = finishedQty, uom = bomUom };
        if (finishedQty <= 0)
        {
            r.message = "Enter the finished quantity this batch is to cover.";
            return r;
        }
        try
        {
            using (var con = new MySqlConnection(System.Configuration.ConfigurationManager.AppSettings["db_connect_mysql"]))
            using (var cmd = new MySqlCommand(RequirementProcedure, con))
            {
                cmd.CommandType = CommandType.StoredProcedure;
                cmd.Parameters.Add(new MySqlParameter("p_batch_id", MySqlDbType.Int32) { Value = batchId });
                cmd.Parameters.Add(new MySqlParameter("p_finished_item_id", MySqlDbType.Int32) { Value = finishedItemId });
                cmd.Parameters.Add(new MySqlParameter("p_finished_qty", MySqlDbType.Decimal) { Value = finishedQty });
                con.Open();
                using (MySqlDataReader rd = cmd.ExecuteReader())
                {
                    if (!rd.Read())
                    {
                        r.message = "The requirement calculation returned no result.";
                        return r;
                    }
                    string status = S(rd["Status"]);
                    string mode = S(rd["CalculationMode"]);
                    string message = S(rd["Message"]);
                    if (S(rd["RequiredUOM"]) != "")
                        r.uom = S(rd["RequiredUOM"]);
                    if (status != "SUCCESS" || (mode != "AUTO" && mode != "MANUAL"))
                    {
                        r.message = message != "" ? message : "The requirement could not be calculated.";
                        return r;
                    }
                    r.mode = mode;
                    r.message = message;
                    if (mode == "AUTO")
                    {
                        r.exact = D(rd["RequiredQty"]) * (mult > 0 ? mult : 1m);
                        // Rounded up so the reservation never falls short of the calculated requirement.
                        r.required = Ceil3(Round6(r.exact));
                        r.meterKg = D(rd["MeterKG"]);
                    }
                    r.ok = true;
                }
            }
        }
        catch (MySqlException ex)
        {
            new LogClass("salesorderstockerror").write(ex);
            r.message = ex.Number == 1305 || ex.Message.IndexOf("cannot be found", StringComparison.OrdinalIgnoreCase) >= 0
                ? "The requirement calculation is not installed in the database (" + RequirementProcedure + "). Ask the administrator to run " + RequirementProcedure + ".sql."
                : "The requirement could not be calculated. Please try again.";
        }
        return r;
    }

    // What one finished unit (sales UOM) needs from one batch, in the raw material's sales UOM, from the same procedure the reservation used
    // (never rounded). AUTO: exact is per finished unit; MANUAL: the user decided the quantity when reserving. Cached for the life of the snapshot.
    static BatchRequirement UnitOf(Snapshot s, Line l, Comp cp, int batchId)
    {
        BatchRequirement u;
        if (!s.Units.TryGetValue(batchId, out u))
        {
            u = RawRequirement(batchId, l.ItmId, 1m, cp.UomName, MultOf(cp));
            s.Units[batchId] = u;
        }
        return u;
    }

    // How many times the BOM uses the raw material per finished unit: the number of BOM lines of a batch-calculated material (layers), or the fixed BOM quantity.
    static decimal MultOf(Comp cp)
    {
        if (cp.BomQtyFromProc)
            return 1m;
        return cp.Dynamic ? Math.Max(1m, cp.Multiplier) : (cp.PerUnit > 0 ? cp.PerUnit : 1m);
    }

    // Finished quantity (sales UOM) the reservations this line holds on a raw material can make, each batch on its own figures. A MANUAL reservation was
    // sized by the user for the whole run, so it counts as covering it; a batch that cannot be calculated covers nothing and is reported in problems.
    static void ComputeCoverage(Snapshot s, Line l, Comp cp, decimal target, List<string> problems)
    {
        cp.Covered = 0m;
        cp.HasManual = false;
        foreach (OwnRes o in s.OwnOnItem(cp.ItmId, l.SioId).Where(x => x.Qty > 0))
        {
            BatchRequirement u = UnitOf(s, l, cp, o.B.Id);
            cp.Units[o.B.Id] = u;
            if (!u.ok)
            {
                if (problems != null && !problems.Contains(u.message))
                    problems.Add(u.message);
                continue;
            }
            if (u.mode == "MANUAL")
                cp.HasManual = true;
            else if (u.exact > 0)
                cp.Covered += o.Qty * cp.F / u.exact;
        }
        cp.Complete = cp.Reserved > 0 && (cp.HasManual || cp.Covered + Tolerance >= target);
    }

    // Raw-material reservations carry the finished quantity each batch was calculated for. The requirement is calculated again here so the batch is
    // known to be calculable; the calculated quantity is the default, but the user may reserve a different (e.g. smaller) quantity. Production only
    // uses what is reserved, so a smaller reservation limits how much can be produced.
    static void ApplyBatchRequirements(Line l, Target t, List<BatchQty> allocations, SortedDictionary<int, decimal> wanted, HashSet<int> auto)
    {
        var seen = new HashSet<int>();
        foreach (BatchQty a in allocations ?? new List<BatchQty>())
        {
            if (a == null || a.qty <= 0)
                continue;
            if (!seen.Add(a.batchId))
                throw new StockException("Select each batch only once for " + t.Name + ".");
            if (a.finishedQty <= 0)
                throw new StockException("Calculate the requirement of every selected batch before reserving. Select the batch again.");
            BatchRequirement r = RequirementFor(a.batchId, "#" + a.batchId, l.ItmId, a.finishedQty, t.UomName, t.Mult);
            if (!r.ok)
                throw new StockException(r.message);
            if (r.mode != "AUTO")
                continue;
            // The quantity may be edited: the calculated requirement is only the default. An unedited quantity keeps the calculated (rounded-up) figure;
            // an edited one is reserved as entered (limited by the free stock of the batch), and production is limited by what is reserved.
            if (Math.Abs(r.required - a.qty) > Tolerance)
                continue;
            wanted[a.batchId] = r.required;
            auto.Add(a.batchId);
        }
    }
}
