-- Loading charge of a sales invoice (neworder.aspx, sales_order_invoice.aspx, editorder.aspx).
-- sm_loading_charge is added to sm_netamount when the invoice is saved or edited; sm_total, discount and tax do not include it.
-- Existing invoices keep 0 (or NULL, which the pages treat as 0), so their net amounts do not change.
--
-- Run once against the application database before deploying the application.
ALTER TABLE tbl_sales_master
    ADD COLUMN IF NOT EXISTS sm_loading_charge DECIMAL(10, 2) NOT NULL DEFAULT 0.00;
