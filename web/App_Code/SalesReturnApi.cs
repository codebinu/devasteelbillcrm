using System;
using System.Collections.Generic;

// What the Sales Return pages call (their [WebMethod]s only forward here). Every method re-checks the login and permission, returns JSON and reports a user-facing problem
// as { ok: false, message }. The list methods return "E" when the request failed, as the other list pages do.
public static partial class SalesReturn
{
    public static string ApiContext(int branchId)
    {
        return Respond(() => Context(Staff(), branchId));
    }

    public static string ApiCustomers(string term)
    {
        return Respond(() => { Staff(); return new { ok = true, customers = SearchCustomers(term) }; });
    }

    public static string ApiCustomer(int customerId)
    {
        return Respond(() =>
        {
            Staff();
            SrCustomer c = LoadCustomer(customerId);
            if (c == null)
                throw new SalesReturnException("The customer was not found.");
            return new { ok = true, customer = c, stats = CustomerStats(customerId) };
        });
    }

    public static string ApiInvoices(int branchId, int customerId)
    {
        return Respond(() => new { ok = true, invoices = LoadInvoices(Staff(), branchId, customerId) });
    }

    public static string ApiInvoiceLines(int branchId, int customerId, int smId)
    {
        return Respond(() => InvoiceLines(Staff(), branchId, customerId, smId));
    }

    public static string ApiInvoiceInfo(int smId)
    {
        return Respond(() => InvoiceInfo(Staff(), smId));
    }

    public static string ApiSave(SrSaveRequest request)
    {
        return Respond(() => SaveReturn(request));
    }

    public static string ApiEdit(SrEditRequest request)
    {
        return Respond(() => EditReturn(request));
    }

    public static string ApiStatus(SrStatusRequest request)
    {
        return Respond(() => ChangeStatus(request));
    }

    // withStock adds the most each line can be raised to, which only the edit page needs.
    public static string ApiDetail(int srmId, bool withStock)
    {
        return Respond(() => Detail(Staff(), srmId, withStock));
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
