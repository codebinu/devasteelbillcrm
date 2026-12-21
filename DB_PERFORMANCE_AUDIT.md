# Database Performance Audit – InvoiceMe / Deva Steel CRM

> **Status: audit + scripts only. Nothing has been applied to the demo or production database.** Production changes need explicit approval (section E).

## 0. Scope and evidence level (read first)

| Fact | Consequence |
|---|---|
| The database is **MariaDB 12.3 / InnoDB** (`MySql.Data`, `db_connect_mysql`), **not SQL Server**. | All scripts are MariaDB SQL. SQL Server concepts map as: clustered index → InnoDB primary key (every secondary index implicitly carries the PK), Query Store → `performance_schema` digests / slow log, missing-index DMV → none (not available), `ONLINE=ON` → `ALGORITHM=INPLACE, LOCK=NONE`. |
| The repo has no `CREATE TABLE` dump. The schema below was **read live** (`information_schema`, `SHOW CREATE TABLE`, read-only) from the configured demo DB `u611891957_devademo`. | Table/index/column facts are verified. 80 tables, **0 foreign keys, 0 views, 0 triggers, 0 events**, 38 procedures. |
| The demo DB is tiny (largest table 21k rows, ~30 MB total; ledgers hold 53 / 23 rows). | **Volume-dependent claims cannot be measured here.** Findings are therefore driven by *code paths that provably scan* (EXPLAIN + SQL read from the SPs/C#), not by row counts. Run `db-performance-audit-readonly.sql` on production to confirm sizes. |
| The app account cannot read `performance_schema` digests (`SELECT command denied`). Global status counters are server-wide on a shared Hostinger host. | No Query Store-style baseline exists. No index-usage evidence exists → **no index is recommended for removal on usage grounds**. |

## A. Database inventory

### A.1 Tables by business module (live schema; `rows` = demo estimate)

| Module | Tables (PK → notable columns) | Keys / indexes today |
|---|---|---|
| Item & stock masters | `tbl_item_master` (itm_id; 6.9k), `tbl_itembranch_stock` (itbs_id; 21k; stock per branch+item, `itbs_stock`), `tbl_item_uom`, `tbl_item_brand`/`category` (**no PK**), `tbl_item_master_spe_*`, `tbl_item_pricelist` (7k), `tbl_price_master`, `tbl_tax_profile`, `tbl_branch` | `tbl_item_master`: **PK only**. `tbl_itembranch_stock`: PK + 2 composite + brand/category + duplicate of PK |
| Batch / warehouse | `tbl_item_batch` (itbh_id; itbs_id, itm_id, branch_id), `tbl_item_batchbranch` (qty per batch+branch), `tbl_item_batch_master(_items)` (batch numbering) | batch: **PK only**; batchbranch: PK + unique(itbh_id,branch_id) |
| Reservations | `tbl_item_batchstock_reserve` (sio_id, itbh_id, branch_id, itbsr_qty) | **PK only** |
| Sales order | `tbl_sales_master_order` (smo_id), `tbl_sales_items_order` (sio_id, smo_id, itm_id, itbs_id), `tbl_order_approve`, `tbl_sales_order_shp_address` | 6–7 single-column indexes on header; no branch/status index |
| Sales invoice | `tbl_sales_master` (sm_id, sm_refid→order), `tbl_sales_items` (si_id, sm_id, sio_id, itbh_id), `tbl_salesreturn_master/_items` | header: 9 single-column indexes; items: sm_id, sio_id, itbs_id (+dup of PK) |
| Purchase | `tbl_purchase_master` (pm_id, vn_id, branch_id, sm_id), `tbl_purchase_items` (pi_id, pm_id, itbs_id, itbh_id), `tbl_purchase_return_*` | master: pm_sessionid only; items: pm_id, itbs_id |
| Stock transfer | `tbl_stock_transfer_header/_items` (st_id, smo_id, sio_id, itbh_id; header sm_id/pm_id link transfer invoices), `tbl_stock_transfer_intra_out_*`, `tbl_stock_transfer_intra_in_*` (stio_id link), `tbl_stock_transfer_history` (legacy) | **PK only** on all |
| Production / BOM | `tbl_item_pro_master` (itpm_id), `tbl_item_pro_items` (itpm_id, itbh_id, in/out), `tbl_item_master_bom` (output/input item, type; 2.4k), `tbl_itm_conversion_master/_converted_items` | pro_*: PK only; bom: 2 composite |
| Ledgers | `tbl_stock_transactions` (stock ledger: itbs_id, action_type, action_ref_id, itbh_id, dr_qty/cr_qty **float**), `tbl_transactions` (customer/vendor/cash ledger: partner_id/partner_type, branch_id, dr/cr, action_type/action_ref_id), `ac_action_type` | stock ledger **PK only**; `tbl_transactions` PK + unique(session_id,dr,cr,action_type) |
| Parties / payments | `tbl_customer` (12.8k), `tbl_vendor`, `tbl_customer_category`, `tbl_payment_edits`, `tbl_incm_exps*` | PK only (+dup) |
| Security / config | `tbl_user_details` (**no PK, no index**; referenced ~480×), `tbl_user_*`, `tbl_page_links`, `tbl_system_settings` (no PK) | – |
| Scratch / unreferenced | `deva_items_updated`, `tbl_item_master_bom1`, `tbl_item_master_bom_old` (0 references in code/SPs) | – |

Procedures that own the transactional rules (all present in the live DB): `sp_save_purchase_entry1.x / sp_save_purchase_json`, `sp_save_sales_entry1.x`, `sp_save_sales_order_json`, `sp_save_production_entry1.x`, `sp_save_stock_transfer_entry1.x`, `sp_save_stock_transfer_intra_in/out`, `sp_save_sales_return_entry1.x`, `sp_save_purchase_return_entry1.x`, `sp_save_transfer_purchase/sales_doc1.0`, `usp_CalculateBOMRequiredQty`. Many are kept in several versions (`1.0 … 1.3`); only the newest is live-called.

### A.2 Module dependency map (application-enforced; the DB declares no FKs)

```mermaid
flowchart LR
  SO[Sales Order<br/>tbl_sales_master_order / _items_order] -->|sio_id| RES[Reservation<br/>tbl_item_batchstock_reserve]
  RES -->|itbh_id| BAT[tbl_item_batch + tbl_item_batchbranch]
  SO -->|smo_id| ST[Stock Transfer<br/>header/items, intra out/in]
  SO -->|sm_refid / sio_id| SI[Sales Invoice<br/>tbl_sales_master / _items]
  SO -->|sio_id| PRO[Production<br/>tbl_item_pro_master/_items + BOM]
  PRO -->|itbh_id in/out| BAT
  PUR[Purchase<br/>tbl_purchase_master/_items] -->|itbh_id, itbs_id| BAT
  BAT -->|itbs_id| STK[tbl_itembranch_stock]
  SI -->|Sold| LEDS[(tbl_stock_transactions)]
  PUR -->|Purchase| LEDS
  PRO -->|Produce/Consume| LEDS
  ST -->|Transfer| LEDS
  SI -->|dr| LEDP[(tbl_transactions<br/>partner ledger)]
  PUR -->|cr| LEDP
  LEDS -->|SUM(cr-dr) -> itbs_stock| STK
  LEDP -->|SUM(dr-cr) -> cust_amount / vn_balance| PARTY[tbl_customer / tbl_vendor]
```

The two ledgers are the join point of every module: each stock-moving procedure appends to `tbl_stock_transactions` and **re-sums the ledger by `itbs_id`** to refresh `itbs_stock`; each sale/purchase/return appends to `tbl_transactions` and **re-sums by partner** to refresh `cust_amount` / `vn_balance`.

## B. Performance audit report

Evidence tags: **[SP]** stored-procedure text read from the live DB, **[APP]** C# in `web/`, **[PLAN]** `EXPLAIN` on live DB (all 12 probed hot queries listed in section 5), **[SCHEMA]** `information_schema`.

| # | Table | Index / column | Issue | Reason | Expected impact | Solution | Priority |
|---|---|---|---|---|---|---|---|
| 1 | `tbl_stock_transactions` | `itbs_id` | Full scan to compute closing stock | `SELECT SUM(cr_qty-dr_qty) … WHERE itbs_id=?` runs in `sp_save_purchase_entry1.x`, `sp_save_production_entry1.x` (input **and** output item), `sp_save_stock_transfer_entry1.x` (from/to), `sp_save_stock_transfer_intra_in/out`, plus `PurchaseReturnEdit`, `SalesReturnEdit`, `IntraStockTransferEdit`, `PurchaseReturn(List)` **[SP][APP]**; PK-only table → `type=ALL` **[PLAN]** | Cost and lock hold-time of *every* stock transaction grows linearly with the whole ledger. Local synthetic (200k rows): 188 ms → 0.07 ms | `ix_stx_itbs_date_cov (itbs_id,date,cr_qty,dr_qty)` – index-only SUM; `date` also serves Stock View history order | **Critical** |
| 2 | `tbl_transactions` | `partner_id, partner_type, branch_id` | Full scan for outstanding balance | `SELECT SUM(dr)-SUM(cr) … WHERE partner_id=? AND partner_type=? [AND branch_id=?]` in `sp_save_sales_entry1.x`, `sp_save_sales_return_entry1.x`, `sp_save_purchase_entry1.x`, and ~20 call sites in `app_Retailer/Salesman/Warehouse` (each receipt/sale also inserts `closing_balance` with the same SUM) **[SP][APP]**; only secondary key leads with `session_id` **[SCHEMA][PLAN]** | Customer/vendor posting and outstanding cost scale with total ledger. Synthetic (100k rows): 122 ms → 0.04 ms | `ix_trn_partner_cov (partner_type,partner_id,branch_id,dr,cr)` | **Critical** |
| 3 | `tbl_stock_transactions`, `tbl_transactions` | `action_type, action_ref_id` | Document-level lookups scan the ledgers | Purchase edit/delete, production "moved" check, return posting (`GROUP BY itbs_id,itbh_id`), invoice batch stock, transfer ledger, `UPDATE tbl_transactions … WHERE action_type=? AND action_ref_id=?` **[SP][APP]** | Linear → logarithmic; also shortens locks of UPDATE/DELETE by document | `ix_stx_action_ref`, `ix_trn_action_ref` | **High** |
| 4 | `tbl_item_batchstock_reserve` | `sio_id, itbh_id, branch_id` | No index; scans **and locks** | `WHERE sio_id=? AND itbh_id=? … LIMIT 1` (sales entry), `SELECT sio_id … WHERE itbh_id=? FOR UPDATE` (`SalesOrderProduction.cs:673`), `DELETE … WHERE sio_id=?`, `SUM(itbsr_qty) WHERE itbh_id=?` (≥12 sites) **[SP][APP]** | An unindexed `FOR UPDATE` locks every row it examines → unrelated reservations/production serialize (lock waits, deadlock risk) | `ix_res_sio_itbh (sio_id,itbh_id)`, `ix_res_itbh_branch (itbh_id,branch_id)` (qty deliberately **not** indexed: it is updated on every consumption) | **High** |
| 5 | `tbl_item_batch` | `itbs_id` | Batch table is PK-only | Stock→batch joins `b.itbs_id=tis.itbs_id` in `SalesOrderStock`, transfer/sales/intra SPs **[SP][APP]** | Reservation/availability screens scale with all batches ever created | `ix_batch_itbs` (T1); `ix_batch_itm_branch`, `ix_batch_custbatch` (T2) | **High** |
| 6 | `tbl_item_pro_items`, `tbl_stock_transfer_items`, `tbl_stock_transfer_intra_out_items`, `tbl_stock_transfer_intra_in_items/_header`, `tbl_salesreturn_items` | `itpm_id`, `st_id`, `stio_id`, `stii_id`, `srm_id` | Header→detail key columns unindexed (the DB has no FKs, so nothing created these implicitly) | Detail rows are always loaded by header **[APP][PLAN]** | Small now; grows with every production/transfer/return | One narrow index each (`ix_proi_itpm`, `ix_sti_st`, `ix_stioi_stio`, `ix_stiii_stii`, `ix_stii_stio`, `ix_sri_srm`) | **High** (cheap, append-only) |
| 7 | `tbl_item_master` | `itm_code` | PK only; lookups by code scan 6.9k rows | ~96 `itm_code =/LIKE` sites incl. duplicate-code check on save **[APP][PLAN]** | Every code search/scan | `ix_itm_code` (non-unique: uniqueness is app-enforced and unverified) | **High** |
| 8 | `sp_save_purchase_entry1.3` | `tbl_item_batchbranch.ibhb_qty` | Global cleanup scan | `DELETE FROM tbl_item_batchbranch WHERE ibhb_qty = 0;` executes on every purchase **edit** – scans (and X-locks while scanning) the whole table, touching other branches/batches **[SP]** | Grows with batch×branch rows; lock footprint outside the document | **SP change** (not an index – ibhb_qty is rewritten on every sale/transfer): restrict to `itbh_id IN (batches of this document)` | **High** |
| 9 | `sp_save_production_entry1.x` / purchase | `tbl_item_batch.itbm_prefix` | Function on indexed-candidate column | `WHERE CONVERT(itbm_prefix USING utf8mb4) COLLATE utf8mb4_general_ci = CONVERT(COALESCE(v_itbm_prefix,'') …)` (serial lookup) — a workaround for column `utf8mb4_general_ci` vs procedure/server `utf8mb4_unicode_ci` **[SP][SCHEMA]** | Full batch-table scan on every batch creation, and no index could ever serve it | Fix at the root: declare the SP variables `… COLLATE utf8mb4_general_ci` and compare plainly; then `ix_batch_*(itbm_prefix,…)` becomes usable | **High** |
| 10 | `SalesOrderOverview.cs` (order overview) | `tbl_item_batch.itbh_custbatchid` | Non-SARGable join | `b.itbh_custbatchid = concat('PRO-',b.itbh_created_doc_id,'-',sio.sio_id)` references only `b`'s own columns → no index can drive it; evaluated per order line **[APP]** | Order overview cost = order lines × all batches | App rewrite (section F-3); `ix_batch_custbatch` helps only after rewrite | **High** |
| 11 | many pages | `date(col) >= …` (≈120 sites) | Function on column | `date(tr.date)`, `date(sm.sm_date)` in WHERE **[APP]** | Defeats any date index; scans ledger/header by branch | Rewrite as `col >= @d AND col < @d + 1 day` (F-4); then `ix_trn_branch_date` (T2) | **Medium** |
| 12 | sales/purchase/order headers | `branch_id`, `*_delivery_status`, `pm_date`, `vn_id`, `sm_sales_sessionid` | No branch/status/date index on any header | 77 `sm.branch_id=`, 44 `smo.branch_id`, 600+ status filters; mobile idempotency check `WHERE sm_sales_sessionid=?` **[APP]** | List pages/paging by `sm_id DESC` need filesort/scan | Tier 2: `ix_sm_branch_status`, `ix_smo_branch_status`, `ix_sm_sessionid`, `ix_pm_branch_date`, `ix_pm_vn`, `ix_pm_sm` | **Medium** (verify on production volume) |
| 13 | 9 tables | `branch_id, cust_id, cust_cat_id, itbs_id, pi_id, si_id, sio_id, sm_id, smo_id` | **Exact duplicate of the PRIMARY KEY** | Same single column as PK; confirmed by `information_schema.statistics` **[SCHEMA]** | Pure write/space overhead on header & line tables (sales/purchase/stock rows) | `db-performance-cleanup-DESTRUCTIVE.sql` (guarded drop) | **Medium** |
| 14 | `tbl_itembranch_stock` | `wdbi_branch_id_itm_id_itbs_stock_…` | Hot-updated column inside an index key | `itbs_stock` is rewritten on every stock movement, so each movement also rewrites this index entry (delete-mark + insert) **[SCHEMA][SP]** | Extra write amplification on the single hottest row type | Do **not** change blindly: it enables "in stock" item search; evaluate on production (audit pack §6, over a full business cycle). Add `ix_ibs_itm_branch` (T2) for item-only access | **Medium** |
| 15 | `tbl_sales_master(_order)` | `*_netamount, *_refno, *_userid, *_date` | Possibly low-value single-column indexes (4 per header table) | Measure/low-selectivity columns; **no usage data available** **[SCHEMA]** | Write overhead on headers | **Not dropped.** Review with production usage stats over a business cycle | **Low** |
| 16 | `tbl_stock_transactions` | `dr_qty, cr_qty, closing_stock` | `FLOAT` quantities | Everything else is `DECIMAL(18,6)`; SUM of floats drifts and mixes types in `SUM(cr_qty-dr_qty)` **[SCHEMA]** | Correctness more than speed; precision errors in closing stock | **No change made** (data/business impact). Plan a separate migration to `DECIMAL(18,6)` | **Medium** |
| 17 | all | collations | Mixed collation | 4 tables (`tbl_item_batchbranch`, `tbl_stock_transfer_intra_out_items`, `ac_action_type`, `deva_items_updated`) are `utf8mb4_unicode_ci`, 76 are `general_ci`; server default `unicode_ci` **[SCHEMA]** | Root cause of the `CONVERT(...) COLLATE` hacks (#9) and of join-column conversions | Pin SP variables to `general_ci`; align the 4 tables in a maintenance window (rebuild) – not in this script | **Medium** |
| 18 | 13 tables | no PRIMARY KEY | `tbl_user_details` (login, 483 refs), `tbl_item_brand/category`, `tbl_system_settings`, `tbl_pending*`, `tbl_offer_*`, … | Hidden 6-byte row id; no uniqueness; `tbl_user_details` has no index at all **[SCHEMA]** | Negligible today (24 rows) | Add PKs/unique in a controlled change (structure change → not in this script) | **Low** |
| 19 | `deva_items_updated`, `tbl_item_master_bom1`, `tbl_item_master_bom_old` | – | 3 unreferenced copies (≈7 MB, 12 % of data) | 0 references in code/SPs **[APP][SP]** | Backup/restore size only | Archive then drop after owner confirmation | **Low** |
| 20 | SP set | – | Duplicate procedure versions (`…1.0`…`1.3`, 38 total) | Version copies identical in size (e.g. `1.2` = `1.3`) | None at runtime; maintenance risk | Retire unused versions | **Low** |

**Checked and found healthy / no action:** InnoDB persistent stats are on with auto-recalc (a new index gets statistics automatically); transaction isolation is `READ-COMMITTED` (good for this workload: no gap locks); the SPs lock batches with `ORDER BY itbh_id … FOR UPDATE` (consistent lock order); `Innodb_deadlocks = 2` since server start (server-wide, shared host – no evidence of a deadlock problem); `data_free` is a few MB (no rebuild warranted); no foreign keys exist – and **none are added**: they would add locking/validation cost and legacy rows (zero IDs, placeholder items) are not verified to satisfy them.

## C. SQL optimization scripts (all validated – see section 5)

| File | Purpose | Touches data/structure? |
|---|---|---|
| [`db-performance-optimization.sql`](db-performance-optimization.sql) | **Main script.** Adds Tier 1 (14 indexes, default) / Tier 2 (+17, `SET @perf_max_tier=2`). Idempotent, online, equivalence-checked, logs CREATED/SKIPPED/FAILED. Optional `ANALYZE TABLE` flag (off). | Only adds secondary indexes |
| [`db-performance-cleanup-DESTRUCTIVE.sql`](db-performance-cleanup-DESTRUCTIVE.sql) | Separate, guarded drop of 9 PK-duplicate indexes + repo-script indexes superseded by new composites. Refuses unique/PK/non-prefix indexes. | Drops redundant indexes only |
| [`db-performance-rollback.sql`](db-performance-rollback.sql) | Drops every `ix_*` index added; re-creates the dropped duplicates. Idempotent. | Index-only |
| [`db-performance-audit-readonly.sql`](db-performance-audit-readonly.sql) | Production baseline/evidence queries (sizes, duplicate-index detector, usage, digests, locks, stats age). | Read-only |

Why these designs (index write-cost review, high-write tables):

* `tbl_stock_transactions` / `tbl_transactions` are **append-only in the code reviewed** (`tbl_stock_transactions` is never UPDATEd; `tbl_transactions` UPDATEs touch `last_updated_date`, or `dr/cr/date` only in income/expense/order-date edits). Extra indexes therefore cost one index insert per ledger row, in exchange for removing a scan from every transaction. The covering columns (`cr_qty,dr_qty`, `dr,cr`) are included because the SUM is the dominant query; if production ledger inserts prove latency-critical, drop the trailing columns (keep the leading ones) – still a large win.
* `tbl_item_batchstock_reserve`: `itbsr_qty` is intentionally not indexed (updated on every consumption). Composite order follows the actual predicates (`sio_id` then `itbh_id`; `itbh_id` then `branch_id`); `itbrs_by` lookups are served by the `sio_id` prefix. `branch_id` is not leading because the code reads it as `ifnull(nullif(r.branch_id,0),b.branch_id)` (non-SARGable).
* No index was created on `tbl_item_batchbranch.ibhb_qty`, `itbs_stock`, or any measure column. No index on `LIKE '%…%'` columns (cannot be used).
* No duplicate or overlapping index is created: the helper skips any request whose column list is already a leading part of an existing index, so it is safe on production where the repo's older `*-indexes.sql` scripts may have been applied.

## D. Risk assessment

| Change | Risk | Mitigation |
|---|---|---|
| New indexes on `tbl_stock_transactions` (2 T1, 1 T2), `tbl_transactions` (2 T1, 1 T2) | +1 index insert per ledger row; larger buffer-pool footprint (covering columns) | Append-only tables; measure insert latency before/after; the covering tail can be trimmed |
| `ix_trn_partner_cov` | `dr`,`cr` updates (income/expense edits) rewrite the entry | Rare edits |
| `ix_sm_*`, `ix_smo_*`, `ix_pm_*` (T2) | Header writes slightly costlier | T2 is opt-in; apply after confirming slow-log evidence |
| DDL itself | `ALGORITHM=INPLACE, LOCK=NONE` still takes a brief exclusive metadata lock at start/end; a long open transaction on the table delays it, and the waiting DDL then **queues other sessions** | `lock_wait_timeout=10` fails fast (logged `FAILED`, safe to retry); run off-peak; check `INNODB_TRX` first |
| Optimizer plan changes | A new index can change a plan for an unrelated query | Capture baseline plans (audit pack §10) and compare; rollback script is index-only |
| Cleanup script | Dropping an index a query relied on | Only exact PK duplicates / strict prefixes are dropped; no `USE/FORCE INDEX` hints exist in code or SPs; reversible |
| Not changed by design | Float→decimal, collation alignment, PK additions, FKs, SP rewrites | Need data validation and a maintenance window – listed in section F |
| Application functionality | None: no schema, data, SP, or code is changed | – |

## E. Execution plan

1. **Approval** for the target database (this audit ran on demo only).
2. **Baseline (before)** on production, off-peak: run `db-performance-audit-readonly.sql`; capture `EXPLAIN FORMAT=JSON`/`ANALYZE FORMAT=JSON` for the section-5 queries; note p95 of the save endpoints (sales invoice, purchase, production, transfer).
3. **Backup:** full logical/physical backup (`mariadb-dump --single-transaction --routines` or provider snapshot); verify restore. Not strictly needed for index adds, mandatory before the cleanup script.
4. **Window:** low traffic (no month-end/stock-take). Check no long transaction (`information_schema.INNODB_TRX`) on the target tables.
5. **Apply `db-performance-optimization.sql`** (Tier 1). Read the result grid; any `FAILED` row is retried after the cause (usually a metadata-lock timeout) clears.
6. **Smoke test** the app: create sales invoice, purchase, production entry, stock transfer, reservation; compare plans/latency with the baseline.
7. **Soak** ≥ 1 business cycle, then decide Tier 2 (`SET @perf_max_tier = 2;`) using slow-log/digest evidence.
8. **Cleanup** (`…-DESTRUCTIVE.sql`) only after steps 5–7 are stable and the backup is verified.
9. **Rollback** at any point: `db-performance-rollback.sql` (section 2 undoes the optimization; section 1 only if cleanup ran).

## 5. Validation strategy (Phase 5) and expected improvement

**Baseline captured (live demo, `EXPLAIN`, 12 hot queries):** 9 are `type=ALL` full table scans (closing-stock SUM, ledger by document – with temporary table + filesort, partner outstanding, transaction by document, reserved-by-batch, production items by document, transfer items by header, item by code over 6,933 rows, batch by item); 2 are full primary-key index scans (reservation by line+batch, invoice list by branch/status); only 1 is a real index range (stock by item + branches, via the existing composite). Raw output: all 12 plans were saved in the session files (`explain_baseline.txt`). Demo volume makes timings meaningless, so the **before/after was measured on a scratch copy** (local MariaDB 10.4, schema recreated from the live DDL, 200k stock-ledger and 100k partner-ledger synthetic rows – *synthetic, indicative only*; the scratch database has been dropped):

| Query | Before | After |
|---|---|---|
| Closing stock `SUM(cr_qty-dr_qty) WHERE itbs_id=?` | `ALL`, 200,000 rows, 188 ms | `ref ix_stx_itbs_date_cov`, 100 rows, index-only, 0.07 ms |
| Party outstanding `SUM(dr)-SUM(cr) WHERE partner…` | `ALL`, 100,000 rows, 122 ms | `ref ix_trn_partner_cov`, 34 rows, index-only, 0.04 ms |
| Ledger by document | `ALL`, 200,000 rows, 206 ms | `range ix_stx_action_ref` |

The same run proved: idempotent re-run (all SKIPPED), Tier 2 creation (17), cleanup (9 dropped, re-run no-op), rollback (back to the original 59 indexes, 0 `ix_*` left, re-run no-op).

**Measure after the change** (production): query time, `rows_examined` and `Handler_read_rnd_next` per statement (digest), logical reads (`Innodb_buffer_pool_read_requests` delta), physical reads (`Innodb_buffer_pool_reads` delta), seek vs scan and key-lookup (`ANALYZE FORMAT=JSON`: `access_type`, "Using index"), lock waits (`Innodb_row_lock_waits/time`), deadlocks (`Innodb_deadlocks`, `SHOW ENGINE INNODB STATUS`), `Created_tmp_disk_tables`.

**Expected impact ranking:** (1) #1 closing-stock index, (2) #2 partner-outstanding index, (3) #4 reservation indexes (also reduces lock contention), (4) #3 document lookups, (5) #8/#9/#10 SP/app fixes (largest *unresolved* items – indexing alone cannot fix them), (6) #5–#7 lookup indexes, (7) Tier 2 and cleanup (write-side gains, modest).

## F. Further recommendations (not solvable by indexing)

1. **Stop recomputing balances from full history on every write.** Closing stock (`SUM(cr_qty-dr_qty) WHERE itbs_id`) and partner balances are recomputed per line/document. With the new indexes this is cheap, but the O(history) design remains; prefer `itbs_stock = itbs_stock ± qty` under the existing row lock (the SPs already lock the stock/batch rows) and keep the SUM as a periodic reconciliation, or add a closing-balance snapshot per period.
2. **Purchase-edit SP:** scope the `DELETE FROM tbl_item_batchbranch WHERE ibhb_qty = 0` to the batches of the document being edited (finding #8).
3. **Batch serial / collation (finding #9, #17):** declare the SP variables with the column collation and remove the `CONVERT(…)` wrapper; align the four `unicode_ci` tables.
4. **`SalesOrderOverview.cs` production join (#10):** derive production batches through `tbl_item_pro_items`/`tbl_item_pro_master` (indexed by `itpm_id`, `itbh_id`) and the order's `sio_id`, or persist the originating `sio_id` on the batch/production line; avoid `concat(...)` on the join key.
5. **Date predicates (#11):** replace `date(col) = '…'` with half-open ranges on the raw column (≈120 sites), then enable `ix_trn_branch_date` / `ix_pm_branch_date`.
6. **Leading-wildcard `LIKE '%…%'` (188 sites):** cannot use B-tree indexes; require ≥3 characters, add `LIMIT`/paging, or add a FULLTEXT index on `tbl_item_master(itm_name)` and `tbl_customer(cust_name)` for search boxes.
7. **Dynamic SQL built by string concatenation** (e.g. `cust_sessionid='…'`, `date_from`/`branch_id` literals in `app_*.aspx.cs`): beyond injection risk, it defeats plan reuse and forces implicit string↔decimal conversions on `sm_sales_sessionid`/`cust_sessionid` (`DECIMAL`). Use `MySqlParameter` with the column's type.
8. **`GROUP BY sm.sm_id … ORDER BY sm.sm_id DESC` list queries** that join the ledger for outstanding amounts (`app_*`, `dashboard`): aggregate the ledger in a derived table keyed by `action_ref_id` (now indexed) instead of joining then grouping.
9. **Quantity types:** migrate `tbl_stock_transactions` `FLOAT` quantities to `DECIMAL(18,6)` (data check first).
10. **Housekeeping:** archive unreferenced tables, retire superseded SP versions, add primary keys to the 13 key-less tables.
11. **Security (found while auditing – outside this task's scope):** `web/Web.config` commits live database credentials (several environments, including a root login). Move them to environment/secret configuration and rotate the passwords.
12. **Platform:** the host is shared (50 GB buffer pool, 2000 max connections, `innodb_flush_log_at_trx_commit=2`); server variables cannot be tuned with the application account. Server-wide counters (`Created_tmp_disk_tables`, `Select_scan`, `Innodb_row_lock_waits`) cannot be attributed to this schema; if the production DB is on a dedicated server, review them there.
