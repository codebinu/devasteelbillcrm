-- One foot is 0.305 m in every sales / purchase / production calculation (the FEET UOM already holds 0.305), so one square foot is
-- 0.305 x 0.305 = 0.093025 SQMT. SQFT held 0.092937 (a linear unit of 0.304856), which made area conversions that go through the UOM factor
-- (price per SQFT, SQFT as a sales UOM, the square-root rule in usp_CalculateBOMRequiredQty and item-width-meters.sql) differ slightly from the rest.
-- Final quantities, prices and stock of saved documents are not touched; only conversions done from now on use the new factor.
--
-- Run once against the application database. Safe to re-run.

UPDATE tbl_item_uom
SET tum_convertion_fac = 0.093025
WHERE tum_name = 'SQFT'
  AND tum_convertion_fac <> 0.093025;
