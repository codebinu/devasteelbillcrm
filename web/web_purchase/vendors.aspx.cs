using commonfunction;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.Data;
using System.Linq;
using System.Text;
using System.Web;
using System.Web.Services;
using System.Web.UI;
using System.Web.UI.WebControls;

public partial class web_purchase_vendors : System.Web.UI.Page
{
    protected void Page_Load(object sender, EventArgs e)
    {
        LoginAuthentication vendors = new LoginAuthentication();
        vendors.userAuthentication();
        vendors.checkPageAcess(19);
        ensureVendorColumns();
    }

    public static void ensureVendorColumns()
    {
        try
        {
            mySqlConnection dbCheck = new mySqlConnection();
            DataTable dtGst = dbCheck.SelectQuery("SHOW COLUMNS FROM tbl_vendor LIKE 'vn_gst'");
            if (dtGst == null || dtGst.Rows.Count == 0)
            {
                dbCheck.ExecuteQuery("ALTER TABLE tbl_vendor ADD COLUMN vn_gst VARCHAR(50) NULL");
            }
            DataTable dtPan = dbCheck.SelectQuery("SHOW COLUMNS FROM tbl_vendor LIKE 'vn_pan'");
            if (dtPan == null || dtPan.Rows.Count == 0)
            {
                dbCheck.ExecuteQuery("ALTER TABLE tbl_vendor ADD COLUMN vn_pan VARCHAR(50) NULL");
            }
            DataTable dtPin = dbCheck.SelectQuery("SHOW COLUMNS FROM tbl_vendor LIKE 'vn_pin'");
            if (dtPin == null || dtPin.Rows.Count == 0)
            {
                dbCheck.ExecuteQuery("ALTER TABLE tbl_vendor ADD COLUMN vn_pin VARCHAR(20) NULL");
            }
        }
        catch { }
    }
    [WebMethod]//serach customers
    public static string searchSuppliers(int page, Dictionary<string, string> filters, int perpage)
    {

        // string outputval = "okkkkkkkkkkk";
        try
        {
            //dynamic filters = JsonConvert.DeserializeObject(filter_string);
            string query_condition = " where 1=1";

            if (filters.Count > 0)
            {
                if (filters.ContainsKey("search"))
                {
                    string search = filters["search"].Replace("\\", "\\\\").Replace("'", "\\'");
                    query_condition += " and (vn_id like '" + search + "%' or vn_name like '%" + search + "%' or vn_phone1 like '" + search + "%' or vn_phone2 like '" + search + "%' or vn_city like '%" + search + "%')";
                }
            }
            int per_page = perpage;
            int offset = (page - 1) * per_page;

            mySqlConnection db = new mySqlConnection();
            string innerqry = "";
            string countQry = "";
            // double numrows = 0;

            DataTable dt1 = new DataTable();
            countQry = "SELECT count(*) FROM tbl_vendor" + query_condition;

            double numrows = Convert.ToInt32(db.SelectScalar(countQry));

            if (numrows == 0)
            {
                return "{\"count\":\"" + numrows + "\",\"data\":[]}"; ;
            }


            // innerqry = "SELECT *, ROW_NUMBER() OVER (order by BillDate Desc) as row FROM billheader " + searchResult;
            innerqry = "SELECT vn_id,vn_name,vn_city,vn_phone1,IFNULL(vn_phone2,'') as vn_phone2,IFNULL(vn_state,'') as vn_state,IFNULL(vn_address,'') as vn_address,IFNULL(vn_gst,'') as vn_gst"
                + " ,IFNULL(vn_balance,0) as vn_balance"
                + " from  tbl_vendor" + query_condition;

            innerqry = innerqry + " order by vn_id asc LIMIT " + offset.ToString() + " ," + per_page;

            int total_pages = Convert.ToInt32(Math.Ceiling(numrows / per_page));


            DataTable dt = db.SelectQuery(innerqry);

            string jsonResponse = "";
            if (dt.Rows.Count > 0)
            {
                string jsonData = JsonConvert.SerializeObject(dt, Formatting.Indented);
                jsonResponse = "{\"count\":\"" + numrows + "\",\"data\":" + jsonData + "}";
            }
            else
            {
                jsonResponse = "N";
            }
            return jsonResponse;

        }
        catch (Exception ex)
        {
            return ex.ToString();
        }
    }//end

    // Adding users
    [WebMethod]
    public static string addVendorDetails(string Name, string mobile, string telephone, string Emailid, string Address, string City, string State, string Country, string gst = "", string pan = "", string pin = "", string vn_gst = "", string vn_pan = "", string vn_pin = "")
    {
        ensureVendorColumns();
        mySqlConnection db = new mySqlConnection();
        DataTable dt = new DataTable();
        String resultStatus = "N";
        string final_gst = !string.IsNullOrEmpty(vn_gst) ? vn_gst : gst;
        string final_pan = !string.IsNullOrEmpty(vn_pan) ? vn_pan : pan;
        string final_pin = !string.IsNullOrEmpty(vn_pin) ? vn_pin : pin;

        string brquery = "INSERT INTO tbl_vendor(vn_name, vn_address, vn_city, vn_state, vn_country, vn_phone1, vn_phone2, vn_email,vn_balance,vn_gst,vn_pan,vn_pin) ";
        brquery = brquery + "VALUES('" + Name + "','" + Address + "','" + City + "','" + State + "','" + Country + "','" + mobile + "','" + telephone + "','" + Emailid + "','0','" + final_gst + "','" + final_pan + "','" + final_pin + "')";
        if (db.ExecuteQuery(brquery))
        {
            resultStatus = "Y";
        }
        else
        {
            resultStatus = "E";
        }
        return resultStatus;
    }

    [WebMethod]
    public static string updateVendorDetails(string vendor_id, string Name, string mobile, string telephone, string Emailid, string Address, string City, string State, string Country, string gst = "", string pan = "", string pin = "", string vn_gst = "", string vn_pan = "", string vn_pin = "")
    {
        ensureVendorColumns();
        mySqlConnection db = new mySqlConnection();
        String resultStatus = "N";
        string final_gst = !string.IsNullOrEmpty(vn_gst) ? vn_gst : gst;
        string final_pan = !string.IsNullOrEmpty(vn_pan) ? vn_pan : pan;
        string final_pin = !string.IsNullOrEmpty(vn_pin) ? vn_pin : pin;

        string updateQuery = "UPDATE tbl_vendor SET vn_name='" + Name + "', vn_address='" + Address + "', vn_city='" + City + "', vn_state='" + State + "', vn_country='" + Country + "', vn_phone1='" + mobile + "', vn_phone2='" + telephone + "', vn_email='" + Emailid + "', vn_gst='" + final_gst + "', vn_pan='" + final_pan + "', vn_pin='" + final_pin + "' WHERE vn_id='" + vendor_id + "'";
        if (db.ExecuteQuery(updateQuery))
        {
            resultStatus = "Y";
        }
        else
        {
            resultStatus = "E";
        }
        return resultStatus;
    }

    //delete vendor
    [WebMethod]
    public static string deleteVendor(string vendor_id)
    {

        String resultStatus = "N";
        bool queryStatus;
        mySqlConnection db = new mySqlConnection();
        DataTable dt = new DataTable();
        int numPurchaseCount = 0;
        string CheckQuery = "SELECT COUNT(pm_id) FROM tbl_purchase_master WHERE  vn_id='" + vendor_id + "' ";
        numPurchaseCount = Convert.ToInt32(db.SelectScalar(CheckQuery));

        if (numPurchaseCount == 0)
        {
            string deleteQuery = "DELETE FROM tbl_vendor ";
            deleteQuery = deleteQuery + "WHERE vn_id='" + vendor_id + "' ";
            queryStatus = db.ExecuteQuery(deleteQuery);
            if (queryStatus)
            {
                resultStatus = "Y";
            }

        }
        else
        {
            resultStatus = "E";
        }

        return resultStatus;
    }
}