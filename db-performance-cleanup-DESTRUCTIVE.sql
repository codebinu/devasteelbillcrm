-- =====================================================================================================================
-- InvoiceMe / Deva Steel CRM - DESTRUCTIVE index cleanup (MariaDB 12 / InnoDB).  Run ONLY after db-performance-optimization.sql,
-- only with explicit approval, and only after a backup (see DB_PERFORMANCE_AUDIT.md, section E).
--
-- Each DROP is guarded: an index is dropped only when it is NON-UNIQUE, is not the primary key, and another index of the same table
-- already starts with exactly the same ordered column list (so every query it could serve is still served). Unique constraints,
-- primary keys and indexes that are the only access path for a column are never touched. The database declares no foreign keys, so
-- no constraint depends on these indexes; the code base and stored procedures contain no USE/FORCE/IGNORE INDEX hints.
-- Every dropped index is re-creatable with db-performance-rollback.sql (section 2). Drops are ALGORITHM=INPLACE, LOCK=NONE.
-- =====================================================================================================================

SET SESSION lock_wait_timeout = 10;
SET SESSION sql_mode = 'NO_ENGINE_SUBSTITUTION';   -- session-only; legacy zero-date defaults make ALTER fail under a strict mode
CREATE TEMPORARY TABLE tmp_perf_log (table_name VARCHAR(64), index_name VARCHAR(64), result VARCHAR(10), detail VARCHAR(255));
DROP PROCEDURE IF EXISTS sp_tmp_perf_drop_redundant;

DELIMITER $$
CREATE PROCEDURE sp_tmp_perf_drop_redundant(IN p_table VARCHAR(64), IN p_index VARCHAR(64), IN p_covered_by VARCHAR(64))
BEGIN
    DECLARE v_cols    TEXT DEFAULT NULL;
    DECLARE v_by_cols TEXT DEFAULT NULL;
    DECLARE v_unique  INT  DEFAULT NULL;
    DECLARE v_err     TEXT DEFAULT NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_err = MESSAGE_TEXT;
        INSERT INTO tmp_perf_log VALUES (p_table, p_index, 'FAILED', LEFT(v_err, 255));
    END;

    SELECT GROUP_CONCAT(column_name ORDER BY seq_in_index SEPARATOR ','), MIN(non_unique = 0)
      INTO v_cols, v_unique
      FROM information_schema.statistics
     WHERE table_schema = DATABASE() AND table_name = p_table AND index_name = p_index;
    SELECT GROUP_CONCAT(column_name ORDER BY seq_in_index SEPARATOR ',')
      INTO v_by_cols
      FROM information_schema.statistics
     WHERE table_schema = DATABASE() AND table_name = p_table AND index_name = p_covered_by;

    IF p_index = 'PRIMARY' THEN
        INSERT INTO tmp_perf_log VALUES (p_table, p_index, 'REFUSED', 'primary key is never dropped');
    ELSEIF v_cols IS NULL THEN
        INSERT INTO tmp_perf_log VALUES (p_table, p_index, 'SKIPPED', 'index not found (already dropped)');
    ELSEIF v_unique = 1 THEN
        INSERT INTO tmp_perf_log VALUES (p_table, p_index, 'REFUSED', 'unique index - enforces a constraint');
    ELSEIF v_by_cols IS NULL THEN
        INSERT INTO tmp_perf_log VALUES (p_table, p_index, 'REFUSED', CONCAT('covering index ', p_covered_by, ' not found'));
    ELSEIF LEFT(CONCAT(v_by_cols, ','), CHAR_LENGTH(v_cols) + 1) <> CONCAT(v_cols, ',') THEN
        INSERT INTO tmp_perf_log VALUES (p_table, p_index, 'REFUSED', CONCAT('(', v_cols, ') is not a prefix of ', p_covered_by, ' (', v_by_cols, ')'));
    ELSE
        SET @perf_sql = CONCAT('ALTER TABLE `', p_table, '` DROP INDEX `', p_index, '`, ALGORITHM=INPLACE, LOCK=NONE');
        PREPARE perf_stmt FROM @perf_sql;
        EXECUTE perf_stmt;
        DEALLOCATE PREPARE perf_stmt;
        INSERT INTO tmp_perf_log VALUES (p_table, p_index, 'DROPPED', CONCAT('redundant: covered by ', p_covered_by));
    END IF;
END$$
DELIMITER ;

-- ---- 1. Exact duplicates of the primary key (same single column as PRIMARY; confirmed on the live schema) ---------------
-- An InnoDB primary key already is the clustered lookup on that column; the extra secondary index only costs space and write time.
CALL sp_tmp_perf_drop_redundant('tbl_branch',               'branch_id',    'PRIMARY');
CALL sp_tmp_perf_drop_redundant('tbl_customer',             'cust_id',      'PRIMARY');
CALL sp_tmp_perf_drop_redundant('tbl_customer_category',    'cust_cat_id',  'PRIMARY');
CALL sp_tmp_perf_drop_redundant('tbl_itembranch_stock',     'itbs_id',      'PRIMARY');
CALL sp_tmp_perf_drop_redundant('tbl_purchase_items',       'pi_id',        'PRIMARY');
CALL sp_tmp_perf_drop_redundant('tbl_sales_items',          'si_id',        'PRIMARY');
CALL sp_tmp_perf_drop_redundant('tbl_sales_items_order',    'sio_id',       'PRIMARY');
CALL sp_tmp_perf_drop_redundant('tbl_sales_master',         'sm_id',        'PRIMARY');
CALL sp_tmp_perf_drop_redundant('tbl_sales_master_order',   'smo_id',       'PRIMARY');

-- ---- 2. Indexes created by the repository's older optional scripts that the new composite indexes now supersede ----------
-- (They exist only where those scripts were applied, e.g. production; the procedure skips them when absent.)
CALL sp_tmp_perf_drop_redundant('tbl_stock_transactions',        'idx_stock_transactions_itbs_date', 'ix_stx_itbs_date_cov');
CALL sp_tmp_perf_drop_redundant('tbl_item_batchstock_reserve',   'idx_batchstock_reserve_sio_id',    'ix_res_sio_itbh');
CALL sp_tmp_perf_drop_redundant('tbl_item_batchstock_reserve',   'idx_batchstock_reserve_itbh',      'ix_res_itbh_branch');

SELECT * FROM tmp_perf_log ORDER BY table_name, index_name;

DROP PROCEDURE IF EXISTS sp_tmp_perf_drop_redundant;
DROP TEMPORARY TABLE IF EXISTS tmp_perf_log;

-- =====================================================================================================================
-- 3. NOT EXECUTED - candidates that must NOT be dropped on this evidence alone.
--    The task forbids removing indexes on low usage statistics only, and performance_schema / INDEX_STATISTICS are not readable with
--    the application account. Evaluate on production with db-performance-audit-readonly.sql (sections 6-7) over a full business cycle
--    (month-end, stock-take) and confirm no stored procedure/report uses them, then drop one at a time with the template below.
--      tbl_sales_master        : sm_netamount, sm_refno, sm_userid, sm_date   (measure/low-selectivity single-column indexes)
--      tbl_sales_master_order  : smo_netamount, smo_refno, smo_userid, smo_date
--      tbl_itembranch_stock    : wdbi_branch_id_itm_id_itbs_stock_8fe07151f715  (itbs_stock is rewritten on every stock movement, so
--                                every movement also rewrites this index; replace by (branch_id,itm_id) only if item search with
--                                "itbs_stock>0" is proven not to need the covering column)
--      tbl_item_master_bom1 / tbl_item_master_bom_old / deva_items_updated : unreferenced copies (no code/SP references) - archive, do not drop here.
--    Template (do not run blindly):
--      ALTER TABLE tbl_sales_master DROP INDEX sm_netamount, ALGORITHM=INPLACE, LOCK=NONE;
-- =====================================================================================================================
