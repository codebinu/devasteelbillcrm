using System;
using System.Collections.Generic;

// What the Purchase Return pages call (their [WebMethod]s only forward here). Every method re-checks the login and permission, returns JSON and reports a user-facing problem
// as { ok: false, message }. The list methods return "E" when the request failed, as the other list pages do.
public static partial class PurchaseReturn
{
    public static string ApiContext(int branchId)
    {
        return Respond(() => Context(Staff(), branchId));
    }

    public static string ApiVendors(string term)
    {
        return Respond(() => { Staff(); return new { ok = true, vendors = SearchVendors(term) }; });
    }

    public static string ApiVendor(int vendorId)
    {
        return Respond(() =>
        {
            int staff = Staff();
            PrVendor v = LoadVendor(vendorId);
            if (v == null)
                throw new PurchaseReturnException("The vendor was not found.");
            return new { ok = true, vendor = v, summary = VendorSummary(staff, vendorId) };
        });
    }

    public static string ApiPurchases(int branchId, int vendorId)
    {
        return Respond(() => new { ok = true, purchases = LoadPurchases(Staff(), branchId, vendorId) });
    }

    public static string ApiPurchaseLines(int branchId, int vendorId, int pmId)
    {
        return Respond(() => PurchaseLines(Staff(), branchId, vendorId, pmId));
    }

    public static string ApiSave(PrSaveRequest request)
    {
        return Respond(() => SaveReturn(request));
    }

    public static string ApiEdit(PrEditRequest request)
    {
        return Respond(() => EditReturn(request));
    }

    public static string ApiStatus(PrStatusRequest request)
    {
        return Respond(() => ChangeStatus(request));
    }

    // withStock adds the most each line can be raised to, which only the edit page needs.
    public static string ApiDetail(int prmId, bool withStock)
    {
        return Respond(() => Detail(Staff(), prmId, withStock));
    }

    public static string ApiOptions()
    {
        return RespondList(() => Options(Staff()));
    }

    public static string ApiSearch(int page, Dictionary<string, string> filters, int perpage, string sortBy, string sortDir)
    {
        return RespondList(() => Search(Staff(), page, perpage, filters, sortBy, sortDir));
    }
}
