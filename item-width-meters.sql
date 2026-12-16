-- Item Specification Width is always metres, whatever UOM a sales order or purchase line is entered in
-- (new_sales_order.aspx, edit_sales_order.aspx, purchaseentry.aspx, editPurchase.aspx).
--   tbl_sales_items_order.sio_width_m   width of an order line, in metres
--   tbl_item_batch.itbh_width_m         width of a purchase / production batch, in metres
-- The older columns (sio_width_cust_fraction, sio_width, itbh_width) are NOT changed: they keep the width in the linear unit of the line's UOM
-- (SQMT = metre, SQFT = 0.3048 m, SQINCH = 0.0254 m; the square root of the UOM factor for any other Area UOM), so quantities, the stored
-- procedures, production and the mobile app keep working. Final quantities, prices and stock of saved documents are not touched.
-- A NULL metre column is read as: older width x metres in one linear unit of its UOM, so the application also works before the backfill below.
--
-- Run once against the application database. The ALTERs and the backfill are safe to re-run.

-- 1. Columns
ALTER TABLE tbl_sales_items_order
    ADD COLUMN IF NOT EXISTS sio_width_m DECIMAL(18, 6) NULL DEFAULT NULL;

ALTER TABLE tbl_item_batch
    ADD COLUMN IF NOT EXISTS itbh_width_m DECIMAL(18, 6) NULL DEFAULT NULL;

-- 2. Backfill of existing rows (only Area UOMs take a width; rows that already have a metre width are left alone)
-- Sales order lines: the width as the customer entered it (tum_id_cust), else the width in the line's own UOM (tum_id).
UPDATE tbl_sales_items_order sio
    INNER JOIN tbl_item_uom u ON u.tum_id = IF(sio.tum_id_cust > 0, sio.tum_id_cust, sio.tum_id)
    INNER JOIN tbl_item_uom_type t ON t.tumt_id = u.tum_type_id AND t.tumt_name = 'Area'
    INNER JOIN tbl_item_uom d ON d.tum_id = t.tum_id
SET sio.sio_width_m = ROUND(IF(sio.tum_id_cust > 0, sio.sio_width_cust_fraction, sio.sio_width)
                            * SQRT(u.tum_convertion_fac / d.tum_convertion_fac), 6)
WHERE sio.sio_width_m IS NULL
  AND IF(sio.tum_id_cust > 0, sio.sio_width_cust_fraction, sio.sio_width) > 0
  AND u.tum_convertion_fac > 0 AND d.tum_convertion_fac > 0;

-- Batches (purchase and production): the width in the linear unit of the batch's UOM.
UPDATE tbl_item_batch ib
    INNER JOIN tbl_item_uom u ON u.tum_id = ib.tum_id
    INNER JOIN tbl_item_uom_type t ON t.tumt_id = u.tum_type_id AND t.tumt_name = 'Area'
    INNER JOIN tbl_item_uom d ON d.tum_id = t.tum_id
SET ib.itbh_width_m = ROUND(ib.itbh_width * SQRT(u.tum_convertion_fac / d.tum_convertion_fac), 6)
WHERE ib.itbh_width_m IS NULL
  AND ib.itbh_width > 0
  AND u.tum_convertion_fac > 0 AND d.tum_convertion_fac > 0;
