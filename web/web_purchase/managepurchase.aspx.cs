using commonfunction;
using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Text;
using System.Web;
using System.Web.Services;
using System.Web.UI;
using System.Web.UI.WebControls;
using Newtonsoft.Json;
using MySql.Data.MySqlClient;

public partial class web_purchase_managepurchase : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication purchase = new LoginAuthentication();
        purchase.userAuthentication();
        purchase.checkPageAcess(5);
    }
  
 

    [WebMethod]
    public static string retrieveData(string purchaseId)
    {
        mySqlConnection db = new mySqlConnection();
        DataTable dtItems = new DataTable();
        DataTable dtOrder = new DataTable();
        StringBuilder sb = new StringBuilder();
        var vendor = 0;

        sb.Append("{");
        string selectvar2 = "";
        string qry = "";
        selectvar2 = selectvar2 + " row_no, ibs.itm_code,";
        selectvar2 = selectvar2 + " ibs.itm_name , pi_qty, pi_price,pi_total,pi_item_tax, pi_discount_rate, pi_discount_amount, pi_net_amount,pi_tax_amount,         ib.itbh_custbatchid, ib.itbh_no,uo.tum_name, ib.itbh_no_piece as input_qty,         ui.tum_name as input_uom, " + ItemDimension.Batch("ib", "dimu") + " as dim ";
                        qry =  "select " + selectvar2 + " from tbl_purchase_items pi inner join tbl_itembranch_stock ibs on ibs.itbs_id=pi.itbs_id INNER JOIN tbl_item_batch ib ON ib.itbh_id=pi.itbh_id INNER JOIN tbl_item_uom uo ON pi.itsv_uom_purchase=uo.tum_id LEFT JOIN tbl_item_uom ui ON ui.tum_id=ib.tum_id " + ItemDimension.BatchJoin("ib", "dimu") + " where pm_id='" + purchaseId + "' order by row_no";
        dtItems = db.SelectQuery(qry);
        sb.Append("\"items\":");
        sb.Append(JsonConvert.SerializeObject(dtItems, Formatting.Indented));
        sb.Append(",");
        string previouspaidqry = "select tv.vn_name,tv.vn_address,tv.vn_city,tv.vn_state,tv.vn_phone1,tv.vn_phone2,tv.vn_email,tv.vn_gst,tv.vn_pan,pm.vn_id,vn_balance,pm_roundoff as roundoff,pm_carry_forward_amt as carryforward,pm_netamount as total_amount,sum(cr)-sum(dr) as pm_total_balance,pm_netamount-(sum(cr)-sum(dr)) as pm_total_paid,IF(TIME(pm_date)='00:00:00',DATE_FORMAT(pm_date,'%d-%b-%Y'),DATE_FORMAT(pm_date,'%d-%b-%Y %h:%i %p')) AS date,pm_note,pm_invoice_no,pm_status as status, tbr.branch_name  AS branchname from tbl_purchase_master pm inner join tbl_vendor tv on tv.vn_id=pm.vn_id inner join tbl_branch tbr on pm.branch_id=tbr.branch_id  inner join tbl_transactions tr on (tr.action_ref_id=pm.pm_id and tr.action_type=" + (int)Constants.ActionType.PURCHASE + ")  where pm_id='" + purchaseId + "' ";
        dtOrder = db.SelectQuery(previouspaidqry);
        vendor = Convert.ToInt32(dtOrder.Rows[0]["vn_id"]);
		sb.Append("\"entry\":");
        sb.Append(JsonConvert.SerializeObject(dtOrder, Formatting.Indented));
        //fetching payment details
        String paymentQry = "select tr.id,DATE_FORMAT(`date`, '%d-%b-%Y %h:%i %p') as date,narration,concat(tu.first_name,' ',tu.last_name) as user_name,cash_amt,card_amt,card_no,cheque_amt,cheque_no,"
         + " cheque_bank,DATE_FORMAT(`cheque_date`, '%d-%b-%Y %h:%i %p') as cheque_date,dr,cr,wallet_amt from tbl_transactions tr "
         + " inner join tbl_user_details tu on tu.user_id=tr.user_id "
         + " where action_ref_id='" + purchaseId + "' and action_type=" + (int)Constants.ActionType.PURCHASE;
        DataTable dtPay = db.SelectQuery(paymentQry);
        sb.Append(",");
        sb.Append("\"transaction_details\":");
        sb.Append(JsonConvert.SerializeObject(dtPay, Formatting.Indented));
		string vendorBalanceQry = @"

SELECT
    q1.amount + q2.amount - q3.amount AS available_wallet_balance
FROM
(
    SELECT IFNULL(SUM(dr)-SUM(cr),0) amount
    FROM tbl_transactions
    WHERE action_type=4 AND partner_type=2 AND partner_id=" + vendor + @"
) q1
CROSS JOIN
(
    SELECT IFNULL(SUM(amount),0) amount
    FROM
    (
        SELECT ABS(SUM(cr)-SUM(dr)) AS amount
        FROM tbl_transactions
        JOIN tbl_purchase_master
            ON tbl_purchase_master.pm_id = tbl_transactions.action_ref_id
           AND tbl_purchase_master.vn_id = tbl_transactions.partner_id
        WHERE action_type=2
          AND partner_type=2
          AND partner_id=" + vendor + @"
        GROUP BY tbl_purchase_master.pm_id
        HAVING SUM(cr)-SUM(dr) < 0
    ) x
) q2
CROSS JOIN
(
    SELECT IFNULL(SUM(cr),0) amount
    FROM tbl_transactions
    WHERE action_type=5 AND partner_type=2 AND partner_id=" + vendor + @"
) q3;";
		DataTable dtWallet = db.SelectQuery(vendorBalanceQry);
        sb.Append(",");
        sb.Append("\"wallet_balance\":"); sb.Append(JsonConvert.SerializeObject(dtWallet, Formatting.Indented));

		sb.Append("}");

        return sb.ToString();
    }

    [WebMethod]
    public static string saveToPurchaseMaster(Dictionary<string, string> filters)
    {

        String resultStatus="N";
        mySqlConnection db = new mySqlConnection();
        string currdatetime;
        try
        {
            currdatetime = BranchClock.NowForPurchase(db, filters["purchaseId"]).ToString("yyyy/MM/dd HH:mm:ss");
        }
        catch (Exception ex)
        {
            new LogClass("managepurchase").write(ex);
            return resultStatus;
        }

        try
        {
            db.BeginTransaction();

            DataTable dt = new DataTable();


            //if (TotalPaidinFull == "1")
            //{

            if (filters.ContainsKey("SpecialNote"))
            {
                db.ExecuteQueryForTransaction("UPDATE tbl_purchase_master set pm_note  ='" + filters["SpecialNote"] + "' ");
            }

			//inserting order - when amount paid from customer wallet
			if (Convert.ToDouble(filters["walletamt"]) != 0)
			{

				MySqlCommand cmdInsWallet = new MySqlCommand();
				cmdInsWallet.CommandText = "INSERT INTO `tbl_transactions` " +
					" (`action_type`,  `partner_id`,`partner_type`, `branch_id`, `user_id`, `narration`, `cr`,  `date`,`closing_balance`)" +
					" select @action_type, @partner_id,@partner_type,@branch_id, @user_id, @narration, @cr, @date,(ifnull(sum(dr)-sum(cr),0)+@cr) from tbl_transactions where partner_id=@partner_id and partner_type=@partner_type ";
				//cmdInsWallet.Parameters.AddWithValue("@session_id", filters["sessionId"]);
				cmdInsWallet.Parameters.AddWithValue("@action_type", (int)Constants.ActionType.WITHDRAWAL);
				cmdInsWallet.Parameters.AddWithValue("@partner_id", filters["vendorId"]);
				cmdInsWallet.Parameters.AddWithValue("@branch_id", "0");
				cmdInsWallet.Parameters.AddWithValue("@partner_type", (int)Constants.PartnerType.VENDOR);
				cmdInsWallet.Parameters.AddWithValue("@user_id", HttpContext.Current.Request.Cookies["invntrystaffId"].Value);
				cmdInsWallet.Parameters.AddWithValue("@narration", "Withdrawn " + filters["walletamt"] + " from Wallet for clearing the Purchase Order #" + filters["purchaseId"]);
				cmdInsWallet.Parameters.AddWithValue("@cr", filters["walletamt"]);
				cmdInsWallet.Parameters.AddWithValue("@date", currdatetime);
				db.ExecuteQueryForTransaction(cmdInsWallet);
			}

			//check is cash paid
			if (Convert.ToDouble(filters["currentPaidamt"]) > 0)
            {
                //inserting order credit entry
                MySqlCommand cmdInsDr = new MySqlCommand();
                cmdInsDr.CommandText = "INSERT INTO `tbl_transactions` " +
					" (`action_type`, `action_ref_id`, `partner_id`,`partner_type`, `user_id`, `narration`,cash_amt,wallet_amt " +
                    (Convert.ToDouble(filters["ChequeAmount"]) != 0 ? ", `cheque_amt`, `cheque_no`, `cheque_date`, `cheque_bank`" : "") +
                    ", `dr`, `date`,`closing_balance`)" +
					" select @action_type, @action_ref_id, @partner_id,@partner_type, @user_id, @narration,@cash_amt,@wallet_amt " +
                    (Convert.ToDouble(filters["ChequeAmount"]) != 0 ? ", @cheque_amt, @cheque_no, @cheque_date, @cheque_bank" : "") +
                    ", @dr, @date,(ifnull(sum(dr)-sum(cr),0)+@dr) from tbl_transactions where partner_id=@partner_id and partner_type=@partner_type ";
                cmdInsDr.Parameters.AddWithValue("@action_type", (int)Constants.ActionType.PURCHASE);
                cmdInsDr.Parameters.AddWithValue("@action_ref_id", filters["purchaseId"]);
                cmdInsDr.Parameters.AddWithValue("@partner_id", filters["vendorId"]);
                cmdInsDr.Parameters.AddWithValue("@partner_type", (int)Constants.PartnerType.VENDOR);
                cmdInsDr.Parameters.AddWithValue("@user_id", HttpContext.Current.Request.Cookies["invntrystaffId"].Value);
                cmdInsDr.Parameters.AddWithValue("@narration", "Paid " + filters["currentPaidamt"] + " for Purchase entry #" + filters["invoiceNum"]);
                cmdInsDr.Parameters.AddWithValue("@cash_amt", Convert.ToDecimal(filters["CashAmount"]));
				//cmdInsDr.Parameters.AddWithValue("@card_amt", neworder["sessionId"]);
				//cmdInsDr.Parameters.AddWithValue("@card_no", neworder["sessionId"]);
				cmdInsDr.Parameters.AddWithValue("@wallet_amt", Convert.ToDecimal(filters["walletamt"]));
				if (Convert.ToDouble(filters["ChequeAmount"]) != 0)
                {
                    cmdInsDr.Parameters.AddWithValue("@cheque_amt", filters["ChequeAmount"]);
                    cmdInsDr.Parameters.AddWithValue("@cheque_no", filters["ChequeNo"]);
                    cmdInsDr.Parameters.AddWithValue("@cheque_date", filters["ChequeDate"]);
                    cmdInsDr.Parameters.AddWithValue("@cheque_bank", filters["BankName"]);
                }

                cmdInsDr.Parameters.AddWithValue("@dr", filters["currentPaidamt"]);
                cmdInsDr.Parameters.AddWithValue("@date", currdatetime);
                db.ExecuteQueryForTransaction(cmdInsDr);
            }

            string update_vendor_qry = "UPDATE tbl_vendor SET vn_balance=(select (sum(cr)-sum(dr)) from tbl_transactions where partner_id='" + filters["vendorId"] + "' and partner_type=" + (int)Constants.PartnerType.VENDOR + ") WHERE vn_id='" + filters["vendorId"] + "'";
            bool upvndr_result = db.ExecuteQueryForTransaction(update_vendor_qry);
            if (upvndr_result)
            {
                resultStatus = "Y";
            }
            resultStatus = resultStatus + "@@##$$" + filters["purchaseId"];
            db.CommitTransaction();
        }
        catch (Exception ex)
        {
            try
            {
                resultStatus = "N";
                db.RollBackTransaction();
                LogClass log = new LogClass("managepurchase");
                log.write(ex);
            }
            catch
            {
            }
        }
        return resultStatus;

    }

    [WebMethod]// users show
    public static string load_payment_edits(string purchaseId)
    {
        mySqlConnection db = new mySqlConnection();
        DataTable dt = new DataTable();

        string query = @"SELECT pe.transaction_id,CONCAT(ud.first_name,' ',ud.last_name)  AS username,pe.ref_id,DATE_FORMAT(pe.tpe_date,'%d %M %Y %H:%i:%s') AS tpe_date ,pe.tpe_prev_cashamt,pe.tpe_new_cashamt,pe.tpe_prev_chequeamt,pe.tpe_new_chequeamt,pe.tpe_prev_walletamt,pe.tpe_new_walletamt 
FROM tbl_payment_edits pe
INNER JOIN tbl_user_details ud ON ud.user_id = pe.user_id
WHERE pe.edit_type = 2 AND pe.ref_id = '" + purchaseId + "'";
        //    query = query + " order by tbl_branch.branch_id";
        dt = db.SelectQuery(query);
        if (dt.Rows.Count > 0)
        {
            return JsonConvert.SerializeObject(dt, Formatting.Indented);
        }
        else
        {
            return "N";
        }
    }//end
}