-- Reservation stock now comes from tbl_item_batchbranch.ibhb_qty (itbh_id + branch_id) instead of tbl_item_batch.itbh_currentqty.
-- Run once against the application database BEFORE deploying the matching code; the table was empty, so without the backfill nothing could be reserved.
-- Safe to re-run: only batches that have no row for their warehouse are added, existing rows (for example from stock transfers) are left alone.

-- 1. One row per batch and warehouse (the table only has the ibhb_id primary key).
ALTER TABLE tbl_item_batchbranch
    ADD UNIQUE KEY IF NOT EXISTS uq_itbh_branch (itbh_id, branch_id);

-- 2. Backfill the current quantity of every batch for its own warehouse.
INSERT INTO tbl_item_batchbranch (itbh_id, branch_id, ibhb_qty)
SELECT b.itbh_id, b.branch_id, GREATEST(COALESCE(b.itbh_currentqty, 0), 0)
FROM tbl_item_batch AS b
WHERE b.branch_id IS NOT NULL
  AND NOT EXISTS (
      SELECT 1 FROM tbl_item_batchbranch AS x
      WHERE x.itbh_id = b.itbh_id AND x.branch_id = b.branch_id
  );

-- 3. Existing reservations were saved without a warehouse (branch_id = 0): set it from the batch.
UPDATE tbl_item_batchstock_reserve AS r
INNER JOIN tbl_item_batch AS b ON b.itbh_id = r.itbh_id
SET r.branch_id = b.branch_id
WHERE IFNULL(r.branch_id, 0) = 0 AND b.branch_id IS NOT NULL;

-- 4. Check: batches whose warehouse quantity differs from the batch quantity (expected: none right after the backfill).
SELECT b.itbh_id, b.itbh_no, b.branch_id, b.itbh_currentqty, bb.ibhb_qty
FROM tbl_item_batch AS b
LEFT JOIN tbl_item_batchbranch AS bb ON bb.itbh_id = b.itbh_id AND bb.branch_id = b.branch_id
WHERE b.branch_id IS NOT NULL
  AND COALESCE(bb.ibhb_qty, 0) <> GREATEST(COALESCE(b.itbh_currentqty, 0), 0);
