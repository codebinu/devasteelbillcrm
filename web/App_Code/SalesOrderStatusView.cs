using commonfunction;
using MySql.Data.MySqlClient;
using System;
using System.Collections.Generic;
using System.Data;

// One line of the "recorded status actions" table of the sales order page.
public sealed class StatusActionRow
{
    public string Status;
    public string Css;
    public string User;
    public string Date;
}

// Result of approving an order without reloading the page: the new status (StockActionResult.status / statusText / statusCss), the rows of
// the status table and which status buttons apply now.
public class OrderApproveResult : StockActionResult
{
    public List<StatusActionRow> actions = new List<StatusActionRow>();
    public bool canApprove, canHold, canCancel;
    public string hint = "";
    public bool canTransfer;
    public string transferHint = "";
}

public class InvoiceBarResult
{
    public bool ok;
    public bool canInvoice;
    public string hint = "";
}

// What the sales order page shows about the status, shared by the page load and the Approve call that updates the page in place.
public static class SalesOrderStatusView
{
    public const string ApprovedMessage = "Sales order approved. It is now eligible for stock reservation.";
    public const string ResumedMessage = "Sales order approved again. Its status was recalculated from its reservations and invoices.";
    const string NoPermission = "You do not have permission to change the status of this order.";

    // Recorded user / date of every status step (order columns and joins used by the page query and by Approve).
    public const string StatusColumnsSql = "smo.smo_approved_id,smo.smo_processed_id,smo.smo_packed_id,smo.smo_delivered_id,smo.smo_cancelled_id,"
        + "DATE_FORMAT(smo.smo_approved_date,'%Y-%m-%d %H:%i') as approved_date,"
        + "DATE_FORMAT(smo.smo_processed_date,'%Y-%m-%d %H:%i') as processed_date,"
        + "DATE_FORMAT(smo.smo_packed_date,'%Y-%m-%d %H:%i') as packed_date,"
        + "DATE_FORMAT(smo.smo_delivered_date,'%Y-%m-%d %H:%i') as delivered_date,"
        + "DATE_FORMAT(smo.smo_cancelled_date,'%Y-%m-%d %H:%i') as cancelled_date,"
        + "trim(concat_ws(' ',approved.first_name,approved.last_name)) as approved_user,"
        + "trim(concat_ws(' ',processed.first_name,processed.last_name)) as processed_user,"
        + "trim(concat_ws(' ',packed.first_name,packed.last_name)) as packed_user,"
        + "trim(concat_ws(' ',delivered.first_name,delivered.last_name)) as delivered_user,"
        + "trim(concat_ws(' ',cancelled.first_name,cancelled.last_name)) as cancelled_user ";

    public const string StatusJoinsSql = "left join tbl_user_details approved on approved.user_id=smo.smo_approved_id "
        + "left join tbl_user_details processed on processed.user_id=smo.smo_processed_id "
        + "left join tbl_user_details packed on packed.user_id=smo.smo_packed_id "
        + "left join tbl_user_details delivered on delivered.user_id=smo.smo_delivered_id "
        + "left join tbl_user_details cancelled on cancelled.user_id=smo.smo_cancelled_id ";

    static string DisplayRecordedValue(object value)
    {
        string text = Convert.ToString(value).Trim();
        return text == "" || text.StartsWith("0000-") || text.StartsWith("00-")
            ? "Not recorded" : text;
    }

    public static List<StatusActionRow> BuildActions(DataRow order, int status)
    {
        var actions = new List<StatusActionRow>();
        int createdStatus = status == SalesOrderStatus.Draft ? SalesOrderStatus.Draft : SalesOrderStatus.New;
        actions.Add(new StatusActionRow {
            Status = SalesOrderStatus.Name(createdStatus) + " (Created)", Css = SalesOrderStatus.Css(createdStatus),
            User = DisplayRecordedValue(order["seller_name"]),
            Date = DisplayRecordedValue(order["orderDate"])
        });
        bool isDelivered = status == SalesOrderStatus.FullyDelivered || status == SalesOrderStatus.PartiallyDelivered;
        bool isCancelled = SalesOrderStatus.IsCancelled(status);
        if (!SalesOrderStatus.IsUnapproved(status))
            AddAction(actions, order, "approved", SalesOrderStatus.Name(SalesOrderStatus.Approved), SalesOrderStatus.Css(SalesOrderStatus.Approved), status == SalesOrderStatus.Approved);
        // Orders approved before the Processed status existed carry processed details too, so it is listed only once the order is really Processed.
        if (status == SalesOrderStatus.Processed || status == SalesOrderStatus.OnHold || isDelivered || isCancelled)
            AddAction(actions, order, "processed", SalesOrderStatus.Name(SalesOrderStatus.Processed), SalesOrderStatus.Css(SalesOrderStatus.Processed), status == SalesOrderStatus.Processed);
        if (isDelivered || isCancelled)
            AddAction(actions, order, "packed", "Packed", "label label-info", false);
        if (isDelivered)
            AddAction(actions, order, "delivered", SalesOrderStatus.Name(status), SalesOrderStatus.Css(status), true);
        if (status == SalesOrderStatus.OnHold)
        {
            actions.Add(new StatusActionRow {
                Status = SalesOrderStatus.Name(status), Css = SalesOrderStatus.Css(status), User = "Not recorded", Date = "Not recorded"
            });
        }
        if (isCancelled)
            AddAction(actions, order, "cancelled", SalesOrderStatus.Name(status), SalesOrderStatus.Css(status), true);
        return actions;
    }

    static void AddAction(List<StatusActionRow> actions, DataRow order, string field, string status, string css, bool isCurrent)
    {
        string date = DisplayRecordedValue(order[field + "_date"]);
        string userId = Convert.ToString(order["smo_" + field + "_id"]).Trim();
        if (!isCurrent && (userId == "" || userId == "0") && date == "Not recorded")
            return;

        string user = DisplayRecordedValue(order[field + "_user"]);
        if (user == "Not recorded" && userId != "" && userId != "0")
            user = "User #" + userId;
        actions.Add(new StatusActionRow { Status = status, Css = css, User = user, Date = date });
    }

    // The note beside the status buttons; canAct is false for salesmen, who can view an order but not change its status.
    public static string ActionHint(int status, bool canAct)
    {
        if (!canAct)
            return NoPermission;
        if (!SalesOrderStatus.CanApprove(status) && !SalesOrderStatus.CanHold(status) && !SalesOrderStatus.CanCancel(status))
            return SalesOrderStatus.IsCancelled(status) ? "This order is cancelled; no further status changes are allowed." : "No further actions are available for this order status.";
        if (status == SalesOrderStatus.OnHold)
            return "This order is on hold. Stock cannot be reserved or invoiced until it is approved again; approving restores its status from its reservations and invoices.";
        if (status == SalesOrderStatus.FullyDelivered)
            return "A fully delivered order cannot be put on hold.";
        return "";
    }

    public static string TransferHint(int status)
    {
        return SalesOrderStatus.CanReserve(status) ? "" : "Stock can be transferred only for an Approved, Processed or Partially Delivered sales order.";
    }

    // Approves the order (or resumes it from On Hold) and returns what the page needs to show the new state without reloading.
    public static OrderApproveResult Approve(int smoId, int staffId, string staffType)
    {
        var result = new OrderApproveResult();
        if (staffType == "2")
        {
            result.message = NoPermission;
            return result;
        }
        try
        {
            int before = SalesOrderStatus.Read(smoId);
            string error = SalesOrderStatus.ChangeSalesOrderStatus(smoId, staffId, SalesOrderStatus.Approved);
            if (error != null)
            {
                result.message = error;
                return result;
            }
            result.ok = true;
            result.message = before == SalesOrderStatus.OnHold ? ResumedMessage : ApprovedMessage;

            // The change is committed; if only reading it back fails the page is told to reload.
            DataTable dt = new mySqlConnection().SelectQuery("select smo.smo_delivery_status,DATE_FORMAT(smo.smo_date,'%d-%b-%Y %H:%i') as orderDate,"
                + "concat(ifnull(ud.first_name,''),' ',ifnull(ud.last_name,'')) as seller_name," + StatusColumnsSql
                + "from tbl_sales_master_order smo left join tbl_user_details ud on ud.user_id=smo.smo_userid " + StatusJoinsSql
                + "where smo.smo_id=@id", new MySqlParameter[] { new MySqlParameter("@id", smoId) });
            int status;
            if (dt == null || dt.Rows.Count == 0 || !int.TryParse(Convert.ToString(dt.Rows[0]["smo_delivery_status"]), out status) || SalesOrderStatus.Name(status) == "")
            {
                result.message += " Reload the page to see its latest details.";
                return result;
            }
            result.status = status;
            result.statusText = SalesOrderStatus.Name(status);
            result.statusCss = SalesOrderStatus.Css(status);
            result.actions = BuildActions(dt.Rows[0], status);
            result.canApprove = SalesOrderStatus.CanApprove(status);
            result.canHold = SalesOrderStatus.CanHold(status);
            result.canCancel = SalesOrderStatus.CanCancel(status);
            result.hint = ActionHint(status, true);
            result.canTransfer = SalesOrderStatus.CanReserve(status);
            result.transferHint = TransferHint(status);
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
            result.message = result.ok ? result.message + " Reload the page to see its latest details."
                : "The status could not be changed. Please reload the page and try again.";
        }
        return result;
    }

    // Whether an invoice can be created now; it depends on the status and on what is left to invoice, so it is read separately from Approve.
    public static InvoiceBarResult LoadInvoiceBar(int smoId, int staffId, string staffType)
    {
        var result = new InvoiceBarResult();
        try
        {
            SalesOrderInvoicePage page = SalesOrderStock.LoadInvoicePage(smoId, staffId, staffType);
            result.ok = true;
            result.canInvoice = page.CanInvoice;
            result.hint = page.CanInvoice ? "" : (page.Message ?? "");
        }
        catch (Exception ex)
        {
            new LogClass("salesordererror").write(ex);
        }
        return result;
    }
}
