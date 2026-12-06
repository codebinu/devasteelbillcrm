# Workflow Review: Purchase → Sales Order → Reservation → Invoice → Production

Date: 2026-12-05. Read-only audit of the code in `web/` and of the live database `u611891957_devademo` (host `srv667.hstgr.io`). Nothing was written to the database, and none of the flows were run, so the findings come from code reading and schema queries.

## 1. Stored procedures

The live DB holds 19 stored procedures and no functions. The app calls these:

| Procedure | Called from |
|---|---|
| `sp_save_purchase_entry1.2` | `web_purchase/purchaseentry.aspx.cs`, `web_purchase/editPurchase.aspx.cs` |
| `sp_save_production_entry1.2` | `App_Code/ProductionService.cs` |
| `sp_save_sales_entry1.2` | `App_Code/SalesOrderInterStock.cs` |
| `sp_create_purchase_from_sales1.0` | `App_Code/SalesOrderInterStock.cs` |
| `sp_save_sales_order_json` | `web_sales/new_sales_order.aspx.cs`, `App_Code/SalesOrderSync.cs` |
| `usp_CalculateBOMRequiredQty` | `App_Code/SalesOrderStockBatchRequirement.cs` |

These live-DB procedures are not referenced anywhere in the code:
- `sp_create_purchase_from_sales`
- `sp_save_production_entry`, `sp_save_production_entry1.0`, `sp_save_production_entry1.1`
- `sp_save_purchase_entry`, `sp_save_purchase_entry1.0`, `sp_save_purchase_entry1.1`
- `sp_save_purchase_json`
- `sp_save_sales_entry1.0`, `sp_save_sales_entry1.1`
- `sp_save_stock_transfer_entry1.0`, `sp_save_stock_transfer_entry1.1`
- `usp_ResolveStandardUOM`

The procedure bodies for the `1.x` versions are not in the repo; only two fix scripts are.

## 2. Decision: the app uses the latest version (1.2)

The call sites for purchase entry, production entry and sales entry were switched from `1.1` to `1.2`. The parameter signatures are identical.

The user-facing error-code range was widened from 30001–30016 to 30001–30019 in `ProductionService.cs` and `SalesOrderInterStock.cs`. The 1.2 procedures raise 30017–30019 for insufficient batch stock.

### KNOWN RISK: 1.2 is incompatible with the current live schema

- Live `tbl_item_batchbranch` has the columns `ibhb_id, itbh_id, branch_id, ibhb_qty`. It has no `itb_qty` column and no unique key apart from the primary key.
- The 1.2 procedures reference `itb_qty`:
  - `sp_save_purchase_entry1.2`: 6 references.
  - `sp_save_production_entry1.2`: 8 references.
  - `sp_save_sales_entry1.2`: 5 references.
- `sp_save_stock_transfer_entry1.0` also uses `itb_qty`. Only `sp_save_stock_transfer_entry1.1` uses `ibhb_qty`, matching the live schema.
- A static alias-based check flagged `itb_qty` only in the purchase and production 1.2 procedures. The sales 1.2 procedure uses `itb_qty` in unaliased statements (for example `UPDATE tbl_item_batchbranch SET itb_qty = ...`), which that check cannot see, so it will fail the same way.
- `tbl_item_batchbranch` is empty (0 rows), while 28 of 29 batches have stock. Even with the column fixed, sales 1.2 refuses to save when the branch quantity is too low (error 30017), and production 1.2 refuses when it is insufficient. The purchase procedure uses `ON DUPLICATE KEY UPDATE` on a table that has no unique key.
- The sales-order reservation flow now reads available stock from `tbl_item_batchbranch.ibhb_qty` (`SalesOrderStock.cs`), and the app-side batch moves mirror their changes into it through `BatchBranchStock.cs`. Run `sales-order-reservation-batchbranch.sql` (unique key and backfill) before deploying that code. The 1.2 procedures are unchanged by this. The app-side batch moves that update `itbh_currentqty` and `itbs_stock` are:
  - `SalesOrderInvoice.cs` (`ConsumeInvoiceStock`).
  - `InvoiceBatchStock.cs` (`Restore`, `Reapply`).
  - `SalesOrderStock.cs` (`CreateFinishedBatch`, `ProduceInWarehouse`).
  - `SalesOrderProduction.cs` (`ApplyProductionStock`, `UndoProduction`).
- Expected result against the current DB: saves through the 1.2 purchase, production and sales procedures fail with an "Unknown column" error. This is inferred from the definitions and has not been run.

Options to make 1.2 work:
1. Align the schema:
   - Add `itb_qty` (or rename `ibhb_qty` to `itb_qty`).
   - Add a unique key on `(itbh_id, branch_id)`.
   - Backfill the table from `tbl_item_batch`.
   - Make every app-side batch move maintain it.
2. Change the 1.2 procedures to use `ibhb_qty`, then do the backfill and unique key.
3. Go back to `1.1` for these three call sites.

## 3. How the flow works

1. **Purchase.** The page builds `{purchase_filters, purchase_items}` JSON and calls the procedure once. The procedure creates the purchase master, batches, stock rows (`tbl_stock_transactions`) and the vendor ledger. Edit reverses the old stock rows and re-posts.
2. **Sales order.** `sp_save_sales_order_json` creates a Draft or New order and touches no stock. Approve, Hold and Cancel are manual and run under an order row lock (`SalesOrderStatusStore.cs`). Edit is blocked once any reservation, invoice or production entry exists.
3. **Reservation.** Reservations are per warehouse and allowed only in Approved, Processed and Partially Delivered status. Raw-material quantities come only from `usp_CalculateBOMRequiredQty`. Every reserve, unreserve and produce locks the order row, then the line row, then the batch rows.
4. **Invoice.** `CreateInvoice` runs in one transaction under the order lock. It deducts `itbh_currentqty`, `itbs_stock` and the reservation per batch and writes `Sold …` ledger rows. Cancel and reject credit the stock back from those ledger rows. An inter-stock transfer invoice instead calls `sp_save_sales_entry`, and `sp_create_purchase_from_sales1.0` then creates the purchase in the target warehouse.
5. **Production.** The app calls `sp_save_production_entry`, then applies the stock movements itself through `ApplyProductionStock`. `UndoProduction` reverses it. Finished batches are joined by `PRO-<itpm>-<sio>`.

Order statuses: Draft 0, New 1, Approved 2, Processed 3, Partially Delivered 9, Fully Delivered 10, Cancelled by Company 11, Cancelled by Customer 12, On Hold 13.

## 4. Findings

### High
1. **Purchase edit wipes recorded payments.** `editPurchase.aspx:1633-1637` sends `paid_amount=0`. The procedure deletes all `tbl_transactions` rows for the purchase and re-inserts a payment row only if `paid_amount>0`. The vendor balance rises. Fix: never delete payment rows on edit, or send the existing paid total. This was found in the code review and has not been checked against the live 1.2 body.
2. **Purchase edit can make batches and stock negative.** The batch delta update does not check consumption, and removed lines leave their batches behind. Fix: block or cap the reduction when `currentqty − old_qty + new_qty < 0`, and void the batch when its line is removed.
3. **Purchase procedure errors are never shown.** `purchaseentry.aspx.cs` (~165) and `editPurchase.aspx.cs` (~140) check only `p_pm_id > 0`. The error code and message in `p_result` are dropped, so every failure reads "could not be saved". Fix: parse `p_result`, require `success==true`, and show the known codes.
4. **No authentication on `[WebMethod]` methods.** `new_sales_order.aspx.cs:27-174` and `sales_order_list.aspx.cs:31,36` (`SaveSalesOrder`, `searchItems`, `searchCustomers`, `loadWarehouses`, `searchSalesOrders`, `getBranches`) read only the `invntrystaffId` and `invntrystaffTypeID` cookies. Fix: call `userAuthentication()` and `checkPageAcess(7)` in each, as `SaveEdit` does.
5. **SQL injection through cookies.** `commonfunction/LoginAuthentication.cs:17,38` concatenates `invntrystaffName`, `invntrystaffPassword` and `invntrystaffTypeID` into SQL and compares the password in plain text. The user id and type come from cookies, so they can be forged. Fix: use parameters, and derive id and type from the authenticated user.
6. **Unsafe SQL concatenation elsewhere.**
   - `purchaseentry.aspx.cs:25` and about `:215`.
   - `editPurchase.aspx.cs:35,48,55,1068,1153`.
   - `neworder.aspx.cs` `SaveInvoice`, at lines 301, 387 and 485 and the `getsessionexist` query.
   - Fix: use parameters and `int.TryParse`.
7. **Legacy purchase methods** (`savePurchaseEntry`, `editPurchaseEntry`, `updatePurchaseEntry`) bypass batch creation and authentication. Fix: delete them.
8. **User identity is client-supplied.** `userid` comes from `$.cookie` in the purchase pages. Fix: use the session.
9. **Production can leave stock unapplied.** `SalesOrderProduction.cs:624` runs `UpdateSalesOrderStatus` without a try/catch before `ApplyProductionStock` (`:632`). If it throws after the procedure has committed, stock is never applied. The user sees "No changes were made", and a retry says "already exists". Fix: apply the stock first, wrap the status update in its own try/catch, and fix the message.
10. **Possible double application in `ApplyProductionStock`** (`SalesOrderProduction.cs:727`). It assumes the procedure changes no stock, and its only guard is "no `action_type=12` ledger rows for the itpm". Confirm what the 1.2 production procedure writes, then either drop `ApplyProductionStock` or guard it on the exact artefact the procedure produces.
11. **Cancel or reject of an inter-stock transfer invoice credits the wrong thing.** `InvoiceBatchStock.Load` (`:36`) excludes transfers, so `manageorders.aspx.cs:343,570` fall back to the legacy credit that adds only `itbs_stock`. `itbh_currentqty`, `tbl_item_batchbranch` and the reservation are not restored, and the target-warehouse purchase stays. Fix: block cancel and reject on transfer invoices, or implement a full reversal that also cancels the purchase.
12. **App-created finished batches** (`SalesOrderStock.cs`, `CreateFinishedBatch`, used by `ProduceInWarehouse`) now get a `tbl_item_batchbranch` row through `BatchBranchStock.Credit`. See the known risk in section 2.

### Medium
13. **Post-commit parse error causes duplicate purchases.** `JsonConvert.DeserializeObject(resultText)` runs after `trans.Commit()`. A failure returns "Unable to save", the user retries, and a second purchase is created. `pm_sessionid` is always `null`, and the invoice-number uniqueness check is commented out in the procedure.
14. **Transaction layering in purchase.** The procedure issues its own `START TRANSACTION`, `COMMIT` and `ROLLBACK`, so the C# `MySqlTransaction` does nothing useful.
15. **`tbl_stock_transactions.closing_stock`** is written with `v_item_qty` instead of `v_closing_stock` in 1.1. Check 1.2.
16. **Reserve rows duplicate on edit.** `tbl_item_batchstock_reserve` is inserted per line and never reversed on edit. The item is resolved by `itm_id` and branch with `LIMIT 1` and no `ORDER BY`.
17. **Purchase edit can un-cancel a purchase.** `UpdatePurchaseEntryNew` forces `pm_status=1` and `pm_cancelled_date=null`. It also does not check that the warehouse equals the stored branch, and skips `PurchaseItemKind.Validate`, so BOM raw-material rules are enforced only on create.
18. **Client-trusted purchase values:** tax rate, cess, discount (no 0–100 check, `DECIMAL(5,2)` overflow), `branch_tax_method`, `branch_tax_inclusive` and payment amounts. Reject `paid > net`.
19. **`CanCancel` allows Fully and Partially Delivered orders** (`SalesOrderStatus.cs:101`). Cancelling deletes reservations (`SalesOrderStatusStore.cs:376`) but leaves valid invoices in place.
20. **`ReserveBatches` can double-reserve and over-reserve** (`SalesOrderStock.cs:475-558`). It has no expected-quantity guard like `Reserve`, and does not cap the total at the line's remaining requirement.
21. **New orders trust the client's quantity and price** (`new_sales_order.aspx.cs:176-315`, `SalesOrderSync.cs`). `si_qty` is not recomputed from piece, length, width and UOM, whereas edit does (`SalesOrderEdit.CalcFinal`).
22. **The item query has no `itbs_available=1` filter** (`new_sales_order.aspx.cs:228`, `SalesOrderSync.cs`).
23. **Stored price is rounded differently from the price used for totals** (`new_sales_order.aspx.cs:315`, `SalesOrderEdit.cs:491`). An invoice rebuilt from the stored price can differ from the order total.
24. **Duplicate-order guard is racy.** The `sp_save_sales_order_json` session-id check is a plain `EXISTS` with no lock, and no unique index on `smo_sales_sessionid` is visible in the repo. `SalesOrderSync.SessionExists` has the same gap.
25. **`EditBlock` ignores inter-stock transfer invoices** (`SalesOrderEdit.cs:233`), so an order with a transfer invoice can be edited and have lines deleted (`:647`).
26. **Status recalculation runs before the branch check** (`edit_sales_order.aspx.cs:46`, `view_sales_order.aspx.cs:35`).
27. **The transfer is not serialised against other stock actions** (`SalesOrderInterStock.cs`). It uses only `get_lock('interstock_so_N')`, while `CreateInvoice`, `Reserve`, `Unreserve`, `Produce` and `Undo` use the order-row lock.
28. **Transfer invoice and link are separate commits.** `LinkTransferInvoice` (`SalesOrderInterStock.cs:549`) retries once, then only logs. An unlinked invoice is not shown in the transfers list.
29. **The production procedure and `ApplyProductionStock` are not atomic.** Another order can reserve the raw batch in between, and `ApplyProductionStock` then fails with "Raw material stock changed". The entry stays saved with only a warning.
30. **Input quantity is re-read after validation** (`ProductionService.cs:148`, `BuildPayload`), so input and output quantities can be inconsistent under concurrent changes.
31. **`ProductionService.Execute` has no `CommandTimeout`,** and `Parse` does not guard `JObject.Parse`.

### Low
32. **0.001 tolerance is not scaled for UOM conversion** (`SalesOrderStock.cs:246,1459-1462`). A line can show as fully reserved when up to 1 sales unit is not.
33. **Batch lock order differs across paths** (`SalesOrderStock.cs:496-540` and `:805`), so deadlocks are possible. Lock batches in ascending id and retry once on error 1213.
34. **In-process guards:** `ProductionService.IsSaving` (`SalesOrderStatusStore.cs:338`) and the `InFlight` guard do not protect across worker processes. Use `GET_LOCK`.
35. **Unreserve and set-priority do not check warehouse access** (`SalesOrderStock.cs:662-745`).
36. **New-order stock checks use `itbs_stock`,** not free stock, so orders can be over-committed.
37. **`MultOf` scales the stored-procedure result in C#** (`SalesOrderStockBatchRequirement.cs:204,223`). Confirm `usp_CalculateBOMRequiredQty` does not already include it.
38. **`sales_order_list.aspx.cs:59-66`: LIKE wildcards are not escaped,** and a large `page` can overflow the `LIMIT` offset.
39. **Transfers allow whole quantities only** (`SalesOrderStockTransfer.cs:299`), so metre and kg items cannot be transferred.
40. **`searchItems` takes `branchId` from the client** (`new_sales_order.aspx.cs:85`), exposing other warehouses' stock and prices. The `@uid` parameter in `searchCustomers` is unused.
41. **Rejected → Cancelled path** in `manageorders.aspx.cs` enters the "reactivation" branch, so `Reapply` debits batches.
42. **`UndoProduction` re-reserves `Floor3(qty)`,** so the fractional remainder is lost.
43. **`ReadTransferLines` ignores `tbl_item_batchbranch`** (`SalesOrderInterStock.cs:493`), so the UI can offer quantities that 1.2 refuses.
44. **Purchase minor items:**
    - `itbh_custbatchid` blank strings are stored blank.
    - Card and wallet payments are dropped from the payload.
    - The `information_schema` parameter lookup runs on every save.
    - `MySqlDbType.JSON` for the OUT parameter can return `byte[]`.
    - Purchases created before stock logging are double-counted on first edit.
    - Lock ordering can deadlock on concurrent edits.

## 5. Verified as correct
- Sales-order edit locks the order, then lines, and validates a SHA1 token before saving.
- The status `UPDATE` is guarded by the previously read status.
- Cancel releases reservations in the same transaction.
- `ReserveItem` guards with `expectedQty`.
- Raw-material reservations are recalculated server-side through `usp_CalculateBOMRequiredQty`.
- All `sp_*1.1`, `sp_save_sales_order_json`, `usp_CalculateBOMRequiredQty` and `usp_ResolveStandardUOM` bodies reference only tables and columns that exist in the live DB.

## 6. Not reviewed
`StockTransferSave.cs`, invoice consumption of reservations in the legacy `neworder` path, other billing paths, and the live body of `sp_save_sales_order_json` (the duplicate-order finding relies on the repo copy `sales-order-price-entry.sql`).

## 7. Security note
`web/Web.config` holds the database password in plain text, including in the commented-out connection lines. Move it to a secret or environment variable.
