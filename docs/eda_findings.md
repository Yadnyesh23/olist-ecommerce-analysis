# EDA Findings

**Scope:** delivered orders that have items (96,478 of 99,441 orders). Purchase dates run from 2016-09-04 to 2018-10-17. Revenue means items plus freight (GMV) unless stated. Customers are counted by `customer_unique_id`. Trend charts exclude partial months.

## Executive summary
1. **Scale and growth:** BRL 15.4M revenue across 96,478 delivered orders. Jan-Aug 2018 is 143% above Jan-Aug 2017, but monthly growth slowed from 745% (Jan) to 53% (Aug).
2. **Retention is the main weakness:** only 3.0% of customers (2,801 of 93,358) ordered more than once.
3. **Late delivery hurts satisfaction:** 8.1% of orders arrive late, and they average 2.57 stars vs 4.29 for on-time orders.
4. **Delivery problems are regional:** the five worst states are all in the Northeast (AL 23.9%, MA 19.7%, PI 16.0%, CE 15.3%, SE 15.2%).
5. **Revenue is concentrated:** the top 20% of sellers earn 82.3% of product revenue, 18 of 74 categories earn 80%, and SP is 42% of orders.

---

## Q1. Repeat customers
| Metric | Value |
|---|---|
| Customers (delivered orders) | 93,358 |
| One-time customers | 90,557 (97.0%) |
| Repeat customers (2+ orders) | 2,801 (3.00%) |
| Orders per repeat customer | 2 orders: 2,573; 3: 181; 4 or more: 47 |
| Repeat rate, all order statuses | 3.12% (2,997 of 96,096) |

- **Finding:** almost every customer buys once. Of the repeaters, 92% ordered exactly twice.
- **Caveat:** customers who first ordered late in the data had little time to return, so the overall rate understates true retention. Chart 16 shows the rate by first-order month: <describe the pattern, e.g. the rate by cohort and where it starts to fall>.
- **So what:** growth depends on acquiring new customers. Even a one-point rise in repeat rate is a large relative gain. The SQL cohort and RFM queries will show who the repeaters are.

## Q2. Reviews and repeat purchases
- **Review distribution:** 59% of reviewed orders give 5 stars, and 12.8% give 1-2 stars (chart 12).
- **First-order experience:** among customers whose first order scored 5 stars, about 4.2% came back, vs <X>% for 1-star first orders (chart 17). <State whether the gap is meaningful, with the n for each group.>
- **Finding:** satisfaction alone is unlikely to explain low retention, because even customers who gave 5 stars rarely come back. This is an association on small counts, not a cause.
- **So what:** test it in SQL with cohort retention by first-order score and delay.

## Q3. Delivery performance
| Metric | Value |
|---|---|
| Median actual delivery | 10.2 days |
| Median promised delivery | 23.2 days |
| Delivered before the estimate | 91.9% |
| Late | 8.1% |
| 95th percentile delivery time | 29.3 days |
| Average review, on time vs late | 4.29 vs 2.57 (gap 1.72 points) |

- **Finding:** Olist's estimates are conservative, and most orders arrive well early. The late minority is where satisfaction drops sharply.
- **Share of bad reviews linked to lateness:** <X>% of 1-2 star reviews are on late orders (check below). Late orders are only 8.1% of orders, so <say whether late delivery explains most low scores or only part of them>.
- **Caveat:** an association. Late orders may also differ by region, category or seller.
- **So what:** a small improvement in the late share could lift ratings noticeably. Next step: delay impact by state, category and seller.

## Q4. Geography
- **Concentration:** SP is 42% of orders. São Paulo city has 15,045 orders (15.6% of the total), followed by Rio de Janeiro (6,601) and Belo Horizonte (2,697).
- **Late delivery by state** (states with 300+ orders):

| State | Orders | Late % |
|---|---|---|
| AL | 397 | 23.9 |
| MA | 717 | 19.7 |
| PI | 476 | 16.0 |
| CE | 1,279 | 15.3 |
| SE | 335 | 15.2 |

- **Finding:** demand is concentrated in the Southeast, while the worst delivery performance is in the Northeast <confirm with the regional late % check; SP is about <X>%>.
- **So what:** Northeast states combine slower delivery with lower volume. That is the case for logistics work there. It is a lead for fulfilment-centre planning, not a recommendation, because the data has no cost information.

## Q5. Category and seller performance
| Category | Product revenue (BRL) | Orders | Revenue per order |
|---|---|---|---|
| health_beauty | 1,233,132 | 8,647 | 143 |
| watches_gifts | 1,166,177 | 5,495 | 212 |
| bed_bath_table | 1,023,435 | 9,272 | 110 |
| sports_leisure | 954,853 | 7,530 | 127 |
| computers_accessories | 888,725 | 6,530 | 136 |
| cool_stuff | 610,204 | 3,559 | 171 |

- **Finding:** bed_bath_table leads on order count (9,272), health_beauty on revenue, and watches_gifts has the highest ticket. 9 of the top 10 categories by revenue are also in the top 10 by orders; `cool_stuff` is in the revenue top 10 only.
- **Concentration:** the top 10 categories are 62.4% of product revenue, and 18 of 74 categories make 80%.
- **Sellers:** among 2,970 active sellers, the top 20% generate 82.3% of product revenue and the top 10 generate 13.3%. Revenue relies on a small group of sellers.
- **Freight:** it equals 16.6% of product revenue, only 0.35% of items ship free, and the median freight-to-price ratio is 0.23. Freight is heavy relative to price for <name the categories from chart 15>.
- **Caveat:** no cost or margin data, so these show revenue and freight burden, not profit.

## Q6. Seasonality and trend
- **Yearly revenue:** 2016 BRL 46.7K (3 months), 2017 BRL 6.92M (12 months), 2018 BRL 8.45M (8 months). 2018 is already above 2017 with four months missing.
- **Peak:** Nov 2017 at BRL 1.15M and 7,289 orders. <Black Friday 2017 fell on 24 Nov; confirm with the daily-orders check.>
- **Year over year (Jan-Aug):** +143% overall, but growth slows over the year: Jan +745%, Mar +171%, May +99%, Aug +53%. The early figures sit on a very small 2017 base.
- **Timing:** Monday is the busiest weekday and 16:00 the busiest hour.
- **Caveat:** only one full year (2017) and eight months of 2018, so a true seasonal pattern can't be established. Sep-Dec 2018 is missing, so calendar-month totals across years are not comparable.

## Q7. Category demand stability
Not answered in the EDA. It needs monthly revenue per category and a variability measure (coefficient of variation). This is planned for the SQL layer.

## Order status and payments
- **Status:** 97.0% of orders are delivered. The other 2,963 are shipped 1,107, canceled 625, unavailable 609, invoiced 314, processing 301, created 5 and approved 2.
- **Payments:** credit card dominates <add share of orders and of value from chart 11>. 66.8% of credit-card payments use 2 or more installments. Debit card is rarely used <add %>.

---

## Data notes that affect interpretation
- Only delivered orders with items count toward revenue and delivery metrics. 8 delivered orders have no delivery date and are excluded from delivery metrics.
- 303 orders show a small gap between payment total and order value (items + freight). Order value is used for revenue.
- Repeat rate is computed per customer, not per order.

## Limitations
- About two years of data, with a sparse 2016 and no data after Oct 2018.
- No cost or margin data, so profitability can't be analysed.
- Recent first-time customers had little time to return, so the repeat rate is understated.
- Review and delay findings are associations, not causes.

## Hypotheses for the SQL layer
1. Retention differs by first-order review score and delay (cohort retention).
2. RFM segments: what share of revenue does each segment contribute?
3. Delay effect on review score by state, category and seller.
4. Seller on-time rate and average score (`seller_summary`).
5. Category demand stability across months (Q7).