-- Keeps what the user entered for an order line's price, so the line can be edited as it was entered
-- (new_sales_order.aspx / edit_sales_order.aspx):
--   sio_price_entered       price as typed (per Price UOM)
--   sio_price_tum_id        Price UOM of the entered price
--   sio_price_tax_inclusive 1 = the entered price includes tax, 0 = it excludes tax
-- sio_price stays the authoritative price used for all calculations. Existing lines keep NULL in the three columns;
-- the edit page then shows sio_price in the sales UOM, with the branch's tax mode.
--
-- Run once against the application database, in this order (MariaDB 11.x: CREATE OR REPLACE is atomic).
-- If your SQL client does not support DELIMITER, run step 2 as a single statement (CREATE ... END).
-- Step 2 is the live sp_save_sales_order_json (as of this change) plus the three columns in the item INSERT; nothing else differs.
--
-- Feet + Inch length entry (Sales Order add / edit only): a Length or Area line can take its length as feet and inches instead of one number.
--   sio_len_feet, sio_len_inch   the feet and inches as typed; both NULL = the length was typed as a single number (all existing lines)
-- The length in the line's UOM is still kept in sio_length_cust_fraction ((feet x 12 + inch) x 0.0254 m, expressed in the UOM's linear unit),
-- so quantity, price and tax calculations are unchanged. Run the ALTER before deploying the code that sends the two values; the procedure
-- (step 2) must also be replaced, otherwise the values are silently not stored.

-- 1. Columns
ALTER TABLE tbl_sales_items_order
    ADD COLUMN IF NOT EXISTS sio_price_entered DECIMAL(18, 2) NULL AFTER sio_price,
    ADD COLUMN IF NOT EXISTS sio_price_tum_id INT(11) NULL AFTER sio_price_entered,
    ADD COLUMN IF NOT EXISTS sio_price_tax_inclusive TINYINT(1) NULL AFTER sio_price_tum_id,
    ADD COLUMN IF NOT EXISTS sio_len_feet DECIMAL(18, 6) NULL,
    ADD COLUMN IF NOT EXISTS sio_len_inch DECIMAL(18, 6) NULL;

-- 2. Procedure
DELIMITER $$

CREATE OR REPLACE PROCEDURE `sp_save_sales_order_json`(
	IN `p_order_json` JSON,
	OUT `p_smo_id` INT,
	OUT `p_result` LONGTEXT
)
    MODIFIES SQL DATA
    SQL SECURITY INVOKER
BEGIN
    DECLARE v_sqlstate CHAR(5);
    DECLARE v_errno INT;
    DECLARE v_message TEXT;
    DECLARE v_order_index INT DEFAULT 0;
    DECLARE v_order_count INT DEFAULT 0;
    DECLARE v_order_item JSON;
    DECLARE v_input_smo_id INT;
    DECLARE v_smo_refno INT;
    DECLARE v_customer_id INT;
    DECLARE v_branch_id INT;
    DECLARE v_user_id INT;
    DECLARE v_order_date DATETIME;
    DECLARE v_special_note TEXT;
    DECLARE v_session_id DECIMAL(20, 0);
    DECLARE v_invoice_no VARCHAR(50);
    DECLARE v_master_action VARCHAR(10);
    DECLARE v_item_index INT DEFAULT 0;
    DECLARE v_row_no INT;
    DECLARE v_itbs_id INT;
    DECLARE v_itm_id INT;
    DECLARE v_found_itm_id INT;
    DECLARE v_item_name VARCHAR(150);
    DECLARE v_item_type INT;
    DECLARE v_item_code VARCHAR(25);
    DECLARE v_tax_rate DECIMAL(5, 2);
    DECLARE v_cess_rate DECIMAL(5, 2);

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        GET DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE,
            v_errno = MYSQL_ERRNO,
            v_message = MESSAGE_TEXT;
        SET p_smo_id = NULL;
        SET p_result = JSON_OBJECT(
            'success', FALSE,
            'error_code', COALESCE(v_errno, 50000),
            'sql_state', COALESCE(v_sqlstate, '45000'),
            'message', COALESCE(v_message, 'Sales order could not be saved'),
            'smo_id', NULL
        );
    END;

    SET p_smo_id = NULL;
    SET p_result = NULL;

    IF p_order_json IS NULL
       OR JSON_TYPE(p_order_json) <> 'OBJECT'
       OR JSON_TYPE(JSON_EXTRACT(p_order_json, '$.master')) <> 'OBJECT'
       OR JSON_TYPE(JSON_EXTRACT(p_order_json, '$.items')) <> 'ARRAY' THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30001,
                MESSAGE_TEXT = 'Sales order JSON must contain an object named master and an array named items';
    END IF;

    SET v_input_smo_id = COALESCE(
        JSON_VALUE(p_order_json, '$.master.smo_id'),
        JSON_VALUE(p_order_json, '$.master.sm_id'));
    SET v_smo_refno = COALESCE(
        JSON_VALUE(p_order_json, '$.master.smo_refno'),
        JSON_VALUE(p_order_json, '$.master.sm_refno'));
    SET v_customer_id = JSON_VALUE(p_order_json, '$.master.cust_id');
    SET v_branch_id = JSON_VALUE(p_order_json, '$.master.branch_id');
    SET v_user_id = COALESCE(
        JSON_VALUE(p_order_json, '$.master.smo_userid'),
        JSON_VALUE(p_order_json, '$.master.sm_userid'));
    SET v_order_date = COALESCE(
        JSON_VALUE(p_order_json, '$.master.smo_date'),
        JSON_VALUE(p_order_json, '$.master.sm_date'));
    SET v_special_note = COALESCE(
        JSON_VALUE(p_order_json, '$.master.smo_specialnote'),
        JSON_VALUE(p_order_json, '$.master.sm_specialnote'));
    SET v_session_id = COALESCE(
        JSON_VALUE(p_order_json, '$.master.smo_sales_sessionid'),
        JSON_VALUE(p_order_json, '$.master.sm_sales_sessionid'));
    SET v_invoice_no = COALESCE(
        JSON_VALUE(p_order_json, '$.master.smo_invoice_no'),
        JSON_VALUE(p_order_json, '$.master.sm_invoice_no'));
    SET v_order_count = JSON_LENGTH(JSON_EXTRACT(p_order_json, '$.items'));

    IF v_customer_id IS NULL
       OR v_branch_id IS NULL
       OR v_user_id IS NULL
       OR v_order_date IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30002,
                MESSAGE_TEXT = 'Required sales order customer, branch, user, and date fields are missing';
    END IF;

    IF v_order_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30003,
                MESSAGE_TEXT = 'Sales order must contain at least one item';
    END IF;

    START TRANSACTION;

    IF v_session_id IS NOT NULL AND EXISTS (
        SELECT 1
        FROM tbl_sales_master_order
        WHERE smo_sales_sessionid = v_session_id
          AND smo_id <> COALESCE(v_input_smo_id, 0)
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30004,
                MESSAGE_TEXT = 'Sales order session id exists';
    END IF;

    IF v_invoice_no IS NOT NULL AND EXISTS (
        SELECT 1
        FROM tbl_sales_master_order
        WHERE smo_invoice_no = v_invoice_no COLLATE utf8mb4_general_ci
          AND smo_id <> COALESCE(v_input_smo_id, 0)
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30005,
                MESSAGE_TEXT = 'Sales order invoice number already exists';
    END IF;

    IF COALESCE(v_input_smo_id, 0) > 0
       AND EXISTS (
           SELECT 1
           FROM tbl_sales_master_order
           WHERE smo_id = v_input_smo_id
       ) THEN
        UPDATE tbl_sales_master_order
        SET smo_refno = COALESCE(v_smo_refno, smo_refno),
            cust_id = v_customer_id,
            branch_id = v_branch_id,
            smo_total = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_total'),
                JSON_VALUE(p_order_json, '$.master.sm_total'), 0.00),
            smo_discount_rate = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_discount_rate'),
                JSON_VALUE(p_order_json, '$.master.sm_discount_rate'), 0.00),
            smo_discount_amount = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_discount_amount'),
                JSON_VALUE(p_order_json, '$.master.sm_discount_amount'), 0.00),
            smo_netamount = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_netamount'),
                JSON_VALUE(p_order_json, '$.master.sm_netamount'), 0.00),
            smo_date = v_order_date,
            smo_userid = v_user_id,
            smo_specialnote = v_special_note,
            smo_delivery_status = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_delivery_status'),
                JSON_VALUE(p_order_json, '$.master.sm_delivery_status'), 0),
            smo_latitude = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_latitude'),
                JSON_VALUE(p_order_json, '$.master.sm_latitude')),
            smo_longitude = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_longitude'),
                JSON_VALUE(p_order_json, '$.master.sm_longitude')),
            smo_approved_id = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_approved_id'),
                JSON_VALUE(p_order_json, '$.master.sm_approved_id')),
            smo_processed_id = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_processed_id'),
                JSON_VALUE(p_order_json, '$.master.sm_processed_id')),
            smo_delivered_id = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_delivered_id'),
                JSON_VALUE(p_order_json, '$.master.sm_delivered_id')),
            smo_cancelled_id = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_cancelled_id'),
                JSON_VALUE(p_order_json, '$.master.sm_cancelled_id')),
            smo_cancelled_date = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_cancelled_date'),
                JSON_VALUE(p_order_json, '$.master.sm_cancelled_date')),
            smo_processed_date = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_processed_date'),
                JSON_VALUE(p_order_json, '$.master.sm_processed_date')),
            smo_delivered_date = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_delivered_date'),
                JSON_VALUE(p_order_json, '$.master.sm_delivered_date')),
            smo_approved_date = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_approved_date'),
                JSON_VALUE(p_order_json, '$.master.sm_approved_date')),
            smo_packed = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_packed'),
                JSON_VALUE(p_order_json, '$.master.sm_packed'), 0),
            smo_packed_id = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_packed_id'),
                JSON_VALUE(p_order_json, '$.master.sm_packed_id'), 0),
            smo_packed_date = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_packed_date'),
                JSON_VALUE(p_order_json, '$.master.sm_packed_date')),
            smo_delivery_latitude = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_delivery_latitude'),
                JSON_VALUE(p_order_json, '$.master.sm_delivery_latitude')),
            smo_delivery_longitude = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_delivery_longitude'),
                JSON_VALUE(p_order_json, '$.master.sm_delivery_longitude')),
            smo_delivery_vehicle_id = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_delivery_vehicle_id'),
                JSON_VALUE(p_order_json, '$.master.sm_delivery_vehicle_id')),
            smo_vehicle_no = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_vehicle_no'),
                JSON_VALUE(p_order_json, '$.master.sm_vehicle_no')),
            smo_sales_sessionid = v_session_id,
            smo_order_type = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_order_type'),
                JSON_VALUE(p_order_json, '$.master.sm_order_type')),
            smo_payment_type = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_payment_type'),
                JSON_VALUE(p_order_json, '$.master.sm_payment_type'), 0),
            smo_tax_excluded_amt = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_tax_excluded_amt'),
                JSON_VALUE(p_order_json, '$.master.sm_tax_excluded_amt'), 0.00),
            smo_tax_amount = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_tax_amount'),
                JSON_VALUE(p_order_json, '$.master.sm_tax_amount'), 0.00),
            branch_tax_method = JSON_VALUE(p_order_json, '$.master.branch_tax_method'),
            branch_tax_inclusive = JSON_VALUE(p_order_json, '$.master.branch_tax_inclusive'),
            smo_prefix = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_prefix'),
                JSON_VALUE(p_order_json, '$.master.sm_prefix')),
            smo_serialNo = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_serialNo'),
                JSON_VALUE(p_order_json, '$.master.sm_serialNo')),
            smo_suffix = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_suffix'),
                JSON_VALUE(p_order_json, '$.master.sm_suffix')),
            smo_invoice_no = v_invoice_no,
            smo_price_class = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_price_class'),
                JSON_VALUE(p_order_json, '$.master.sm_price_class'), 3),
            smo_type = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_type'),
                JSON_VALUE(p_order_json, '$.master.sm_type'), 1),
            smo_last_updated_date = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_last_updated_date'),
                JSON_VALUE(p_order_json, '$.master.sm_last_updated_date'), v_order_date),
            smo_roundoff = COALESCE(
                JSON_VALUE(p_order_json, '$.master.smo_roundoff'),
                JSON_VALUE(p_order_json, '$.master.sm_roundoff'), 0.00)
        WHERE smo_id = v_input_smo_id;

        SET p_smo_id = v_input_smo_id;
        SET v_master_action = 'updated';
        DELETE FROM tbl_sales_items_order
        WHERE smo_id = p_smo_id;
    ELSE
        INSERT INTO tbl_sales_master_order (
            smo_refno, cust_id, branch_id, smo_total, smo_discount_rate,
            smo_discount_amount, smo_netamount, smo_date, smo_userid,
            smo_specialnote, smo_delivery_status, smo_latitude, smo_longitude,
            smo_approved_id, smo_processed_id, smo_delivered_id, smo_cancelled_id,
            smo_cancelled_date, smo_processed_date, smo_delivered_date,
            smo_approved_date, smo_packed, smo_packed_id, smo_packed_date,
            smo_delivery_latitude, smo_delivery_longitude, smo_delivery_vehicle_id,
            smo_vehicle_no, smo_sales_sessionid, smo_order_type, smo_payment_type,
            smo_tax_excluded_amt, smo_tax_amount, branch_tax_method,
            branch_tax_inclusive, smo_prefix, smo_serialNo, smo_suffix,
            smo_invoice_no, smo_price_class, smo_type, smo_last_updated_date,
            smo_roundoff
        ) VALUES (
            COALESCE(v_smo_refno, 0), v_customer_id, v_branch_id,
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_total'),
                     JSON_VALUE(p_order_json, '$.master.sm_total'), 0.00),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_discount_rate'),
                     JSON_VALUE(p_order_json, '$.master.sm_discount_rate'), 0.00),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_discount_amount'),
                     JSON_VALUE(p_order_json, '$.master.sm_discount_amount'), 0.00),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_netamount'),
                     JSON_VALUE(p_order_json, '$.master.sm_netamount'), 0.00),
            v_order_date, v_user_id, v_special_note,
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_delivery_status'),
                     JSON_VALUE(p_order_json, '$.master.sm_delivery_status'), 0),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_latitude'),
                     JSON_VALUE(p_order_json, '$.master.sm_latitude')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_longitude'),
                     JSON_VALUE(p_order_json, '$.master.sm_longitude')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_approved_id'),
                     JSON_VALUE(p_order_json, '$.master.sm_approved_id')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_processed_id'),
                     JSON_VALUE(p_order_json, '$.master.sm_processed_id')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_delivered_id'),
                     JSON_VALUE(p_order_json, '$.master.sm_delivered_id')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_cancelled_id'),
                     JSON_VALUE(p_order_json, '$.master.sm_cancelled_id')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_cancelled_date'),
                     JSON_VALUE(p_order_json, '$.master.sm_cancelled_date')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_processed_date'),
                     JSON_VALUE(p_order_json, '$.master.sm_processed_date')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_delivered_date'),
                     JSON_VALUE(p_order_json, '$.master.sm_delivered_date')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_approved_date'),
                     JSON_VALUE(p_order_json, '$.master.sm_approved_date')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_packed'),
                     JSON_VALUE(p_order_json, '$.master.sm_packed'), 0),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_packed_id'),
                     JSON_VALUE(p_order_json, '$.master.sm_packed_id'), 0),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_packed_date'),
                     JSON_VALUE(p_order_json, '$.master.sm_packed_date')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_delivery_latitude'),
                     JSON_VALUE(p_order_json, '$.master.sm_delivery_latitude')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_delivery_longitude'),
                     JSON_VALUE(p_order_json, '$.master.sm_delivery_longitude')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_delivery_vehicle_id'),
                     JSON_VALUE(p_order_json, '$.master.sm_delivery_vehicle_id')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_vehicle_no'),
                     JSON_VALUE(p_order_json, '$.master.sm_vehicle_no')),
            v_session_id,
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_order_type'),
                     JSON_VALUE(p_order_json, '$.master.sm_order_type')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_payment_type'),
                     JSON_VALUE(p_order_json, '$.master.sm_payment_type'), 0),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_tax_excluded_amt'),
                     JSON_VALUE(p_order_json, '$.master.sm_tax_excluded_amt'), 0.00),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_tax_amount'),
                     JSON_VALUE(p_order_json, '$.master.sm_tax_amount'), 0.00),
            JSON_VALUE(p_order_json, '$.master.branch_tax_method'),
            JSON_VALUE(p_order_json, '$.master.branch_tax_inclusive'),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_prefix'),
                     JSON_VALUE(p_order_json, '$.master.sm_prefix')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_serialNo'),
                     JSON_VALUE(p_order_json, '$.master.sm_serialNo')),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_suffix'),
                     JSON_VALUE(p_order_json, '$.master.sm_suffix')),
            v_invoice_no,
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_price_class'),
                     JSON_VALUE(p_order_json, '$.master.sm_price_class'), 3),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_type'),
                     JSON_VALUE(p_order_json, '$.master.sm_type'), 1),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_last_updated_date'),
                     JSON_VALUE(p_order_json, '$.master.sm_last_updated_date'), v_order_date),
            COALESCE(JSON_VALUE(p_order_json, '$.master.smo_roundoff'),
                     JSON_VALUE(p_order_json, '$.master.sm_roundoff'), 0.00)
        );

        SET p_smo_id = LAST_INSERT_ID();
        SET v_master_action = 'inserted';
    END IF;

    UPDATE tbl_sales_master_order
    SET smo_refno = COALESCE(NULLIF(v_smo_refno, 0), p_smo_id)
    WHERE smo_id = p_smo_id;

    WHILE v_item_index < v_order_count DO
        SET v_order_item = JSON_EXTRACT(
            p_order_json, CONCAT('$.items[', v_item_index, ']'));
        SET v_row_no = COALESCE(
            JSON_VALUE(v_order_item, '$.row_no'), v_item_index);
        SET v_itbs_id = JSON_VALUE(v_order_item, '$.itbs_id');
        SET v_itm_id = JSON_VALUE(v_order_item, '$.itm_id');
        SET v_found_itm_id = NULL;
        SET v_item_name = COALESCE(
            JSON_VALUE(v_order_item, '$.itm_name'),
            JSON_VALUE(v_order_item, '$.sio_itm_name'));
        SET v_item_type = COALESCE(
            JSON_VALUE(v_order_item, '$.itm_type'), 0);
        SET v_tax_rate = COALESCE(
            JSON_VALUE(v_order_item, '$.sio_item_tax'),
            JSON_VALUE(v_order_item, '$.si_item_tax'));
        SET v_cess_rate = COALESCE(
            JSON_VALUE(v_order_item, '$.sio_item_cess'),
            JSON_VALUE(v_order_item, '$.si_item_cess'));

        IF v_itm_id IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MYSQL_ERRNO = 30008,
                    MESSAGE_TEXT = 'Each sales order item requires itm_id';
        ELSE
            SELECT itm_id, itm_name, itm_type
            INTO v_found_itm_id, v_item_name, v_item_type
            FROM tbl_item_master
            WHERE itm_id = v_itm_id;

            IF v_found_itm_id IS NULL THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 30009,
                        MESSAGE_TEXT = 'Sales order item does not exist in the item master';
            END IF;
        END IF;

        IF COALESCE(
              JSON_VALUE(v_order_item, '$.sio_finalqty'),
              JSON_VALUE(v_order_item, '$.si_qty')) IS NULL
           OR COALESCE(
              JSON_VALUE(v_order_item, '$.sio_finalqty'),
              JSON_VALUE(v_order_item, '$.si_qty')) <= 0
           OR COALESCE(
              JSON_VALUE(v_order_item, '$.sio_price'),
              JSON_VALUE(v_order_item, '$.si_price')) IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MYSQL_ERRNO = 30010,
                    MESSAGE_TEXT = 'Each sales order item requires positive quantity and a price';
        END IF;

        INSERT INTO tbl_sales_items_order (
            smo_id, row_no, itbs_id, itm_name, itm_id, tum_id_cust, sio_length_cust_fraction, sio_width_cust_fraction, tum_id,
            sio_no_piece, sio_length, sio_width, sio_finalqty, sio_status,
            sio_org_price, sio_price, sio_price_entered, sio_price_tum_id, sio_price_tax_inclusive,
            sio_total, sio_discount_rate,
            sio_discount_amount, sio_net_amount, sio_foc, sio_approval_status,
            itm_commision, itm_commisionamt, ofr_id, ofritm_id, sio_itm_type,
            sio_item_tax, sio_item_cgst, sio_item_sgst, sio_item_igst,
            sio_item_utgst, sio_item_cess, sio_tax_excluded_total,
            sio_tax_amount, itm_type, sio_len_feet, sio_len_inch
        ) VALUES (
            p_smo_id, v_row_no, v_itbs_id, v_item_name, v_itm_id,
            COALESCE(JSON_VALUE(v_order_item, '$.tum_id_cust'), 0),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_length_cust_fraction'),
                     JSON_VALUE(v_order_item, '$.si_length_cust_fraction')),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_width_cust_fraction'),
                     JSON_VALUE(v_order_item, '$.si_width_cust_fraction')),
            COALESCE(JSON_VALUE(v_order_item, '$.tum_id'), 0),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_no_piece'),
                     JSON_VALUE(v_order_item, '$.no_piece')),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_length'),
                     JSON_VALUE(v_order_item, '$.length')),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_width'),
                     JSON_VALUE(v_order_item, '$.width')),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_finalqty'),
                     JSON_VALUE(v_order_item, '$.si_qty')),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_status'), 1),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_org_price'),
                     JSON_VALUE(v_order_item, '$.si_org_price'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_price'),
                     JSON_VALUE(v_order_item, '$.si_price')),
            JSON_VALUE(v_order_item, '$.sio_price_entered'),
            JSON_VALUE(v_order_item, '$.sio_price_tum_id'),
            JSON_VALUE(v_order_item, '$.sio_price_tax_inclusive'),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_total'),
                     JSON_VALUE(v_order_item, '$.si_total'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_discount_rate'),
                     JSON_VALUE(v_order_item, '$.si_discount_rate'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_discount_amount'),
                     JSON_VALUE(v_order_item, '$.si_discount_amount'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_net_amount'),
                     JSON_VALUE(v_order_item, '$.si_net_amount'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_foc'),
                     JSON_VALUE(v_order_item, '$.si_foc'), 0),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_approval_status'),
                     JSON_VALUE(v_order_item, '$.si_approval_status'), 0),
            COALESCE(JSON_VALUE(v_order_item, '$.itm_commision'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.itm_commisionamt'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.ofr_id'), 0),
            COALESCE(JSON_VALUE(v_order_item, '$.ofritm_id'), 0),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_itm_type'),
                     JSON_VALUE(v_order_item, '$.si_itm_type'), 0),
            COALESCE(v_tax_rate, 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_item_cgst'),
                     JSON_VALUE(v_order_item, '$.si_item_cgst'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_item_sgst'),
                     JSON_VALUE(v_order_item, '$.si_item_sgst'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_item_igst'),
                     JSON_VALUE(v_order_item, '$.si_item_igst'), 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_item_utgst'),
                     JSON_VALUE(v_order_item, '$.si_item_utgst'), 0.00),
            COALESCE(v_cess_rate, 0.00),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_tax_excluded_total'),
                     JSON_VALUE(v_order_item, '$.si_tax_excluded_total')),
            COALESCE(JSON_VALUE(v_order_item, '$.sio_tax_amount'),
                     JSON_VALUE(v_order_item, '$.si_tax_amount')),
            v_item_type,
            JSON_VALUE(v_order_item, '$.sio_len_feet'),
            JSON_VALUE(v_order_item, '$.sio_len_inch')
        );

        SET v_item_index = v_item_index + 1;
    END WHILE;

    COMMIT;
    SET p_result = JSON_OBJECT(
        'success', TRUE,
        'error_code', 0,
        'message', 'Sales order saved successfully',
        'master_action', v_master_action,
        'smo_id', p_smo_id,
        'item_count', v_order_count
    );
END$$

DELIMITER ;
