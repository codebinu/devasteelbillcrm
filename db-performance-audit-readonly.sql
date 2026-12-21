-- =====================================================================================================================
-- InvoiceMe / Deva Steel CRM - READ-ONLY audit pack (MariaDB 12). Run on the PRODUCTION database before and after the change.
-- Every statement is a SELECT/SHOW. Nothing is modified. Needs only SELECT on information_schema; sections 6-8 need extra
-- privileges (PROCESS / performance_schema / mysql.* read) that the application account does not have - run them as an admin.
-- The audit that produced DB_PERFORMANCE_AUDIT.md ran on the demo database (u611891957_devademo, ~30 MB), where volume-dependent
-- findings cannot be measured; these queries close that gap.
-- =====================================================================================================================

-- 1. Largest tables (rows are estimates), free space (fragmentation proxy) --------------------------------------------------
SELECT table_name, engine, table_rows,
       ROUND(data_length/1048576,1) AS data_mb, ROUND(index_length/1048576,1) AS index_mb,
       ROUND(data_free/1048576,1) AS free_mb, ROUND(100*data_free/NULLIF(data_length+index_length,0),1) AS free_pct
FROM information_schema.tables WHERE table_schema = DATABASE() AND table_type='BASE TABLE'
ORDER BY data_length + index_length DESC;

-- 2. Tables without a primary key ------------------------------------------------------------------------------------------
SELECT t.table_name FROM information_schema.tables t
LEFT JOIN information_schema.table_constraints c ON c.table_schema=t.table_schema AND c.table_name=t.table_name AND c.constraint_type='PRIMARY KEY'
WHERE t.table_schema = DATABASE() AND t.table_type='BASE TABLE' AND c.constraint_name IS NULL;

-- 3. Duplicate / prefix-redundant indexes (an index whose column list is a leading part of another index) ---------------------
WITH idx AS (
  SELECT table_name, index_name, MIN(non_unique) AS non_unique,
         GROUP_CONCAT(column_name ORDER BY seq_in_index SEPARATOR ',') AS cols
  FROM information_schema.statistics WHERE table_schema = DATABASE() GROUP BY table_name, index_name)
SELECT a.table_name, a.index_name AS redundant_index, a.cols AS redundant_cols, b.index_name AS covered_by, b.cols AS covering_cols
FROM idx a JOIN idx b ON a.table_name=b.table_name AND a.index_name<>b.index_name
WHERE a.non_unique=1 AND LEFT(CONCAT(b.cols,','), CHAR_LENGTH(a.cols)+1)=CONCAT(a.cols,',')
  AND (b.cols<>a.cols OR a.index_name > b.index_name)
ORDER BY a.table_name, a.index_name;

-- 4. Low-cardinality / suspicious index columns and stale index statistics (cardinality as seen by the optimizer) ---------------
SELECT s.table_name, s.index_name, s.column_name, s.seq_in_index, s.cardinality, t.table_rows
FROM information_schema.statistics s JOIN information_schema.tables t ON t.table_schema=s.table_schema AND t.table_name=s.table_name
WHERE s.table_schema = DATABASE() AND s.seq_in_index = 1 AND t.table_rows > 10000 AND s.cardinality IS NOT NULL
ORDER BY s.cardinality / GREATEST(t.table_rows,1) ASC LIMIT 50;

-- 5. Row counts of the hot ledgers (exact) - drives whether Tier 2 indexes are worth it --------------------------------------
SELECT 'tbl_stock_transactions' t, COUNT(*) n FROM tbl_stock_transactions UNION ALL
SELECT 'tbl_transactions', COUNT(*) FROM tbl_transactions UNION ALL
SELECT 'tbl_item_batch', COUNT(*) FROM tbl_item_batch UNION ALL
SELECT 'tbl_item_batchbranch', COUNT(*) FROM tbl_item_batchbranch UNION ALL
SELECT 'tbl_item_batchstock_reserve', COUNT(*) FROM tbl_item_batchstock_reserve UNION ALL
SELECT 'tbl_sales_master', COUNT(*) FROM tbl_sales_master UNION ALL
SELECT 'tbl_sales_items', COUNT(*) FROM tbl_sales_items UNION ALL
SELECT 'tbl_purchase_items', COUNT(*) FROM tbl_purchase_items;

-- 6. Index usage since server start (needs performance_schema access). NEVER drop on this alone: also check a month-end cycle. --
SELECT object_name AS table_name, index_name, count_read, count_write, count_insert, count_update, count_delete
FROM performance_schema.table_io_waits_summary_by_index_usage
WHERE object_schema = DATABASE() AND index_name IS NOT NULL AND index_name <> 'PRIMARY'
ORDER BY count_read ASC, count_write DESC LIMIT 60;
-- if userstat=ON:  SELECT * FROM information_schema.INDEX_STATISTICS WHERE table_schema = DATABASE() ORDER BY rows_read;

-- 7. Heaviest statements (the Query Store equivalent). Capture before and after the change. --------------------------------------
SELECT LEFT(digest_text,200) AS q, count_star, ROUND(sum_timer_wait/1e12,2) AS total_s, ROUND(avg_timer_wait/1e12,4) AS avg_s,
       sum_rows_examined, sum_rows_sent, sum_no_index_used, sum_created_tmp_disk_tables, sum_lock_time/1e12 AS lock_s
FROM performance_schema.events_statements_summary_by_digest
WHERE schema_name = DATABASE() ORDER BY sum_rows_examined DESC LIMIT 40;
-- Also: SET GLOBAL slow_query_log=1, long_query_time=1, log_queries_not_using_indexes=1 temporarily (admin only) and review with pt-query-digest.

-- 8. Locking and deadlocks --------------------------------------------------------------------------------------------------
SHOW GLOBAL STATUS LIKE 'Innodb_row_lock%';
SHOW GLOBAL STATUS LIKE 'Innodb_deadlocks';
SELECT * FROM information_schema.INNODB_TRX ORDER BY trx_started LIMIT 20;   -- long-running transactions
-- SHOW ENGINE INNODB STATUS\G  (LATEST DETECTED DEADLOCK);  consider SET GLOBAL innodb_print_all_deadlocks=ON while testing.

-- 9. Persistent statistics freshness ----------------------------------------------------------------------------------------------
SELECT table_name, index_name, last_update, stat_value AS distinct_prefix_values FROM mysql.innodb_index_stats
WHERE database_name = DATABASE() AND stat_name='n_diff_pfx01' ORDER BY last_update ASC LIMIT 40;

-- 10. Baseline plans: run EXPLAIN FORMAT=JSON (or ANALYZE FORMAT=JSON for actual rows/time) for the queries in
--     DB_PERFORMANCE_AUDIT.md section 5 and keep the output; compare after the change.
