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


## Customers
| Column | Issue | Decision | Reason |
|---|---|---|---|

## Sellers
| Column | Issue | Decision | Reason |
|---|---|---|---|

## Products
| Column | Issue | Decision | Reason |
|---|---|---|---|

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