-- QR Manager (web_inventory/qr_manager.aspx): the number of mapped QR codes of a batch is kept on the header instead of being counted from
-- tbl_qr_code_details on every list load (that count read every detail row of every listed batch, and the summary line read the whole table).
--   tbl_qr_code_header.mapped_count   QR codes of the batch whose tbl_qr_code_details.mapped_at is set
-- Triggers on tbl_qr_code_details keep it exact, whatever code maps, unmaps, moves or deletes a QR code, in the same transaction as that change:
-- the generation (rows inserted with mapped_at NULL) therefore never touches the header again.
--
-- Run once against the application database (MariaDB). Everything below is safe to re-run.

-- 1. Column
ALTER TABLE tbl_qr_code_header
    ADD COLUMN IF NOT EXISTS mapped_count INT NOT NULL DEFAULT 0 AFTER is_printed;

-- 2. Backfill / repair: recount every batch
UPDATE tbl_qr_code_header h
SET h.mapped_count = (SELECT COUNT(*) FROM tbl_qr_code_details d WHERE d.header_id = h.id AND d.mapped_at IS NOT NULL);

-- 3. Triggers
DROP TRIGGER IF EXISTS trg_qr_code_details_ai;
DROP TRIGGER IF EXISTS trg_qr_code_details_au;
DROP TRIGGER IF EXISTS trg_qr_code_details_ad;

DELIMITER $$

CREATE TRIGGER trg_qr_code_details_ai AFTER INSERT ON tbl_qr_code_details FOR EACH ROW
BEGIN
    IF NEW.mapped_at IS NOT NULL THEN
        UPDATE tbl_qr_code_header SET mapped_count = mapped_count + 1 WHERE id = NEW.header_id;
    END IF;
END$$

CREATE TRIGGER trg_qr_code_details_au AFTER UPDATE ON tbl_qr_code_details FOR EACH ROW
BEGIN
    IF OLD.header_id = NEW.header_id THEN
        IF OLD.mapped_at IS NULL AND NEW.mapped_at IS NOT NULL THEN
            UPDATE tbl_qr_code_header SET mapped_count = mapped_count + 1 WHERE id = NEW.header_id;
        ELSEIF OLD.mapped_at IS NOT NULL AND NEW.mapped_at IS NULL THEN
            UPDATE tbl_qr_code_header SET mapped_count = mapped_count - 1 WHERE id = NEW.header_id;
        END IF;
    ELSE
        IF OLD.mapped_at IS NOT NULL THEN
            UPDATE tbl_qr_code_header SET mapped_count = mapped_count - 1 WHERE id = OLD.header_id;
        END IF;
        IF NEW.mapped_at IS NOT NULL THEN
            UPDATE tbl_qr_code_header SET mapped_count = mapped_count + 1 WHERE id = NEW.header_id;
        END IF;
    END IF;
END$$

CREATE TRIGGER trg_qr_code_details_ad AFTER DELETE ON tbl_qr_code_details FOR EACH ROW
BEGIN
    IF OLD.mapped_at IS NOT NULL THEN
        UPDATE tbl_qr_code_header SET mapped_count = mapped_count - 1 WHERE id = OLD.header_id;
    END IF;
END$$

DELIMITER ;
