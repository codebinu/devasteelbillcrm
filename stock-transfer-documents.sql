-- Stock transfer invoice and purchase entry (web_sales/stock_transfer_details.aspx).
-- Run once on the application database, BEFORE the two procedures sp_save_transfer_sales_doc1.0.sql and sp_save_transfer_purchase_doc1.0.sql.
-- Safe to re-run.
--
-- A transfer saved by sp_save_stock_transfer_entry1.1 moves the stock but creates no document. The invoice (source warehouse -> target warehouse's
-- customer account) and the purchase entry (target warehouse, source warehouse's vendor account) are created afterwards from the details page, without
-- moving stock again. The header remembers which documents exist: 0 = not created yet.

ALTER TABLE tbl_stock_transfer_header
    ADD COLUMN IF NOT EXISTS sm_id INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS pm_id INT NOT NULL DEFAULT 0;
