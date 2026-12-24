# InvoiceMe

InvoiceMe is an ASP.NET Web Forms application targeting .NET Framework 4.8. The application database is MySQL-compatible and is accessed through the `MySql.Data` provider.

## Database at a glance

The active database configuration was tested read-only on 2026-10-29:

| Property | Verified value |
|---|---|
| Database | `u611891957_deva` |
| Server engine/version | MariaDB 11.8.9 |
| Schema objects | 74 InnoDB base tables, 854 columns, 5 stored procedures |
| Declared foreign keys | None |

These are observations of the configured database at the time of inspection, not a promise that another deployment has the same schema or server version. The inspection read schema metadata only; it did not read or change application records.

## Connection and configuration

- The web application reads the `db_connect_mysql` app setting in [`web/Web.config`](web/Web.config). [`commonfunction/mySqlConnection.cs`](commonfunction/mySqlConnection.cs) uses this setting to construct the MySQL connection.
- Keep connection secrets out of this README, source control, logs, and support tickets. Do not copy a full connection string into documentation. Use the deployment's approved secret/configuration mechanism and verify the effective setting in the target environment.
- [`web/Web.config`](web/Web.config) also defines `DefaultConnection` for ASP.NET session state using `(LocalDb)\MSSQLLocalDB`. This is not the application business database.
- [`commonfunction/dbConnection.cs`](commonfunction/dbConnection.cs) is a separate SQL Server helper that expects an app setting named `DB_CONNECT`. That setting is not present in the active web configuration inspected here; do not assume this helper points to the live application database.
- The project pins `MySql.Data` 9.2.0 in [`commonfunction/packages.config`](commonfunction/packages.config).

To confirm the target in a database client, use read-only metadata queries first:

```sql
SELECT DATABASE(), VERSION();

SELECT TABLE_NAME, TABLE_TYPE
FROM INFORMATION_SCHEMA.TABLES
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME;

SELECT TABLE_NAME, COLUMN_NAME, COLUMN_TYPE, IS_NULLABLE, COLUMN_KEY
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = DATABASE()
ORDER BY TABLE_NAME, ORDINAL_POSITION;
```

Do not run schema-changing or data-changing SQL against production as part of routine discovery.

## Schema map

The schema is a legacy, broadly denormalized design. Most entities use integer IDs, with header/detail tables joined by matching ID columns. The database declares no foreign-key constraints, so referential integrity and many relationship rules are enforced by application code and stored procedures. Names below were read from the configured database; the purpose groupings are based on names and application usage.

| Area | Tables |
|---|---|
| Organization and geography | `tbl_branch`, `tbl_country`, `tbl_currency_details`, `tbl_date_setting`, `tbl_district`, `tbl_location`, `tbl_state` |
| Users and access | `ac_action_type`, `tbl_button_permission`, `tbl_page_links`, `tbl_root_tracker`, `tbl_status`, `tbl_user_branches`, `tbl_user_buttons`, `tbl_user_details`, `tbl_user_locations`, `tbl_user_permissions`, `tbl_user_type` |
| Customers | `tbl_customer`, `tbl_customer_category`, `tbl_customer_packages`, `tbl_redeem_history` |
| Items, pricing, and tax | `tbl_coupon_master`, `tbl_item_brand`, `tbl_item_category`, `tbl_item_master`, `tbl_item_master_spe_type`, `tbl_item_master_spe_values`, `tbl_item_pricelist`, `tbl_item_uom`, `tbl_item_uom_type`, `tbl_offer_items`, `tbl_offer_master`, `tbl_price_master`, `tbl_tax_profile`, `tbl_itm_conversion_master`, `tbl_itm_converted_items` |
| Inventory and production | `deva_items_updated`, `tbl_central_stock`, `tbl_itembranch_stock`, `tbl_item_batch`, `tbl_item_batchbranch`, `tbl_item_batchstock_reserve`, `tbl_item_batch_master`, `tbl_item_batch_master_items`, `tbl_item_master_bom`, `tbl_item_master_bom_old`, `tbl_item_pro_items`, `tbl_item_pro_master`, `tbl_stock_transactions`, `tbl_stock_transfer_header`, `tbl_stock_transfer_history`, `tbl_stock_transfer_items` |
| Sales and sales orders | `tbl_sales_master`, `tbl_sales_items`, `tbl_sales_master_order`, `tbl_sales_items_order`, `tbl_salesreturn_master`, `tbl_salesreturn_items`, `tbl_order_approve`, `tbl_edit_history`, `tbl_pending`, `tbl_pending_new`, `tbl_print_info` |
| Purchasing | `tbl_vendor`, `tbl_purchase_master`, `tbl_purchase_items`, `tbl_purchase_return_master`, `tbl_purchase_return_items` |
| Finance | `tbl_transactions`, `tbl_incm_exps`, `tbl_incm_exps_category`, `tbl_payment_edits` |
| General settings | `tbl_system_settings` |

### Important relationships and data conventions

- **Branches and users:** `tbl_branch.branch_id` identifies a branch. `tbl_user_branches` maps users to branches and is used by sales-order queries to enforce branch visibility.
- **Customers:** `tbl_customer.cust_id` is the customer identifier referenced by sales, orders, and returns.
- **Items and branch stock:** `tbl_item_master.itm_id` is the catalog item ID. `tbl_itembranch_stock` associates item/stock data with a branch and exposes `itbs_id`, which detail records commonly use. Item codes/names are also copied into several transaction rows, so historical descriptions can be snapshots rather than live catalog values.
- **Sales invoices:** `tbl_sales_master` is the invoice/sale header; `tbl_sales_items` contains its item rows, joined by `sm_id`.
- **Sales orders:** `tbl_sales_master_order` is the order header; `tbl_sales_items_order` contains its item rows, joined by `smo_id`. The order lines include item, unit, quantity/dimension, price, discount, tax, and net-amount fields. The view page also joins the header to customer, branch, and user records.
- **Purchases:** `tbl_purchase_master` and `tbl_purchase_items` are joined by `pm_id`; vendor and branch IDs are stored on the header.
- **Returns:** sales and purchase returns each have separate master and item tables. Check the original document ID and status rules in the relevant workflow before changing return data.
- **Stock movement:** `tbl_stock_transactions` records quantity movement and references an item/branch stock ID; stock transfers use a header plus item rows. Batch and reservation tables represent additional inventory state.
- **Financial movements:** `tbl_transactions` stores payment/accounting movement fields (cash, wallet, card, cheque, debit/credit and balance); income/expense entries are stored separately.

The ID relationships above are application conventions, not enforced foreign keys. Confirm the exact join and deletion/update behavior in the calling workflow before modifying records.

## Sales-order details

The sales-order view is implemented in [`web/web_sales/view_sales_order.aspx.cs`](web/web_sales/view_sales_order.aspx.cs) and [`web/web_sales/view_sales_order.aspx`](web/web_sales/view_sales_order.aspx). It loads a single header from `tbl_sales_master_order`, loads lines from `tbl_sales_items_order`, and restricts visibility to branches in `tbl_user_branches`. Sales staff (user type `2`) are further restricted to their own orders and cannot change order status on this page.

### Item remarks

Every sales-order line (`tbl_sales_items_order.sio_item_note`) and invoice line (`tbl_sales_items.si_item_note`) can carry an optional remark of up to 500 characters; an empty remark is stored as `NULL`. The UI is one shared note icon next to the item name ([`web/js/item-remark.js`](web/js/item-remark.js): grey = no remark, amber = has a remark; one modal to add, edit or delete it, with a confirmation on delete).

- **Saved with the form:** `new_sales_order.aspx` (written after `sp_save_sales_order_json`, by `itbs_id`), `edit_sales_order.aspx` (`SalesOrderEdit`; a remark-only change is saved without recalculating the line), `neworder.aspx` / `editorder.aspx` (the shared `SaveInvoice` / `editOrder` INSERTs), and `sales_order_invoice.aspx` (starts as the order line's remark; the invoice line keeps its own copy).
- **Saved on their own:** the Sales Order Items tab of `view_sales_order.aspx` and the item list of `manageorders.aspx` call [`ItemRemark`](web/App_Code/ItemRemark.cs) (`SaveOrderItem` / `SaveInvoiceItem`), which updates only the note column, with the same branch / owner scoping as the page. Cancelled orders and cancelled or rejected invoices are read-only.

### Item Specification width (always metres)

The Width of the Item Specification (`new_sales_order.aspx`, `edit_sales_order.aspx`, `purchaseentry.aspx`, `editPurchase.aspx`) is always entered and shown in **metres**, whatever UOM the line uses; the Item Master width (`itsv_spec_width`, text such as `1.10M`, `3.6FT`, `43"`; no unit = metres) is read as metres and never re-expressed for the selected UOM. Run [`item-width-meters.sql`](item-width-meters.sql) once before deploying (adds and backfills the columns).

- **Stored in metres:** `tbl_sales_items_order.sio_width_m` and `tbl_item_batch.itbh_width_m` (purchase and production batches). A `NULL` value (a row saved before the script) is read as the older width x metres in one linear unit of its UOM.
- **Older columns unchanged:** `sio_width_cust_fraction`, `sio_width` and `itbh_width` still hold the width in the linear unit of the line's UOM (SQMT = metre, SQFT = 0.305 m, SQINCH = 0.0254 m), because `sp_save_sales_order_json`, `sp_save_purchase_entry1.3`, production and the mobile app use them. The quantity of a sales-order line is calculated from the width in metres: area = length in metres (feet x 0.305, inch x 0.0254, Feet + Inch = (feet x 12 + inch) x 0.0254) x width in metres x quantity, so the width is never converted to feet for the calculation (`UomConversion.calculateFinalQuantity` with `widthMetres`, `SalesOrderEdit.CalcFinal` on the server). `UomConversion.widthToUnit` only fills the legacy columns (6 decimals). Length is still entered in the UOM's unit.
- **Saved with the document:** sales orders write `sio_width_m` after the order procedure (by `row_no`, [`WidthMeters`](web/App_Code/WidthMeters.cs)); `SalesOrderEdit` writes it with the line (client field `widthM`; the mobile app sends only `width`, so metres are derived from it); purchases write `itbh_width_m` in the purchase transaction after `sp_save_purchase_entry1.3`; produced batches copy the order line's `sio_width_m`.

### Item size next to the item name

Screens that list order lines, batches, invoice/return/transfer lines, reservations and production rows show the size as `Length × Width UOM` (`10 FT × 1.22 M`, `120 CM × 0.6 M`, `10 FT` when there is only a length; nothing when there is no size) in a small muted line (`.item-dim`) under or after the item name. It is display only and built in SQL by [`ItemDimension`](web/App_Code/ItemDimension.cs) from columns that already exist: order lines use `sio_length` / `sio_width_m` (or the customer-entered `tum_id_cust`, `sio_length_cust_fraction`), batches use `itbh_length` / `itbh_width_m`, invoice lines use their order line (`sio_id`) or batch (`itbh_id`). The length is shown in the linear unit of its UOM (SQFT -> FT, SQMT -> M, SQINCH -> IN) and the width is always in metres, as stored (e.g. `10 FT × 1.22 M`); a row without a metre width has its older width column converted to metres (FT = 0.305, IN = 0.0254). Item-level lists (item master, stock summary), printed documents, exports and the mobile APIs are not changed. Requires [`item-width-meters.sql`](item-width-meters.sql) (`sio_width_m`, `itbh_width_m`).

### Print Name of a sales-order line

Every sales-order line can carry its own Print Name in `tbl_sales_items_order.sio_print_name` (and the invoice line created from it in `tbl_sales_items.si_print_name`); run [`sales-order-print-name.sql`](sales-order-print-name.sql) once before deploying. The item master's `itsv_printing_name` is never written. `NULL` means "no change": the item master's Print Name is used (also for every order created before the column existed), and a name typed that equals the item master's is stored as `NULL`. Single line, up to 255 characters; the shared logic is [`PrintName`](web/App_Code/PrintName.cs) and the UI is [`web/js/print-name.js`](web/js/print-name.js) (a print icon beside the item name: grey = default, amber = edited; the modal can reset to the item default). The item-name cell tooltip ("Print Name: ...") shows the effective name.

- **Saved with the form:** `new_sales_order.aspx` (written after `sp_save_sales_order_json`, by `row_no`) and `edit_sales_order.aspx` (`SalesOrderEdit`; part of the edit token, `printName` null keeps the saved name, empty resets it).
- **Saved on their own:** the Sales Order Items tab of `view_sales_order.aspx` calls `PrintName.SaveOrderItem` (only that column, same branch / owner scoping as the remarks; cancelled orders are read-only).
- **Used by:** `print_sales_order.aspx` (the "Print Name" option; the "Spec Name" option still prints the line's `itm_name`), `sales_order_invoice.aspx` (the invoice line copies the order line's name; `editorder.aspx` keeps it when it rewrites a linked invoice) and the invoice item tooltip in `manageorders.aspx`.

The page maps `smo_delivery_status` as follows (single definition: [`web/App_Code/SalesOrderStatus.cs`](web/App_Code/SalesOrderStatus.cs)):

| Value | Meaning |
|---:|---|
| 0 | Draft (saved with **Save as Draft**, not yet approved) |
| 1 | New, shown as "To be confirmed" (saved with **Save Order**, not yet approved) |
| 2 | Approved |
| 3 | Processed (a valid reservation exists) |
| 9 | Partially Delivered |
| 10 | Fully Delivered |
| 11 | Cancelled by Company |
| 12 | Cancelled by Customer |
| 13 | On Hold |

**Save as Draft** on `new_sales_order.aspx` stores status 0 and **Save Order** stores status 1 (orders created by the app sync are also saved as New); both are unapproved and behave identically, and approving is a separate action on the view page. Orders created before this model use the old values (0 New, 1 Approved, 2 Fully Delivered, 3 Partially Delivered, 4 Pending, 5 Customer Cancelled, 6 Company Cancelled, 7 Processed); run [`sales-order-status-migration.sql`](sales-order-status-migration.sql) once, with the application stopped, to convert them, then [`sales-order-status-new-onhold-migration.sql`](sales-order-status-new-onhold-migration.sql) once to move On Hold from 1 to 13 (1 now means New).

Two separate mechanisms change the status ([`SalesOrderStatus.cs`](web/App_Code/SalesOrderStatus.cs) holds the rules, [`SalesOrderStatusStore.cs`](web/App_Code/SalesOrderStatusStore.cs) the stored-data operations):

- **Manual actions** (`ChangeSalesOrderStatus`): Approve (from Draft, New or On Hold), Put On Hold (from Draft, New, Approved, Processed or Partially Delivered, never from Fully Delivered) and Cancel by customer / company (from every non-cancelled status). A cancelled order accepts no further change. The transition, the branch scope and the user's permission (salesmen, user type 2, cannot change statuses) are validated on the server against the locked order row, and the update is guarded by the status that was read. Cancelling releases the order's reservations and does not touch its invoices. Approving an On Hold order resumes it and recalculates the operational status.
- **Automatic calculation** (`UpdateSalesOrderStatus`): the single place that derives Approved / Processed / Partially Delivered / Fully Delivered. It recalculates from the current records every time, in this priority: cancelled and On Hold keep their status, Draft and New are never approved automatically, then Fully Delivered (every ordered quantity is invoiced and every invoiced quantity is delivered, judged per order line), Partially Delivered (a valid invoice has `sm_delivery_status = 2`), Processed (a reservation row with a quantity exists), Approved. Valid invoices are the order's invoices (`sm_refid = smo_id`, not inter-stock transfers) that are not cancelled (`sm_delivery_status = 4`) or rejected (5). The status moves backward as well as forward. It runs after reservation create / release / production, invoice creation, invoice cancel / delivery / reversal / edit (web and the `app_*` endpoints), inter-stock transfers, order edits, resuming an On Hold order, and when the order is opened. A delivered order with no linked invoice at all (delivered before invoices were linked to orders) is left unchanged.

A partially delivered order stays open for reservations, production, transfers and invoicing, so its remaining quantity can be delivered. The recalculation is not part of the main operation's success: inside a transaction a failed recalculation is logged and corrected by the next recalculation.

The page allows editing in Draft, New, On Hold, Approved and Processed (when no invoice exists). Status updates include the previous status and the user's branch membership in the `UPDATE` predicate to avoid applying a stale or out-of-scope transition. These codes and transitions are application behavior; verify all other clients and workflows before changing them. `app_Retailer.aspx.cs` still lists `tbl_sales_master_order` rows with the stored values for its legacy quote flow, so its client sees the new numbers after the migration.

The live database contains `sp_save_sales_order_json`. The local [`sales-order-procedure.inspected.sql`](sales-order-procedure.inspected.sql) file documents an inspected definition for it, but it is not a complete schema baseline or migration history. Compare it with the live routine before relying on it or deploying it.

### Invoice warehouse

An invoice created from a sales order (`sales_order_invoice.aspx` -> `SalesOrderStock.CreateInvoice`) belongs to the warehouse that holds the stock being dispatched, not the warehouse the order was taken in: `tbl_sales_master.branch_id` is the warehouse of the consumed reservations (`tbl_item_batchstock_reserve.branch_id`, else the batch's own), each invoice row's `itbs_id` is the item's stock row in that warehouse, and the invoice number series, GST place (IGST/CGST) and customer ledger use it. The invoice address printed and shown everywhere is that warehouse's `tbl_branch.branch_address`, because every invoice view and print reads the branch of `sm.branch_id`. Selected items whose stock is held in more than one warehouse are refused (invoice them separately); an invoice with no reserved stock lines (services) keeps the order's warehouse. The order's tax snapshot (`smo.branch_tax_*`) still applies, and allocation, reservation and stock deduction are unchanged.

### Shipping address

A sales order and a sales invoice can carry an optional multi-line shipping address (up to 500 characters) in `tbl_sales_order_shp_address` (`sosa_id`, `cust_id`, `sm_id`, `smo_id`, `sosa_address`). There is at most one row per document and an empty address deletes the row, so documents without one keep working. A sales order owns the row `smo_id = order, sm_id = 0`; an invoice owns `sm_id = invoice` with `smo_id` = the order it was created from (`sm_refid`, 0 for a direct invoice). The customer's saved addresses offered in the picker are the distinct `sosa_address` values of the rows with that `cust_id`; whenever an address is saved, replaced or removed it is also kept once as a customer row (`sm_id = 0, smo_id = 0`), so changing a document's address never drops the previous one from the picker. The billing address (`tbl_customer.cust_address`) is not touched. Line breaks are stored as `\n` (parameterised INSERT / UPDATE) and shown with `white-space: pre-line`.

- **UI:** one shared widget ([`web/js/shipping-address.js`](web/js/shipping-address.js)): a compact section with **Add / Change Shipping Address** that opens a modal with the customer's saved addresses (click to fill the text area, double-click to use it, or enter a new one), plus Remove.
- **Saved with the form:** `new_sales_order.aspx` (after `sp_save_sales_order_json`), `neworder.aspx` (inside the `SaveInvoice` transaction) and `sales_order_invoice.aspx` (starts as the order's address; the invoice keeps its own row).
- **Saved on their own:** `view_sales_order.aspx`, `edit_sales_order.aspx` and `manageorders.aspx` call [`ShippingAddress`](web/App_Code/ShippingAddress.cs) (`SaveOrderAddress` / `SaveInvoiceAddress`), with the same branch / owner scoping as the item remarks. Cancelled orders and cancelled or rejected invoices are read-only.

### Bulk Production

[`web/web_production/bulk_production.aspx`](web/web_production/bulk_production.aspx) (server side: `ProductionPageService.SearchBulkGroups` / `ProduceLine`) produces the same item for several sales orders in one run. It follows the sales order status rules above rather than having its own:

- Only Approved, Processed and Partially Delivered orders are listed (`SalesOrderStatus.CanReserve`, the same rule as reserving stock and the production entry). Draft, To be confirmed, On Hold, cancelled and Fully Delivered orders are not, and a note counts the Draft / To be confirmed / On Hold orders that were held back. The order status is shown with the shared label and colour (`SalesOrderStatus.Name` / `Css`), the order number links to `view_sales_order.aspx`, and the filters (product, order, customer, warehouse, order status, order dates) work like the sales order list.
- The list is rebuilt from the database on every load. The Production Queue board cache is also dropped when any order on it has a different status than the one it was built with.
- A line is selectable only when the production entry itself would accept it (`EntryIssue`, plus exactly one usable reservation that yields the pending quantity, `SalesOrderStock.BulkIssue`). One production entry is saved per sales order, so only the first producible line of an order is offered; the reason is shown on the others.
- Each order is re-validated when produced (status read under the order row lock, `ProductionService.CheckOwnership`). Hold and cancel are refused while a production entry of that order is being saved, because the stored procedure commits on its own connection. After producing, the order status is recalculated (`UpdateSalesOrderStatus`, for example Approved becomes Processed) and shown in the run log.

### Batch-based raw-material consumption

A BOM raw material received by length or area (its batch UOM is a Length or Area unit, e.g. a coil) is consumed from the actual reserved batch; all other raw materials keep their fixed BOM quantity. No setting or migration is needed. Producing from **Reserved Items** calculates the raw material for each reserved batch from its own weight and length in `tbl_item_batch` (`itbh_kg / (itbh_length x itbh_no_piece)`) and the finished item's `Spec Width`, shows it per batch before the production is confirmed, and deducts exactly that from each batch. The engine is [`BomConsumption.cs`](web/App_Code/BomConsumption.cs); formulas, the validation of the reference workbook and the assumptions are in [`production_workflow_reference.md`](production_workflow_reference.md) section 12a.

### Sales-order overview row

A one-row overview sits between the order header and the tabs of `view_sales_order.aspx`. It is requested by one `LoadOverview` page method after the page has finished loading (skeleton placeholders until then) and again only after a reserve / release / produce / undo action; switching tabs does not refetch. The figures come from [`web/App_Code/SalesOrderOverview.cs`](web/App_Code/SalesOrderOverview.cs) with aggregate queries only:

- **Delivery completion** = delivered quantity / ordered quantity, per order line and capped at the ordered quantity, so it never exceeds 100% and is rounded down to one decimal. Delivered quantity is the quantity on delivered (`sm_delivery_status = 2`) invoices that are not cancelled or rejected, so cancelled invoices and reversed deliveries no longer count; each invoice line is counted once. Lines with no quantity are ignored.
- **Overall completion** is a separate, weighted measure of how far every ordered unit has progressed, not an average of counts and not derived from the status number. Each line moves through up to four stages with these weights: Reservation 20, Production 20, Invoicing 25, Delivery 35. Per line and stage the progress is the quantity done / ordered quantity (capped at 1); a line's progress is the weighted sum divided by the weights of the stages that apply to it, and the order's value is the lines' progress weighted by their ordered quantity. A unit counts once in each stage with that stage's share of the weight, so quantities are not counted twice. Stages that do not apply are left out and the remaining weights scale up, so they never lower the result:
  - *Reservation* (stock items only): reserved now + invoiced. Invoicing consumes the reservation, so an invoiced unit was reserved; cancelled invoices and released reservations stop counting.
  - *Production* (stock items with an active BOM only): produced / (produced + shortfall), where the shortfall is what no reservation, invoice or production covers. A BOM item served entirely from stock, with nothing produced, has no production stage.
  - *Invoicing*: quantity on valid (not cancelled or rejected) invoices.
  - *Delivery*: quantity on valid delivered invoices.
  Service lines have no reservation or production stage. Example: an order fully invoiced with 60% of it delivered shows Overall 82.5% and Delivery 60%.
- **Reservation completion** = active reserved quantity of the lines' own item (converted to the line UOM) / ordered quantity of the stock lines, each line capped at its ordered quantity. The bar and percentage stop at 100%; the real (uncapped) reserved quantity is still returned and shown in the tooltip.- **Invoices**: valid invoices of the order (`sm_refid = smo_id`, not inter-stock transfers); delivered versus pending.
- **Production**: the order's production jobs, as in the Production Details tab. A job is completed once its stock movements were applied (`tbl_stock_transactions`, action type 12) and pending while they are not.
- **Transfers**: inter-stock transfer invoices of the order; completed = its purchase exists and is not cancelled, pending = the purchase is still to be created (cancelled purchases are shown in the tooltip).

Each figure links to the corresponding tab.

### Sales-order invoices

The **Invoices** tab of the order view lists the invoices created for the order, and **Create Invoice** opens [`web/web_sales/sales_order_invoice.aspx`](web/web_sales/sales_order_invoice.aspx) (`?smoId=`). The invoicing rules are implemented in [`web/App_Code/SalesOrderInvoice.cs`](web/App_Code/SalesOrderInvoice.cs) (a partial of `SalesOrderStock`).

- An invoice is an ordinary `tbl_sales_master` / `tbl_sales_items` bill saved by the same code as `neworder.aspx` (`web_sales_neworder.SaveInvoice`, which both pages call). It is linked with `tbl_sales_master.sm_refid = smo_id`, `sm_is_inter_stock_transfer_invoice = 0` and `tbl_sales_items.sio_id` = the order line. Only rows with both header values count as invoices of the order; normal bills (`sm_refid` NULL) and inter-stock-transfer invoices never do. Each product row also carries the batch it was taken from (`tbl_sales_items.itbh_id` and `itm_batchno`, both set to `tbl_item_batch.itbh_id`); an order line reserved across several batches is invoiced as one row per batch (for example 10 = 4 from batch A + 6 from batch B gives two rows with the same `sio_id`).
- Quantities are in the order line's UOM, the unit of `si_qty`: remaining = `sio_finalqty` - `SUM(si_qty)` of the linked invoices, recalculated from the database on every load and save. `si_qty` must be `decimal(18,3)` ([`sales-order-invoice-decimal-qty.sql`](sales-order-invoice-decimal-qty.sql), run once before deploying), so invoice quantities may have up to 3 decimal places.
- Orders in status Approved, Processed or Partially Delivered can be invoiced. Cancelled (`sm_delivery_status` 4) and rejected (5) invoices no longer count as invoiced, so their quantity can be invoiced again. Saving locks the order row, creates the invoice and then consumes the line's own reservations (oldest batch first, same item only): `tbl_item_batch.itbh_currentqty` and `tbl_itembranch_stock.itbs_stock` are reduced by the invoiced quantity converted to the batch UOM, reservation rows are reduced or deleted, and a batch-level `tbl_stock_transactions` row is written. Product lines can only be invoiced up to their reserved quantity. Everything runs in one transaction, which also recalculates the order status before it commits; the shared saver's `sm_sales_sessionid` check rejects a repeated submission.
- Cancelling or rejecting an invoice (`manageorders.aspx`, `editorder.aspx`) credits the invoice's batches back (`web\App_Code\InvoiceBatchStock.cs`): for every batch in its `tbl_stock_transactions` rows the net quantity (batch UOM) is added to `tbl_item_batch.itbh_currentqty` and `tbl_itembranch_stock.itbs_stock`, with a `cr_qty` ledger row per batch. Reservations are not recreated, so the quantity becomes free stock again and can be reserved and invoiced again. Making a rejected invoice active again debits the same batches (and is refused if a batch no longer holds the quantity). A cancelled invoice cannot be changed any more. Invoices that have no batch ledger rows (older or non-order invoices) keep the previous item-level `itbs_stock` credit only.
- Items and quantities of an invoice created from a sales order cannot be edited in `editorder.aspx` (cancel it and invoice again); prices, discounts and the note can, and the order line (`sio_id`) and batch (`itbh_id`, `itm_batchno`) of every row are kept.
- **Round Off** (`tbl_sales_master.sm_roundoff`, may be negative, 2 decimals, at most 99,999,999.99; the same fields as the Loading Charge: `neworder.aspx`, `sales_order_invoice.aspx`, `editorder.aspx`) is entered manually and saved by the same savers (`InvoiceRoundOff` in [`web/App_Code/InvoiceRoundOff.cs`](web/App_Code/InvoiceRoundOff.cs)): `sm_netamount` = rounded (item net amounts + loading charge + round off). The savers used to store 0; a net amount below 0 is refused. `manageorders.aspx` shows the loading charge and the round off above the total.
- Sales orders have a manual **Round Off** too (`tbl_sales_master_order.smo_roundoff`; `new_sales_order.aspx`, `edit_sales_order.aspx`, shown on `view_sales_order.aspx`): `smo_netamount` = item net amounts + round off. New orders pass it as `master.sm_roundoff` / `sm_netamount` to `sp_save_sales_order_json`, which already stores both; `SalesOrderEdit.Save` writes both and keeps the saved round off when the page does not send one. Same limits as above; a negative net amount is refused.
- **Loading Charge** (`tbl_sales_master.sm_loading_charge`, default 0, 0 or more with up to 2 decimals, at most 99,999,999.99; run [`sales-invoice-loading-charge.sql`](sales-invoice-loading-charge.sql) once before deploying) can be entered on `neworder.aspx`, `sales_order_invoice.aspx` and `editorder.aspx`. The savers (`SaveInvoice`, `editOrder`, via [`web/App_Code/LoadingCharge.cs`](web/App_Code/LoadingCharge.cs)) add it to `sm_netamount` after rounding the item amounts; `sm_total`, discount and tax exclude it. `editorder.aspx` loads the stored value and keeps it when the field is not sent.

### Inter-warehouse stock transfer

> **Deprecated:** [`web/web_sales/sales_order_interstock_transfer.aspx`](web/web_sales/sales_order_interstock_transfer.aspx) and its logic in [`web/App_Code/SalesOrderInterStock.cs`](web/App_Code/SalesOrderInterStock.cs) (a partial of `SalesOrderStock`) are no longer linked from anywhere and show a deprecation notice. They are kept for reference and rollback only; the notes below the next paragraph describe that old invoice-based flow.

The **Inter Stock Transfers** tab of the order view (right after **Invoices**) lists, one page of 10 at a time, the transfers saved through **New Transfer** ([`web/web_sales/new_stock_transfer.aspx`](web/web_sales/new_stock_transfer.aspx)) that carry at least one line of this order (`tbl_stock_transfer_items.smo_id`, or the order of its `sio_id` when `smo_id` is 0). Each row shows the transfer number and date, source and destination warehouse, the order's items (item, batch, quantity, UOM), the quantity and a status, and links to `stock_transfer_details.aspx`; the logic is in [`web/App_Code/SalesOrderTransferHistory.cs`](web/App_Code/SalesOrderTransferHistory.cs). Status follows the documents of the transfer: *Transferred* (stock moved only), *Invoiced* (`sm_id` set) or *Completed* (`pm_id` set; the purchase entry reserves the stock for the order in the target warehouse). Invoice-based transfers made earlier with the old page are still listed below, under **Earlier Invoice-based Transfers**.

**Create New Transfer** opens `new_stock_transfer.aspx?smoId=<order>`. The page loads the order (customer, date, status, warehouse), offers only the warehouses of the user that hold stock reserved for the order as source, and lists only that order's reserved batch rows (`SalesOrderStock.LoadStockTransferRows(source, smoId)`). The review and save steps repeat the check on the server (`StockTransferRequest.smoId`): a line of another order, or one exceeding the reserved/available quantity, is refused. The save, reservation release and stock movement are those of the standalone New Transfer, which still works without `smoId`.

The old invoice-based flow: the **Create New Transfer** button opened `sales_order_interstock_transfer.aspx` (`?smoId=`). It moves stock reserved for the order in a source warehouse to another warehouse.

- Listing: one row per invoice with `sm_refid = smo_id` and `sm_is_inter_stock_transfer_invoice = 1` (the only rows that qualify; ordinary invoices have the flag 0), joined to its purchase by a scalar subquery so no invoice is listed twice. The purchase status is *created* (purchase exists), *pending* (no purchase yet, **Retry Purchase** is offered) or *cancelled* (`pm_status = 0`). A failed purchase attempt is not stored, so it shows as pending. **Details** loads both documents' lines (batch, quantity, CGST/SGST/IGST) and links to the existing `manageorders.aspx` and `managepurchase.aspx` views. After a save the transfer page returns to this tab.

- Flow: source warehouse (one of the user's `tbl_user_branches` that has both `tbl_branch.cust_id` and `tbl_branch.vn_id`) -> target customer (the `cust_id` of every other warehouse that is linked to exactly one warehouse) -> reserved batches of the order in the source warehouse -> whole-number transfer quantities per batch. The target customer's state must equal its warehouse's state, because the invoice procedure decides CGST/SGST or IGST by comparing the customer's state with the source warehouse's state.
- `sp_save_sales_entry1.1` saves the invoice with `branch_id` = source warehouse, `cust_id` = the target customer, `sm_is_inter_stock_transfer_invoice = 1` and per row `itbs_id` / `itbh_id` / `sio_id` of the source warehouse. It reduces `itbs_stock`, the batch and the order line's reservation, but does not check that the reservation covers the quantity, so the page limits each row to `MIN(reservation row, batch quantity, itbs_stock)`. The page then sets `sm_refid = smo_id`; transfer invoices are not counted as invoices of the order (`sm_is_inter_stock_transfer_invoice = 1`).
- `sp_create_purchase_from_sales1.0` creates the purchase in the target warehouse (the single `tbl_branch` with `cust_id` = the invoice customer) against the source warehouse's `vn_id`, with `pm_ref_no` = the invoice id and the same `sio_id`, so the received batch is reserved for the same order line. The page then sets `tbl_purchase_master.sm_id` and `pm_is_inter_stock_transfer_invoice = 1`.
- Both procedures commit internally, so the invoice and the purchase cannot share a transaction. The invoice is saved first; if the purchase fails, the invoice stays, the page reports an incomplete transfer, and **Retry Purchase** calls the purchase procedure again. A purchase already linked to the invoice (by `sm_id`, or by `pm_ref_no`, vendor and warehouse) is never created twice. A named MySQL lock per order serialises concurrent transfers.
- **New Transfer (stock transfer details page):** saving the transfer releases the order line's reservation at the source warehouse. **Create Purchase Entry** (`StockTransferList.CreatePurchase`) then calls `SalesOrderStock.ReserveTransferredStock` ([`SalesOrderStockTransferReserve.cs`](web/App_Code/SalesOrderStockTransferReserve.cs)), which reserves each transfer line that has a `sio_id` again, for the same line and batch, in the target warehouse (`tbl_item_batchstock_reserve.branch_id`). Per sales order, in one transaction: the order must be Approved / Processed / Partially Delivered, and each line is capped at the batch's free stock in the target warehouse (`ibhb_qty` - active reservations there). The purchase has already committed, so an order that cannot be reserved is only reported in the message (reserve it from the sales order). The purchase can be created only once, so the reservation is made once.

### Intra stock transfer (same-state warehouses)

A two-stage movement between two warehouses of the **same** state, independent of sales orders, reservation links and tax. Menu: **Intra Stock Transfer** (Intra Out, Intra In, Transfers). Access follows the New Transfer permission (`tbl_page_links` page 7); ownership of the warehouses (`tbl_user_branches`) decides who may dispatch, edit and receive. All logic is in `web/App_Code/IntraStockTransfer*.cs`; the pages' `[WebMethod]`s only forward to `IntraStockTransfer.Api*`.

- **Intra Out** ([`intra_stock_transfer.aspx`](web/web_sales/intra_stock_transfer.aspx)): source = one of the user's warehouses, target = another warehouse with the same `tbl_branch.branch_state_id` (the page filters the dropdown, the server checks again; a warehouse without a state is refused). An item is picked from the source warehouse, then its batches are listed (only batches of the item's own stock row there, because `sp_save_stock_transfer_intra_out` rejects any other) with stock = `tbl_item_batchbranch.ibhb_qty`, reserved = the sum of `tbl_item_batchstock_reserve` rows of that batch in that warehouse, **free = stock - reserved**; only the free stock can be transferred, in the item's purchase UOM, up to three decimals. The save re-reads the free stock under a named lock of the source warehouse and calls `sp_save_stock_transfer_intra_out` (JSON `master{user_id, from_branch_id, to_branch_id, st_date}` and `items[{itm_id, itbh_id, sio_id=0, smo_id=0, quantity}]`; it commits or rolls back itself). The procedure debits the source at once (stock ledger action type 19, `itbs_stock`, `ibhb_qty`) and values lines at the batch cost; it does not check reservations or states, so the application does. Reservations are never changed.
- **Intra In** ([`intra_stock_receive.aspx`](web/web_sales/intra_stock_receive.aspx), `?stioId=` opens one): lists the dispatches to the user's warehouses that have no `tbl_stock_transfer_intra_in_header` row yet. Receiving calls `sp_save_stock_transfer_intra_in`, which credits the target (action type 20, `ibhb_qty`, the item's stock row is created when missing) and links the receipt through `tbl_stock_transfer_intra_in_header.stio_id`. The procedure takes the received quantities from its caller and requires every dispatched line, so the lines are read from the database, never from the browser, and a version token of the lines the user saw must still match. A dispatch is received once, with a receipt date from the dispatch date to today.
- **Edit** (`intra_stock_transfer.aspx?stioId=`, until the receipt exists): quantities can be lowered, raised (up to the batch's free stock) or an item removed, at least one stays. The procedures have no edit, so `IntraStockTransferEdit.cs` posts the difference in one transaction: `ibhb_qty` is credited or debited (an emptied row is re-created), a correcting action-19 ledger row is **added** (never changed), `itbs_stock` is set from the ledger total and the item row gets the new quantity and amount. The edit and the receipt both take a named lock of the transfer, so they cannot overlap.
- **Transfers** ([`intra_stock_transfer_list.aspx`](web/web_sales/intra_stock_transfer_list.aspx)): one row per Intra Out with its Intra In number, date and user once received. Status: *Dispatched* (waiting for the target), *Pending receipt* (the same, seen by a user of the target warehouse) and *Completed*. Filters: search (Out / In number, item, batch), dispatch dates, status, my Intra Out / Intra In, source, target, user. Actions: Items (dispatched and received quantities), **Edit** (pending, source warehouse's users) and **Receive** (pending, target warehouse's users).
- Stock dispatched and not yet received is in transit: it is in neither warehouse's `ibhb_qty`. The procedures do not touch `tbl_item_batch.itbh_currentqty`.

### Purchase entry: Round Off and Carry Forward Amount

[`purchaseentry.aspx`](web/web_purchase/purchaseentry.aspx) and [`editPurchase.aspx`](web/web_purchase/editPurchase.aspx) have two manual fields (default 0) under the item totals; both pages save through `sp_save_purchase_entry1.3` (JSON `$.roundoff` and `$.carry_forward_amt`, [`sp_save_purchase_entry1.2-roundoff-carryforward.sql`](sp_save_purchase_entry1.2-roundoff-carryforward.sql), run once before deploying).

- **Round Off** (`tbl_purchase_master.pm_roundoff`) and **Carry Forward Amount** (`pm_carry_forward_amt`) can each be negative or positive and are both part of the net amount: `pm_netamount` = sum of the item net amounts + round off + carry forward amount, and that is the vendor ledger credit. Both are also stored in their own columns, so they stay editable. The procedure no longer rounds to a whole number by itself. Old purchases keep the round off they were saved with, so editing one shows it and keeps its net amount.
- Both have at most 2 decimals and an absolute value of at most 99,999,999.99 (`PurchaseAdjustments.Validate`); the procedure also refuses a negative net amount.

### Purchase returns

Goods sent back to a vendor against **one completed purchase** (`pm_status = 1`) of a warehouse. Menu: **Purchase > New Purchase Return / Purchase Returns**. Access follows the Sales Return permission that the old page used (`tbl_page_links` page 38); the user must own the warehouse (`tbl_user_branches`). All logic is in `web/App_Code/PurchaseReturn*.cs`; the pages' `[WebMethod]`s only forward to `PurchaseReturn.Api*`.

- **New** ([`purchasereturn.aspx`](web/web_purchase/purchasereturn.aspx), `?vendorId=` preselects the vendor): warehouse, vendor, purchase, date, note, then the purchase's batch lines. Rate, discount, tax and cess are **read from the purchase line** (unit price = `pi_total / pi_qty`, which is tax-excluded even when the purchase price included tax; tax is 0 when the purchase's `branch_tax_method` is 0), never from the browser. Reason per line: 0 Damaged, 1 Expired, 2 Good condition. Quantities are **whole numbers** because `sp_save_purchase_return_entry1.1` stores `INT`. A line can give back at most `floor(min(purchased - already returned, free stock, tbl_item_batch.itbh_currentqty, stock ledger total))`, where free stock = `ibhb_qty` - active reservations in that warehouse (the Intra Stock Transfer rule). "Already returned" counts cancelled returns too, because the procedure does (its check does not look at `prm_status`).
- **Save** calls `sp_save_purchase_return_entry1.1` (JSON `master{pm_id, vendor_id, branch_id, prm_userid, prm_invoice_no, prm_description, prm_date, prm_session_id, prm_status=1, prm_prefix, prm_suffix, prm_slno}` and `items[{row_no, itbs_id, itbh_id, itm_code, itm_name, pi_price, pi_discount_rate, pri_qty, pri_tax_percentage, pri_cess, pri_type, stock_decrease=1}]`) after re-checking everything under named locks of the warehouse and of the numbering. The procedure debits the batch (`ibhb_qty`, `itbh_currentqty`), `itbs_stock`, the stock ledger (action type 4, with `itbh_id` and `branch_id`) and the vendor ledger (`tbl_transactions` action type 4, `dr`), and sets `tbl_vendor.vn_balance = SUM(cr) - SUM(dr)`. It always needs an `itbh_id` (a `NULL` would fail the NOT NULL column) and rejects a repeated `prm_session_id` (the page token is 18 digits, the column is `DECIMAL(18,0)`) or `prm_invoice_no`. The return number is `branch_returnPrefixPur + serial + branch_returnSuffixPur`, the serial continuing the highest `prm_slno` with the same prefix and suffix in any warehouse (and at least `branch_returnSINoPur`).
- **Status:** 1 Initiated, 2 Received, 3 Approved, 4 Cancelled ([`manage_purchasereturns.aspx`](web/web_purchase/manage_purchasereturns.aspx), `?returnId=`). Receive and Approve only stamp `pri_recieved_*` / `pri_approved_*`; stock and money moved at creation. Roles follow the old pages: admin (user type 1) does everything, type 2 edits and cancels Initiated returns, type 4 receives.
- **Edit** (`purchasereturn.aspx?prmId=`, Initiated only): quantity, reason, remove a line (at least one stays) and the note. The procedure has no edit, so `PurchaseReturnEdit.cs` posts the difference in one transaction: batch and warehouse stock, a correcting action-4 stock-ledger row (added, never changed), `itbs_stock` from the ledger total, line amounts calculated by the database with the procedure's formulas, and a `dr` / `cr` row in the vendor ledger for the difference. A version token of the lines the user saw must still match.
- **Cancel** reverses what the two ledgers hold for the return (so it also undoes edits): stock goes back into the batch and the warehouse, the vendor ledger gets a `cr` row, the status becomes 4. A return without `itbh_id` on its lines (made before batch tracking) is not edited or cancelled here, because its stock rows cannot be told apart from other documents.
- **List** ([`list_purchasereturns.aspx`](web/web_purchase/list_purchasereturns.aspx)): returns of the user's warehouses with filters (search, dates, status, warehouse, vendor, user) and expandable lines. **Print** ([`printPurchaseReturn.aspx`](web/web_purchase/printPurchaseReturn.aspx), `?id=`): the Purchase Return / Debit Note, marked CANCELLED when cancelled.

### Sales returns

Goods a customer sends back against **one delivered invoice** (`sm_delivery_status = 2`, not an inter-stock-transfer invoice) of a warehouse. Menu: **Sales & Invoices > New Sales Return / Sales Returns**. Same permission (`tbl_page_links` page 38) and warehouse ownership rule as the purchase returns. All logic is in `web/App_Code/SalesReturn*.cs`; the pages' `[WebMethod]`s only forward to `SalesReturn.Api*`.

- **New** ([`salesreturn.aspx`](web/web_sales/salesreturn.aspx); `?orderId=` opens it for that invoice, `?customerid=` preselects the customer): warehouse, customer, invoice, date, note, then the invoice's **batch lines** (`itbh_id > 0` with a `Sold ...` row in the stock ledger; older lines without a batch are not returnable here). Rate, discount, tax and cess are **read from the invoice line** (unit price `si_price`, or `si_total / si_qty` for a tax-inclusive invoice; tax is 0 when the invoice's `branch_tax_method` is 0). Reason per line: 0 Damaged, 1 Expired, 2 Good condition (the only one that goes back to stock). Quantities are **whole numbers** (`sp_save_sales_return_entry1.1` stores `INT`), at most `floor(min(line qty, sold of the batch on the invoice - returned))`; "returned" counts cancelled returns too because the procedure does.
- **Save** calls `sp_save_sales_return_entry1.1` **always with `srm_status = 1`**. At status 1 the procedure only validates and stores the return and its lines; at status 2 or more it would post the customer credit with ledger `action_type = 6`, which every sales report reads as a customer **deposit** (the sales-return credit is `action_type = 3` everywhere else), so stock and credit are posted by `SalesReturnEdit.cs` instead. The number is `branch_returnPrefix + serial + branch_returnSuffix` (serial continues the highest `srm_serialNo` with that prefix/suffix, at least `branch_returnSlNo`).
- **Status:** 1 Initiated, 2 Received, 3 Approved, 4 Cancelled ([`manage_salesreturns.aspx`](web/web_sales/manage_salesreturns.aspx), `?returnId=`). Same roles as the purchase returns (admin all, type 2 edits/cancels Initiated, type 4 receives).
  - **Receive** (one transaction): every Good-condition line goes back into its batch and the warehouse (`ibhb_qty`, `itbh_currentqty`, `itbs_stock` from the ledger total, stock-ledger row `action_type = 3` with `itbh_id`, `branch_id` and the sale's `Cost`). The quantity is converted from the invoice unit to the batch unit with the invoice's own ratio (`sum(Sold dr_qty) / sum(si_qty)` of that batch). The customer ledger gets a `cr` row (`action_type = 3`, the whole return total, damaged lines included) and `tbl_customer.cust_amount` is set from the ledger.
  - **Approve** stamps the lines. **Cancel** of an Initiated return only changes the status; of a Received/Approved one it takes the stock out again (refused if the warehouse no longer holds it) and debits the customer again, from what the two ledgers hold for this return.
- **Edit** (`salesreturn.aspx?srmId=`, Initiated only): quantity, reason, remove a line, note. Nothing is posted before receipt, so only the lines and totals change (amounts recomputed by the database with the procedure's formulas). A version token must still match.
- A return made by the mobile apps or old pages (no `itbh_id` on a line, or no invoice) is shown, listed and printed, but not changed here.
- **List** ([`list_salesreturns.aspx`](web/web_sales/list_salesreturns.aspx)) and **Print** ([`PrintSalesReturn.aspx`](web/web_sales/PrintSalesReturn.aspx), `?id=`, the Sales Return / Credit Note).


## Track Batch

The **Track Batch** menu item (above **Purchase**) opens [`web/web_inventory/track_batch.aspx`](web/web_inventory/track_batch.aspx), a read-only list of `tbl_item_batch`, and [`track_batch_details.aspx`](web/web_inventory/track_batch_details.aspx) (`?batchId=`), the batch's origin, reservations, invoices, inter-stock transfers, production use and timeline. All queries are in [`web/App_Code/BatchTrace.cs`](web/App_Code/BatchTrace.cs); nothing writes to the database. Access follows the **Purchase Lists** permission (`tbl_page_links` page 4), the page methods re-check it, and batches are limited to the user's `tbl_user_branches`. [`track-batch-indexes.sql`](track-batch-indexes.sql) holds optional indexes.

How a batch is linked (verified against the live schema and the workflows above):

- **Origin:** a purchase line (`tbl_purchase_items.itbh_id`) or a production output row (`tbl_item_pro_items.itbh_id`, `itpi_inputoutput = 2`). `itbh_created_doc_type` is `2` for both and `itbh_created_doc_id` is the `pi_id` for a purchase but the `itpm_id` for production, so neither is used to tell them apart; a batch with no or ambiguous references shows "Origin Not Identified". A production batch is tied to its sales order the way production history does it (`itbh_custbatchid = PRO-<itpm_id>-<sio_id>`).
- **Customer vs system batch:** `itbh_custbatchid` is a customer batch unless it is empty or the `PUR-<id>-<row>` / `PRO-<id>-<line>` default stored by the purchase / production procedures.
- **Reservations:** `tbl_item_batchstock_reserve` rows (`itbsr_qty` in the batch UOM) through `sio_id`. A reservation is deleted when consumed or released and no history is kept, so only active reservations are listed; consumption is taken from invoices, transfers and production.
- **Invoices:** `tbl_stock_transactions` rows with `action_type = 1`, `itbh_id` and `action_ref_id = sm_id` (batch UOM), plus invoices whose `tbl_sales_items.itbh_id` points at the batch (legacy and inter-stock invoices; their quantity is in the invoice line UOM and is only added to a total when it equals the batch UOM). Cancelled (4) and rejected (5) invoices are listed but not counted in Total invoiced; their stock is credited back to the batch by a `cr_qty` ledger row.
- **Inter-stock transfers:** an invoice with `sm_is_inter_stock_transfer_invoice = 1` (out) and the purchase with `pm_is_inter_stock_transfer_invoice = 1` that receives it (in, `sm_id` / `pm_ref_no` = invoice id). The receiving purchase creates its own batch, so a transfer links two different batches.
- **Production use:** `tbl_item_pro_items` rows with `itpi_inputoutput = 1`.
- **Current quantity:** `itbh_currentqty`, as everywhere else in the application (reservations do not reduce it; free stock is current minus reserved). It is never rebuilt from the other quantities.
- **Other transactions:** `tbl_stock_transactions` rows for the batch that none of the records above explain.

### Batch number display

Wherever a batch number is shown (sales order reservation / production / transfer lists, invoice and stock ledger texts, returns, inter-stock and intra-stock transfers, purchase-return and sales-return screens and prints), the system number `itbh_no` is followed by the manually entered `itbh_custbatchid`, e.g. `B000123 (Manual: ABC-77)`. [`web/App_Code/BatchLabel.cs`](web/App_Code/BatchLabel.cs) builds it (`BatchLabel.Sql("b")` in a query, selected `as itbh_no`; `BatchLabel.Of` for values already read). The default `PUR-<id>-<row>` / `PRO-<id>-<line>` keys and a manual number equal to the system number are not repeated. The label is display-only: batches are always looked up by `itbh_id`. The batch search boxes of those lists also match the manual number.

## Stock View

The **Stock View** menu item (above **Track Batch**) opens [`web/web_inventory/stock_view.aspx`](web/web_inventory/stock_view.aspx), an item-level (not batch-level) stock overview per warehouse or for all warehouses, with item details in [`stock_view_details.aspx`](web/web_inventory/stock_view_details.aspx) (`?itemId=&wh=`) and an Excel export of everything that matches the filters ([`stock_view_export.aspx`](web/web_inventory/stock_view_export.aspx)). All queries are in [`web/App_Code/StockView.cs`](web/App_Code/StockView.cs); nothing writes to the database. Access follows the **Stock Management** permission (`tbl_page_links` page 13), the page methods re-check it, and warehouses are limited to the user's `tbl_user_branches`. [`stock-view-indexes.sql`](stock-view-indexes.sql) holds optional indexes.

Quantities are shown in the item's sales UOM and follow the existing workflows (verified against the live schema):

- **Physical stock:** `tbl_itembranch_stock.itbs_stock` per warehouse (`tbl_branch`). Batches cover only part of it (opening / legacy stock has no batch), so `tbl_item_batch` is not used. The invoice flow deducts it when the invoice is created, so invoiced quantity is already out.
- **Reserved:** `SUM(tbl_item_batchstock_reserve.itbsr_qty)`, in the warehouse of the reserved batch's stock row. Reservations are deleted when consumed or released, so every row is an active hold; consumed / released quantities are not recorded (the details page shows the invoiced quantity of the order line as "consumed"). **Free = Physical - Reserved.**
- **Pending reservation:** per line of an **Approved, Processed or Partially Delivered** order (the statuses that may reserve), `max(0, ordered - invoiced) - reserved by the line on the item`, with the rounding rule of `SalesOrderStock.Compute`. Invoices count unless cancelled / rejected or inter-stock transfers. It belongs to the warehouse of the order; reservations in other warehouses still count against the line, so nothing is counted twice across warehouses. **Projected = Free - Pending** (for all warehouses, from the consolidated totals, never by adding warehouse shortages).
- **Status:** Negative, Shortage (projected < 0), Zero, Pending Demand, Reserved, otherwise Healthy.
- **Item type** (no raw / finished flag exists): Finished Goods when the item has a BOM, Raw Material when it is a BOM component, otherwise Other. **Category** is the item's stock group and **Brand** its spec brand (`tbl_item_master_spe_values`); there is no barcode column.
- Orders still on the pre-migration status values (see `sales-order-status-migration.sql`) are not counted as active.

## QR Manager

The **QR Manager** menu item (between **Inventory** and **OP Center**) opens [`web/web_inventory/qr_manager.aspx`](web/web_inventory/qr_manager.aspx): a searchable, sortable, filterable list of QR code batches (`tbl_qr_code_header`, one row per generation, with the number of QR codes mapped in `tbl_qr_code_details`) and the **New QR Generation** modal. All queries are in [`web/App_Code/QrManager.cs`](web/App_Code/QrManager.cs); access follows the Inventory permission (`tbl_page_links` page 12) and the page methods re-check it.

- **Serials:** the first generation starts at `100001`; later ones start at the last serial in use + 1 (`MAX(series_number)` of `tbl_qr_code_details`, also compared with `MAX(end_series)` of the headers). It is `series_number`, not the `id` surrogate key, that carries the series; `series_number` is `UNIQUE`, so a duplicate can never be stored. Start / End Serial in the modal are read-only (End = Start + Number of QR Codes - 1, 1 to 10,000 per generation).
- **Mapped count:** `tbl_qr_code_header.mapped_count` (QR codes with `mapped_at` set) is stored on the header and kept exact by triggers on `tbl_qr_code_details`, so the list, its Mapped filter / sort and the summary line never count detail rows. Run [`qr-header-mapped-count.sql`](qr-header-mapped-count.sql) once (column, backfill and triggers; safe to re-run). Map / unmap QR codes by updating `tbl_qr_code_details.mapped_at`; do not write `mapped_count` yourself.
- **Generation:** one header (`start_series`, `end_series`, `created_by`, `is_printed = 0`) and one detail row per serial (`header_id`, `series_number`; `batch_id`, `item_master_id`, `mapped_by`, `mapped_at` NULL) in **one transaction**. A MySQL user lock (`<db>:qr_generate`) around "read the last serial + insert" queues concurrent requests, and the start serial shown in the modal is only a preview: the range is decided again under the lock and reported back.

## Operational reports

Nine read-only reports live under **Reports** (`common.js` menu), each on its own page in `web/web_reports/` (own URL and code-behind: `daily_sales_register`, `asm_item_sales`, `dispatch_consolidated`, `loading_plan`, `production_list`, `sales_order_status_report`, `pending_sales_orders`, `manufacturing_report`, `profitability_report`). The pages share the markup in [`ReportShell.ascx`](web/web_reports/ReportShell.ascx), the script [`report-view.js`](web/js/report-view.js), one Excel export, [`report_export.aspx`](web/web_reports/report_export.aspx)`?r=<key>`, and one engine, [`ReportEngine.cs`](web/App_Code/ReportEngine.cs). Each report is a declaration in [`ReportDefs.cs`](web/App_Code/ReportDefs.cs): select list, FROM / WHERE, columns, extra filters and summary cards. A page only names its report key and forwards its two page methods (`getOptions`, `searchReport`) to [`ReportPage.cs`](web/App_Code/ReportPage.cs). Adding a report = one `ReportDef`, a copy of one of the small pages with its key, and a menu line.

- **Mandatory filters on every report:** warehouse (limited to the user's `tbl_user_branches`, "All Warehouses" = every accessible one) and a date range (both dates required, From <= To, at most 366 days; enforced on the page and on the server). Other filters (search, ASM, Route Code, brand / thickness / machine, status) are optional.
- **Paging and summary:** the grid is paginated on the server (25 / 50 / 100). The summary cards and the row count are aggregated over **all** rows that match the filters, never just the visible page. **Excel** exports every matching row (cap 100,000) in the screen's sort order, with title, warehouse and period above the table and a TOTAL row for the columns that can be added up. Quantity columns in mixed units (SQMT, KGS, NOS...) are not added up; the cards split them by unit.
- **Permissions** (`tbl_user_permissions.page_id`, re-checked by every page method): Daily Sales Register, Dispatch, Loading Plan, Production List, Sales Order Status, Pending Sales Orders and Manufacturing use 27 (Sales Reports); ASM Wise Item Sales 28; Profitability 45 (Profit & Loss).

| Key | Rows | Warehouse / date | Notes |
|---|---|---|---|
| `daily-sales-register` | one per invoice | `sm.branch_id` / `sm.sm_date` | Taxable = `sm_tax_excluded_amt`, Net = `sm_netamount`. |
| `asm-item-sales` | one per invoice line | `sm.branch_id` / `sm.sm_date` | Rate = taxable amount / quantity; item specs from `tbl_item_master_spe_values`. |
| `dispatch-consolidated` | one per invoice | `sm.branch_id` / `sm.sm_date` | SO via `sm_refid`; vehicle = `sm_vehicle_no` (else the vehicle user), driver = delivery man (`sm_delivered_id`, phone from `tbl_user_details`). |
| `loading-plan` | one per order (status 2, 3, 9, 10) | `smo.branch_id` / `smo.smo_date` | Delivery site = the order's shipping address; Dispatched = YES (10) / PARTIAL (9) / NO. |
| `production-list` | one per order line with a BOM (orders 2, 3, 9) | `smo.branch_id` / `smo.smo_date` | Remarks = the line's print name; raw-material batch = batches reserved for the line. |
| `sales-order-status` | one per order line (orders 2, 3, 9, 10) | `smo.branch_id` / `smo.smo_date` | Dispatched = quantity on valid invoices; FG = own item reserved (line UOM); RM = other items reserved; WIP = still to produce while RM is reserved. |
| `pending-sales-orders` | one per order (2, 3, 9) | `smo.branch_id` / `smo.smo_date` | Status = Produced (a production entry exists) / Partially Delivered / Reserved / Approved. |
| `manufacturing-report` | one per production entry | output batch branch / `itpm_docdate` | Order via the finished batch `PRO-<itpm_id>-<sio_id>`. |
| `profitability-invoice-wise` | one per invoice line (and batch) | `sm.branch_id` / `sm.sm_date` | Purchase rate = batch `itbh_cost` converted to the line UOM (else `itbs_purchase_price`); sales rate before tax. |

Shared rules: an invoice is a `tbl_sales_master` row with an invoice number that is not cancelled / rejected (`sm_delivery_status` 4 / 5) and not an inter-stock transfer. An order with no saved number is shown as `#<order id>`. **ASM** = the customer's assigned user (`tbl_customer.user_id`); **Route Code** = the district of the customer's location. **Item weight** = quantity x the Item Master `itsv_spec_weight_kg` (kg per sales unit; a KGS quantity is the weight itself); items with no weight count as 0.

Known gaps, not implemented yet: Modified User on orders, scrap weight and an `MF` production numbering, Addt Exp1 / Exp2 on the profitability report (shown as 0), and a planned loading / dispatch date on orders.

## Stored procedures

The configured database currently exposes these procedures:

- `sp_create_purchase_from_sales1.0`
- `sp_save_production_entry`
- `sp_save_production_entry1.1`
- `sp_save_purchase_entry`
- `sp_save_purchase_entry1.1`
- `sp_save_purchase_json`
- `sp_save_sales_entry1.0`
- `sp_save_sales_entry1.1`
- `sp_save_sales_order_json`

Stored procedures can own business rules and transaction boundaries. Inspect their live definitions and callers before changing table writes or reproducing their behavior in application code.

## Working safely with the database

1. Confirm the target database and server version before investigating or making changes.
2. Start with `INFORMATION_SCHEMA` and read-only `SELECT` queries. Avoid selecting personal, customer, or financial record data unless the task specifically requires it.
3. Use parameterized commands. The MySQL helper provides parameter overloads; avoid concatenating user input into SQL.
4. Prefer the existing application workflow or the owning stored procedure for writes. Preserve its transaction, validation, status, tax, and stock rules.
5. Because the database has no declared foreign keys, verify related rows and the effects on stock, transactions, returns, and reports before deleting or changing IDs.
6. There is no complete schema dump or migration history in the repository. Treat live metadata as environment-specific; capture and review explicit schema changes before deployment, and do not assume the inspected sales-order procedure is a full database backup.
7. The MySQL helper catches provider errors and can return `null`, an empty result, or `false`. Check these results at call sites and consult application logs rather than interpreting an empty result as proof that no matching data exists.
