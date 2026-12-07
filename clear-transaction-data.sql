-- Clears the transactional data of the application: sales orders, invoices, purchases, returns, stock transfers, production, item conversions,
-- batches, reservations and the stock / customer / vendor ledgers. Items, customers, vendors, warehouses, users, permissions, tax, UOM, BOM and price lists
-- are NOT touched.  DESTRUCTIVE AND NOT UNDOABLE (TRUNCATE commits at once): take a backup first.
--
-- How to use
--   1. Take a backup of the database.
--   2. Run this whole file: it only CREATES the procedure sp_tmp_clear_transactions, nothing is deleted yet.
--   3. Run the CALL line below with the exact name of the database you want to clear (SELECT DATABASE() tells you which one the client is on).
--      A wrong name stops the procedure before anything is deleted.
--   4. Drop the procedure.
--
--   p_reset_stock         1 = set tbl_itembranch_stock.itbs_stock and tbl_central_stock.cs_total_stock to 0 (the batches and the stock ledger are gone,
--                             so the quantities would otherwise be wrong). 0 = leave them.
--   p_recompute_balances  1 = set tbl_customer.cust_amount and tbl_vendor.vn_balance from the ledger rows that remain (the same formulas the application uses:
--                             customer SUM(dr - cr), vendor SUM(cr - dr)). A balance that was imported without a ledger row becomes 0. 0 = leave them.
--   p_reset_batch_serial  1 = restart batch numbering: tbl_item_batch_master.itbm_serl = 0 (new batches are numbered from the master serial / the highest batch
--                             serial, so without this numbering continues). Invoice and return numbering (tbl_branch.branch_*Serial / *SlNo) is never changed.
--
-- Cleared with TRUNCATE (rows and AUTO_INCREMENT):
--   Sales orders      tbl_sales_master_order, tbl_sales_items_order
--   Sales invoices    tbl_sales_master, tbl_sales_items, tbl_order_approve, tbl_salesreturn_master, tbl_salesreturn_items,
--                     tbl_customer_packages, tbl_redeem_history, tbl_payment_edits, tbl_edit_history
--   Purchases         tbl_purchase_master, tbl_purchase_items, tbl_purchase_return_master, tbl_purchase_return_items
--   Stock transfers   tbl_stock_transfer_header, tbl_stock_transfer_items, tbl_stock_transfer_history
--   Production        tbl_item_pro_master, tbl_item_pro_items
--   Item conversion   tbl_itm_conversion_master, tbl_itm_converted_items
--   Stock             tbl_item_batch, tbl_item_batchbranch, tbl_item_batchstock_reserve, tbl_stock_transactions
-- Cleared with DELETE:
--   tbl_transactions rows of action type 1 Sales, 2 Purchase, 3 Sales return, 4 Purchase return, 5 Withdrawal, 7 Debit note, 8 Stock transfer,
--   12 Item conversion, 15 Receipt, 16 Payment, 18 Production. Kept: 6 Deposit, 9 Income, 10 Expenses, 13 Journal voucher, 14 Contra, 17 Opening balance.
-- Left alone on purpose: tbl_incm_exps (income / expenses), tbl_pending and tbl_pending_new (imported pending list), tbl_root_tracker, tbl_item_batch_master
-- rows (only the serial, optionally), every master table.

DROP PROCEDURE IF EXISTS `sp_tmp_clear_transactions`;

DELIMITER $$

CREATE PROCEDURE `sp_tmp_clear_transactions`(
    IN p_confirm_db VARCHAR(64),
    IN p_reset_stock TINYINT,
    IN p_recompute_balances TINYINT,
    IN p_reset_batch_serial TINYINT
)
BEGIN
    IF p_confirm_db IS NULL OR p_confirm_db <> DATABASE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'The database name does not match the current database. Nothing was deleted.';
    END IF;

    -- Sales orders
    TRUNCATE TABLE tbl_sales_master_order;
    TRUNCATE TABLE tbl_sales_items_order;

    -- Sales invoices and returns
    TRUNCATE TABLE tbl_sales_master;
    TRUNCATE TABLE tbl_sales_items;
    TRUNCATE TABLE tbl_order_approve;
    TRUNCATE TABLE tbl_salesreturn_master;
    TRUNCATE TABLE tbl_salesreturn_items;
    TRUNCATE TABLE tbl_customer_packages;
    TRUNCATE TABLE tbl_redeem_history;
    TRUNCATE TABLE tbl_payment_edits;
    TRUNCATE TABLE tbl_edit_history;

    -- Purchases and returns
    TRUNCATE TABLE tbl_purchase_master;
    TRUNCATE TABLE tbl_purchase_items;
    TRUNCATE TABLE tbl_purchase_return_master;
    TRUNCATE TABLE tbl_purchase_return_items;

    -- Stock transfers
    TRUNCATE TABLE tbl_stock_transfer_header;
    TRUNCATE TABLE tbl_stock_transfer_items;
    TRUNCATE TABLE tbl_stock_transfer_history;

    -- Production and item conversion
    TRUNCATE TABLE tbl_item_pro_master;
    TRUNCATE TABLE tbl_item_pro_items;
    TRUNCATE TABLE tbl_itm_conversion_master;
    TRUNCATE TABLE tbl_itm_converted_items;

    -- Batches, reservations and the stock ledger
    TRUNCATE TABLE tbl_item_batch;
    TRUNCATE TABLE tbl_item_batchbranch;
    TRUNCATE TABLE tbl_item_batchstock_reserve;
    TRUNCATE TABLE tbl_stock_transactions;

    -- Customer / vendor ledger: only the rows that belong to the documents above
    DELETE FROM tbl_transactions WHERE action_type IN (1, 2, 3, 4, 5, 7, 8, 12, 15, 16, 18);

    IF p_reset_stock = 1 THEN
        UPDATE tbl_itembranch_stock SET itbs_stock = 0 WHERE itbs_stock <> 0;
        UPDATE tbl_central_stock SET cs_total_stock = 0 WHERE cs_total_stock <> 0;
    END IF;

    IF p_recompute_balances = 1 THEN
        UPDATE tbl_customer
        SET cust_amount = COALESCE((
            SELECT SUM(t.dr - t.cr)
            FROM tbl_transactions AS t
            WHERE t.partner_id = tbl_customer.cust_id
              AND t.partner_type = 1
        ), 0);

        UPDATE tbl_vendor
        SET vn_balance = COALESCE((
            SELECT SUM(t.cr - t.dr)
            FROM tbl_transactions AS t
            WHERE t.partner_id = tbl_vendor.vn_id
              AND t.partner_type = 2
        ), 0);
    END IF;

    IF p_reset_batch_serial = 1 THEN
        UPDATE tbl_item_batch_master SET itbm_serl = 0;
    END IF;

    -- Row counts after the clean-up (all of the first group should be 0)
    SELECT 'tbl_sales_master_order' AS table_name, COUNT(*) AS row_count FROM tbl_sales_master_order
    UNION ALL SELECT 'tbl_sales_master', COUNT(*) FROM tbl_sales_master
    UNION ALL SELECT 'tbl_purchase_master', COUNT(*) FROM tbl_purchase_master
    UNION ALL SELECT 'tbl_stock_transfer_header', COUNT(*) FROM tbl_stock_transfer_header
    UNION ALL SELECT 'tbl_item_pro_master', COUNT(*) FROM tbl_item_pro_master
    UNION ALL SELECT 'tbl_item_batch', COUNT(*) FROM tbl_item_batch
    UNION ALL SELECT 'tbl_item_batchstock_reserve', COUNT(*) FROM tbl_item_batchstock_reserve
    UNION ALL SELECT 'tbl_stock_transactions', COUNT(*) FROM tbl_stock_transactions
    UNION ALL SELECT 'tbl_transactions (kept types only)', COUNT(*) FROM tbl_transactions
    UNION ALL SELECT 'tbl_itembranch_stock with stock <> 0', COUNT(*) FROM tbl_itembranch_stock WHERE itbs_stock <> 0;
END$$

DELIMITER ;

-- Step 3: replace the name with your database, then run this line (reset stock, recompute balances, keep batch numbering):
-- CALL `sp_tmp_clear_transactions`('your_database_name', 1, 1, 0);

-- Step 4: after the call
-- DROP PROCEDURE IF EXISTS `sp_tmp_clear_transactions`;
