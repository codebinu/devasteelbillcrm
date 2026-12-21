-- =====================================================================================================================
-- InvoiceMe / Deva Steel CRM - database performance optimization (MariaDB 12 / InnoDB)
--
-- NOTE: the application database is MariaDB (MySql.Data), NOT SQL Server. This script is therefore MariaDB SQL.
-- Companion documents: DB_PERFORMANCE_AUDIT.md (evidence + risk), db-performance-cleanup-DESTRUCTIVE.sql, db-performance-rollback.sql.
--
-- WHAT THIS SCRIPT DOES: only adds secondary indexes (and optionally refreshes statistics). It never drops anything, never changes
-- a table definition, a column, a primary key, a unique key or any data, and it does not touch stored procedures or application code.
--
-- SAFETY PROPERTIES
--   * Idempotent: an index is created only if no index with that name exists AND no existing index already starts with the same
--     column list (so re-running, or running after the repo's older *-indexes.sql scripts, never creates duplicates).
--   * Online: every CREATE INDEX uses ALGORITHM=INPLACE, LOCK=NONE. If InnoDB cannot do it online the statement FAILS instead of
--     silently blocking writers (the failure is logged and the script continues).
--   * Fail-fast on metadata locks: lock_wait_timeout is lowered so the DDL never queues behind (and then blocks) a long transaction.
--   * It has NOT been run against the demo or production database. Do not run it on production without explicit approval.
--
-- HOW TO RUN: execute the whole file in one session (HeidiSQL "Run" or mysql client) during a low-traffic window. The last result set
-- lists CREATED / SKIPPED / FAILED for every index.
--   @perf_max_tier = 1  -> Tier 1: indexes justified directly by code paths that scan a table today (recommended first wave).
--   @perf_max_tier = 2  -> also Tier 2: likely-beneficial indexes whose benefit depends on production volume/filters. Apply after
--                          confirming with the slow log / EXPLAIN on production (see DB_PERFORMANCE_AUDIT.md, section 5).
-- =====================================================================================================================

SET @perf_max_tier = 1;
SET SESSION lock_wait_timeout = 10;
SET SESSION innodb_lock_wait_timeout = 10;
-- Session-only. Some tables carry legacy zero-date defaults (e.g. tbl_item_batchstock_reserve.itbrs_date); under a strict sql_mode MariaDB
-- rejects ANY ALTER of such a table ("Out of range value"). The production server already runs non-strict; this makes the script independent of the client.
SET SESSION sql_mode = 'NO_ENGINE_SUBSTITUTION';

DROP TEMPORARY TABLE IF EXISTS tmp_perf_log;
CREATE TEMPORARY TABLE tmp_perf_log (
    tier TINYINT, table_name VARCHAR(64), index_name VARCHAR(64), result VARCHAR(10), detail VARCHAR(255)
);

DROP PROCEDURE IF EXISTS sp_tmp_perf_add_index;

DELIMITER $$
CREATE PROCEDURE sp_tmp_perf_add_index(
    IN p_tier  INT,
    IN p_table VARCHAR(64),
    IN p_index VARCHAR(64),
    IN p_cols  VARCHAR(255),   -- comma separated, no spaces, in index order
    IN p_why   VARCHAR(200))
BEGIN
    DECLARE v_match VARCHAR(64) DEFAULT NULL;
    DECLARE v_err   TEXT DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT;
        INSERT INTO tmp_perf_log VALUES (p_tier, p_table, p_index, 'FAILED', LEFT(v_err, 255));
    END;

    IF p_tier > @perf_max_tier THEN
        INSERT INTO tmp_perf_log VALUES (p_tier, p_table, p_index, 'SKIPPED', 'tier not enabled');
    ELSEIF NOT EXISTS (SELECT 1 FROM information_schema.tables
                       WHERE table_schema = DATABASE() AND table_name = p_table AND table_type = 'BASE TABLE') THEN
        INSERT INTO tmp_perf_log VALUES (p_tier, p_table, p_index, 'SKIPPED', 'table not found');
    ELSE
        -- an existing index with the same name, or one whose leading columns already equal the requested list, makes this index redundant
        SELECT MIN(s.index_name) INTO v_match
        FROM (SELECT index_name, GROUP_CONCAT(column_name ORDER BY seq_in_index SEPARATOR ',') AS cols
              FROM information_schema.statistics
              WHERE table_schema = DATABASE() AND table_name = p_table
              GROUP BY index_name) s
        WHERE s.index_name = p_index
           OR LEFT(CONCAT(s.cols, ','), CHAR_LENGTH(p_cols) + 1) = CONCAT(p_cols, ',');

        IF v_match IS NOT NULL THEN
            INSERT INTO tmp_perf_log VALUES (p_tier, p_table, p_index, 'SKIPPED', CONCAT('same name or equivalent/covering index exists: ', v_match));
        ELSE
            SET @perf_sql = CONCAT('CREATE INDEX `', p_index, '` ON `', p_table, '` (`', REPLACE(p_cols, ',', '`,`'),
                                   '`) ALGORITHM=INPLACE LOCK=NONE');
            PREPARE perf_stmt FROM @perf_sql;
            EXECUTE perf_stmt;
            DEALLOCATE PREPARE perf_stmt;
            INSERT INTO tmp_perf_log VALUES (p_tier, p_table, p_index, 'CREATED', p_why);
        END IF;
    END IF;
END$$
DELIMITER ;

-- =====================================================================================================================
-- TIER 1 - each index below removes a table scan (or a scan-under-lock) that a current code path performs.
-- =====================================================================================================================

-- ---- tbl_stock_transactions (stock ledger; append-mostly, so extra indexes are cheap) --------------------------------
-- Every stock-moving procedure (purchase 1.x, production 1.x, stock transfer 1.x, intra in/out) and the return/edit screens
-- (PurchaseReturnEdit, SalesReturnEdit, IntraStockTransferEdit) recompute the closing balance with
--   SELECT SUM(cr_qty-dr_qty) FROM tbl_stock_transactions WHERE itbs_id = ?
-- while the stock row is being updated. With only the primary key this is a full ledger scan inside the transaction (cost and lock
-- time grow with the whole ledger). This index makes it an index-only range scan; (date) in the middle also serves the date-ordered
-- Stock View history (StockView.cs) and BatchTrace ordering.
CALL sp_tmp_perf_add_index(1, 'tbl_stock_transactions', 'ix_stx_itbs_date_cov', 'itbs_id,date,cr_qty,dr_qty',
     'closing-stock SUM by itbs_id becomes index-only');

-- Document lookups: WHERE action_type=? AND action_ref_id=? [AND branch_id=?] [AND itbh_id>0] (purchase edit, production
-- "moved" check, return posting, transfer ledger, invoice batch stock, SalesOrderProduction). itbh_id is third so GROUP BY itbs_id,itbh_id
-- and the batch filter are served from the index.
CALL sp_tmp_perf_add_index(1, 'tbl_stock_transactions', 'ix_stx_action_ref', 'action_type,action_ref_id,itbh_id',
     'ledger rows of one document');

-- ---- tbl_transactions (customer / vendor / cash ledger) ------------------------------------------------------------------
-- Outstanding balance recomputed on every sale, purchase and return and for each mobile-app payment/receipt:
--   SELECT SUM(dr)-SUM(cr) FROM tbl_transactions WHERE partner_id=? AND partner_type=? [AND branch_id=?]
-- (sp_save_sales_entry1.x, sp_save_purchase_entry1.x, sp_save_sales_return_entry1.x, app_Retailer/Salesman/Warehouse). The only
-- existing secondary key leads with session_id, so this scanned the whole ledger. dr/cr are included so the SUM is index-only.
CALL sp_tmp_perf_add_index(1, 'tbl_transactions', 'ix_trn_partner_cov', 'partner_type,partner_id,branch_id,dr,cr',
     'party outstanding SUM becomes index-only');

-- Document lookups: WHERE action_type=? AND action_ref_id=? (purchase edit/delete, UPDATE last_updated_date, invoice joins in
-- CustomerDue / collection_report / SalesOverview).
CALL sp_tmp_perf_add_index(1, 'tbl_transactions', 'ix_trn_action_ref', 'action_type,action_ref_id',
     'ledger rows of one document');

-- ---- tbl_item_batchstock_reserve (stock reservations; rows are updated/deleted as they are consumed) -----------------------
-- Only the PK exists. Reads/locks by order line and batch: sp_save_sales_entry1.x (WHERE sio_id=? AND itbh_id=? ... LIMIT 1),
-- SalesOrderStock (sio_id + itbh_id), SalesOrderEdit/StatusStore (DELETE ... WHERE sio_id=?), ProductionPageService (sio_id + itbrs_by).
CALL sp_tmp_perf_add_index(1, 'tbl_item_batchstock_reserve', 'ix_res_sio_itbh', 'sio_id,itbh_id',
     'reservation of an order line / batch');
-- Reserved quantity of a batch: SUM(itbsr_qty) WHERE itbh_id=? [branch]. SalesOrderProduction.cs also runs
-- "SELECT sio_id ... WHERE itbh_id=? FOR UPDATE"; without an index that statement locks every row it scans, so concurrent
-- reservations/production on unrelated batches block each other.
CALL sp_tmp_perf_add_index(1, 'tbl_item_batchstock_reserve', 'ix_res_itbh_branch', 'itbh_id,branch_id',
     'reserved qty per batch; narrows FOR UPDATE locking');

-- ---- tbl_item_batch --------------------------------------------------------------------------------------------------
-- Stock -> batch joins (b.itbs_id = tis.itbs_id) in SalesOrderStock, sp_save_stock_transfer_entry1.x, sp_save_sales_entry1.x,
-- intra transfer: the batch table is only keyed by itbh_id today.
CALL sp_tmp_perf_add_index(1, 'tbl_item_batch', 'ix_batch_itbs', 'itbs_id', 'batches of a stock row');

-- ---- production ------------------------------------------------------------------------------------------------------
-- Detail rows are always loaded by document (itpm_id): SalesOrderOverview, ProductionPageService, sp_save_production_entry1.x.
CALL sp_tmp_perf_add_index(1, 'tbl_item_pro_items', 'ix_proi_itpm', 'itpm_id', 'production document lines');

-- ---- stock transfers: header -> detail lookup columns that have no index -----------------------------------------------
CALL sp_tmp_perf_add_index(1, 'tbl_stock_transfer_items',            'ix_sti_st',    'st_id',   'interstock transfer lines by header');
CALL sp_tmp_perf_add_index(1, 'tbl_stock_transfer_intra_out_items',  'ix_stioi_stio','stio_id', 'intra-out lines by header');
CALL sp_tmp_perf_add_index(1, 'tbl_stock_transfer_intra_in_items',   'ix_stiii_stii','stii_id', 'intra-in lines by header');
-- intra-in must be matched against ALL out lines of its out document
CALL sp_tmp_perf_add_index(1, 'tbl_stock_transfer_intra_in_header',  'ix_stii_stio', 'stio_id', 'intra-in headers by intra-out document');

-- ---- sales return lines by header (empty today, but a header->detail key like every other return table) ----------------
CALL sp_tmp_perf_add_index(1, 'tbl_salesreturn_items', 'ix_sri_srm', 'srm_id', 'sales return lines by header');

-- ---- item master lookups by code (barcode / code search, duplicate-code check on save; ~96 call sites) -----------------
-- tbl_item_master only has its PK. A plain (non-unique) index: the application, not the database, enforces uniqueness and
-- existing data has not been verified to be duplicate-free, so no unique constraint is introduced here.
CALL sp_tmp_perf_add_index(1, 'tbl_item_master', 'ix_itm_code', 'itm_code', 'item lookup by code');

-- =====================================================================================================================
-- TIER 2 - benefit depends on production volume / filters. Enable with  SET @perf_max_tier = 2;  after verifying on production.
-- =====================================================================================================================

-- ledger by batch (Track Batch / BatchTrace: WHERE itbh_id=? [AND action_type=?] ORDER BY date,id)
CALL sp_tmp_perf_add_index(2, 'tbl_stock_transactions', 'ix_stx_itbh_type', 'itbh_id,action_type', 'batch history');
-- day/branch collection and cash reports (after the date(col) predicates are rewritten as ranges - see audit section F)
CALL sp_tmp_perf_add_index(2, 'tbl_transactions', 'ix_trn_branch_date', 'branch_id,date', 'branch daily ledger/collection reports');

-- document lists are filtered by branch + status and paged by id DESC (no branch index exists on any header table).
-- The implicit primary-key suffix of a secondary index lets "ORDER BY sm_id DESC LIMIT n" avoid a filesort.
CALL sp_tmp_perf_add_index(2, 'tbl_sales_master',       'ix_sm_branch_status',  'branch_id,sm_delivery_status',   'invoice lists by branch/status');
CALL sp_tmp_perf_add_index(2, 'tbl_sales_master_order', 'ix_smo_branch_status', 'branch_id,smo_delivery_status',  'order lists by branch/status');
-- idempotency check for mobile/API saves: WHERE sm_sales_sessionid = ?
CALL sp_tmp_perf_add_index(2, 'tbl_sales_master', 'ix_sm_sessionid', 'sm_sales_sessionid', 'duplicate-submit check');

CALL sp_tmp_perf_add_index(2, 'tbl_purchase_master', 'ix_pm_branch_date', 'branch_id,pm_date', 'purchase lists/reports by branch and date');
CALL sp_tmp_perf_add_index(2, 'tbl_purchase_master', 'ix_pm_vn',          'vn_id',             'vendor purchase history');
CALL sp_tmp_perf_add_index(2, 'tbl_purchase_master', 'ix_pm_sm',          'sm_id',             'purchase created from an interstock invoice');

CALL sp_tmp_perf_add_index(2, 'tbl_purchase_items',     'ix_pi_itbh',  'itbh_id', 'purchase lines of a batch (returns, BatchTrace)');
CALL sp_tmp_perf_add_index(2, 'tbl_sales_items',        'ix_si_itbh',  'itbh_id', 'invoice lines of a batch (returns, BatchTrace)');
CALL sp_tmp_perf_add_index(2, 'tbl_sales_items_order',  'ix_sio_itm',  'itm_id',  'order lines by item');
CALL sp_tmp_perf_add_index(2, 'tbl_item_pro_items',     'ix_proi_itbh','itbh_id', 'production lines of a batch');
CALL sp_tmp_perf_add_index(2, 'tbl_item_batch',         'ix_batch_itm_branch', 'itm_id,branch_id', 'batches by item and warehouse');
CALL sp_tmp_perf_add_index(2, 'tbl_item_batch',         'ix_batch_custbatch',  'itbh_custbatchid', 'production batch lookup by custom batch id');
CALL sp_tmp_perf_add_index(2, 'tbl_itembranch_stock',   'ix_ibs_itm_branch',   'itm_id,branch_id', 'item totals across warehouses (item-only access)');
CALL sp_tmp_perf_add_index(2, 'tbl_stock_transfer_items','ix_sti_smo', 'smo_id', 'transfers of a sales order');
CALL sp_tmp_perf_add_index(2, 'tbl_stock_transfer_header','ix_sth_sm',  'sm_id',  'transfer document -> invoice');

-- =====================================================================================================================
-- OPTIONAL STATISTICS REFRESH. InnoDB persistent statistics (innodb_stats_persistent=ON, auto_recalc=ON) are recomputed
-- automatically for a new index, so this is normally NOT needed. Enable only if EXPLAIN row estimates look stale after bulk loads.
-- ANALYZE TABLE takes a brief metadata lock: run off-peak.
-- =====================================================================================================================
SET @perf_run_analyze = 0;
DROP PROCEDURE IF EXISTS sp_tmp_perf_analyze;
DELIMITER $$
CREATE PROCEDURE sp_tmp_perf_analyze()
BEGIN
    IF @perf_run_analyze = 1 THEN
        ANALYZE TABLE tbl_stock_transactions, tbl_transactions, tbl_item_batchstock_reserve, tbl_item_batch, tbl_item_batchbranch,
                      tbl_itembranch_stock, tbl_sales_master, tbl_sales_items, tbl_sales_master_order, tbl_sales_items_order,
                      tbl_purchase_master, tbl_purchase_items, tbl_item_pro_items, tbl_item_master;
    END IF;
END$$
DELIMITER ;
CALL sp_tmp_perf_analyze();

-- ---- result ---------------------------------------------------------------------------------------------------------
SELECT * FROM tmp_perf_log ORDER BY tier, table_name, index_name;

DROP PROCEDURE IF EXISTS sp_tmp_perf_analyze;
DROP PROCEDURE IF EXISTS sp_tmp_perf_add_index;
DROP TEMPORARY TABLE IF EXISTS tmp_perf_log;
