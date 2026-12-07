-- Fixes sp_save_sales_entry1.2 (used by the sales-order inter-stock transfer, SalesOrderInterStock.cs) failing with MySQL error 1054 "Unknown column 'itb_qty'".
-- tbl_item_batchbranch has the column ibhb_qty, not itb_qty: every itb_qty is renamed (5 places). Everything else is the live definition.
-- Prerequisite: run sales-order-reservation-batchbranch.sql first (backfills tbl_item_batchbranch, which is empty on a new database; without
-- a row for the batch the procedure refuses with error 30017 "batch branch stock is insufficient").

DELIMITER $$

CREATE OR REPLACE PROCEDURE `sp_save_sales_entry1.2`(
    IN p_filters JSON,
    IN p_items JSON,
    IN p_current_datetime DATETIME,
    OUT p_sm_id INT,
    OUT p_result LONGTEXT
)
    MODIFIES SQL DATA
BEGIN
    DECLARE v_sqlstate CHAR(5);
    DECLARE v_errno INT;
    DECLARE v_message TEXT;
    DECLARE v_customer_id INT;
    DECLARE v_found_customer_id INT;
    DECLARE v_branch_id INT;
    DECLARE v_found_branch_id INT;
    DECLARE v_user_id INT;
    DECLARE v_session_id DECIMAL(20, 0);
    DECLARE v_sm_delivery_status INT;
    DECLARE v_sm_order_type INT;
    DECLARE v_sm_payment_type INT;
    DECLARE v_sm_is_inter_stock_transfer_invoice INT;
    DECLARE v_sm_latitude DECIMAL(20, 15);
    DECLARE v_sm_longitude DECIMAL(20, 15);
    DECLARE v_sm_note TEXT;
    DECLARE v_tax_method INT;
    DECLARE v_tax_inclusive INT;
    DECLARE v_price_class INT;
    DECLARE v_customer_state INT;
    DECLARE v_branch_state INT;
    DECLARE v_decimal_accuracy INT DEFAULT 2;
    DECLARE v_item_index INT DEFAULT 0;
    DECLARE v_item_count INT DEFAULT 0;
    DECLARE v_item_json JSON;
    DECLARE v_row_no INT;
    DECLARE v_input_itbs_id INT;
    DECLARE v_itbs_id INT;
    DECLARE v_itbh_id INT;
    DECLARE v_sio_id INT;
    DECLARE v_reserve_id INT;
    DECLARE v_reserved_qty DECIMAL(10, 3);
    DECLARE v_reserve_to_consume DECIMAL(10, 3);
    DECLARE v_reserve_remaining DECIMAL(10, 3);
    DECLARE v_itm_id INT;
    DECLARE v_itm_type INT;
    DECLARE v_si_itm_type INT;
    DECLARE v_item_code VARCHAR(25);
    DECLARE v_item_name VARCHAR(150);
    DECLARE v_item_qty DECIMAL(18, 6);
    DECLARE v_item_foc DECIMAL(18, 6);
    DECLARE v_item_org_price DECIMAL(18, 2);
    DECLARE v_item_price DECIMAL(18, 2);
    DECLARE v_discount_rate DECIMAL(18, 2);
    DECLARE v_discount_amount DECIMAL(18, 6);
    DECLARE v_item_tax_rate DECIMAL(5, 2);
    DECLARE v_item_cess_rate DECIMAL(5, 2);
    DECLARE v_item_commission DECIMAL(8, 2);
    DECLARE v_item_commission_amount DECIMAL(15, 2);
    DECLARE v_item_cgst DECIMAL(5, 2);
    DECLARE v_item_sgst DECIMAL(5, 2);
    DECLARE v_item_igst DECIMAL(5, 2);
    DECLARE v_calculated_price DECIMAL(18, 6);
    DECLARE v_item_total DECIMAL(18, 6);
    DECLARE v_item_tax_excluded DECIMAL(18, 6);
    DECLARE v_item_tax_amount DECIMAL(18, 6);
    DECLARE v_item_net_amount DECIMAL(18, 6);
    DECLARE v_closing_stock DECIMAL(18, 6);
    DECLARE v_total DECIMAL(18, 6) DEFAULT 0.000000;
    DECLARE v_discount_total DECIMAL(18, 6) DEFAULT 0.000000;
    DECLARE v_tax_excluded_total DECIMAL(18, 6) DEFAULT 0.000000;
    DECLARE v_tax_total DECIMAL(18, 6) DEFAULT 0.000000;
    DECLARE v_net_total DECIMAL(18, 6) DEFAULT 0.000000;
    DECLARE v_discount_percent DECIMAL(5, 2) DEFAULT 0.00;
    DECLARE v_cash_amount DECIMAL(15, 4) DEFAULT 0.0000;
    DECLARE v_cheque_amount DECIMAL(15, 4) DEFAULT 0.0000;
    DECLARE v_card_amount DECIMAL(15, 4) DEFAULT 0.0000;
    DECLARE v_wallet_amount DECIMAL(15, 4) DEFAULT 0.0000;
    DECLARE v_paid_amount DECIMAL(15, 4) DEFAULT 0.0000;
    DECLARE v_balance DECIMAL(15, 4) DEFAULT 0.0000;
    DECLARE v_cheque_no VARCHAR(20);
    DECLARE v_cheque_date DATETIME;
    DECLARE v_cheque_bank VARCHAR(45);
    DECLARE v_card_no VARCHAR(20);
    DECLARE v_opening_balance DECIMAL(15, 4) DEFAULT 0.0000;
    DECLARE v_ack_sales INT DEFAULT 0;
    DECLARE v_ack_account INT DEFAULT 0;
    DECLARE v_ack_delivery INT DEFAULT 0;
    DECLARE v_invoice_prefix VARCHAR(25);
    DECLARE v_invoice_serial INT;
    DECLARE v_invoice_suffix VARCHAR(50);
    DECLARE v_invoice_no VARCHAR(50)
        CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
    DECLARE v_now DATETIME;
    DECLARE v_coupon_qty INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        GET DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE,
            v_errno = MYSQL_ERRNO,
            v_message = MESSAGE_TEXT;
        SET p_sm_id = NULL;
        SET p_result = JSON_OBJECT(
            'success', FALSE,
            'error_code', COALESCE(v_errno, 50000),
            'sql_state', COALESCE(v_sqlstate, '45000'),
            'message', COALESCE(v_message, 'Sales order could not be saved'),
            'sm_id', NULL
        );
    END;

    SET p_sm_id = NULL;
    SET p_result = NULL;

    IF p_filters IS NULL
       OR JSON_TYPE(p_filters) <> 'OBJECT'
       OR p_items IS NULL
       OR JSON_TYPE(p_items) <> 'ARRAY'
       OR p_current_datetime IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30001,
                MESSAGE_TEXT = 'Sales filters must be an object, items an array, and current datetime supplied';
    END IF;

    SET v_customer_id = JSON_VALUE(p_filters, '$.cust_id');
    SET v_branch_id = COALESCE(
        JSON_VALUE(p_filters, '$.branch'),
        JSON_VALUE(p_filters, '$.branch_id'));
    SET v_user_id = JSON_VALUE(p_filters, '$.sm_userid');
    SET v_session_id = COALESCE(
        JSON_VALUE(p_filters, '$.sessionId'),
        JSON_VALUE(p_filters, '$.sm_sales_sessionid'));
    SET v_sm_delivery_status = COALESCE(
        JSON_VALUE(p_filters, '$.sm_delivery_status'), 0);
    SET v_sm_order_type = COALESCE(JSON_VALUE(p_filters, '$.sm_order_type'), 1);
    SET v_sm_payment_type = COALESCE(JSON_VALUE(p_filters, '$.sm_payment_type'), 0);
    SET v_sm_is_inter_stock_transfer_invoice = COALESCE(
        JSON_VALUE(p_filters, '$.sm_is_inter_stock_transfer_invoice'), 0);
    SET v_sm_latitude = JSON_VALUE(p_filters, '$.sm_latitude');
    SET v_sm_longitude = JSON_VALUE(p_filters, '$.sm_longitude');
    SET v_sm_note = JSON_VALUE(p_filters, '$.sm_specialnote');
    SET v_tax_method = JSON_VALUE(p_filters, '$.branch_tax_method');
    SET v_tax_inclusive = JSON_VALUE(p_filters, '$.branch_tax_inclusive');
    SET v_invoice_prefix = JSON_VALUE(p_filters, '$.sm_prefix');
    SET v_invoice_serial = JSON_VALUE(p_filters, '$.sm_serialNo');
    SET v_invoice_suffix = JSON_VALUE(p_filters, '$.sm_suffix');
    SET v_invoice_no = JSON_VALUE(p_filters, '$.sm_invoice_no');
    SET v_cash_amount = COALESCE(
        JSON_VALUE(p_filters, '$.sm_cash_amt'),
        JSON_VALUE(p_filters, '$.payment.cash_amount'), 0.0000);
    SET v_cheque_amount = COALESCE(
        JSON_VALUE(p_filters, '$.sm_chq_amt'),
        JSON_VALUE(p_filters, '$.payment.cheque_amount'), 0.0000);
    SET v_card_amount = COALESCE(
        JSON_VALUE(p_filters, '$.sm_card_amt'),
        JSON_VALUE(p_filters, '$.payment.card_amount'), 0.0000);
    SET v_wallet_amount = COALESCE(
        JSON_VALUE(p_filters, '$.sm_wallet_amt'),
        JSON_VALUE(p_filters, '$.payment.wallet_amount'), 0.0000);
    SET v_cheque_no = COALESCE(
        JSON_VALUE(p_filters, '$.sm_chq_no'),
        JSON_VALUE(p_filters, '$.payment.cheque_no'));
    SET v_cheque_date = COALESCE(
        JSON_VALUE(p_filters, '$.sm_chq_date'),
        JSON_VALUE(p_filters, '$.payment.cheque_date'));
    SET v_cheque_bank = COALESCE(
        JSON_VALUE(p_filters, '$.sm_bank'),
        JSON_VALUE(p_filters, '$.payment.cheque_bank'));
    SET v_card_no = COALESCE(
        JSON_VALUE(p_filters, '$.sm_card_no'),
        JSON_VALUE(p_filters, '$.payment.card_no'));
    SET v_ack_sales = COALESCE(JSON_VALUE(p_filters, '$.acknowledgement.salesTick'), 0);
    SET v_ack_account = COALESCE(JSON_VALUE(p_filters, '$.acknowledgement.accountTick'), 0);
    SET v_ack_delivery = COALESCE(JSON_VALUE(p_filters, '$.acknowledgement.deliveryTick'), 0);
    SET v_item_count = JSON_LENGTH(p_items);
    SET v_now = p_current_datetime;

    IF v_customer_id IS NULL
       OR v_branch_id IS NULL
       OR v_user_id IS NULL
       OR v_session_id IS NULL
       OR v_tax_method IS NULL
       OR v_tax_inclusive IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30002,
                MESSAGE_TEXT = 'Required sales customer, branch, user, session, and tax fields are missing';
    END IF;

    IF v_tax_method NOT IN (0, 1, 2)
       OR v_tax_inclusive NOT IN (0, 1) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30003,
                MESSAGE_TEXT = 'Unsupported branch tax configuration';
    END IF;

    IF v_item_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30004,
                MESSAGE_TEXT = 'Sales order must contain at least one item';
    END IF;

    IF v_cash_amount < 0 OR v_cheque_amount < 0
       OR v_card_amount < 0 OR v_wallet_amount < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30005,
                MESSAGE_TEXT = 'Sales payment amounts cannot be negative';
    END IF;

    START TRANSACTION;

    SELECT cust_id, cust_type, cust_state
    INTO v_found_customer_id, v_price_class, v_customer_state
    FROM tbl_customer
    WHERE cust_id = v_customer_id
    FOR UPDATE;

    IF v_found_customer_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30006,
                MESSAGE_TEXT = 'Customer does not exist';
    END IF;

    SELECT branch_id, branch_state_id
    INTO v_found_branch_id, v_branch_state
    FROM tbl_branch
    WHERE branch_id = v_branch_id
    FOR UPDATE;

    IF v_found_branch_id IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30007,
                MESSAGE_TEXT = 'Branch does not exist';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM tbl_sales_master
        WHERE sm_sales_sessionid = v_session_id
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30008,
                MESSAGE_TEXT = 'Sales session id exists';
    END IF;

    IF v_invoice_no IS NOT NULL AND EXISTS (
        SELECT 1
        FROM tbl_sales_master
        WHERE sm_invoice_no = v_invoice_no
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MYSQL_ERRNO = 30009,
                MESSAGE_TEXT = 'Sales invoice number already exists';
    END IF;

    SELECT COALESCE(MAX(ss_decimal_accuracy), 2)
    INTO v_decimal_accuracy
    FROM tbl_system_settings;

    INSERT INTO tbl_sales_master (
        sm_refno, cust_id, branch_id, sm_total, sm_discount_rate,
        sm_discount_amount, sm_netamount, sm_date, sm_userid,
        sm_specialnote, sm_delivery_status, sm_latitude, sm_longitude,
        sm_processed_date, sm_last_updated_date, sm_sales_sessionid,
        sm_order_type, sm_payment_type, branch_tax_method,
        branch_tax_inclusive, sm_prefix, sm_serialNo, sm_suffix,
        sm_invoice_no, sm_price_class, sm_type, sm_roundoff,
        sm_is_inter_stock_transfer_invoice
    ) VALUES (
        0, v_customer_id, v_branch_id, 0.00, 0.00, 0.00, 0.0000,
        v_now, v_user_id, v_sm_note, v_sm_delivery_status,
        v_sm_latitude, v_sm_longitude, v_now, v_now, v_session_id,
        v_sm_order_type, v_sm_payment_type, v_tax_method,
        v_tax_inclusive, v_invoice_prefix, v_invoice_serial,
        v_invoice_suffix, v_invoice_no, v_price_class, 1, 0.00,
        v_sm_is_inter_stock_transfer_invoice
    );

    SET p_sm_id = LAST_INSERT_ID();

    WHILE v_item_index < v_item_count DO
        SET v_item_json = JSON_EXTRACT(p_items, CONCAT('$[', v_item_index, ']'));
        SET v_row_no = COALESCE(JSON_VALUE(v_item_json, '$.row_no'), v_item_index);
        SET v_input_itbs_id = JSON_VALUE(v_item_json, '$.itbs_id');
        SET v_itbh_id = JSON_VALUE(v_item_json, '$.itbh_id');
        SET v_sio_id = JSON_VALUE(v_item_json, '$.sio_id');
        SET v_itbs_id = v_input_itbs_id;
        SET v_item_qty = JSON_VALUE(v_item_json, '$.si_qty');
        SET v_item_foc = COALESCE(JSON_VALUE(v_item_json, '$.si_foc'), 0);
        SET v_item_org_price = COALESCE(JSON_VALUE(v_item_json, '$.si_org_price'), 0.00);
        SET v_item_price = JSON_VALUE(v_item_json, '$.si_price');
        SET v_discount_rate = COALESCE(JSON_VALUE(v_item_json, '$.si_discount_rate'), 0.00);
        SET v_si_itm_type = COALESCE(JSON_VALUE(v_item_json, '$.si_itm_type'), 0);
        SET v_item_name = JSON_VALUE(v_item_json, '$.itm_name');
        SET v_item_code = JSON_VALUE(v_item_json, '$.itm_code');
        SET v_itm_id = NULL;
        SET v_itm_type = 0;
        SET v_item_tax_rate = 0.00;
        SET v_item_cess_rate = 0.00;
        SET v_item_commission = 0.00;
        SET v_closing_stock = NULL;
        SET v_item_cgst = 0.00;
        SET v_item_sgst = 0.00;
        SET v_item_igst = 0.00;

        IF v_item_qty IS NULL OR v_item_qty <= 0
           OR v_item_price IS NULL OR v_item_foc < 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MYSQL_ERRNO = 30010,
                    MESSAGE_TEXT = 'Each sales item requires positive si_qty, si_price, and non-negative si_foc';
        END IF;

        IF v_si_itm_type = 4 THEN
            SET v_item_name = COALESCE(v_item_name, '');
            SET v_item_code = '0000000000000';
            SET v_item_commission = 6.00;
        ELSE
            SET v_itbs_id = NULL;
            SET v_itm_type = NULL;
            SELECT
                stock.itbs_id,
                stock.itm_id,
                item.itm_type,
                stock.itm_code,
                stock.itm_name,
                stock.itm_commision,
                tax.tp_tax_percentage,
                tax.tp_cess,
                COALESCE(stock.itbs_stock, 0)
            INTO
                v_itbs_id,
                v_itm_id,
                v_itm_type,
                v_item_code,
                v_item_name,
                v_item_commission,
                v_item_tax_rate,
                v_item_cess_rate,
                v_closing_stock
            FROM tbl_itembranch_stock AS stock
            INNER JOIN tbl_item_master AS item
                ON item.itm_id = stock.itm_id
            INNER JOIN tbl_tax_profile AS tax
                ON tax.tp_tax_code = stock.tp_tax_code
            WHERE stock.itbs_id = v_input_itbs_id
              AND stock.branch_id = v_branch_id
            FOR UPDATE;

            IF v_itbs_id IS NULL THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 30011,
                        MESSAGE_TEXT = 'Sales item stock does not exist in the selected branch';
            END IF;
        END IF;

        SET v_calculated_price = v_item_price;
        IF v_tax_method IN (1, 2) AND v_tax_inclusive = 1 THEN
            IF v_item_cess_rate > 0 THEN
                SET v_calculated_price =
                    (10000 * v_calculated_price)
                    / (10000 + (100 * v_item_tax_rate)
                              + (v_item_tax_rate * v_item_cess_rate));
            ELSE
                SET v_calculated_price =
                    v_calculated_price / (1 + (v_item_tax_rate / 100));
                IF v_tax_method = 2 THEN
                    SET v_item_cess_rate = 0.00;
                END IF;
            END IF;
        END IF;

        SET v_item_total = v_calculated_price * v_item_qty;
        IF v_tax_method = 0 THEN
            SET v_item_total = ROUND(v_item_total, v_decimal_accuracy);
        END IF;
        SET v_discount_amount = (v_item_total * v_discount_rate) / 100;
        SET v_item_tax_excluded = v_item_total - v_discount_amount;
        IF v_tax_method = 0 THEN
            SET v_item_tax_amount = 0.00;
            SET v_item_net_amount = ROUND(v_item_tax_excluded, v_decimal_accuracy);
        ELSE
            SET v_item_tax_amount =
                (v_item_tax_excluded * v_item_tax_rate / 100)
                * (1 + (v_item_cess_rate / 100));
            SET v_item_net_amount = v_item_tax_excluded + v_item_tax_amount;
        END IF;

        IF v_tax_method = 2 THEN
            IF v_customer_state = v_branch_state THEN
                SET v_item_cgst = ROUND(v_item_tax_rate / 2, v_decimal_accuracy);
                SET v_item_sgst = ROUND(v_item_tax_rate / 2, v_decimal_accuracy);
            ELSE
                SET v_item_igst = v_item_tax_rate;
            END IF;
        END IF;

        SET v_item_commission_amount =
            ROUND(v_item_net_amount * v_item_commission / 100, v_decimal_accuracy);

        INSERT INTO tbl_sales_items (
            sm_id, row_no, itbs_id, itm_code, itm_name, itm_batchno,
            si_org_price, si_price, si_qty, si_total, si_discount_rate,
            si_discount_amount, si_net_amount, si_foc, si_approval_status,
            itm_commision, itm_commisionamt, ofr_id, ofritm_id, si_itm_type,
            si_item_tax, si_item_cgst, si_item_sgst, si_item_igst,
            si_item_utgst, si_item_cess, si_tax_excluded_total,
            si_tax_amount, itm_type, sio_id, itbh_id
        ) VALUES (
            p_sm_id, v_row_no, v_itbs_id, v_item_code, v_item_name, 0,
            v_item_org_price, v_item_price, v_item_qty, v_item_total,
            v_discount_rate, v_discount_amount, v_item_net_amount,
            v_item_foc, COALESCE(JSON_VALUE(v_item_json, '$.si_approval_status'), 0),
            v_item_commission, v_item_commission_amount,
            COALESCE(JSON_VALUE(v_item_json, '$.ofr_id'), 0),
            COALESCE(JSON_VALUE(v_item_json, '$.ofritm_id'), 0),
            v_si_itm_type, v_item_tax_rate, v_item_cgst, v_item_sgst,
            v_item_igst, 0.00, v_item_cess_rate, v_item_tax_excluded,
            v_item_tax_amount, v_itm_type, v_sio_id, v_itbh_id
        );
        UPDATE tbl_sales_items_order 
            SET sio_status = IF(v_sm_is_inter_stock_transfer_invoice = 1, 6, 8) 
            WHERE sio_id = v_sio_id;

        IF v_si_itm_type NOT IN (1, 3, 4) AND v_itm_type = 1 THEN
            SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
            INTO v_closing_stock
            FROM tbl_stock_transactions
            WHERE itbs_id = v_itbs_id;

            SET v_closing_stock = v_closing_stock - v_item_qty - v_item_foc;

            INSERT INTO tbl_stock_transactions (
                itbs_id, action_type, action_ref_id, user_id, narration,
                dr_qty, cr_qty, closing_stock, date, is_reconciliation
            ) VALUES (
                v_itbs_id, 1, p_sm_id, v_user_id,
                CONCAT('Sold ', v_item_qty + v_item_foc, ' ',
                       COALESCE(v_item_name, ''), ' in order #', p_sm_id),
                v_item_qty + v_item_foc, 0, v_closing_stock, v_now, 0
            );

            SELECT COALESCE(SUM(cr_qty - dr_qty), 0)
            INTO v_closing_stock
            FROM tbl_stock_transactions
            WHERE itbs_id = v_itbs_id;

            UPDATE tbl_itembranch_stock
            SET itbs_stock = v_closing_stock,
                itm_last_update_date = v_now
            WHERE itbs_id = v_itbs_id;

            IF v_itbh_id IS NOT NULL AND v_itbh_id > 0 THEN
                UPDATE tbl_item_batchbranch
                SET ibhb_qty = GREATEST(
                    COALESCE(ibhb_qty, 0) - v_item_qty - v_item_foc,
                    0
                )
                WHERE itbh_id = v_itbh_id
                  AND branch_id = v_branch_id
                  AND ibhb_qty >= v_item_qty + v_item_foc;

                IF ROW_COUNT() <> 1 THEN
                    SIGNAL SQLSTATE '45000'
                        SET MYSQL_ERRNO = 30017,
                            MESSAGE_TEXT = 'Sales item batch branch stock is insufficient';
                END IF;

                DELETE FROM tbl_item_batchbranch
                WHERE itbh_id = v_itbh_id
                  AND branch_id = v_branch_id
                  AND ibhb_qty = 0;

                UPDATE tbl_item_batch
                SET itbh_currentqty =
                    COALESCE(itbh_currentqty, 0) - v_item_qty - v_item_foc
                WHERE itbh_id = v_itbh_id
                  AND branch_id = v_branch_id
                  AND itbs_id = v_itbs_id
                  AND itbh_currentqty >= v_item_qty + v_item_foc;

                IF ROW_COUNT() = 0 THEN
                    SIGNAL SQLSTATE '45000'
                        SET MYSQL_ERRNO = 30013,
                            MESSAGE_TEXT = 'Sales item batch does not exist or has insufficient stock for the selected branch';
                END IF;
            END IF;

            IF v_sio_id IS NOT NULL AND v_sio_id > 0 THEN
                IF v_itbh_id IS NULL OR v_itbh_id <= 0 THEN
                    SIGNAL SQLSTATE '45000'
                        SET MYSQL_ERRNO = 30014,
                            MESSAGE_TEXT = 'A batch id is required to reduce the sales order item reservation';
                END IF;

                SET v_reserve_remaining = v_item_qty + v_item_foc;
                IF v_reserve_remaining > 0 THEN
                    SET v_reserve_id = NULL;
                    SET v_reserved_qty = NULL;

                    SELECT itbsr_id, itbsr_qty
                    INTO v_reserve_id, v_reserved_qty
                    FROM tbl_item_batchstock_reserve
                    WHERE sio_id = v_sio_id
                      AND itbh_id = v_itbh_id
                    ORDER BY itbsr_id
                    LIMIT 1
                    FOR UPDATE;

                    IF v_reserve_id IS NULL
                       OR v_reserved_qty IS NULL
                       OR v_reserved_qty <= 0 THEN
                        SIGNAL SQLSTATE '45000'
                            SET MYSQL_ERRNO = 30015,
                                MESSAGE_TEXT = 'Sales order item reservation is missing or has insufficient quantity';
                    END IF;

                    SET v_reserve_to_consume =
                        LEAST(v_reserve_remaining, v_reserved_qty);

                    UPDATE tbl_item_batchstock_reserve
                    SET itbsr_qty = itbsr_qty - v_reserve_to_consume
                    WHERE itbsr_id = v_reserve_id
                      AND itbsr_qty >= v_reserve_to_consume;

                    IF ROW_COUNT() <> 1 THEN
                        SIGNAL SQLSTATE '45000'
                            SET MYSQL_ERRNO = 30016,
                                MESSAGE_TEXT = 'Sales order item reservation quantity could not be reduced';
                    END IF;

                    DELETE FROM tbl_item_batchstock_reserve
                    WHERE itbsr_id = v_reserve_id
                      AND itbsr_qty = 0;

/*delete row from table tbl_item_batchbranch when qty is 0*/
                    DELETE FROM tbl_item_batchbranch
                    WHERE itbh_id = v_itbh_id
                      AND branch_id = v_branch_id
                      AND ibhb_qty = 0;

                    SET v_reserve_remaining =
                        v_reserve_remaining - v_reserve_to_consume;
                END IF;
            END IF;
        END IF;

        IF v_itm_type = 3 AND v_si_itm_type NOT IN (1, 3, 4) THEN
            SET v_coupon_qty = NULL;
            SELECT cpn_qty
            INTO v_coupon_qty
            FROM tbl_coupon_master
            WHERE cpn_itm_id = v_itm_id
            LIMIT 1;

            IF v_coupon_qty IS NULL THEN
                SIGNAL SQLSTATE '45000'
                    SET MYSQL_ERRNO = 30012,
                        MESSAGE_TEXT = 'Coupon quantity is missing for the package item';
            END IF;

            INSERT INTO tbl_customer_packages (
                cust_id, sm_id, itbs_id, package_total_count,
                package_current_count, package_date
            ) VALUES (
                v_customer_id, p_sm_id, v_itbs_id,
                v_coupon_qty * v_item_qty, v_coupon_qty * v_item_qty,
                DATE(v_now)
            );
        END IF;

        SET v_total = v_total + v_item_total;
        SET v_discount_total = v_discount_total + v_discount_amount;
        SET v_tax_excluded_total = v_tax_excluded_total + v_item_tax_excluded;
        SET v_tax_total = v_tax_total + v_item_tax_amount;
        SET v_net_total = v_net_total + v_item_net_amount;
        SET v_item_index = v_item_index + 1;
    END WHILE;

    SET v_net_total = ROUND(v_net_total, v_decimal_accuracy);
    SET v_tax_excluded_total = ROUND(v_tax_excluded_total, v_decimal_accuracy);
    SET v_discount_total = ROUND(v_discount_total, v_decimal_accuracy);
    SET v_tax_total = ROUND(v_tax_total, v_decimal_accuracy);
    IF v_tax_excluded_total + v_discount_total <> 0 THEN
        SET v_discount_percent = ROUND(
            v_discount_total * 100 / (v_tax_excluded_total + v_discount_total),
            v_decimal_accuracy);
    END IF;

    UPDATE tbl_sales_master
    SET sm_refno = p_sm_id,
        sm_total = v_total,
        sm_discount_rate = v_discount_percent,
        sm_discount_amount = v_discount_total,
        sm_netamount = v_net_total,
        sm_tax_excluded_amt = v_tax_excluded_total,
        sm_tax_amount = v_tax_total
    WHERE sm_id = p_sm_id;

    SET v_paid_amount = ROUND(
        v_cash_amount + v_cheque_amount + v_card_amount + v_wallet_amount,
        v_decimal_accuracy);
    SET v_balance = v_net_total - v_paid_amount;

    SELECT COALESCE(SUM(dr - cr), 0.0000)
    INTO v_opening_balance
    FROM tbl_transactions
    WHERE partner_id = v_customer_id
      AND partner_type = 1
      AND branch_id = v_branch_id;

    INSERT INTO tbl_transactions (
        session_id, action_type, action_ref_id, partner_id, partner_type,
        branch_id, user_id, narration, dr, cr, date, closing_balance
    ) VALUES (
        CAST(v_session_id AS CHAR), 1, p_sm_id, v_customer_id, 1,
        v_branch_id, v_user_id,
        CONCAT('Order #', p_sm_id, ' is placed with net amount ', v_net_total),
        v_net_total, 0.0000, v_now, v_opening_balance + v_net_total
    );

    IF v_wallet_amount > 0 THEN
        SELECT COALESCE(SUM(dr - cr), 0.0000)
        INTO v_opening_balance
        FROM tbl_transactions
        WHERE partner_id = v_customer_id
          AND partner_type = 1
          AND branch_id = v_branch_id;

        INSERT INTO tbl_transactions (
            session_id, action_type, partner_id, partner_type, branch_id,
            user_id, narration, dr, cr, date, closing_balance
        ) VALUES (
            CAST(v_session_id AS CHAR), 5, v_customer_id, 1, v_branch_id,
            v_user_id,
            CONCAT('Withdrawn ', v_wallet_amount,
                   ' from Wallet for clearing the Order #', p_sm_id),
            v_wallet_amount, 0.0000, v_now, v_opening_balance + v_wallet_amount
        );
    END IF;

    IF v_paid_amount > 0 THEN
        SELECT COALESCE(SUM(dr - cr), 0.0000)
        INTO v_opening_balance
        FROM tbl_transactions
        WHERE partner_id = v_customer_id
          AND partner_type = 1
          AND branch_id = v_branch_id;

        INSERT INTO tbl_transactions (
            session_id, action_type, action_ref_id, partner_id, partner_type,
            branch_id, user_id, narration, cash_amt, wallet_amt, card_amt,
            card_no, cheque_amt, cheque_no, cheque_date, cheque_bank,
            dr, cr, date, closing_balance
        ) VALUES (
            CAST(v_session_id AS CHAR), 1, p_sm_id, v_customer_id, 1,
            v_branch_id, v_user_id,
            CONCAT('Paid ', v_paid_amount, ' for Order #', p_sm_id),
            v_cash_amount, v_wallet_amount, v_card_amount, v_card_no,
            v_cheque_amount, v_cheque_no, v_cheque_date, v_cheque_bank,
            0.0000, v_paid_amount, v_now, v_opening_balance - v_paid_amount
        );
    END IF;

    UPDATE tbl_customer
    SET cust_last_updated_date = v_now,
        cust_amount = (
            SELECT COALESCE(SUM(dr - cr), 0.00)
            FROM tbl_transactions
            WHERE partner_id = v_customer_id
              AND partner_type = 1
        )
    WHERE cust_id = v_customer_id;

    UPDATE tbl_transactions
    SET last_updated_date = v_now
    WHERE action_type = 1
      AND action_ref_id = p_sm_id;

    INSERT INTO tbl_order_approve (
        sm_id, oa_sales_id, oa_account_id, oa_delivery_id,
        oa_sales_status, oa_account_status, oa_delivery_status,
        oa_sales_date, oa_account_date, oa_delivery_date
    ) VALUES (
        p_sm_id,
        IF(v_ack_sales = 1, v_user_id, 0),
        IF(v_ack_account = 1, v_user_id, 0),
        IF(v_ack_delivery = 1, v_user_id, 0),
        IF(v_ack_sales = 1, 1, 0),
        IF(v_ack_account = 1, 1, 0),
        IF(v_ack_delivery = 1, 1, 0),
        IF(v_ack_sales = 1, v_now, NULL),
        IF(v_ack_account = 1, v_now, NULL),
        IF(v_ack_delivery = 1, v_now, NULL)
    );

    COMMIT;
    SET p_result = JSON_OBJECT(
        'success', TRUE,
        'error_code', 0,
        'message', 'Sales order saved successfully',
        'sm_id', p_sm_id,
        'item_count', v_item_count,
        'total', v_total,
        'discount_amount', v_discount_total,
        'tax_amount', v_tax_total,
        'net_amount', v_net_total,
        'paid_amount', v_paid_amount,
        'balance', v_balance
    );
END$$

DELIMITER ;
