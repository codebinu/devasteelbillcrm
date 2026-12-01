-- usp_CalculateBOMRequiredQty: the single place where the raw-material (BOM item) quantity needed for a finished-goods quantity is worked
-- out from the ACTUAL purchase batch the user selected while reserving stock for production. Read-only: nothing in tbl_item_batch,
-- tbl_item_master or any other table is written.
--
-- Inputs : p_batch_id          tbl_item_batch.itbh_id of the selected raw-material batch (the BOM item is the batch's item)
--          p_finished_item_id  tbl_item_master.itm_id of the finished good being produced
--          p_finished_qty      finished-goods quantity this batch is to cover, in the finished good's sales UOM (itsv_uom_sales)
-- Output : one row: CalculationMode (AUTO / MANUAL / NULL on error), RequiredQty (BOM item's sales UOM; NULL for MANUAL and ERROR),
--          RequiredUOM (BOM item's sales UOM name), MeterKG (kg per metre of the batch, Cases 1 and 2 only), Status (SUCCESS / ERROR), Message.
--
-- Units are never hard-coded by id. A UOM's category comes from tbl_item_uom_type (Length, Area, Weight, Count) and its conversion
-- factor from tbl_item_uom.tum_convertion_fac relative to the category's default UOM (tbl_item_uom_type.tum_id): qty x factor / default factor.
-- The default UOM of Length, Area and Weight must be metre, square metre and kilogram; otherwise the calculation returns an ERROR.
--
-- Automatic cases (everything else is MANUAL, which is a supported workflow and not an error):
--   1. finished Area (SQMT)    + BOM Weight (KG): MeterKG = batch kg / (pieces x batch length m);  qty = MeterKG / width m x finished qty
--   2. finished Length (METER) + BOM Weight (KG): MeterKG as above;                                qty = MeterKG x finished qty
--   3. finished Weight         + BOM Weight:      qty = finished qty (converted between weight UOMs when they differ)
--   4. finished Count (NOS)    + BOM Count:       qty = finished qty (converted between count UOMs when they differ)
--   Override: a finished good whose UOM name is KGS or NOS (any BOM item UOM) skips the cases above: qty = SUM(tbl_item_master_bom.itmbi_qty) x finished qty,
--   in the BOM item's sales UOM, MeterKG NULL. The application then applies no extra BOM multiplier for these goods.
--
-- Batch measurements (tbl_item_batch has one UOM column, tum_id, and it is not a weight or count unit):
--   itbh_kg        Total KG of the batch (the purchase screen's "Total KG" field)       -> used as KG
--   itbh_no_piece  number of pieces                                                     -> used as NOS
--   itbh_length    length per piece, in the linear unit of the batch UOM (the purchase screen's rule):
--                  Length UOM -> converted with its factor; Area UOM (SQFT ...) -> linear factor = SQRT(area factor); any other UOM -> metres.
-- Finished width: tbl_item_master.itsv_spec_width -> tbl_item_master_spe_values.itsv_name, text such as 1.10M, 1100MM, 110CM, 3.6FT or 43".
--   A value without a unit is metres and must be below 10 (a larger bare number is ambiguous).
--
-- Run once on the application database (MariaDB 10.2+ / MySQL 8). If your SQL client does not support DELIMITER, run only the
-- CREATE PROCEDURE ... END block as a single statement.

DELIMITER $$

DROP PROCEDURE IF EXISTS `usp_CalculateBOMRequiredQty`$$

CREATE PROCEDURE `usp_CalculateBOMRequiredQty`(
    IN p_batch_id INT,
    IN p_finished_item_id INT,
    IN p_finished_qty DECIMAL(18, 6)
)
    READS SQL DATA
    SQL SECURITY INVOKER
main: BEGIN
    DECLARE v_found TINYINT DEFAULT 1;
    DECLARE v_errno INT;
    DECLARE v_text VARCHAR(400);

    DECLARE v_mode VARCHAR(10) DEFAULT NULL;
    DECLARE v_status VARCHAR(10) DEFAULT 'SUCCESS';
    DECLARE v_msg VARCHAR(500) DEFAULT '';
    DECLARE v_required DECIMAL(36, 12) DEFAULT NULL;
    DECLARE v_bom_qty DECIMAL(36, 12) DEFAULT NULL;
    DECLARE v_meter_kg DECIMAL(36, 12) DEFAULT NULL;
    DECLARE v_required_uom VARCHAR(100) DEFAULT NULL;

    DECLARE v_batch_no VARCHAR(50);
    DECLARE v_batch_itbs INT;
    DECLARE v_batch_status INT;
    DECLARE v_batch_tum INT;
    DECLARE v_batch_kg DECIMAL(36, 12);
    DECLARE v_batch_pieces DECIMAL(36, 12);
    DECLARE v_batch_length DECIMAL(36, 12);
    DECLARE v_bom_item INT;

    DECLARE v_fg_tum INT;
    DECLARE v_bom_tum INT;
    DECLARE v_width_text VARCHAR(255);

    DECLARE v_fg_name VARCHAR(100);
    DECLARE v_fg_kind VARCHAR(10);
    DECLARE v_fg_f2d DECIMAL(36, 12);
    DECLARE v_fg_def_name VARCHAR(100);
    DECLARE v_bom_name VARCHAR(100);
    DECLARE v_bom_kind VARCHAR(10);
    DECLARE v_bom_f2d DECIMAL(36, 12);
    DECLARE v_bom_def_name VARCHAR(100);
    DECLARE v_b_kind VARCHAR(10);
    DECLARE v_b_f2d DECIMAL(36, 12);

    DECLARE v_scenario TINYINT DEFAULT 0;
    DECLARE v_fg_std DECIMAL(36, 12);
    DECLARE v_length_m DECIMAL(36, 12);
    DECLARE v_width_m DECIMAL(36, 12);
    DECLARE v_wt VARCHAR(255);
    DECLARE v_wnum VARCHAR(255);
    DECLARE v_wunit VARCHAR(255);
    DECLARE v_wfac DECIMAL(36, 12);
    DECLARE v_req_std DECIMAL(36, 12);

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_found = 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_errno = MYSQL_ERRNO, v_text = MESSAGE_TEXT;
        SELECT NULL AS CalculationMode, NULL AS RequiredQty, v_required_uom AS RequiredUOM, NULL AS MeterKG, 'ERROR' AS Status,
               LEFT(CONCAT('The requirement could not be calculated (database error ', COALESCE(v_errno, 0), ': ', COALESCE(v_text, ''), ').'), 500) AS Message;
    END;

    calc: BEGIN
        IF p_batch_id IS NULL OR p_batch_id <= 0 THEN
            SET v_status = 'ERROR', v_msg = 'Select a purchase batch.';
            LEAVE calc;
        END IF;
        IF p_finished_item_id IS NULL OR p_finished_item_id <= 0 THEN
            SET v_status = 'ERROR', v_msg = 'The finished item is missing.';
            LEAVE calc;
        END IF;
        IF p_finished_qty IS NULL OR p_finished_qty <= 0 THEN
            SET v_status = 'ERROR', v_msg = 'The finished quantity must be greater than zero.';
            LEAVE calc;
        END IF;

        -- Selected batch and the item it belongs to (the BOM item).
        SET v_found = 1;
        SELECT b.itbh_no, b.itbs_id, IFNULL(b.itbh_status, 1), b.tum_id, b.itbh_kg, b.itbh_no_piece, b.itbh_length, tis.itm_id
          INTO v_batch_no, v_batch_itbs, v_batch_status, v_batch_tum, v_batch_kg, v_batch_pieces, v_batch_length, v_bom_item
          FROM tbl_item_batch b
          LEFT JOIN tbl_itembranch_stock tis ON tis.itbs_id = b.itbs_id
         WHERE b.itbh_id = p_batch_id
         LIMIT 1;
        IF v_found = 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('Purchase batch ', p_batch_id, ' was not found.');
            LEAVE calc;
        END IF;
        IF v_batch_status <> 1 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('Batch ', COALESCE(v_batch_no, p_batch_id), ' is not active.');
            LEAVE calc;
        END IF;
        IF v_bom_item IS NULL OR v_bom_item <= 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('Batch ', COALESCE(v_batch_no, p_batch_id), ' is not linked to a stocked item.');
            LEAVE calc;
        END IF;

        SET v_found = 1;
        SELECT m.itsv_uom_sales, w.itsv_name
          INTO v_fg_tum, v_width_text
          FROM tbl_item_master m
          LEFT JOIN tbl_item_master_spe_values w ON w.itsv_id = m.itsv_spec_width
         WHERE m.itm_id = p_finished_item_id
         LIMIT 1;
        IF v_found = 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('Finished item ', p_finished_item_id, ' was not found.');
            LEAVE calc;
        END IF;

        SET v_found = 1;
        SELECT m.itsv_uom_sales
          INTO v_bom_tum
          FROM tbl_item_master m
         WHERE m.itm_id = v_bom_item
         LIMIT 1;
        IF v_found = 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('The BOM item of batch ', COALESCE(v_batch_no, p_batch_id), ' was not found.');
            LEAVE calc;
        END IF;

        SET v_found = 1;
        SELECT 1 INTO v_found
          FROM tbl_item_master_bom bm
         WHERE bm.itm_id_output = p_finished_item_id AND bm.itm_id_input = v_bom_item AND bm.itmbi_type = 1
         LIMIT 1;
        IF v_found = 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('The item of batch ', COALESCE(v_batch_no, p_batch_id), ' is not a BOM component of the finished item.');
            LEAVE calc;
        END IF;

        -- Finished goods UOM: category, name and conversion factor to the category's default UOM.
        SET v_found = 1;
        SELECT u.tum_name, UPPER(TRIM(t.tumt_name)), u.tum_convertion_fac / d.tum_convertion_fac, d.tum_name
          INTO v_fg_name, v_fg_kind, v_fg_f2d, v_fg_def_name
          FROM tbl_item_uom u
          LEFT JOIN tbl_item_uom_type t ON t.tumt_id = u.tum_type_id
          LEFT JOIN tbl_item_uom d ON d.tum_id = t.tum_id AND d.tum_convertion_fac > 0
         WHERE u.tum_id = v_fg_tum AND u.tum_convertion_fac > 0
         LIMIT 1;
        IF v_fg_tum IS NULL OR v_found = 0 THEN
            SET v_status = 'ERROR', v_msg = 'The finished item has no valid sales UOM.';
            LEAVE calc;
        END IF;

        -- BOM item UOM, the unit the required quantity is returned in.
        SET v_found = 1;
        SELECT u.tum_name, UPPER(TRIM(t.tumt_name)), u.tum_convertion_fac / d.tum_convertion_fac, d.tum_name
          INTO v_bom_name, v_bom_kind, v_bom_f2d, v_bom_def_name
          FROM tbl_item_uom u
          LEFT JOIN tbl_item_uom_type t ON t.tumt_id = u.tum_type_id
          LEFT JOIN tbl_item_uom d ON d.tum_id = t.tum_id AND d.tum_convertion_fac > 0
         WHERE u.tum_id = v_bom_tum AND u.tum_convertion_fac > 0
         LIMIT 1;
        IF v_bom_tum IS NULL OR v_found = 0 THEN
            SET v_status = 'ERROR', v_msg = 'The BOM item has no valid sales UOM.';
            LEAVE calc;
        END IF;
        SET v_required_uom = v_bom_name;

        -- Finished good in KGS or NOS: the BOM quantity per finished unit is tbl_item_master_bom.itmbi_qty itself (summed when the BOM lists the item
        -- on more than one line), scaled only by the finished quantity. No UOM conversion and no batch measurement is involved.
        IF UPPER(TRIM(v_fg_name)) IN ('KGS', 'NOS') THEN
            SET v_found = 1, v_bom_qty = NULL;
            SELECT SUM(bm.itmbi_qty)
              INTO v_bom_qty
              FROM tbl_item_master_bom bm
             WHERE bm.itm_id_output = p_finished_item_id AND bm.itm_id_input = v_bom_item AND bm.itmbi_type = 1;
            IF v_bom_qty IS NULL OR v_bom_qty <= 0 THEN
                SET v_status = 'ERROR', v_msg = CONCAT('The BOM quantity (itmbi_qty) of the item of batch ', COALESCE(v_batch_no, p_batch_id), ' is not set.');
                LEAVE calc;
            END IF;
            SET v_required = v_bom_qty * p_finished_qty, v_mode = 'AUTO';
            LEAVE calc;
        END IF;

        IF v_fg_kind = 'AREA' AND v_bom_kind = 'WEIGHT' THEN
            SET v_scenario = 1;
        ELSEIF v_fg_kind = 'LENGTH' AND v_bom_kind = 'WEIGHT' THEN
            SET v_scenario = 2;
        ELSEIF v_fg_kind = 'WEIGHT' AND v_bom_kind = 'WEIGHT' THEN
            SET v_scenario = 3;
        ELSEIF v_fg_kind = 'COUNT' AND v_bom_kind = 'COUNT' THEN
            SET v_scenario = 4;
        END IF;

        IF v_scenario = 0 THEN
            SET v_mode = 'MANUAL',
                v_msg = CONCAT('Manual quantity required: ', v_fg_name, ' to ', v_bom_name, ' has no automatic calculation. Enter the quantity in ', v_bom_name, '.');
            LEAVE calc;
        END IF;

        IF v_fg_f2d IS NULL OR v_bom_f2d IS NULL THEN
            SET v_status = 'ERROR', v_msg = 'The default UOM of the unit category is not configured, so the quantities cannot be converted.';
            LEAVE calc;
        END IF;

        -- Cases 3 and 4: no batch measurement is involved.
        IF v_scenario IN (3, 4) THEN
            IF v_scenario = 3 AND UPPER(TRIM(v_bom_def_name)) NOT IN ('KG', 'KGS', 'KILOGRAM', 'KILOGRAMS') THEN
                SET v_status = 'ERROR', v_msg = CONCAT('The default Weight UOM is ', v_bom_def_name, '; it must be kilograms.');
                LEAVE calc;
            END IF;
            SET v_required = p_finished_qty * v_fg_f2d / v_bom_f2d, v_mode = 'AUTO';
            LEAVE calc;
        END IF;

        -- Cases 1 and 2: the standard units are KG, METER and SQMT.
        IF UPPER(TRIM(v_bom_def_name)) NOT IN ('KG', 'KGS', 'KILOGRAM', 'KILOGRAMS') THEN
            SET v_status = 'ERROR', v_msg = CONCAT('The default Weight UOM is ', v_bom_def_name, '; it must be kilograms.');
            LEAVE calc;
        END IF;
        IF v_scenario = 1 AND UPPER(TRIM(v_fg_def_name)) NOT IN ('SQMT', 'SQM', 'SQMTR', 'SQMTRS', 'SQ.MT', 'SQ.M', 'SQ.MTR', 'M2') THEN
            SET v_status = 'ERROR', v_msg = CONCAT('The default Area UOM is ', v_fg_def_name, '; it must be square metres.');
            LEAVE calc;
        END IF;
        IF v_scenario = 2 AND UPPER(TRIM(v_fg_def_name)) NOT IN ('M', 'MT', 'MTR', 'MTRS', 'METER', 'METERS', 'METRE', 'METRES') THEN
            SET v_status = 'ERROR', v_msg = CONCAT('The default Length UOM is ', v_fg_def_name, '; it must be metres.');
            LEAVE calc;
        END IF;

        IF v_batch_kg IS NULL OR v_batch_kg <= 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('Batch ', COALESCE(v_batch_no, p_batch_id), ' has no weight (Total KG).');
            LEAVE calc;
        END IF;
        IF v_batch_pieces IS NULL OR v_batch_pieces <= 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('Batch ', COALESCE(v_batch_no, p_batch_id), ' has no quantity (number of pieces).');
            LEAVE calc;
        END IF;
        IF v_batch_length IS NULL OR v_batch_length <= 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('Batch ', COALESCE(v_batch_no, p_batch_id), ' has no length.');
            LEAVE calc;
        END IF;

        -- Batch length in metres, from the linear unit of the batch UOM.
        SET v_b_kind = NULL, v_b_f2d = NULL;
        IF v_batch_tum IS NOT NULL THEN
            SET v_found = 1;
            SELECT UPPER(TRIM(t.tumt_name)), u.tum_convertion_fac / d.tum_convertion_fac
              INTO v_b_kind, v_b_f2d
              FROM tbl_item_uom u
              LEFT JOIN tbl_item_uom_type t ON t.tumt_id = u.tum_type_id
              LEFT JOIN tbl_item_uom d ON d.tum_id = t.tum_id AND d.tum_convertion_fac > 0
             WHERE u.tum_id = v_batch_tum AND u.tum_convertion_fac > 0
             LIMIT 1;
            IF v_found = 0 THEN
                SET v_b_kind = NULL, v_b_f2d = NULL;
            END IF;
        END IF;
        IF v_b_kind = 'LENGTH' THEN
            IF v_b_f2d IS NULL THEN
                SET v_status = 'ERROR', v_msg = CONCAT('The length of batch ', COALESCE(v_batch_no, p_batch_id), ' cannot be converted to metres: the default Length UOM is not configured.');
                LEAVE calc;
            END IF;
            SET v_length_m = v_batch_length * v_b_f2d;
        ELSEIF v_b_kind = 'AREA' THEN
            IF v_b_f2d IS NULL THEN
                SET v_status = 'ERROR', v_msg = CONCAT('The length of batch ', COALESCE(v_batch_no, p_batch_id), ' cannot be converted to metres: the default Area UOM is not configured.');
                LEAVE calc;
            END IF;
            SET v_length_m = v_batch_length * SQRT(v_b_f2d);
        ELSE
            SET v_length_m = v_batch_length;
        END IF;
        IF v_length_m <= 0 THEN
            SET v_status = 'ERROR', v_msg = CONCAT('Batch ', COALESCE(v_batch_no, p_batch_id), ' has no length.');
            LEAVE calc;
        END IF;

        SET v_meter_kg = v_batch_kg / (v_batch_pieces * v_length_m);
        SET v_fg_std = p_finished_qty * v_fg_f2d;

        IF v_scenario = 2 THEN
            SET v_req_std = v_meter_kg * v_fg_std;
        ELSE
            SET v_wt = TRIM(REPLACE(COALESCE(v_width_text, ''), '&quot;', '"'));
            IF v_wt = '' THEN
                SET v_status = 'ERROR', v_msg = 'The width of the finished item is not configured in the Item Master (Spec Width).';
                LEAVE calc;
            END IF;
            SET v_wnum = REGEXP_SUBSTR(v_wt, '^[0-9]*[.]?[0-9]+');
            IF v_wnum IS NULL OR v_wnum = '' THEN
                SET v_status = 'ERROR', v_msg = CONCAT('The Spec Width of the finished item (', v_wt, ') is not a recognised dimension.');
                LEAVE calc;
            END IF;
            SET v_wunit = UPPER(TRIM(SUBSTRING(v_wt, CHAR_LENGTH(v_wnum) + 1)));
            SET v_wfac = CASE
                WHEN v_wunit = 'MM' THEN 0.001
                WHEN v_wunit = 'CM' THEN 0.01
                WHEN v_wunit IN ('M', 'MT', 'MTR', 'MTRS', 'METER', 'METERS', 'METRE', 'METRES') THEN 1
                WHEN v_wunit IN ('FT', 'FEET', 'FOOT', '''') THEN 0.3048
                WHEN v_wunit IN ('IN', 'INCH', 'INCHES', '"') THEN 0.0254
                WHEN v_wunit = '' AND CAST(v_wnum AS DECIMAL(36, 12)) < 10 THEN 1
                ELSE NULL
            END;
            IF v_wfac IS NULL THEN
                SET v_status = 'ERROR',
                    v_msg = CONCAT('The Spec Width of the finished item (', v_wt, ') ',
                                   CASE WHEN v_wunit = '' THEN 'has no unit and is too large to be metres; write it with a unit such as 1.10M or 1100MM.' ELSE 'has an unsupported unit.' END);
                LEAVE calc;
            END IF;
            SET v_width_m = CAST(v_wnum AS DECIMAL(36, 12)) * v_wfac;
            IF v_width_m <= 0 THEN
                SET v_status = 'ERROR', v_msg = 'The width of the finished item must be greater than zero.';
                LEAVE calc;
            END IF;
            SET v_req_std = (v_meter_kg / v_width_m) * v_fg_std;
        END IF;

        SET v_required = v_req_std / v_bom_f2d, v_mode = 'AUTO';
    END calc;

    IF v_status = 'ERROR' THEN
        SET v_mode = NULL, v_required = NULL, v_meter_kg = NULL;
    ELSEIF v_mode = 'MANUAL' THEN
        SET v_required = NULL, v_meter_kg = NULL;
    END IF;

    SELECT v_mode AS CalculationMode,
           CAST(v_required AS DECIMAL(30, 9)) AS RequiredQty,
           v_required_uom AS RequiredUOM,
           CAST(v_meter_kg AS DECIMAL(30, 9)) AS MeterKG,
           v_status AS Status,
           CASE WHEN v_status = 'SUCCESS' AND v_mode = 'AUTO' THEN 'Calculated from the selected batch.' ELSE v_msg END AS Message;
END$$

DELIMITER ;
