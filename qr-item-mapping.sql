-- QR Item Mapping (web_inventory/qr_mapping.aspx): finds the batches that already have QR codes mapped (the Mapped / Unmapped batch filter and the "QR codes mapped" count of a
-- batch) by tbl_qr_code_details.batch_id, which had no index. Safe to re-run.

CREATE INDEX IF NOT EXISTS idx_qr_details_batch ON tbl_qr_code_details (batch_id);

-- The Mapping history view lists mappings newest first (mapped_at), so it can read the latest rows without sorting the whole table.
CREATE INDEX IF NOT EXISTS idx_qr_details_mapped_at ON tbl_qr_code_details (mapped_at);
CREATE INDEX IF NOT EXISTS idx_qr_history_mapped_at ON tbl_qr_code_details_history (mapped_at);
