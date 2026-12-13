-- sp_save_stock_transfer_entry1.1: allow the same item and batch on more than one line of a transfer.
-- Several sales orders can reserve the same batch, and each sales order line must stay its own tbl_stock_transfer_items row (with its sio_id / smo_id)
-- so that a transfer can be edited line by line later.
--
-- Only change from the live definition: the "Each item and batch may appear only once" check (error 31006) is removed. Every line is already processed
-- on its own (stock ledger, tbl_itembranch_stock and tbl_item_batchbranch are re-read for each line), so repeated lines are posted correctly.
--
-- Run once against the application database (MariaDB 11.x: CREATE OR REPLACE is atomic).
-- If your SQL client does not support DELIMITER, run only the CREATE ... END block as a single statement.

DELIMITER $$

CREATE OR REPLACE DEFINER = CURRENT_USER PROCEDURE `sp_save_stock_transfer_entry1.1`(
    IN p_transfer_json LONGTEXT,
    OUT p_st_id INT,
    OUT p_result LONGTEXT
)
MODIFIES SQL DATA
BEGIN
    DECLARE v_sqlstate CHAR(5);
    DECLARE v_errno INT;
    DECLARE v_message TEXT;
    DECLARE v_item_index INT DEFAULT 1;
    DECLARE v_item_count INT DEFAULT 0;
    DECLARE v_user_id INT;
    DECLARE v_from_branch_id INT;
    DECLARE v_to_branch_id INT;
    DECLARE v_st_date DATETIME;
    DECLARE v_st_type INT;
    DECLARE v_itm_id INT;
    DECLARE v_itbh_id INT;
    DECLARE v_sio_id INT;
    DECLARE v_smo_id INT;
    DECLARE v_found_itbh_id INT;
    DECLARE v_from_ibhb_id INT;
    DECLARE v_quantity DECIMAL(20, 6);
    DECLARE v_from_itbs_id INT;
    DECLARE v_to_itbs_id INT;
    DECLARE v_item_name VARCHAR(150);
    DECLARE v_item_code VARCHAR(25);
    DECLARE v_item_cost DECIMAL(10, 6);
    DECLARE v_from_closing DECIMAL(18, 6);
    DECLARE v_to_closing DECIMAL(18, 6);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        GET DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE,
            v_errno = MYSQL_ERRNO,
            v_message = MESSAGE_TEXT;
        DROP TEMPORARY TABLE IF EXISTS tmp_sp_save_stock_transfer_items;
        SET p_st_id = NULL;
        SET p_result = JSON_OBJECT(
            'success', FALSE,
            'error_code', COALESCE(v_errno, 50000),
            'sql_state', COALESCE(v_sqlstate, '45000'),
            'message', COALESCE(v_message, 'Stock transfer could not be saved'),
            'st_id', NULL
        );
    END;

    SET p_st_id = NULL;
    SET p_result = NULL;

    IF p_transfer_json IS NULL
       OR BINARY JSON_TYPE(p_transfer_json) <> BINARY 'OBJECT'
       OR BINARY JSON_TYPE(JSON_EXTRACT(p_transfer_json, '$.master')) <> BINARY 'OBJECT'
       OR BINARY JSON_TYPE(JSON_EXTRACT(p_transfer_json, '$.items')) <> BINARY 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 31001,
                MESSAGE_TEXT = 'Stock transfer JSON must contain a master object and an items array';
    END IF;

    SET v_user_id = JSON_VALUE(p_transfer_json, '$.master.user_id');
    SET v_from_branch_id = JSON_VALUE(p_transfer_json, '$.master.from_branch_id');
    SET v_to_branch_id = JSON_VALUE(p_transfer_json, '$.master.to_branch_id');
    SET v_st_date = COALESCE(
        JSON_VALUE(p_transfer_json, '$.master.st_date'),
        CURRENT_TIMESTAMP
    );
    SET v_st_type = COALESCE(
        JSON_VALUE(p_transfer_json, '$.master.st_type'),
        1
    );
    SET v_item_count = JSON_LENGTH(JSON_EXTRACT(p_transfer_json, '$.items'));

    IF v_user_id IS NULL OR v_user_id <= 0
       OR v_from_branch_id IS NULL OR v_from_branch_id <= 0
       OR v_to_branch_id IS NULL OR v_to_branch_id <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 31002,
                MESSAGE_TEXT = 'Transfer user and both branches are required';
    END IF;

    IF v_from_branch_id = v_to_branch_id THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 31003,
                MESSAGE_TEXT = 'Source and destination branches must be different';
    END IF;

    IF v_item_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 31004,
                MESSAGE_TEXT = 'Stock transfer must contain at least one item';
    END IF;

    DROP TEMPORARY TABLE IF EXISTS tmp_sp_save_stock_transfer_items;
    CREATE TEMPORARY TABLE tmp_sp_save_stock_transfer_items (
        item_index INT NOT NULL PRIMARY KEY,
        itm_id INT,
        itbh_id INT,
        sio_id INT,
        smo_id INT,
        quantity DECIMAL(20, 6)
    ) ENGINE=InnoDB;

    INSERT INTO tmp_sp_save_stock_transfer_items (
        item_index,
        itm_id,
        itbh_id,
        sio_id,
        smo_id,
        quantity
    )
    SELECT
        item_data.item_index,
        item_data.itm_id,
        item_data.itbh_id,
        item_data.sio_id,
        item_data.smo_id,
        item_data.quantity
    FROM JSON_TABLE(
        p_transfer_json,
        '$.items[*]' COLUMNS (
            item_index FOR ORDINALITY,
            itm_id INT PATH '$.itm_id',
            itbh_id INT PATH '$.itbh_id',
            sio_id INT PATH '$.sio_id' NULL ON EMPTY,
            smo_id INT PATH '$.smo_id' NULL ON EMPTY,
            quantity DECIMAL(20, 6) PATH '$.quantity'
        )
    ) AS item_data;

    IF EXISTS (
        SELECT 1
        FROM tmp_sp_save_stock_transfer_items
        WHERE itm_id IS NULL OR itm_id <= 0
           OR itbh_id < 0 OR sio_id < 0 OR smo_id < 0
           OR quantity IS NULL OR quantity <= 0
        ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 31005,
                MESSAGE_TEXT = 'Each transfer item requires itm_id and positive quantity';
    END IF;

    START TRANSACTION;

    IF NOT EXISTS (
        SELECT 1 FROM tbl_branch WHERE branch_id = v_from_branch_id
    ) OR NOT EXISTS (
        SELECT 1 FROM tbl_branch WHERE branch_id = v_to_branch_id
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 31007,
                MESSAGE_TEXT = 'Source or destination branch does not exist';
    END IF;

    INSERT INTO tbl_stock_transfer_header (
        user_id,
        st_from_branch_id,
        st_to_branch_id,
        st_date,
        st_updated_date,
        st_updated_user,
        st_type
    ) VALUES (
        v_user_id,
        v_from_branch_id,
        v_to_branch_id,
        v_st_date,
        CURRENT_TIMESTAMP,
        v_user_id,
        v_st_type
    );

    SET p_st_id = LAST_INSERT_ID();

    WHILE v_item_index <= v_item_count DO
        SET v_itm_id = NULL;
        SET v_itbh_id = NULL;
        SET v_sio_id = NULL;
        SET v_smo_id = NULL;
        SET v_quantity = NULL;
        SELECT itm_id, itbh_id, sio_id, smo_id, quantity
        INTO v_itm_id, v_itbh_id, v_sio_id, v_smo_id, v_quantity
        FROM tmp_sp_save_stock_transfer_items
        WHERE item_index = v_item_index;

        SET v_from_itbs_id = NULL;
        SET v_to_itbs_id = NULL;
        SET v_item_name = NULL;
        SET v_item_code = NULL;
        SET v_item_cost = NULL;
        SET v_found_itbh_id = NULL;
        SET v_from_ibhb_id = NULL;

        SELECT itbs_id, itm_code, itm_name
        INTO v_from_itbs_id, v_item_code, v_item_name
        FROM tbl_itembranch_stock
        WHERE branch_id = v_from_branch_id
          AND itm_id = v_itm_id
        LIMIT 1
        FOR UPDATE;

        IF v_from_itbs_id IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MYSQL_ERRNO = 31008,
                    MESSAGE_TEXT = 'Item does not exist in the source branch';
        END IF;

        IF v_itbh_id IS NOT NULL AND v_itbh_id > 0
           AND v_quantity <> ROUND(v_quantity, 3) THEN
            SIGNAL SQLSTATE '45000'
                SET MYSQL_ERRNO = 31014,
                    MESSAGE_TEXT = 'Batch transfer quantity supports at most three decimal places';
        END IF;

        SELECT itbs_id
        INTO v_to_itbs_id
        FROM tbl_itembranch_stock
        WHERE branch_id = v_to_branch_id
          AND itm_id = v_itm_id
        LIMIT 1
        FOR UPDATE;

        IF v_to_itbs_id IS NULL THEN
            INSERT INTO tbl_itembranch_stock (
                branch_id,
                itm_id,
                itbs_stock,
                itbs_reorder,
                itbs_available,
                itm_code,
                itm_name,
                itm_brand_id,
                itm_category_id,
                itm_subcategory_id,
                itm_mrp,
                itm_commision,
                itm_target,
                tp_tax_code,
                itbs_duration,
                itm_last_update_date,
                itbs_purchase_price,
                itbs_purchase_status
            )
            SELECT
                v_to_branch_id,
                item_master.itm_id,
                0,
                100,
                1,
                LEFT(COALESCE(item_master.itm_code, v_item_code), 25),
                LEFT(COALESCE(item_master.itm_name, v_item_name), 150),
                COALESCE(item_master.itm_brand_id, 0),
                COALESCE(item_master.itm_category_id, 0),
                item_master.itm_subcategory_id,
                0,
                0,
                0,
                '1',
                0,
                v_st_date,
                COALESCE(
                    (SELECT itbs_purchase_price
                     FROM tbl_itembranch_stock
                     WHERE itbs_id = v_from_itbs_id),
                    0
                ),
                1
            FROM tbl_item_master AS item_master
            WHERE item_master.itm_id = v_itm_id;

            IF ROW_COUNT() <> 1 THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 31009,
                        MESSAGE_TEXT = 'Item does not exist in the item master';
            END IF;

            SET v_to_itbs_id = LAST_INSERT_ID();
        END IF;

        SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
        INTO v_from_closing
        FROM tbl_stock_transactions
        WHERE itbs_id = v_from_itbs_id;

        IF v_from_closing < v_quantity THEN
            SIGNAL SQLSTATE '45000'
                SET MYSQL_ERRNO = 31010,
                    MESSAGE_TEXT = 'Insufficient source branch stock';
        END IF;

        SET v_from_closing = v_from_closing - v_quantity;

        IF v_itbh_id IS NOT NULL AND v_itbh_id > 0 THEN
            SELECT batch.itbh_id,
                   COALESCE(batch.itbh_cost, stock.itbs_purchase_price, 0)
            INTO v_found_itbh_id, v_item_cost
            FROM tbl_item_batch AS batch
            INNER JOIN tbl_itembranch_stock AS stock
                ON stock.itbs_id = batch.itbs_id
            WHERE batch.itbh_id = v_itbh_id
              AND batch.itbs_id = v_from_itbs_id
              AND batch.itm_id = v_itm_id
            FOR UPDATE;

            IF v_found_itbh_id IS NULL THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 31013,
                        MESSAGE_TEXT = 'Selected batch does not belong to this source-branch item';
            END IF;
        ELSE
            SELECT COALESCE(itbs_purchase_price, 0)
            INTO v_item_cost
            FROM tbl_itembranch_stock
            WHERE itbs_id = v_from_itbs_id;
        END IF;

        INSERT INTO tbl_stock_transfer_items (
            st_id,
            itm_id,
            sti_quantity,
            itbh_id,
            sio_id,
            smo_id,
            sti_rate,
            sti_amount
        ) VALUES (
            p_st_id,
            v_itm_id,
            v_quantity,
            COALESCE(v_itbh_id, 0),
            COALESCE(v_sio_id, 0),
            COALESCE(v_smo_id, 0),
            COALESCE(v_item_cost, 0),
            v_quantity * COALESCE(v_item_cost, 0)
        );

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
            itbh_id,
            branch_id
        ) VALUES (
            v_from_itbs_id,
            8,
            p_st_id,
            v_user_id,
            CONCAT('Debiting of quantity ', v_quantity, ' ',
                   COALESCE(v_item_name, ''),
                   ' after the stock transfer #', p_st_id),
            v_quantity,
            0,
            v_from_closing,
            v_st_date,
            0,
            v_item_cost,
            v_itbh_id,
            v_from_branch_id
        );

        SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
        INTO v_from_closing
        FROM tbl_stock_transactions
        WHERE itbs_id = v_from_itbs_id;

        UPDATE tbl_itembranch_stock
        SET itbs_stock = v_from_closing,
            itm_last_update_date = v_st_date
        WHERE itbs_id = v_from_itbs_id;

        IF v_itbh_id IS NOT NULL AND v_itbh_id > 0 THEN
            SELECT ibhb_id
            INTO v_from_ibhb_id
            FROM tbl_item_batchbranch
            WHERE itbh_id = v_itbh_id
              AND branch_id = v_from_branch_id
            ORDER BY ibhb_id
            LIMIT 1
            FOR UPDATE;

            IF v_from_ibhb_id IS NULL THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 31011,
                        MESSAGE_TEXT = 'Source batch branch stock is insufficient';
            END IF;

            UPDATE tbl_item_batchbranch
            SET ibhb_qty = GREATEST(COALESCE(ibhb_qty, 0) - v_quantity, 0)
            WHERE ibhb_id = v_from_ibhb_id
              AND ibhb_qty >= v_quantity;

            IF ROW_COUNT() <> 1 THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 31011,
                        MESSAGE_TEXT = 'Source batch branch stock is insufficient';
            END IF;

            INSERT INTO tbl_item_batchbranch (
                itbh_id,
                branch_id,
                ibhb_qty
            ) VALUES (
                v_itbh_id,
                v_to_branch_id,
                v_quantity
            )
            ON DUPLICATE KEY UPDATE
                ibhb_qty = COALESCE(ibhb_qty, 0) + VALUES(ibhb_qty);

            DELETE FROM tbl_item_batchbranch
            WHERE ibhb_id = v_from_ibhb_id
              AND ibhb_qty = 0;
        END IF;

        SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
        INTO v_to_closing
        FROM tbl_stock_transactions
        WHERE itbs_id = v_to_itbs_id;

        SET v_to_closing = v_to_closing + v_quantity;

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
            itbh_id,
            branch_id
        ) VALUES (
            v_to_itbs_id,
            8,
            p_st_id,
            v_user_id,
            CONCAT('Crediting of quantity ', v_quantity, ' ',
                   COALESCE(v_item_name, ''),
                   ' after the stock transfer #', p_st_id),
            0,
            v_quantity,
            v_to_closing,
            v_st_date,
            0,
            v_item_cost,
            v_itbh_id,
            v_to_branch_id
        );

        SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
        INTO v_to_closing
        FROM tbl_stock_transactions
        WHERE itbs_id = v_to_itbs_id;

        UPDATE tbl_itembranch_stock
        SET itbs_stock = v_to_closing,
            itm_last_update_date = v_st_date
        WHERE itbs_id = v_to_itbs_id;

        SET v_item_index = v_item_index + 1;
    END WHILE;

    COMMIT;
    DROP TEMPORARY TABLE IF EXISTS tmp_sp_save_stock_transfer_items;

    SET p_result = JSON_OBJECT(
        'success', TRUE,
        'error_code', 0,
        'message', 'Stock transfer saved successfully',
        'st_id', p_st_id,
        'from_branch_id', v_from_branch_id,
        'to_branch_id', v_to_branch_id,
        'item_count', v_item_count
    );
END$$

DELIMITER ;
