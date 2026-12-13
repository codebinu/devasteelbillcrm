using System;
using System.Collections.Generic;

// What the Intra Stock Transfer pages call (their [WebMethod]s only forward here). Every method re-checks the login and permission, returns JSON and reports a user-facing
// problem as { ok: false, message }. The list methods return "E" when the request failed, as the other list pages do.
public static partial class IntraStockTransfer
{
    // Same state check as the save, so the page can show the problem and the transfer date limit as soon as both warehouses are chosen.
    public static string ApiContext(int sourceBranchId, int targetBranchId)
    {
        return Respond(() =>
        {
            int staff = Staff();
            using (var con = Open(false))
            {
                RequireOwnSource(con, staff, sourceBranchId);
                RequireSameState(con, sourceBranchId, targetBranchId);
                return new { ok = true, today = TodayOf(con, sourceBranchId) };
            }
        });
    }

    public static string ApiItems(int sourceBranchId, string term)
    {
        return Respond(() => new { ok = true, items = SearchItems(Staff(), sourceBranchId, term) });
    }

    public static string ApiBatches(int sourceBranchId, int itmId)
    {
        return Respond(() => new { ok = true, batches = LoadBatches(Staff(), sourceBranchId, itmId) });
    }

    public static string ApiSaveOut(IntraOutRequest request)
    {
        return Respond(() => SaveOut(request));
    }

    public static string ApiEditOut(IntraEditRequest request)
    {
        return Respond(() => EditOut(request));
    }

    public static string ApiReceive(IntraReceiveRequest request)
    {
        return Respond(() => Receive(request));
    }

    // withStock adds the free stock of each batch, which only the edit page needs.
    public static string ApiDetail(int stioId, bool withStock)
    {
        return Respond(() => Detail(Staff(), stioId, withStock));
    }

    public static string ApiOptions()
    {
        return RespondList(() => Options(Staff()));
    }

    public static string ApiSearch(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return RespondList(() => Search(Staff(), page, perpage, filters, sortBy, sortDir));
    }

    // Transfers dispatched to one of the user's warehouses that are not received yet.
    public static string ApiPendingReceipts()
    {
        return RespondList(() => Search(Staff(), 1, 100, new Dictionary<string, string> { { "direction", "in" }, { "status", "pending" } }, "date", "asc"));
    }
}
