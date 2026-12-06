-- Fixes sp_save_production_entry1.2 (the production procedure the app calls, ProductionService.cs):
--   1. tbl_item_batchbranch has the column ibhb_qty, not itb_qty (every itb_qty renamed; 6 places).
--   2. The finished batch's reservation row now sets branch_id (NOT NULL, no default) to the producing warehouse.
-- Everything else is the live definition. Prerequisite: sales-order-reservation-batchbranch.sql (unique key on itbh_id, branch_id, needed by ON DUPLICATE KEY UPDATE).

DELIMITER $$

CREATE OR REPLACE PROCEDURE `sp_save_production_entry1.2`(
    IN p_production_json JSON,
    OUT p_itpm_id INT,
    OUT p_result LONGTEXT
)
    MODIFIES SQL DATA
BEGIN
    DECLARE v_sqlstate CHAR(5);
    DECLARE v_errno INT;
    DECLARE v_message TEXT;
    DECLARE v_item_index INT DEFAULT 0;
    DECLARE v_item_count INT DEFAULT 0;
    DECLARE v_input_count INT DEFAULT 0;
    DECLARE v_output_count INT DEFAULT 0;
    DECLARE v_input_itbsr_id INT;
    DECLARE v_input_itbh_id INT;
    DECLARE v_input_qty DECIMAL(10, 6);
    DECLARE v_input_reserved_qty DECIMAL(10, 6);
    DECLARE v_input_sio_id INT;
    DECLARE v_input_batch_id INT;
    DECLARE v_input_batch_branch_id INT;
    DECLARE v_input_batch_cost DECIMAL(10, 6);
    DECLARE v_input_batch_branch_qty DECIMAL(10, 6);
    DECLARE v_input_batch_current_qty DECIMAL(10, 6);
    DECLARE v_input_itbs_id INT;
    DECLARE v_input_stock_closing DECIMAL(18, 6);
    DECLARE v_input_item_name VARCHAR(150);
    DECLARE v_input_serial INT DEFAULT 0;
    DECLARE v_first_itbsr_id INT;
    DECLARE v_smo_id INT;
    DECLARE v_found_smo_id INT;
    DECLARE v_sio_id INT;
    DECLARE v_invoice_no VARCHAR(50);
    DECLARE v_doc_no VARCHAR(50);
    DECLARE v_branch_id INT;
    DECLARE v_output_itbs_id INT;
    DECLARE v_output_itm_id INT;
    DECLARE v_output_tum_id INT;
    DECLARE v_output_length DECIMAL(10, 6);
    DECLARE v_output_width DECIMAL(10, 6);
    DECLARE v_output_qty DECIMAL(10, 6);
    DECLARE v_output_cost DECIMAL(10, 6);
    DECLARE v_input_cost_total DECIMAL(18, 6) DEFAULT 0.000000;
    DECLARE v_itpm_docdate DATETIME;
    DECLARE v_itpm_createdby INT;
    DECLARE v_itpm_createddate DATETIME;
    DECLARE v_master_doc_no VARCHAR(50);
    DECLARE v_itbm_prefix VARCHAR(30);
    DECLARE v_itbm_suffix VARCHAR(30);
    DECLARE v_itbm_serl INT;
    DECLARE v_batch_serial_no INT;
    DECLARE v_output_itbh_id INT;
    DECLARE v_output_itbsr_id INT;
    DECLARE v_output_stock_closing DECIMAL(18, 6);
    DECLARE v_output_item_name VARCHAR(150);
    DECLARE v_current_datetime DATETIME;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        GET DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE,
            v_errno = MYSQL_ERRNO,
            v_message = MESSAGE_TEXT;
        DROP TEMPORARY TABLE IF EXISTS tmp_sp_save_production_items;
        SET p_itpm_id = NULL;
        SET p_result = JSON_OBJECT(
            'success', FALSE,
            'error_code', COALESCE(v_errno, 50000),
            'sql_state', COALESCE(v_sqlstate, '45000'),
            'message', COALESCE(v_message, 'Production entry could not be saved'),
            'itpm_id', NULL
        );
    END;

    SET p_itpm_id = NULL;
    SET p_result = NULL;

    IF p_production_json IS NULL
       OR BINARY JSON_TYPE(p_production_json) <> BINARY 'OBJECT'
       OR BINARY JSON_TYPE(JSON_EXTRACT(p_production_json, '$.master')) <> BINARY 'OBJECT'
       OR BINARY JSON_TYPE(JSON_EXTRACT(p_production_json, '$.items')) <> BINARY 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30001,
                MESSAGE_TEXT = 'Production JSON must contain a master object and an items array';
    END IF;

    SET v_master_doc_no = JSON_VALUE(p_production_json, '$.master.itpm_doc_no');
    SET v_itpm_docdate = JSON_VALUE(p_production_json, '$.master.itpm_docdate');
    SET v_itpm_createdby = JSON_VALUE(p_production_json, '$.master.itpm_createdby');
    SET v_itpm_createddate = JSON_VALUE(p_production_json, '$.master.itpm_createddate');
    SET v_item_count = JSON_LENGTH(JSON_EXTRACT(p_production_json, '$.items'));

    IF v_itpm_docdate IS NULL
       OR v_itpm_createdby IS NULL
       OR v_itpm_createdby <= 0
       OR v_itpm_createddate IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30002,
                MESSAGE_TEXT = 'Production date, created-by user, and created date are required in master';
    END IF;

    IF v_item_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30003,
                MESSAGE_TEXT = 'Production must contain at least one input and one output item';
    END IF;

    DROP TEMPORARY TABLE IF EXISTS tmp_sp_save_production_items;
    CREATE TEMPORARY TABLE tmp_sp_save_production_items (
        item_index INT NOT NULL PRIMARY KEY,
        inputoutput INT,
        itbsr_id INT,
        itbh_id INT,
        itbs_id INT,
        itm_id INT,
        tum_id INT,
        quantity DECIMAL(10, 6),
        item_length DECIMAL(10, 6),
        item_width DECIMAL(10, 6)
    ) ENGINE=InnoDB;

    INSERT INTO tmp_sp_save_production_items (
        item_index,
        inputoutput,
        itbsr_id,
        itbh_id,
        itbs_id,
        itm_id,
        tum_id,
        quantity,
        item_length,
        item_width
    )
    SELECT
        item_data.item_index,
        item_data.inputoutput,
        item_data.itbsr_id,
        item_data.itbh_id,
        item_data.itbs_id,
        item_data.itm_id,
        item_data.tum_id,
        item_data.quantity,
        item_data.item_length,
        item_data.item_width
    FROM JSON_TABLE(
        p_production_json,
        '$.items[*]' COLUMNS (
            item_index FOR ORDINALITY,
            inputoutput INT PATH '$.itpi_inputoutput',
            itbsr_id INT PATH '$.itbsr_id',
            itbh_id INT PATH '$.itbh_id',
            itbs_id INT PATH '$.itbs_id',
            itm_id INT PATH '$.itm_id',
            tum_id INT PATH '$.tum_id',
            quantity DECIMAL(10, 6) PATH '$.itpi_quantity',
            item_length DECIMAL(10, 6) PATH '$.itbh_length',
            item_width DECIMAL(10, 6) PATH '$.itbh_width'
        )
    ) AS item_data;

    SELECT
        COALESCE(SUM(inputoutput = 1), 0),
        COALESCE(SUM(inputoutput = 2), 0)
    INTO v_input_count, v_output_count
    FROM tmp_sp_save_production_items;

    IF v_input_count = 0
       OR v_output_count <> 1
       OR v_input_count + v_output_count <> v_item_count THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30004,
                MESSAGE_TEXT = 'Production requires one or more input rows and exactly one output row';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM tmp_sp_save_production_items
        WHERE inputoutput NOT IN (1, 2)
           OR inputoutput IS NULL
           OR quantity IS NULL
           OR quantity <= 0
           OR (inputoutput = 1
               AND (itbsr_id IS NULL OR itbsr_id <= 0
                    OR itbh_id IS NULL OR itbh_id <= 0))
           OR (inputoutput = 2 AND (itbs_id IS NULL OR itm_id IS NULL))
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30005,
                MESSAGE_TEXT = 'Each input requires itbsr_id, itbh_id, and positive quantity; the output requires itbs_id, itm_id, and positive quantity';
    END IF;

    IF EXISTS (
        SELECT itbsr_id
        FROM tmp_sp_save_production_items
        WHERE inputoutput = 1
        GROUP BY itbsr_id
        HAVING COUNT(*) > 1
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30006,
                MESSAGE_TEXT = 'Each input reservation may appear only once';
    END IF;

    SELECT itbsr_id
    INTO v_first_itbsr_id
    FROM tmp_sp_save_production_items
    WHERE inputoutput = 1
    ORDER BY item_index
    LIMIT 1;

    SELECT oi.smo_id, oi.sio_id
    INTO v_smo_id, v_sio_id
    FROM tbl_item_batchstock_reserve AS rs
    INNER JOIN tbl_sales_items_order AS oi
        ON oi.sio_id = rs.sio_id
    WHERE rs.itbsr_id = v_first_itbsr_id;

    IF v_smo_id IS NULL OR v_sio_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30007,
                MESSAGE_TEXT = 'The first input reservation does not exist';
    END IF;

    START TRANSACTION;

    SELECT smo_id, smo_invoice_no, branch_id
    INTO v_found_smo_id, v_invoice_no, v_branch_id
    FROM tbl_sales_master_order
    WHERE smo_id = v_smo_id
    FOR UPDATE;

    IF v_found_smo_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30008,
                MESSAGE_TEXT = 'Sales order does not exist';
    END IF;

    IF v_branch_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30009,
                MESSAGE_TEXT = 'Sales order does not have a branch';
    END IF;

    SET v_doc_no = COALESCE(
        NULLIF(v_invoice_no, ''),
        CONCAT('SO-', v_smo_id));

    IF NULLIF(v_master_doc_no, '') IS NOT NULL
       AND BINARY v_master_doc_no <> BINARY v_doc_no THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30010,
                MESSAGE_TEXT = 'Production document number must match the associated sales order';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM tbl_item_pro_master
        WHERE itpm_doc_no = v_doc_no
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30016,
                MESSAGE_TEXT = 'A production entry already exists for this document number';
    END IF;

    SET v_output_itbs_id = NULL;
    SET v_output_itm_id = NULL;
    SET v_output_tum_id = NULL;
    SET v_output_length = NULL;
    SET v_output_width = NULL;
    SELECT
        oi.itbs_id,
        oi.itm_id,
        oi.tum_id,
        oi.sio_length,
        oi.sio_width
    INTO
        v_output_itbs_id,
        v_output_itm_id,
        v_output_tum_id,
        v_output_length,
        v_output_width
    FROM tbl_sales_items_order AS oi
    WHERE oi.sio_id = v_sio_id
      AND oi.smo_id = v_smo_id
    FOR UPDATE;

    IF v_output_itbs_id IS NULL OR v_output_itm_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30011,
                MESSAGE_TEXT = 'Sales order item must identify the finished item stock and item';
    END IF;

    SELECT itbs_id, itm_id, quantity
    INTO v_output_itbs_id, v_output_itm_id, v_output_qty
    FROM tmp_sp_save_production_items
    WHERE inputoutput = 2;

    IF NOT EXISTS (
        SELECT 1
        FROM tbl_sales_items_order AS oi
        WHERE oi.sio_id = v_sio_id
          AND oi.smo_id = v_smo_id
          AND oi.itbs_id = v_output_itbs_id
          AND oi.itm_id = v_output_itm_id
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30012,
                MESSAGE_TEXT = 'Output item must match the finished item on the reserved sales order';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM tbl_itembranch_stock AS st
        WHERE st.itbs_id = v_output_itbs_id
          AND st.itm_id = v_output_itm_id
          AND st.branch_id = v_branch_id
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30013,
                MESSAGE_TEXT = 'Finished item stock does not exist in the sales order branch';
    END IF;

    SET v_output_tum_id = COALESCE(
        (SELECT tum_id
         FROM tmp_sp_save_production_items
         WHERE inputoutput = 2),
        v_output_tum_id);
    SET v_output_length = COALESCE(
        (SELECT item_length
         FROM tmp_sp_save_production_items
         WHERE inputoutput = 2),
        v_output_length);
    SET v_output_width = COALESCE(
        (SELECT item_width
         FROM tmp_sp_save_production_items
         WHERE inputoutput = 2),
        v_output_width);

    SET v_item_index = 1;
    SET v_input_cost_total = 0.000000;
    WHILE v_item_index <= v_item_count DO
        SET v_input_itbsr_id = NULL;
        SET v_input_qty = NULL;
        SET v_input_itbh_id = NULL;
        SELECT itbsr_id, quantity, itbh_id
        INTO v_input_itbsr_id, v_input_qty, v_input_itbh_id
        FROM tmp_sp_save_production_items
        WHERE item_index = v_item_index
          AND inputoutput = 1;

        IF v_input_itbsr_id IS NOT NULL THEN
            SET v_input_sio_id = NULL;
            SET v_input_reserved_qty = NULL;
            SET v_input_batch_id = NULL;
            SET v_input_batch_branch_id = NULL;
            SET v_input_batch_cost = NULL;
            SELECT
                oi.sio_id,
                rs.itbsr_qty,
                bt.itbh_id,
                bt.branch_id,
                bt.itbh_cost,
                COALESCE(bb.ibhb_qty, 0),
                COALESCE(bt.itbh_currentqty, 0)
            INTO
                v_input_sio_id,
                v_input_reserved_qty,
                v_input_batch_id,
                v_input_batch_branch_id,
                v_input_batch_cost,
                v_input_batch_branch_qty,
                v_input_batch_current_qty
            FROM tbl_item_batchstock_reserve AS rs
            INNER JOIN tbl_sales_items_order AS oi
                ON oi.sio_id = rs.sio_id
            LEFT JOIN tbl_item_batch AS bt
                ON bt.itbh_id = rs.itbh_id
            LEFT JOIN tbl_item_batchbranch AS bb
                ON bb.itbh_id = rs.itbh_id
               AND bb.branch_id = bt.branch_id
            WHERE rs.itbsr_id = v_input_itbsr_id
              AND oi.smo_id = v_smo_id
            FOR UPDATE;

            IF v_input_sio_id IS NULL
               OR v_input_sio_id <> v_sio_id
               OR v_input_reserved_qty IS NULL
               OR v_input_qty > v_input_reserved_qty
               OR v_input_batch_id IS NULL
               OR v_input_qty > v_input_batch_branch_qty
               OR v_input_qty > v_input_batch_current_qty
               OR (v_input_itbh_id IS NOT NULL
                   AND v_input_itbh_id <> v_input_batch_id)
               OR (v_input_batch_branch_id IS NOT NULL
                   AND v_input_batch_branch_id <> v_branch_id) THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 30014,
                        MESSAGE_TEXT = 'Input reservation is invalid, belongs to another order item, or has insufficient quantity';
            END IF;

            SET v_input_cost_total = v_input_cost_total
                + (v_input_qty * COALESCE(v_input_batch_cost, 0.000000));
            UPDATE tbl_sales_items_order SET sio_status = 5 WHERE sio_id = v_input_sio_id;
        END IF;

        SET v_item_index = v_item_index + 1;
    END WHILE;

    SET v_output_cost = v_input_cost_total / v_output_qty;
    SET v_current_datetime = CURRENT_TIMESTAMP;

    INSERT INTO tbl_item_pro_master (
        itpm_doc_no,
        itpm_docdate,
        itpm_createdby,
        itpm_createddate
    ) VALUES (
        v_doc_no,
        v_itpm_docdate,
        v_itpm_createdby,
        v_itpm_createddate
    );

    SET p_itpm_id = LAST_INSERT_ID();

    SET v_item_index = 1;
    SET v_input_serial = 0;
    WHILE v_item_index <= v_item_count DO
        SET v_input_itbsr_id = NULL;
        SET v_input_qty = NULL;
        SET v_input_itbh_id = NULL;
        SELECT itbsr_id, quantity, itbh_id
        INTO v_input_itbsr_id, v_input_qty, v_input_itbh_id
        FROM tmp_sp_save_production_items
        WHERE item_index = v_item_index
          AND inputoutput = 1;

        IF v_input_itbsr_id IS NOT NULL THEN
            SET v_input_serial = v_input_serial + 1;
            SET v_input_batch_cost = NULL;
            SET v_input_itbs_id = NULL;
            SET v_input_item_name = NULL;
            SELECT bt.itbh_cost, bt.itbs_id, COALESCE(stock.itm_name, '')
            INTO v_input_batch_cost, v_input_itbs_id, v_input_item_name
            FROM tbl_item_batch AS bt
            LEFT JOIN tbl_itembranch_stock AS stock
                ON stock.itbs_id = bt.itbs_id
            WHERE bt.itbh_id = v_input_itbh_id
            FOR UPDATE;

            IF v_input_itbs_id IS NULL THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 30017,
                        MESSAGE_TEXT = 'Input batch does not identify its item branch stock';
            END IF;

            UPDATE tbl_item_batchbranch
            SET ibhb_qty = GREATEST(COALESCE(ibhb_qty, 0) - v_input_qty, 0)
            WHERE itbh_id = v_input_itbh_id
              AND branch_id = v_branch_id
              AND ibhb_qty >= v_input_qty;

            IF ROW_COUNT() <> 1 THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 30018,
                        MESSAGE_TEXT = 'Input batch branch stock could not be reduced';
            END IF;

            DELETE FROM tbl_item_batchbranch
            WHERE itbh_id = v_input_itbh_id
              AND branch_id = v_branch_id
              AND ibhb_qty = 0;

            UPDATE tbl_item_batch
            SET itbh_currentqty = GREATEST(COALESCE(itbh_currentqty, 0) - v_input_qty, 0)
            WHERE itbh_id = v_input_itbh_id
              AND itbh_currentqty >= v_input_qty;

            IF ROW_COUNT() <> 1 THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 30019,
                        MESSAGE_TEXT = 'Input batch stock could not be reduced';
            END IF;

            SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
            INTO v_input_stock_closing
            FROM tbl_stock_transactions
            WHERE itbs_id = v_input_itbs_id;

            SET v_input_stock_closing = v_input_stock_closing - v_input_qty;

            INSERT INTO tbl_stock_transactions (
                itbs_id,
                action_type,
                action_ref_id,
                user_id,
                narration,
                dr_qty,
                cr_qty,
                closing_stock,
                date,
                is_reconciliation,
                Cost,
                itbh_id
            ) VALUES (
                v_input_itbs_id,
                5,
                p_itpm_id,
                v_itpm_createdby,
                CONCAT('Consumed ', v_input_qty, ' ', v_input_item_name,
                       ' in production entry #', p_itpm_id),
                v_input_qty,
                0,
                v_input_stock_closing,
                v_current_datetime,
                0,
                v_input_batch_cost,
                v_input_itbh_id
            );

            SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
            INTO v_input_stock_closing
            FROM tbl_stock_transactions
            WHERE itbs_id = v_input_itbs_id;

            UPDATE tbl_itembranch_stock
            SET itbs_stock = v_input_stock_closing,
                itm_last_update_date = v_itpm_docdate
            WHERE itbs_id = v_input_itbs_id;

            INSERT INTO tbl_item_pro_items (
                itpi_branch,
                itpm_id,
                itpi_serial,
                itbh_id,
                itpi_inputoutput,
                itpi_quantity,
                itpi_cost
            ) VALUES (
                v_branch_id,
                p_itpm_id,
                v_input_serial,
                v_input_itbh_id,
                1,
                v_input_qty,
                COALESCE(v_input_batch_cost, 0.000000)
            );

            UPDATE tbl_item_batchstock_reserve
            SET itbsr_qty = itbsr_qty - v_input_qty
            WHERE itbsr_id = v_input_itbsr_id
              AND itbsr_qty >= v_input_qty;

            IF ROW_COUNT() <> 1 THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 30015,
                        MESSAGE_TEXT = 'Input reservation quantity could not be reduced';
            END IF;

            DELETE FROM tbl_item_batchstock_reserve
            WHERE itbsr_id = v_input_itbsr_id
              AND itbsr_qty = 0;
        END IF;

        SET v_item_index = v_item_index + 1;
    END WHILE;

    SET v_itbm_prefix = NULL;
    SET v_itbm_suffix = NULL;
    SET v_itbm_serl = NULL;
    SET v_batch_serial_no = NULL;
    SELECT bm.itbm_prefix, bm.itbm_suffix, bm.itbm_serl
    INTO v_itbm_prefix, v_itbm_suffix, v_itbm_serl
    FROM tbl_item_batch_master_items AS batch_item
    INNER JOIN tbl_item_batch_master AS bm
        ON bm.itbm_id = batch_item.itbm_id
    WHERE batch_item.itm_id = v_output_itm_id
    ORDER BY batch_item.itbmi_id DESC
    LIMIT 1;

    SELECT COALESCE(MAX(CAST(itbm_serl AS UNSIGNED)), 0)
    INTO v_batch_serial_no
    FROM tbl_item_batch
    WHERE CONVERT(itbm_prefix USING utf8mb4) COLLATE utf8mb4_general_ci
              = CONVERT(COALESCE(v_itbm_prefix, '') USING utf8mb4) COLLATE utf8mb4_general_ci
      AND CONVERT(itbm_suffix USING utf8mb4) COLLATE utf8mb4_general_ci
              = CONVERT(COALESCE(v_itbm_suffix, '') USING utf8mb4) COLLATE utf8mb4_general_ci;

    SET v_itbm_prefix = COALESCE(v_itbm_prefix, '');
    SET v_itbm_suffix = COALESCE(v_itbm_suffix, '');
    IF COALESCE(v_itbm_serl, 0) > COALESCE(v_batch_serial_no, 0) THEN
        SET v_batch_serial_no = v_itbm_serl + 1;
    ELSE
        SET v_batch_serial_no = COALESCE(v_batch_serial_no, 0) + 1;
    END IF;

    INSERT INTO tbl_item_batch (
        itbh_custbatchid,
        itbm_prefix,
        itbm_suffix,
        itbm_serl,
        itbh_no,
        branch_id,
        itbs_id,
        itm_id,
        tum_id,
        itbh_no_piece,
        itbh_length,
        itbh_width,
        itbh_startqty,
        itbh_currentqty,
        itbh_status,
        itbh_created_doc_type,
        itbh_cost,
        itbh_costotal,
        itbh_created_doc_id,
        itbh_createddate,
        itbh_createduser
    ) VALUES (
        CONCAT('PRO-', p_itpm_id, '-', v_sio_id),
        v_itbm_prefix,
        v_itbm_suffix,
        v_batch_serial_no,
        CONCAT(v_itbm_prefix, v_batch_serial_no, v_itbm_suffix),
        v_branch_id,
        v_output_itbs_id,
        v_output_itm_id,
        v_output_tum_id,
        v_output_qty,
        v_output_length,
        v_output_width,
        v_output_qty,
        v_output_qty,
        1,
        2,
        v_output_cost,
        v_input_cost_total,
        p_itpm_id,
        v_current_datetime,
        v_itpm_createdby
    );

    SET v_output_itbh_id = LAST_INSERT_ID();
    SET v_output_item_name = (
        SELECT COALESCE(itm_name, '')
        FROM tbl_itembranch_stock
        WHERE itbs_id = v_output_itbs_id
          AND branch_id = v_branch_id
        LIMIT 1
    );

    INSERT INTO tbl_item_batchbranch (
        itbh_id,
        branch_id,
        ibhb_qty
    ) VALUES (
        v_output_itbh_id,
        v_branch_id,
        v_output_qty
    )
    ON DUPLICATE KEY UPDATE
        ibhb_qty = COALESCE(ibhb_qty, 0) + v_output_qty;

    SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
    INTO v_output_stock_closing
    FROM tbl_stock_transactions
    WHERE itbs_id = v_output_itbs_id;

    SET v_output_stock_closing = v_output_stock_closing + v_output_qty;

    INSERT INTO tbl_stock_transactions (
        itbs_id,
        action_type,
        action_ref_id,
        user_id,
        narration,
        dr_qty,
        cr_qty,
        closing_stock,
        date,
        is_reconciliation,
        Cost,
        itbh_id
    ) VALUES (
        v_output_itbs_id,
        5,
        p_itpm_id,
        v_itpm_createdby,
        CONCAT('Produced ', v_output_qty, ' ', v_output_item_name,
               ' in production entry #', p_itpm_id),
        0,
        v_output_qty,
        v_output_stock_closing,
        v_current_datetime,
        0,
        v_output_cost,
        v_output_itbh_id
    );

    SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
    INTO v_output_stock_closing
    FROM tbl_stock_transactions
    WHERE itbs_id = v_output_itbs_id;

    UPDATE tbl_itembranch_stock
    SET itbs_stock = v_output_stock_closing,
        itm_last_update_date = v_itpm_docdate
    WHERE itbs_id = v_output_itbs_id
      AND branch_id = v_branch_id;

    INSERT INTO tbl_item_pro_items (
        itpi_branch,
        itpm_id,
        itpi_serial,
        itbh_id,
        itpi_inputoutput,
        itpi_quantity,
        itpi_cost
    ) VALUES (
        v_branch_id,
        p_itpm_id,
        v_input_count + 1,
        v_output_itbh_id,
        2,
        v_output_qty,
        v_output_cost
    );

    INSERT INTO tbl_item_batchstock_reserve (
        sio_id,
        itbh_id,
        branch_id,
        itbsr_qty
    ) VALUES (
        v_sio_id,
        v_output_itbh_id,
        v_branch_id,
        v_output_qty
    );

    SET v_output_itbsr_id = LAST_INSERT_ID();

    COMMIT;
    DROP TEMPORARY TABLE IF EXISTS tmp_sp_save_production_items;

    SET p_result = JSON_OBJECT(
        'success', TRUE,
        'error_code', 0,
        'message', 'Production entry created successfully',
        'itpm_id', p_itpm_id,
        'smo_id', v_smo_id,
        'sio_id', v_sio_id,
        'output_itbh_id', v_output_itbh_id,
        'output_itbsr_id', v_output_itbsr_id,
        'doc_no', v_doc_no,
        'input_count', v_input_count,
        'output_qty', v_output_qty,
        'input_cost_total', v_input_cost_total
    );
END$$

DELIMITER ;
