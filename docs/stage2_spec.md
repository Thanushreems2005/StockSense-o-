# StockSense O - Stage 2 Spec (Sales ingestion)

Status: DRAFT v1. Date: 2026-12-22. Source: Database Design Rationale v7 Final (sections 4 and 12) and Business Rules v7. Items marked (provisional) are proposals for the owner to decide. No SQL is written until this spec is approved.

## 1. Scope

Tables: transactions and transaction_lines only. Orders, receipts, inventory snapshots and recommendation runs belong to Stages 3 and 4. There are no customer returns or refunds: a negative quantity is a "documented correction" only.

Exit criteria (frozen design): repeatable import; duplicate identifiers, dates, quantities, currency and line values validated; correction provenance supported.

## 2. transactions (one customer bill)

| Column | Type | Rule |
|---|---|---|
| transaction_id | BIGINT identity | primary key |
| store_id | INTEGER NOT NULL | foreign key to stores |
| source_bill_id | TEXT NOT NULL | not blank after trimming |
| sold_at | TIMESTAMPTZ NOT NULL | bill timestamp |
| status | TEXT NULL | not blank when present (provisional) |
| currency | CHAR(3) NULL | upper-case 3-letter code when present (provisional) |
| source_system | TEXT NULL | (provisional) |
| import_batch_id | TEXT NULL | supports repeatable import and provenance (provisional) |

Keys: UNIQUE (store_id, source_bill_id) (provisional; see open point 1). Index: (store_id, sold_at).

## 3. transaction_lines (one bill line)

| Column | Type | Rule |
|---|---|---|
| transaction_line_id | BIGINT identity | primary key |
| transaction_id | BIGINT NOT NULL | foreign key to transactions |
| source_line_id | TEXT NOT NULL | not blank after trimming |
| sku_id | BIGINT NOT NULL | foreign key to skus |
| quantity | INTEGER NOT NULL | not zero |
| list_price | NUMERIC(12,2) NULL | at least 0 when present |
| selling_price | NUMERIC(12,2) NULL | at least 0 when present |
| discount_amount | NUMERIC(12,2) NULL | at least 0; total discount on the line (provisional) |
| line_amount | NUMERIC(14,2) NULL | not enforced by arithmetic in the database |
| correction_reason | TEXT NULL | see rule below |
| correction_source | TEXT NULL | see rule below |

Keys: UNIQUE (transaction_id, source_line_id). Index: (transaction_id, sku_id).

Correction rule: quantity < 0 requires a non-blank correction_reason AND a non-blank correction_source (label: "documented correction", never a return). quantity > 0 requires both to be NULL.

## 4. Loader checks (Python; proposed L-22 to L-30)

- L-22 duplicate source bill ids per store in the file
- L-23 duplicate source line ids within a bill
- L-24 sold_at inside a season window (half-open) and within the store's trading dates (closed_on is included)
- L-25 every SKU exists
- L-26 quantity is a whole, non-zero number
- L-27 currency: one upper-case code per import
- L-28 line_amount reconciles with quantity x selling_price - discount, within 0.01, when all are present
- L-29 selling_price at most list_price (warning only)
- L-30 negative quantity has reason and source
- Numeric sentinel values (-1, 9999) are handled here (backlog item)

Deferred to Stage 3 (needs orders and receipts): cumulative units sold at most units received per store, SKU and season; orders or shipments dated after season start (warning).

## 5. SQL tests (proposed T-39 onwards)

Accept: a bill with two lines; a negative line with reason and source; the same source_bill_id in two different stores; the same SKU on two bills.

Reject, with the constraint name asserted: duplicate (store, source bill); duplicate (transaction, source line); missing store; missing SKU; zero quantity; negative price; negative quantity without a reason; negative quantity with only one of reason and source; positive quantity with a correction reason; blank source ids; lower-case currency.

## 6. Open points (owner decides)

1. Scope of source_bill_id uniqueness: per store (proposed) or per source system.
2. Meaning of discount_amount: per line total (proposed) or per unit; rounding rule.
3. sold_at: timestamp with time zone (proposed) and the store's local time zone.
4. Currency: optional per bill (proposed) or required.
5. Repeatable import: skip rows already loaded (store, source bill) plus import_batch_id (proposed), or replace by batch.
6. The weekly store x recipe sales in the simulator spec (section 4) are a DERIVED aggregate of transaction_lines, not a stored source table. The generator therefore emits bills and lines.
7. Keep the status and source_system columns or drop them.
