-- One-time fix for stock transfers saved BEFORE the reservation was moved with the stock (tbl_item_batchstock_reserve.branch_id).
-- The common stock transfer (sp_save_stock_transfer_entry1.1) moves the stock but not the order's reservation; the application now sets the reservation's
-- branch_id to the target warehouse after a transfer, and New Transfer reads the warehouse of a reservation from that column. Transfers made earlier left the
-- reservation in the source warehouse, so they were offered again. This moves them: every reservation of a transferred (sales order line, batch) that still
-- sits in the transfer's source warehouse goes to its target warehouse. Run once, oldest transfers first is not needed for a single transfer per line.

UPDATE tbl_item_batchstock_reserve AS r
INNER JOIN tbl_stock_transfer_items AS si ON si.sio_id = r.sio_id AND si.itbh_id = r.itbh_id AND si.sio_id > 0
INNER JOIN tbl_stock_transfer_header AS h ON h.st_id = si.st_id
SET r.branch_id = h.st_to_branch_id
WHERE r.branch_id = h.st_from_branch_id;

-- Check: reservations that were transferred, with the warehouse they are in now.
SELECT r.itbsr_id, r.sio_id, r.itbh_id, r.branch_id, si.st_id, h.st_to_branch_id
FROM tbl_item_batchstock_reserve AS r
INNER JOIN tbl_stock_transfer_items AS si ON si.sio_id = r.sio_id AND si.itbh_id = r.itbh_id AND si.sio_id > 0
INNER JOIN tbl_stock_transfer_header AS h ON h.st_id = si.st_id;
