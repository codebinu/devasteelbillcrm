-- QR Manager: batch-wise QR label printing (web_inventory/qr_manager.aspx -> Print, qr_print_download.aspx).
-- One row per PRN generated for a batch (partial selections and reprints included), so the print history of a batch is kept and any earlier PRN can be downloaded again:
--   selection      the printed serials as ranges, e.g. "100001-100010,100015" (serial numbers never change, so the PRN is rebuilt from tbl_qr_code_details)
--   qr_count       number of labels in the PRN
--   is_full_batch  1 when the selection is every QR code of the batch
--   status         0 = PRN generated, 1 = the user confirmed that the labels printed
-- tbl_qr_code_header.is_printed is set to 1 only when a CONFIRMED print has is_full_batch = 1; a partial print never marks the batch.
--
-- Run once against the application database (MariaDB). Safe to re-run.

CREATE TABLE IF NOT EXISTS tbl_qr_code_print (
    id             INT          NOT NULL AUTO_INCREMENT,
    header_id      INT          NOT NULL,
    qr_count       INT          NOT NULL,
    selection      MEDIUMTEXT   NOT NULL,
    is_full_batch  TINYINT(1)   NOT NULL DEFAULT 0,
    status         TINYINT(1)   NOT NULL DEFAULT 0,
    created_by     INT          NOT NULL,
    created_at     DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    confirmed_by   INT          NULL DEFAULT NULL,
    confirmed_at   DATETIME     NULL DEFAULT NULL,
    PRIMARY KEY (id),
    KEY idx_qr_print_header (header_id, id),
    CONSTRAINT fk_qr_print_header FOREIGN KEY (header_id) REFERENCES tbl_qr_code_header (id)
) ENGINE = InnoDB;
