using commonfunction;
using System.Collections.Generic;

// Links an invoice created by neworder.aspx.cs SaveInvoice to its sales order: SmoId is written to tbl_sales_master.sm_refid and
// SioIds[i] to tbl_sales_items.sio_id of the i-th invoice item.
public class SalesOrderInvoiceLink
{
    public int SmoId;
    public List<int> SioIds = new List<int>();
}

// The shared invoice saver (neworder.aspx.cs SaveInvoice). Returns the new sm_id as text; completed is false when it rolled back.
public delegate string SalesInvoiceSaver(mySqlConnection db, Dictionary<string, string> neworder, SalesOrderInvoiceLink link, out bool completed);

public class SalesOrderInvoiceRequest
{
    public int smoId { get; set; }
    public string sessionId { get; set; }
    public int paymentMode { get; set; }
    public decimal cashAmount { get; set; }
    public decimal chequeAmount { get; set; }
    public string chequeNo { get; set; }
    public string chequeDate { get; set; }
    public string chequeBank { get; set; }
    public string note { get; set; }
    // Shipping address of the invoice (empty: none). The page starts with the sales order's address.
    public string shippingAddress { get; set; }
    // Loading charge of the invoice (0 by default); added to the invoice's net amount.
    public decimal loadingCharge { get; set; }
    // Manual round off of the invoice (0 by default, may be negative); added to the invoice's net amount.
    public decimal roundOff { get; set; }
    public List<SalesOrderInvoiceLineRequest> lines { get; set; }
}

public class SalesOrderInvoiceLineRequest
{
    public int sioId { get; set; }
    public decimal qty { get; set; }
    // Remark of the invoice line. null takes the remark of the order line; an empty text means no remark.
    public string note { get; set; }
}

public class SalesOrderInvoiceResult
{
    public bool ok;
    public string message;
    public int invoiceId;
    public int taxMethod;
    // Warehouse the invoice was raised for (the one the stock was dispatched from)
    public int branchId;
}

// One sales order line as shown on sales_order_invoice.aspx. Quantities are in the order line's UOM, the same unit as tbl_sales_items.si_qty.
public class SalesOrderInvoiceLine
{
    public int SioId, RowNo, ItmId, ItbsId;
    public string Name, PrintName, Code, Uom, Note, Dim;
    // The Print Name saved on the order line (null = the item master's); copied to the invoice line
    public string CustomPrintName;
    public decimal Ordered, Invoiced, Remaining, Reserved;
    public decimal Price, OrgPrice, DiscountRate, TaxPercent, CessPercent;
    public decimal MaxQty, InvoiceableQty;
    public bool IsProduct;
    public string Issue;
    // Warehouses that hold this line's reservations (the stock that is dispatched); the invoice is raised for that warehouse.
    public List<int> WarehouseIds = new List<int>();
}

// A warehouse an invoice can be raised for: its name and (plain text) address are what the invoice shows.
public class SalesOrderInvoiceWarehouse
{
    public int Id;
    public string Name, Address;
}

public class SalesOrderInvoiceHeader
{
    public int SmoId, BranchId, CustId, Status, TaxMethod, TaxInclusive;
    public string OrderNo, OrderDate, CustomerName, Phone, Phone2, Email, Address, City, TaxRegId, BranchName, StatusText, StatusCss;
    // Shipping address of the sales order; the invoice starts with it and may change it
    public string ShipAddressText;
    public decimal AccountBalance, CreditAmount, CreditPeriod;
}

public class SalesOrderInvoicePage
{
    public SalesOrderInvoiceHeader Header;
    public List<SalesOrderInvoiceLine> Lines = new List<SalesOrderInvoiceLine>();
    // The order's warehouse and every warehouse holding reserved stock of the order
    public List<SalesOrderInvoiceWarehouse> Warehouses = new List<SalesOrderInvoiceWarehouse>();
    public string Message;
    public bool CanInvoice;
}

public class SalesOrderInvoiceRow
{
    public int SmId, ItemCount, Status, TaxMethod;
    public string InvoiceNo, Date, Customer, StatusText, StatusCss, PaymentText, PaymentCss, Warehouse;
    public decimal Amount, Paid;
}
