using System;
using commonfunction;
using MySql.Data.MySqlClient;

// Customer Due Amount shown on the sales order create, edit and view pages.
// It is the outstanding balance (customer ledger debit - credit, tbl_transactions action type 1) of the customer's delivered invoices
// whose credit period has expired: DATEDIFF(today, sm_processed_date, the invoice date) > the higher of tbl_customer.max_creditperiod and new_creditperiod.
// Inter-stock transfer invoices are not customer invoices and are left out.
public static class CustomerDue
{
    const string Sql = "select ifnull(sum(x.bal),0) from ("
        + "select sum(tr.dr)-sum(tr.cr) as bal from tbl_sales_master sm "
        + "inner join tbl_customer cu on cu.cust_id=sm.cust_id "
        + "inner join tbl_transactions tr on tr.action_ref_id=sm.sm_id and tr.action_type=@a and tr.partner_type=@p "
        + "where sm.cust_id=@c and sm.sm_delivery_status=@d and sm.sm_is_inter_stock_transfer_invoice=0 "
        + "and datediff(curdate(),date(sm.sm_processed_date))>greatest(ifnull(cu.max_creditperiod,0),ifnull(cu.new_creditperiod,0)) "
        + "group by sm.sm_id having sum(tr.dr)-sum(tr.cr)>0) x";

    public static decimal For(mySqlConnection db, int custId)
    {
        if (custId <= 0) return 0m;
        string v = db.SelectScalar(Sql, new MySqlParameter[] {
            new MySqlParameter("@a", (int)Constants.ActionType.SALES),
            new MySqlParameter("@p", (int)Constants.PartnerType.CUSTOMER),
            new MySqlParameter("@c", custId),
            new MySqlParameter("@d", SalesOrderStatus.InvoiceDelivered) });
        decimal d;
        return decimal.TryParse(v, out d) ? d : 0m;
    }
}
