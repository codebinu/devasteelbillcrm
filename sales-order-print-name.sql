-- Editable Print Name of a sales order line (new_sales_order.aspx, edit_sales_order.aspx, view_sales_order.aspx, print_sales_order.aspx)
-- and of the invoice line created from it (sales_order_invoice.aspx).
-- sio_print_name / si_print_name hold the Print Name typed for that line only; tbl_item_master.itsv_printing_name is never changed.
-- NULL means "no change": the item's Print Name from the item master is used, so existing orders and invoices print as before.
--
-- Run once against the application database before deploying the application.
ALTER TABLE tbl_sales_items_order
    ADD COLUMN IF NOT EXISTS sio_print_name VARCHAR(255) NULL DEFAULT NULL;

ALTER TABLE tbl_sales_items
    ADD COLUMN IF NOT EXISTS si_print_name VARCHAR(255) NULL DEFAULT NULL;
