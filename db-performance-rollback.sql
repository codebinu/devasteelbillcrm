-- =====================================================================================================================
-- Rollback for db-performance-optimization.sql and db-performance-cleanup-DESTRUCTIVE.sql (MariaDB 12 / InnoDB)
-- Every statement is idempotent (IF [NOT] EXISTS) and online (ALGORITHM=INPLACE, LOCK=NONE). No data is touched.
-- =====================================================================================================================
SET SESSION lock_wait_timeout = 10;
SET SESSION sql_mode = 'NO_ENGINE_SUBSTITUTION';   -- session-only; legacy zero-date defaults make ALTER fail under a strict mode the cleanup: re-create the dropped duplicates of the primary key (same names and columns as before) ------------
-- RUN SECTION 1 ONLY IF db-performance-cleanup-DESTRUCTIVE.sql WAS EXECUTED (its result set lists the DROPPED indexes; re-create only those).
-- Section 2 alone undoes db-performance-optimization.sql.
CREATE INDEX IF NOT EXISTS branch_id   ON tbl_branch             (branch_id)   ALGORITHM=INPLACE LOCK=NONE;
CREATE INDEX IF NOT EXISTS cust_id     ON tbl_customer           (cust_id)     ALGORITHM=INPLACE LOCK=NONE;
CREATE INDEX IF NOT EXISTS cust_cat_id ON tbl_customer_category  (cust_cat_id) ALGORITHM=INPLACE LOCK=NONE;
CREATE INDEX IF NOT EXISTS itbs_id     ON tbl_itembranch_stock   (itbs_id)     ALGORITHM=INPLACE LOCK=NONE;
CREATE INDEX IF NOT EXISTS pi_id       ON tbl_purchase_items     (pi_id)       ALGORITHM=INPLACE LOCK=NONE;
CREATE INDEX IF NOT EXISTS si_id       ON tbl_sales_items        (si_id)       ALGORITHM=INPLACE LOCK=NONE;
CREATE INDEX IF NOT EXISTS sio_id      ON tbl_sales_items_order  (sio_id)      ALGORITHM=INPLACE LOCK=NONE;
CREATE INDEX IF NOT EXISTS sm_id       ON tbl_sales_master       (sm_id)       ALGORITHM=INPLACE LOCK=NONE;
CREATE INDEX IF NOT EXISTS smo_id      ON tbl_sales_master_order (smo_id)      ALGORITHM=INPLACE LOCK=NONE;
-- Repo-script indexes dropped by cleanup section 2 (only needed where they existed before):
-- CREATE INDEX IF NOT EXISTS idx_stock_transactions_itbs_date ON tbl_stock_transactions      (itbs_id, date) ALGORITHM=INPLACE LOCK=NONE;
-- CREATE INDEX IF NOT EXISTS idx_batchstock_reserve_sio_id    ON tbl_item_batchstock_reserve (sio_id)        ALGORITHM=INPLACE LOCK=NONE;
-- CREATE INDEX IF NOT EXISTS idx_batchstock_reserve_itbh      ON tbl_item_batchstock_reserve (itbh_id)       ALGORITHM=INPLACE LOCK=NONE;

-- ---- 2. Undo the optimization: drop every index this project added (names are unique to this project, prefix ix_) --------
-- Tier 1
ALTER TABLE tbl_stock_transactions             DROP INDEX IF EXISTS ix_stx_itbs_date_cov, ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_stock_transactions             DROP INDEX IF EXISTS ix_stx_action_ref,    ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_transactions                   DROP INDEX IF EXISTS ix_trn_partner_cov,   ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_transactions                   DROP INDEX IF EXISTS ix_trn_action_ref,    ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_item_batchstock_reserve        DROP INDEX IF EXISTS ix_res_sio_itbh,      ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_item_batchstock_reserve        DROP INDEX IF EXISTS ix_res_itbh_branch,   ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_item_batch                     DROP INDEX IF EXISTS ix_batch_itbs,        ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_item_pro_items                 DROP INDEX IF EXISTS ix_proi_itpm,         ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_stock_transfer_items           DROP INDEX IF EXISTS ix_sti_st,            ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_stock_transfer_intra_out_items DROP INDEX IF EXISTS ix_stioi_stio,        ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_stock_transfer_intra_in_items  DROP INDEX IF EXISTS ix_stiii_stii,        ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_stock_transfer_intra_in_header DROP INDEX IF EXISTS ix_stii_stio,         ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_salesreturn_items              DROP INDEX IF EXISTS ix_sri_srm,           ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_item_master                    DROP INDEX IF EXISTS ix_itm_code,          ALGORITHM=INPLACE, LOCK=NONE;
-- Tier 2
ALTER TABLE tbl_stock_transactions             DROP INDEX IF EXISTS ix_stx_itbh_type,     ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_transactions                   DROP INDEX IF EXISTS ix_trn_branch_date,   ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_sales_master                   DROP INDEX IF EXISTS ix_sm_branch_status,  ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_sales_master_order             DROP INDEX IF EXISTS ix_smo_branch_status, ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_sales_master                   DROP INDEX IF EXISTS ix_sm_sessionid,      ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_purchase_master                DROP INDEX IF EXISTS ix_pm_branch_date,    ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_purchase_master                DROP INDEX IF EXISTS ix_pm_vn,             ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_purchase_master                DROP INDEX IF EXISTS ix_pm_sm,             ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_purchase_items                 DROP INDEX IF EXISTS ix_pi_itbh,           ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_sales_items                    DROP INDEX IF EXISTS ix_si_itbh,           ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_sales_items_order              DROP INDEX IF EXISTS ix_sio_itm,           ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_item_pro_items                 DROP INDEX IF EXISTS ix_proi_itbh,         ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_item_batch                     DROP INDEX IF EXISTS ix_batch_itm_branch,  ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_item_batch                     DROP INDEX IF EXISTS ix_batch_custbatch,   ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_itembranch_stock               DROP INDEX IF EXISTS ix_ibs_itm_branch,    ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_stock_transfer_items           DROP INDEX IF EXISTS ix_sti_smo,           ALGORITHM=INPLACE, LOCK=NONE;
ALTER TABLE tbl_stock_transfer_header          DROP INDEX IF EXISTS ix_sth_sm,            ALGORITHM=INPLACE, LOCK=NONE;
