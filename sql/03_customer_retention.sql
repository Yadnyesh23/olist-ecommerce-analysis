-- =====================================================================
-- 03_customer_retention.sql
-- Business questions: Who comes back? Does the first-order experience matter? (Q1, Q2)
--
-- SCOPE: delivered orders only, customers identified by customer_unique_id.
-- This matches the EDA notebook (2,801 of 93,358 customers = 3.00%).
-- NOTE: customer_summary uses a wider scope (every status except canceled/unavailable),
-- so its counts differ slightly. Use it only if you say so.
--
-- All the queries below read from one temp table, so the scope is defined once.
-- A temp table lives for this session only: run the whole file in one Query Tool tab.
-- =====================================================================

DROP TABLE IF EXISTS tmp_orders_ranked;
CREATE TEMP TABLE tmp_orders_ranked AS
SELECT c.customer_unique_id,
       o.order_id,
       o.order_purchase_timestamp AS ts,
       c.customer_state,
       c.customer_region,
       o.is_late,
       o.delay_bucket,
       r.review_score,
       ROW_NUMBER() OVER (PARTITION BY c.customer_unique_id
                          ORDER BY o.order_purchase_timestamp, o.order_id) AS order_seq,
       COUNT(*)     OVER (PARTITION BY c.customer_unique_id)              AS n_orders
FROM orders o
JOIN customers c           ON c.customer_id = o.customer_id
JOIN order_summary s       ON s.order_id    = o.order_id
LEFT JOIN review_summary r ON r.order_id    = o.order_id
WHERE o.order_status = 'delivered';

CREATE INDEX ON tmp_orders_ranked (customer_unique_id);
ANALYZE tmp_orders_ranked;


-- Q3.1  Overall repeat rate (delivered orders), and the all-status rate for comparison
SELECT 'delivered orders only' AS scope,
       COUNT(*)                                        AS customers,
       COUNT(*) FILTER (WHERE n_orders >= 2)           AS repeat_customers,
       ROUND(COUNT(*) FILTER (WHERE n_orders >= 2) * 100.0 / COUNT(*), 2) AS repeat_rate_pct
FROM tmp_orders_ranked
WHERE order_seq = 1
UNION ALL
SELECT 'all order statuses',
       COUNT(*),
       COUNT(*) FILTER (WHERE n >= 2),
       ROUND(COUNT(*) FILTER (WHERE n >= 2) * 100.0 / COUNT(*), 2)
FROM (SELECT c.customer_unique_id, COUNT(*) AS n
      FROM orders o JOIN customers c ON c.customer_id = o.customer_id
      GROUP BY 1) a;


-- Q3.2  How many orders do customers place?
SELECT LEAST(n_orders, 5) AS orders_placed,         -- 5 means "5 or more"
       COUNT(*)           AS customers,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct
FROM tmp_orders_ranked
WHERE order_seq = 1
GROUP BY 1
ORDER BY 1;


-- Q3.3  Repeat rate by the customer's state (state of the first order; states with 500+ customers)
SELECT customer_state,
       COUNT(*)                                       AS customers,
       COUNT(*) FILTER (WHERE n_orders >= 2)          AS repeat_customers,
       ROUND(COUNT(*) FILTER (WHERE n_orders >= 2) * 100.0 / COUNT(*), 2) AS repeat_rate_pct
FROM tmp_orders_ranked
WHERE order_seq = 1
GROUP BY customer_state
HAVING COUNT(*) >= 500
ORDER BY repeat_rate_pct DESC;


-- Q3.4  Repeat rate by the category of the FIRST order
-- "Repeat" means the customer placed another order of any kind. Each customer is counted once,
-- under the category of the most expensive item in their first order.
-- (Counting orders per customer WITHIN a category would measure same-category repeats instead,
--  and would count one customer in several categories.)
WITH first_cat AS (
    SELECT DISTINCT ON (t.customer_unique_id)
           t.customer_unique_id, p.product_category_name_english AS category
    FROM tmp_orders_ranked t
    JOIN order_items i ON i.order_id   = t.order_id
    JOIN products p    ON p.product_id = i.product_id
    WHERE t.order_seq = 1
    ORDER BY t.customer_unique_id, i.price DESC, i.order_item_id
)
SELECT fc.category,
       COUNT(*)                                       AS customers,
       COUNT(*) FILTER (WHERE t.n_orders >= 2)        AS repeat_customers,
       ROUND(COUNT(*) FILTER (WHERE t.n_orders >= 2) * 100.0 / COUNT(*), 2) AS repeat_rate_pct
FROM first_cat fc
JOIN tmp_orders_ranked t ON t.customer_unique_id = fc.customer_unique_id AND t.order_seq = 1
GROUP BY fc.category
HAVING COUNT(*) >= 500
ORDER BY repeat_rate_pct DESC;


-- Q3.5  Does the FIRST order's review score relate to coming back?
-- Only customers whose first order is at least 180 days before the end of the data are used,
-- so everyone had time to return. Review scores are the latest review per order.
SELECT review_score AS first_order_score,
       COUNT(*)                                       AS customers,
       COUNT(*) FILTER (WHERE n_orders >= 2)          AS repeat_customers,
       ROUND(COUNT(*) FILTER (WHERE n_orders >= 2) * 100.0 / COUNT(*), 2) AS repeat_rate_pct
FROM tmp_orders_ranked
WHERE order_seq = 1
  AND review_score IS NOT NULL
  AND ts <= (SELECT MAX(ts) FROM tmp_orders_ranked) - INTERVAL '180 days'
GROUP BY review_score
ORDER BY review_score;


-- Q3.6  Does the FIRST order's delivery delay relate to coming back?
-- Using the first order avoids a bias: a customer with more orders has more chances to hit a
-- late delivery, so "ever had a late order" would make repeaters look more affected.
SELECT delay_bucket AS first_order_delay,
       COUNT(*)                                       AS customers,
       COUNT(*) FILTER (WHERE n_orders >= 2)          AS repeat_customers,
       ROUND(COUNT(*) FILTER (WHERE n_orders >= 2) * 100.0 / COUNT(*), 2) AS repeat_rate_pct
FROM tmp_orders_ranked
WHERE order_seq = 1
  AND delay_bucket IS NOT NULL
  AND ts <= (SELECT MAX(ts) FROM tmp_orders_ranked) - INTERVAL '180 days'
GROUP BY delay_bucket
ORDER BY MIN(CASE delay_bucket WHEN 'On time / early' THEN 1 WHEN '1-3 days late' THEN 2
                               WHEN '4-7 days late' THEN 3 ELSE 4 END);


-- Q3.7  How long until the second order?
WITH gaps AS (
    SELECT a.customer_unique_id,
           EXTRACT(EPOCH FROM (b.ts - a.ts)) / 86400 AS days_to_second
    FROM tmp_orders_ranked a
    JOIN tmp_orders_ranked b ON b.customer_unique_id = a.customer_unique_id
                            AND a.order_seq = 1 AND b.order_seq = 2
)
SELECT COUNT(*)                                                         AS repeat_customers,
       ROUND(AVG(days_to_second)::numeric, 1)                           AS avg_days,
       ROUND((PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY days_to_second))::numeric, 1) AS p25_days,
       ROUND((PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY days_to_second))::numeric, 1) AS median_days,
       ROUND((PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY days_to_second))::numeric, 1) AS p75_days,
       ROUND(COUNT(*) FILTER (WHERE days_to_second < 1)  * 100.0 / COUNT(*), 1) AS pct_same_day,
       ROUND(COUNT(*) FILTER (WHERE days_to_second <= 30) * 100.0 / COUNT(*), 1) AS pct_within_30d,
       ROUND(COUNT(*) FILTER (WHERE days_to_second <= 90) * 100.0 / COUNT(*), 1) AS pct_within_90d
FROM gaps;


-- Q3.8  Repeat rate by month of first order (recent cohorts have had less time to return)
SELECT TO_CHAR(DATE_TRUNC('month', ts), 'YYYY-MM') AS first_order_month,
       COUNT(*)                                    AS customers,
       ROUND(COUNT(*) FILTER (WHERE n_orders >= 2) * 100.0 / COUNT(*), 2) AS repeat_rate_pct
FROM tmp_orders_ranked
WHERE order_seq = 1
  AND DATE_TRUNC('month', ts) BETWEEN DATE '2017-01-01' AND DATE '2018-08-01'
GROUP BY 1
ORDER BY 1;


-- Q3.9  COHORT RETENTION (long format: one row per cohort and month since first order)
-- cohort_month  = month of the customer's first delivered order
-- month_index   = months since that month (0 = the first order month)
-- retention_pct = share of the cohort that placed an order in EXACTLY that month
WITH cust_months AS (
    SELECT DISTINCT customer_unique_id, DATE_TRUNC('month', ts)::date AS order_month
    FROM tmp_orders_ranked
),
cohort AS (
    SELECT customer_unique_id, MIN(order_month) AS cohort_month
    FROM cust_months
    GROUP BY customer_unique_id
),
activity AS (
    SELECT cm.customer_unique_id, ch.cohort_month,
           ((EXTRACT(YEAR  FROM cm.order_month) - EXTRACT(YEAR  FROM ch.cohort_month)) * 12
          +  EXTRACT(MONTH FROM cm.order_month) - EXTRACT(MONTH FROM ch.cohort_month))::int AS month_index
    FROM cust_months cm
    JOIN cohort ch ON ch.customer_unique_id = cm.customer_unique_id
),
sizes AS (
    SELECT cohort_month, COUNT(*) AS cohort_size
    FROM activity WHERE month_index = 0
    GROUP BY cohort_month
)
SELECT TO_CHAR(a.cohort_month, 'YYYY-MM') AS cohort,
       a.month_index,
       sz.cohort_size,
       COUNT(*)                                          AS active_customers,
       ROUND(COUNT(*) * 100.0 / sz.cohort_size, 2)       AS retention_pct
FROM activity a
JOIN sizes sz ON sz.cohort_month = a.cohort_month
WHERE a.cohort_month BETWEEN DATE '2017-01-01' AND DATE '2018-08-01'
GROUP BY a.cohort_month, a.month_index, sz.cohort_size
ORDER BY a.cohort_month, a.month_index;


-- Q3.10  Cohort retention matrix (months 0 to 6), ready for a heatmap
WITH cust_months AS (
    SELECT DISTINCT customer_unique_id, DATE_TRUNC('month', ts)::date AS order_month
    FROM tmp_orders_ranked
),
cohort AS (
    SELECT customer_unique_id, MIN(order_month) AS cohort_month
    FROM cust_months GROUP BY customer_unique_id
),
activity AS (
    SELECT ch.cohort_month,
           ((EXTRACT(YEAR  FROM cm.order_month) - EXTRACT(YEAR  FROM ch.cohort_month)) * 12
          +  EXTRACT(MONTH FROM cm.order_month) - EXTRACT(MONTH FROM ch.cohort_month))::int AS month_index
    FROM cust_months cm
    JOIN cohort ch ON ch.customer_unique_id = cm.customer_unique_id
)
SELECT TO_CHAR(cohort_month, 'YYYY-MM') AS cohort,
       COUNT(*) FILTER (WHERE month_index = 0)                              AS cohort_size,
       ROUND(COUNT(*) FILTER (WHERE month_index = 1) * 100.0 / COUNT(*) FILTER (WHERE month_index = 0), 2) AS m1,
       ROUND(COUNT(*) FILTER (WHERE month_index = 2) * 100.0 / COUNT(*) FILTER (WHERE month_index = 0), 2) AS m2,
       ROUND(COUNT(*) FILTER (WHERE month_index = 3) * 100.0 / COUNT(*) FILTER (WHERE month_index = 0), 2) AS m3,
       ROUND(COUNT(*) FILTER (WHERE month_index = 4) * 100.0 / COUNT(*) FILTER (WHERE month_index = 0), 2) AS m4,
       ROUND(COUNT(*) FILTER (WHERE month_index = 5) * 100.0 / COUNT(*) FILTER (WHERE month_index = 0), 2) AS m5,
       ROUND(COUNT(*) FILTER (WHERE month_index = 6) * 100.0 / COUNT(*) FILTER (WHERE month_index = 0), 2) AS m6
FROM activity
WHERE cohort_month BETWEEN DATE '2017-01-01' AND DATE '2018-08-01'
GROUP BY cohort_month
ORDER BY cohort_month;