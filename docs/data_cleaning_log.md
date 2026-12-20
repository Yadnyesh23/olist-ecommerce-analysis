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
| Column | Issue | Decision | Reason |
|---|---|---|---|

## Products
| Column | Issue | Decision | Reason |
|---|---|---|---|
|product_name_lenght, product_description_lenght, product_photos_qty|Useless columns|Removed them from the clean version| not needed for any business question |
|product_weight_g, product_length_cm, product_height_cm, product_width_cm| This 4 columns are empty for 2 products, out of 32951 rows ,2 nulls each (same 2 products, 0.006% of 32,951) only 2 rows have this 4 columns as NaN|Kept rows, left as NaN, no imputation|Negligible share; imputing would invent values and dropping would orphan order_items. Aggregations ignore NaN.  |
| product_weight_g | 4 products with weight = 0, all in cama_mesa_banho | Set to NaN, rows kept | No product weighs 0 g, so zero means missing. NaN is ignored in aggregates, whereas 0 would bias category averages down. Only 4 of 32,951 rows, a large category, so likely seller data entry rather than a category issue |
| products_category_name | 610 products with null category (1.9% of 32,951 together with the 13 below) | Filled with "unknown" | Real products that may have orders; dropping would lose revenue |
| products_category_translation_name.product_category_english  | 2 categories missing: portateis_cozinha_e_preparadores_de_alimentos (10 products), pc_gamer (3 products) | Added English names manually | Prevents null English names and keeps the FK valid |
| products_category_translation_name.product_category_english | No row for "unknown" | Added "unknown" -> "unknown" | Needed for the filled nulls |

## Order_Items
| Column | Issue | Decision | Reason |
|---|---|---|---|

## Order_Payments
| Column | Issue | Decision | Reason |
|---|---|---|---|

## Order_Reviews
| Column | Issue | Decision | Reason |
|---|---|---|---|

## Geolocation
| Column | Issue | Decision | Reason |
|---|---|---|---|

## Product_Category_Name_Translation
| Column | Issue | Decision | Reason |
|---|---|---|---|