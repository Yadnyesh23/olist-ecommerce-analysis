# Data Cleaning Log

This log contains the issue in the tables, what decision i made and what is the reason for particular decision

## Orders

| Column | Issue | Decision | Reason |
|---|---|---|---|
| All 5 timestamp columns | Stored as strings | Converted to datetime | Needed for date arithmetic (delivery_days, delay_days) |
| order_approved_at | 160 nulls: 141 canceled, 5 created, 14 delivered | Keep all rows, leave as NaT | Canceled/created orders were never approved, so null is expected. 14 delivered orders without approval are a data-entry anomaly; kept, since approval time is not used in core metrics |
| order_delivered_carrier_date | 1,783 nulls (status breakdown: 2 approved, 550 canceled, 5 created, 2 delivered, 314 invoiced, 301 processing, 609 unavailable) | Keep, leave as NaT | Order not yet handed to carrier (canceled, unavailable, invoiced, processing, created, approved). 2 delivered orders have no carrier date: flagged |
| order_delivered_customer_date | 2,965 nulls (status breakdown : approved  2, canceled 619,created 5, delivered 8, invoiced 314, processing 301, shipped 1107, unavailable 609) | Keep, leave as NaT | Not delivered yet (shipped, canceled, etc.). X delivered orders with no date are excluded from delivery metrics |
| order_status | 5 orders in `created` with only purchase time | Keep, but exclude from revenue and delivery analysis | Never approved or shipped |
| order_delivered_carrier_date | 166 rows where carrier date is before purchase | Keep rows, flag `carrier_date_anomaly`, do not use carrier date for these | Impossible sequence, so carrier date is unreliable. Core metrics use purchase to customer date, so delivery_days is unaffected. |
| order_delivered_carrier_date | 23 rows where customer delivery is before carrier handover | Keep rows, flag same column; keep delivery_days only if customer date is after purchase | Carrier date is unreliable again. Customer date is the one the business cares about. |
| order_delivered_customer_date | 6 canceled orders with a delivery date | Keep, flag `status_date_conflict`; exclude from revenue and delivery metrics (status is not delivered) | Possibly canceled or returned after delivery. Status decides revenue scope. |
| order_delivered_customer_date | 8 delivered orders with null delivery date | Keep, leave NaT; delivery_days, delay_days and is_late stay null | Cannot compute delivery metrics. Imputing would invent data. Still count as delivered for revenue. |
| order_approved_at | 14 delivered orders with null approval | Keep, leave NaT | Approval time isn't used in core metrics. Order clearly completed. |
| (consistency checks) | <counts from the checks above> | <decision> | <reason> |

## Orders: Data-Quality Flags

| Flag | Formula | Rows flagged | Purpose |
|---|---|---|---|
| carrier_date_anomaly | carrier_date < purchase_timestamp OR customer_date < carrier_date | <count> (166 + 23, minus overlap) | Marks orders with impossible carrier timestamps so carrier-based metrics can exclude them |
| status_date_conflict | order_status != 'delivered' AND customer_date is not null | <count> | Marks status/date contradictions (e.g. 6 canceled orders with a delivery date); excluded from revenue and delivery metrics |

## Orders: Feature Engineering

Valid delivery rows = status is `delivered`, customer delivery date is not null, and delivery date >= purchase date. Delivery features are computed only on these rows and are NaN otherwise.

| Feature | Formula | Purpose (business question) |
|---|---|---|
| delivery_days | (customer_date - purchase_timestamp) in fractional days, valid rows only | Actual delivery time (Q3, Q4) |
| estimated_days | (estimated_delivery_date - purchase_timestamp) in fractional days | What Olist promised the customer (Q3) |
| delay_days | (customer_date - estimated_delivery_date) in fractional days, valid rows only; positive = late | How late or early an order was (Q3) |
| is_late | delay_days > 0, nullable boolean, <NA> for invalid/undelivered rows | Late-delivery % without counting undelivered orders as on time (Q3) |
| delay_bucket | Bins of delay_days: On time / early, 1-3, 4-7, 7+ days late | Delay vs review score analysis (Q3) |
| purchase_year | Year of purchase_timestamp | Yearly trends (Q6) |
| purchase_month | Month number (1-12) of purchase_timestamp | Seasonality (Q6, Q7) |
| year_month | Purchase month as YYYY-MM | Monthly trend and cohort grouping (Q6) |
| purchase_dow | Day name of purchase_timestamp | Weekday ordering pattern (Q6) |
| purchase_hour | Hour (0-23) of purchase_timestamp | Time-of-day ordering pattern (Q6) |
| is_partial_period | year_month < '2017-01' OR > '2018-08' (cutoffs checked against monthly order counts) | Excludes sparse or incomplete months from trend charts (Q6) |

**Design decisions**
- Fractional days (`total_seconds() / 86400`) were used instead of `.dt.days`, which truncates.
- Missing values were left as NaN/NaT, not imputed. `is_late` is a nullable boolean, so undelivered orders are not counted as on time.
- Delivery features exclude rows with `status_date_conflict`, null delivery date, or delivery before purchase.
- Final counts: <valid delivery rows> of 99,441 orders (<x>%) have valid delivery metrics.


## Customers

| Check | Result | Decision | Reason |
|---|---|---|---|
| Nulls | 0 | None needed | - |
| Duplicate rows | 0 | None needed | - |
| customer_id unique | True (99,441) | Valid PK | - |
| customer_unique_id | 96,096 unique | Kept all rows | Repeats are real returning customers, so customer_unique_id identifies the person |
| Repeat customers | 2,997 people (3.1%) with 2+ customer_ids | Recorded; recompute on delivered orders only | Repeat definition must exclude canceled/unavailable orders |
| customer_state | 27 values, all uppercase 2-letter | No change | Matches Brazil's 26 states + DF |
| Orders <-> customers | Every order has a customer and vice versa | No change | No orphans |
| Zip prefix vs geolocation | 278 customers (0.28%) have no match | Keep rows, LEFT JOIN to geolocation, FK not enforced | Dropping them would lose real orders; state is still available from customer_state |
| customer_city | 4,119 unique | None needed | <pending> |

## Sellers

**Summary:** 3,095 rows in, 3,095 rows out. No sellers were dropped. `seller_id` is unique (valid PK). Raw file: `data/raw/sellers.csv`. Output: `data/processed/sellers_clean.parquet` and `.csv`.

### 1. Structure and key checks
| Check | Result | Decision | Reason |
|---|---|---|---|
| Shape | 3,095 rows, 4 columns | - | Baseline for row-count assertions |
| Nulls | 0 in all columns | None needed | - |
| Duplicate rows | 0 | None needed | - |
| seller_id unique | True (3,095 of 3,095) | Valid PK | One row per seller |
| seller_id length | all 32 characters | None needed | Confirms IDs are well-formed |
| seller_zip_code_prefix | Integer, 2,246 unique values | Kept as integer | Same dtype as customers and geolocation, so joins match |
| seller_state | 23 unique values, all uppercase 2-letter | No change | Sellers cover 23 of Brazil's 27 states |

### 2. City standardization (main cleaning work)
`seller_city` is free text typed by sellers: **611 unique values** before cleaning.

| Issue | Examples | Decision | Reason |
|---|---|---|---|
| Mixed case, accents, extra spaces | `sao  paulo`, `ferraz de  vasconcelos` | Lowercased, accents removed, whitespace collapsed | Needed for grouping and joins |
| State or country appended | `lages - sc`, `auriflama/sp`, `sao paulo sp`, `andira-pr`, `novo hamburgo, rio grande do sul, brasil` | Rule: keep the text before `/`, `,`, `\` or ` - `; strip a trailing state code (space or hyphen) | Same city written with extra text |
| Repeated city | `sao paulo / sao paulo`, `rio de janeiro / rio de janeiro`, `sp / sp` | Same rule | - |
| Bracketed text | `arraial d'ajuda (porto seguro)` | Brackets removed | - |
| Encoding damage (mojibake) | `saÌ\x83o paulo`, `santa barbara dÂ´oeste` | latin1-to-utf8 repair inside `normalize()`, acute accent turned into apostrophe | Accent removal alone cannot repair broken characters |
| Apostrophes and hyphens | `santa barbara d'oeste` vs `d oeste`; `mogi-guacu` | Both turned into spaces | One spelling per city |
| Typos | `sao paluo`, `sao pauo`, `ribeirao pretp`, `riberao preto`, `robeirao preto`, `belo horizont`, `floranopolis`, `sando andre`, `garulhos`, `cascavael`, `mogi das cruses`, `balenario camboriu`, `tabao da serra`, `juzeiro do norte`, `sao jose dos pinhas` | Fixed with a hand-written `TYPO_MAP` after reviewing the full city list | Cannot be fixed by rules |
| Abbreviations | `sp`, `sbc`, `s jose do rio preto`, `ao bernardo do campo` | Mapped in `TYPO_MAP` | - |
| Not a city | `04482255`, `vendas@creditparts.com.br`, `bahia`, `minas gerais`, `parana`, `santa catarina`, `tocantins`, `california`, `centro` (<n> sellers) | Replaced with the cleaned geolocation city for the seller's zip prefix; <n> with no match set to `unknown` | Cannot be repaired from the text itself. Geolocation is the more reliable source here |
| Valid but unusual names | `poa`, `mage`, `ipe`, `echapora`, `pirituba` | Left unchanged | Real place names |
| **Result** | 611 unique values reduced to <final n> | - | Rules and manual maps merged spelling variants |

### 3. Zip prefix and geolocation consistency
| Check | Result | Decision | Reason |
|---|---|---|---|
| Zip prefix not found in geolocation | 7 sellers (0.23%) | Kept, LEFT JOIN used, FK not enforced | Dropping them would lose real sellers; `seller_state` is still available |
| Seller city vs geolocation city (first pass) | 56 sellers (1.8%) differed: 7 unmatched + 49 genuine disagreements | Reviewed the 49 individually | - |
| Spelling variants found in the 49 | `mogi guacu` (8), `embu guacu`, `ji parana`, `sao miguel d'oeste`, `paincandu`, `janauba`, `jaguariuna` | Fixed through hyphen and apostrophe rules and `TYPO_MAP`, applied to both sellers and geolocation | Geolocation text was noisy too (`janaaoba`, `jaguariaona`) |
| Remaining disagreements | <n> sellers (<x>%) | Left as typed | Mostly "sao paulo" for sellers in neighbouring cities (osasco, diadema, piracicaba), or a zip prefix spanning two cities. A few (`castro pires` vs `teofilo otoni`, `tatui` vs `laranjal paulista`) are likely wrong zip or city entries. Used as a data-quality indicator, and the seller's own text is not overwritten |
| Stopping rule | Remaining differences are genuine disagreements, not spelling | Stopped cleaning | Further effort has low return; `seller_state` is the reliable geographic field |

### 4. Cross-table checks
| Check | Result | Decision | Reason |
|---|---|---|---|
| order_items.seller_id exists in sellers | No orphan items | No change | Every item has a valid seller |
| Sellers with at least one sale | All 3,095 | No change | Seller counts in the dashboard are reliable |

### 5. Features added
| Column | Formula | Purpose |
|---|---|---|
| seller_region | `seller_state` mapped to North, Northeast, Southeast, South, Central-West | Geography question (Q4). Same map as `customer_region` |

Seller-level performance features (orders, revenue, review score, late-delivery rate) go in a separate `seller_summary` table, built after `order_items` and `order_reviews`.

### 6. Final checks and output
- `len(sellers_clean) == 3095` and `seller_id` unique
- No nulls; `seller_city` contains only lowercase letters and spaces
- Columns: `seller_id`, `seller_zip_code_prefix`, `seller_city`, `seller_state`, `seller_region`
- Saved: `data/processed/sellers_clean.parquet` and `.csv`

### 7. Dependencies and notes
- The city fix needs the cleaned `geolocation` table (`geo_city` lookup), so geolocation is cleaned first.
- `normalize()` and `TYPO_MAP` are shared with `customers` and `geolocation`, so city names match across all three tables.
- `TYPO_MAP` was written by hand after reviewing the full list of 611 cities.
- Update `schema.dbml`: city standardized, FK to geolocation not enforced (7 unmatched), `seller_region` added.
- Update the data dictionary with the new column and final city count.

## Products

**Summary:** 32,951 rows in and 32,951 rows out. No products were dropped, and `product_id` is unique (valid PK).

### Columns removed
| Column | Issue | Decision | Reason |
|---|---|---|---|
| product_name_lenght, product_description_lenght, product_photos_qty | Not used by any business question | Dropped from the cleaned table | Remain in the raw data if needed later. (Raw column names contain the typo "lenght".) |

### Missing and invalid values
| Column | Issue | Decision | Reason |
|---|---|---|---|
| product_weight_g, product_length_cm, product_height_cm, product_width_cm | The same 2 products (0.006%) have NaN in all four columns | Kept rows, left as NaN, no imputation | Negligible share. Imputing would invent values, and dropping would orphan order_items. Aggregations ignore NaN. |
| product_weight_g | 4 products have weight = 0, all in cama_mesa_banho | Set to NaN, rows kept | No product weighs 0 g, so zero means missing. A zero would bias category averages down. Only 4 rows in a large category, so likely seller data entry rather than a category issue. Weight now has 6 NaN (2 + 4). |
| product_length_cm, product_height_cm, product_width_cm | Checked for zeros | None found | No action needed |
| product_category_name | 610 products (1.85%) have a null category | Filled with "unknown" | Real products that may have orders. Dropping them would lose revenue, and a separate label keeps the gap visible. |

### Category translation
| Item | Issue | Decision | Reason |
|---|---|---|---|
| Translation file | First column name contained a BOM character (`ï»¿product_category_name`) | Re-read with `encoding="utf-8-sig"` | Otherwise the key column is misnamed and merges fail |
| Translation file | 2 categories used in products are missing: portateis_cozinha_e_preparadores_de_alimentos (10 products), pc_gamer (3 products) | Added English names manually | Prevents null English names after the merge. These two mappings are my own translations, not from Olist. |
| Translation file | No row for "unknown" | Added "unknown" -> "unknown" | Needed for the 610 filled nulls |
| Merge | Left merge of products with the translation table | Verified: row count unchanged (32,951), no null English names | Confirms no products were lost or duplicated |
| Translation table | Not saved as a separate processed file | English names merged into products_clean; the 3 manual mappings live in the notebook | The table was only a lookup, so a copy would duplicate information. The FK to it is removed from the DBML. |

### Features added
| Column | Formula | Purpose |
|---|---|---|
| product_category_name_english | Merged from the translation table | Readable labels for all charts (Q5, Q7). The Portuguese column is kept for traceability. |
| product_volume_cm3 | length x height x width | Freight analysis (Q5). NaN for the 2 products with missing dimensions. |

### Final output
`data/processed/products_clean.parquet` and `.csv`. Columns: product_id, product_category_name, product_category_name_english, product_weight_g, product_length_cm, product_height_cm, product_width_cm, product_volume_cm3.

## Order Items

**Summary:** 112,650 rows in, 112,650 rows out. No rows were dropped or altered. Composite key (`order_id`, `order_item_id`) is unique. Raw file: `olist_order_items_dataset.csv`. Outputs: `data/processed/order_items_clean.parquet` and `.csv`, plus the derived table `order_summary`.

### 1. Structure and key checks
| Check | Result | Decision | Reason |
|---|---|---|---|
| Nulls | 0 in all columns | None needed | - |
| Duplicate rows | 0 | None needed | - |
| (order_id, order_item_id) unique | Yes, 0 duplicates | Valid composite PK | `order_item_id` is only a sequence within an order, so it repeats across orders |
| order_item_id sequence (1..n, no gaps) | <0 orders with gaps> | None needed | Confirms no items were removed from an order |
| shipping_limit_date dtype | String | Converted to datetime | Needed for date comparisons |
| shipping_limit_date before purchase | 0 rows | None needed | Dates are consistent with orders |

### 2. Value checks
| Column | Result | Decision | Reason |
|---|---|---|---|
| price | No zeros, no negatives. Range 0.85 to 6,735; 75th percentile 134 | Kept all values | Long right tail from expensive items (appliances, furniture), not typos |
| freight_value | No negatives. Range 0 to 409.68; 75th percentile 21 | Kept all values | Freight depends on weight and distance, not price |
| freight_value = 0 | 383 rows (0.34%). 4 sellers account for 369 of them (96%) | Kept as 0, added `is_free_shipping` | Free shipping is a seller-level policy, not missing data. Setting it to NaN would overstate average freight |
| Freight-to-price ratio | Extreme values up to about 26x, all on very cheap items (0.85 BRL) with ordinary freight (18 to 22 BRL) | Kept | Genuine. Use the median, or sum(freight)/sum(price) at category level, instead of averaging item ratios |
| Repeated identical rows within an order | Same product, same price, consecutive `order_item_id` | Kept | There is no quantity column, so multiple units appear as multiple rows. `item_count` means units, not distinct products |

### 3. Cross-table checks
| Check | Result | Decision | Reason |
|---|---|---|---|
| order_id exists in orders | No orphans | No change | - |
| product_id exists in products | No orphans | No change | - |
| seller_id exists in sellers | No orphans | No change | Every seller also has at least 1 sale |
| Orders with no items | 775 of 99,441 (0.78%): 603 unavailable, 164 canceled, 5 created, 2 invoiced, 1 shipped | Kept in `orders_clean`; absent from `order_summary` | No items means no revenue. No delivered order is missing its items |

### 4. Features added to order_items
| Column | Formula | Purpose |
|---|---|---|
| item_total | price + freight_value | Item-level value (Q5) |
| freight_ratio | freight_value / price | Freight burden as a profit proxy (Q5). No divide-by-zero since price is never 0 |
| is_free_shipping | freight_value == 0 | Free-shipping analysis (Q5) |
| product_category_name_english | Left join from `products_clean` on product_id | Readable category labels. Row count verified unchanged |

`order_status` is deliberately not stored here. It is joined in at analysis time, so status lives in one place only.

### 5. Derived table: order_summary (one row per order)
| Column | Formula | Purpose |
|---|---|---|
| order_id | PK | - |
| items_value | sum(price) | Revenue excluding freight |
| total_freight | sum(freight_value) | Freight analysis (Q5) |
| order_value | items_value + total_freight | AOV, order-level revenue |
| item_count | rows per order | Basket size (units) |
| n_distinct_products | distinct product_id | Basket variety |
| n_sellers | distinct seller_id | Multi-seller orders |

Built from items before any join to payments, to avoid duplicated revenue. Result: 98,666 rows (99,441 - 775), `order_id` unique.

### 6. Final checks and output
- `len(order_items_clean) == 112,650`, composite key unique, no nulls
- `order_summary`: 98,666 rows, `order_id` unique
- Saved: `order_items_clean` and `order_summary` as parquet and CSV in `data/processed/`

### 7. Notes for later
- Revenue scope: only `delivered` orders count. Filter at analysis time using `orders_clean.order_status`.
- Cross-validate `order_value` against the payment total per order once `order_payments` is cleaned. A mismatch is a finding.
- `order_summary` will later gain payment total and review score, and a separate `seller_summary` is built from items and reviews.
- Update `schema.dbml` (composite PK, new columns, `order_summary` table) and the data dictionary, then commit: `Clean order_items and add order_summary`.

## Order Payments

**Summary:** 103,886 rows in, 103,886 rows out. No rows dropped. Composite key (`order_id`, `payment_sequential`) is unique. Raw file: `olist_order_payments_dataset.csv`. Outputs: `data/processed/order_payments_clean.parquet` and `.csv`, plus the order-level table `payment_summary` (99,440 rows).

### 1. Structure and key checks
| Check | Result | Decision | Reason |
|---|---|---|---|
| Shape | 103,886 rows, 5 columns | - | Baseline for row-count assertions |
| Nulls | 0 in all columns | None needed | - |
| Full-row duplicates | 0 | None needed | - |
| order_id length | All 32 characters | None needed | - |
| (order_id, payment_sequential) unique | Yes, 0 duplicates | Valid composite PK | `payment_sequential` repeats across orders |
| Orphan payments | <None: every order_id exists in orders> | None needed | - |
| Orders with no payment | 1 (has items, no payment record) <status: ...> | Kept in orders; absent from `payment_summary` | Absence is a source-data gap, not something to invent |

### 2. payment_sequential
| Check | Result | Decision | Reason |
|---|---|---|---|
| Sequence starts at 1 and has no gaps | 80 orders start at 2, with no gaps inside the sequence. Same 80 orders fail both checks | Kept rows, not renumbered; flagged `has_sequence_anomaly` at order level | Renumbering would hide a source quirk and alter the record |
| Financial impact of the anomaly | 0 of the 80 orders have an amount mismatch | None needed | The numbering is off, but no money is missing |
| Maximum value | 29 | None needed | Orders paid in many parts (mostly vouchers) |

### 3. payment_type
| Check | Result | Decision | Reason |
|---|---|---|---|
| Distinct values | 5, no whitespace or case issues | None needed | - |
| Rows vs distinct orders | boleto 19,784 / 19,784; credit_card 76,795 / 76,505; debit_card 1,529 / 1,528; voucher 5,775 / 3,866; not_defined 3 / 3 | None needed | Rows are payments, not orders. Many orders use several vouchers |
| not_defined | 3 rows, all with payment_value = 0 and installments = 1 <orders' status: ...> | Kept | Real records with a zero amount; no revenue effect |
| Orders with more than one payment | 2.98% of orders; 2,246 orders use more than one payment type | None needed | This is why payments must be aggregated before any join to items |

### 4. payment_value
| Check | Result | Decision | Reason |
|---|---|---|---|
| Negative values | 0 | None needed | - |
| Zero values | 9 rows: 6 voucher, 3 not_defined | Kept as 0 | A zero amount is a real value here, unlike a zero product weight |
| Range | 0 to 13,664.08; median 100; 75th percentile 171.84 | Kept all values | Long right tail. The largest payments were checked in the reconciliation <confirm>, not judged by value alone |

### 5. payment_installments
| Check | Result | Decision | Reason |
|---|---|---|---|
| Installments = 0 | 2 rows, both credit_card, each the only payment of its order (sequence 2) <overlap with the 80 anomaly orders: ...> | Set to missing (nullable `Int64`); rows kept | A card payment has at least 1 installment. Setting it to 1 would invent a value, and the amounts (58.69 and 129.94) are real |
| Non-card payments with installments > 1 | 0 | None needed | - |
| Range | 1 to 24 (credit card mean 3.5, median 3) | None needed | Plausible in Brazil |
| boleto, debit_card, voucher, not_defined | Always 1 installment | None needed | - |

### 6. Reconciliation with order_summary (per order, after summing payments)
| Check | Result | Decision | Reason |
|---|---|---|---|
| Orders with items and payments | 98,665 | Compared `payment_total` with `order_value` | Compared per order, never row against row, because the tables have different grains |
| Payments but no items | 775 | Excluded from the comparison; `has_amount_mismatch` is `<NA>` | Exactly the 775 itemless orders (unavailable, canceled, ...), so no revenue |
| Items but no payment | 1 order <status: ...> | Kept in order_summary | Logged as an anomaly |
| Amount mismatch (\|diff\| > 0.01) | 303 orders (0.31%). Differences range from -51.62 to +182.81; median 0, mean +0.03 | Kept, not adjusted; added `payment_diff` and `has_amount_mismatch` | `order_value` (items + freight) is the revenue definition. `payment_total` is cash paid. The net gap is tiny |
| Direction of mismatch | <n paid more, n paid less> | - | <likely cause after checking: installment interest, vouchers, discounts> |
| Mismatch by status | <breakdown> | - | - |
| Mismatch among the 80 sequence-anomaly orders | 0 | None needed | They reconcile exactly |

### 7. Features and derived table
**payment_summary (one row per order, 99,440 rows, `order_id` unique):**
| Column | Formula | Purpose |
|---|---|---|
| payment_total | sum(payment_value), rounded to 2 decimals | Cash paid per order |
| n_payments | rows per order | Info |
| n_payment_types | distinct payment_type | Info |
| max_installments | max(payment_installments) | Payment behaviour (Q1) |
| uses_voucher | any voucher payment | Info |
| primary_payment_type | Type with the largest value in the order | Q1, Q2. Ties broken by lowest `payment_sequential`, so results are the same on every run |
| has_sequence_anomaly | Sequence does not start at 1 or has gaps | Flags 80 orders |
| payment_diff | payment_total - order_value | Makes the gap visible |
| has_amount_mismatch | \|payment_diff\| > 0.01; `<NA>` if the order has no items | Flags 303 orders |

`order_value` is not stored in `payment_summary`; `order_summary` remains the single source for it.

### 8. Final checks and output
- 103,886 rows, composite key unique, no nulls except the 2 installments set to missing
- `payment_summary`: 99,440 rows, 80 sequence anomalies, 303 amount mismatches
- Total of `payment_total` equals total of `payment_value` (within rounding)
- Saved: `order_payments_clean` and `payment_summary` as parquet and CSV in `data/processed/`

### 9. Notes for later
- Revenue scope: use `order_summary.order_value` for delivered orders. Use `payment_total` only for payment-method analysis.
- Join `payment_summary` to orders, never `order_payments` directly to items.
- Update `schema.dbml` (nullable `payment_installments`, new `payment_summary` table) and the data dictionary.
- Commit: `Clean order_payments and add payment_summary`.

## Order Reviews

**Summary:** 99,224 rows in, 99,224 rows out. No rows dropped. Composite key (`review_id`, `order_id`) is unique. Raw file: `olist_order_reviews_dataset.csv`. Outputs: `data/processed/order_reviews_clean.parquet` and `.csv`, plus the order-level table `review_summary` (98,673 rows).

### 1. Structure and key checks
| Check | Result | Decision | Reason |
|---|---|---|---|
| Shape, full-row duplicates | 99,224 x 7, 0 duplicates | None needed | - |
| review_id length | All 32 characters | None needed | - |
| (review_id, order_id) unique | Yes, 0 duplicates | Valid composite PK | - |
| review_id unique | No: 98,410 distinct values; 789 IDs appear on 1,603 rows | Kept, flagged `shared_review_id` | Identical text, score and timestamps on different orders suggest one review covering several orders (hypothesis). Count distinct reviews by review_id, scores per order by order_id |
| order_id unique | No: 98,673 distinct values (551 extra rows) | Kept all rows, added `is_latest_review` and `review_summary` | Prevents duplicated orders when joining reviews to orders |
| Reviews per order | 98,126 with 1, 543 with 2, 4 with 3 (547 multi-review orders) | See above | - |
| Orphan reviews | None: every order_id exists in orders | None needed | - |
| Review score range | 1 to 5 only | None needed | - |

### 2. Multiple reviews per order
| Check | Result | Decision | Reason |
|---|---|---|---|
| Orders where the scores differ | 202 of 98,673 (0.2%): 90 differ by 1 point, 47 by 2, 32 by 3, 33 by 4 | Latest review kept in `review_summary`; orders flagged `review_scores_differ` | The later review is taken as the customer's final view. Impact is tiny, but the 33 orders with a 1-versus-5 flip show the choice matters for them |
| Tie-break for "latest" | Sort by review_answer_timestamp, review_creation_date, review_id | Deterministic order | Same result on every run |

### 3. Dates
| Column | Issue | Decision | Reason |
|---|---|---|---|
| review_creation_date, review_answer_timestamp | Stored as strings | Converted to datetime | Needed for date logic |
| review_creation_date | Date only (no time component), range 2016-10-02 to 2018-08-31 | Compared with order dates at day level | A midnight date compared with a timestamp creates false "before" results (74 became 64, and 8,320 became 5,127 after fixing this) |
| Answer before creation | 0 rows | None needed | - |
| Review before purchase date | 64 rows (<n> also have a shared review_id) | Kept, flagged `review_before_purchase`; excluded from review-versus-delivery analysis | Impossible sequence. <likely cause after checking> |
| Review before delivery date | 5,127 rows (5.2%) | Kept, flagged `review_before_delivery` | Plausible: the survey is sent around the estimated delivery date. Relevant to late-delivery analysis |

### 4. Text columns
| Column | Issue | Decision | Reason |
|---|---|---|---|
| review_comment_title | 87,656 nulls (88%), plus 2 blank strings | Blanks set to NaN, nulls kept | Null means "no title", not missing data |
| review_comment_message | 58,247 nulls (59%), plus 27 blank strings | Blanks set to NaN, nulls kept | Same. Otherwise `has_comment` would be wrong for the blanks |
| Comment text | Portuguese free text | Not cleaned | No text analysis is planned |

### 5. Coverage
| Check | Result | Decision | Reason |
|---|---|---|---|
| Orders with no review | 768 (646 delivered, 75 shipped, 20 canceled, 14 unavailable, ...) | Kept in orders; left join gives NaN | No review is information, not an error |
| Reviews on orders without items | About 760 review rows (99.2% of reviews are on orders with items) | Kept; excluded by joining to `order_summary` | These orders have no revenue |
| Score distribution | 1: 11,424 (11.5%), 2: 3,151, 3: 8,179, 4: 19,142, 5: 57,328 (57.8%) | No change | Skewed: use distributions and the 1-2 star share (14.7%), not only the mean |

### 6. Features added
| Column | Formula | Purpose |
|---|---|---|
| is_latest_review | Last review per order by answer time | One review per order for analysis |
| shared_review_id | review_id appears on more than one row | Flags the 1,603 shared-review rows |
| review_before_purchase, review_before_delivery | Review date earlier than purchase or delivery date (day level) | Data-quality flag and survey-timing flag |
| has_title, has_comment | Not null | Q2 |
| comment_length | Characters in the message (NaN if none) | Q2 |
| response_days | answer_timestamp - creation_date, in days | Survey response time |
| score_band | 1-2 negative, 3 neutral, 4-5 positive | A banding of the score, not text sentiment |

### 7. Derived table: review_summary (one row per order)
Built from the latest review. Columns: order_id, review_id, review_score, score_band, has_comment, comment_length, n_reviews, review_scores_differ, review_before_delivery, review_answer_timestamp. Result: 98,673 rows, order_id unique. Joined to orders for "delay vs review score" and to customer_summary for first-order review features.

### 8. Final checks and output
- 99,224 rows, composite key unique, scores 1 to 5, 98,673 latest reviews, 202 orders with differing scores
- Saved: `order_reviews_clean` and `review_summary` as parquet and CSV in `data/processed/`
- Update `schema.dbml` (new flag columns, `review_summary` table) and the data dictionary

## Geolocation

**Summary:** <1,000,163> raw rows (<19,015> distinct zip prefixes) reduced to <n> rows, one per zip prefix. Raw file: `olist_geolocation_dataset.csv`. Output: `data/processed/geolocation_clean.parquet` and `.csv`.

### 1. Structure and key checks
| Check | Result | Decision | Reason |
|---|---|---|---|
| Shape | <1,000,163> rows, 5 columns | - | Baseline for the row-count comparison |
| Nulls | 0 | None needed | - |
| Exact duplicate rows | <n> (the raw file has many) | Not removed separately | They collapse when grouped by zip prefix |
| geolocation_zip_code_prefix unique | No: many rows per prefix (about <n> on average) | Collapsed to one row per prefix | Raw data is a list of coordinate records, not a lookup. A unique key is needed for joins from customers and sellers |
| Zip prefix dtype | Integer | Kept as integer | Same dtype as customers and sellers, so joins match |
| geolocation_state | <27> values, all uppercase 2-letter | No change | Matches Brazil's 26 states + DF |

### 2. Invalid coordinates
| Issue | Result | Decision | Reason |
|---|---|---|---|
| Latitude/longitude outside Brazil's bounding box (lat -33.75 to 5.27, lng -73.99 to -34.79) | <n> rows (<x>%) | Dropped before averaging | Impossible GPS records would pull a prefix's mean coordinates off |
| Prefixes lost because all their rows were out of range | <n> | Logged | Any customer or seller with such a prefix now has no geolocation match |

The bounding box is a rough rectangle, so it catches only gross errors, not points that are inside the box but in the wrong city.

### 3. City standardization
| Issue | Decision | Reason |
|---|---|---|
| Mixed case, accents, extra spaces, encoding damage, apostrophes, hyphens (`mogi-guacu`) | Same `normalize()` function as sellers | City names must match across tables |
| State/country suffixes | Same rule as sellers | - |
| Typos (`janaaoba`, `jaguariaona`) | Fixed with the shared `TYPO_MAP` | Found while reconciling sellers against geolocation, so the noise exists in both tables |
| Unique cities | <n> raw reduced to <n> | Spelling variants merged |

Normalization ran on the unique (city, state) pairs and was mapped back, because running it on 1M rows would be slow.

### 4. Collapse to one row per zip prefix
| Column | Rule | Reason |
|---|---|---|
| geolocation_lat, geolocation_lng | Mean of the in-Brazil records | One representative point per prefix; prefixes cover small areas |
| geolocation_city, geolocation_state | Most frequent (city, state) pair per prefix | Most reliable spelling. A prefix can appear under different cities in the raw data, so the mode is a choice, and it is a limitation |
| n_raw_records (new) | Count of raw rows per prefix | Shows how well supported each prefix is |

### 5. Cross-table checks
| Check | Result | Decision | Reason |
|---|---|---|---|
| Customer prefixes not in geolocation | 278 customers (0.28%) | Kept, LEFT JOIN, FK not enforced | State is still available from `customer_state` |
| Seller prefixes not in geolocation | 7 sellers (0.23%) | Kept, LEFT JOIN, FK not enforced | Same |
| Seller city vs geolocation city | <n> sellers (<x>%) still disagree | Left as typed | Prefixes can span neighbouring cities. Used as a data-quality indicator |

Recheck the customer count after this cleaning, since dropping out-of-range rows can change it.

### 6. Features and output
| Item | Detail |
|---|---|
| New column | `n_raw_records` |
| Final columns | `geolocation_zip_code_prefix`, `geolocation_lat`, `geolocation_lng`, `geolocation_city`, `geolocation_state`, `n_raw_records` |
| Saved | `data/processed/geolocation_clean.parquet` and `.csv` |
| Final checks | Prefix unique, no nulls, <n> rows |

### 7. Limitations and notes
- Mean coordinates are an approximation: a prefix spanning two cities gets a point between them.
- The mode city can be wrong where a prefix is split between cities.
- Used for state-level maps and regional analysis. City-level geography relies on the cleaned text, so treat it with some caution.
- Update `schema.dbml` (one row per prefix, `n_raw_records` added) and the data dictionary.

## Product_Category_Name_Translation
| Column | Issue | Decision | Reason |
|---|---|---|---|