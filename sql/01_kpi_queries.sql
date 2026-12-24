-- =====================================================================
-- 01_kpi_queries.sql
-- Business questions: how are revenue, orders and AOV trending? Is there seasonality? (Q6)
--
-- SCOPE (same as the EDA notebook):
--   * Revenue orders = order_status 'delivered' AND the order has items (is in order_summary)
--   * Revenue = order_value (items + freight). product revenue = items_value
--   * Trend queries exclude partial months (is_partial_period)
-- order_summary is already one row per order, so joins to it never duplicate revenue.
-- =====================================================================

-- Q1.1  Headline KPIs for delivered orders
SELECT COUNT(*)                                                   AS delivered_orders,
       COUNT(DISTINCT c.customer_unique_id)                       AS unique_customers,
       ROUND(SUM(s.order_value), 0)                               AS revenue_incl_freight,
       ROUND(SUM(s.items_value), 0)                               AS product_revenue,
       ROUND(SUM(s.total_freight) / SUM(s.items_value) * 100, 1)  AS freight_pct_of_product_revenue,
       ROUND(AVG(s.order_value), 2)                               AS aov_mean,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY s.order_value))::numeric, 2) AS aov_median,
       ROUND(AVG(s.item_count), 2)                                AS avg_items_per_order
FROM orders o
JOIN order_summary s ON s.order_id    = o.order_id
JOIN customers c     ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered';


-- Q1.2  Revenue by year, with months covered (2016 and 2018 are partial years)
SELECT o.purchase_year,
       COUNT(*)                         AS orders,
       ROUND(SUM(s.order_value), 2)     AS revenue,
       COUNT(DISTINCT o.year_month)     AS months_covered
FROM orders o
JOIN order_summary s ON s.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY o.purchase_year
ORDER BY o.purchase_year;


-- Q1.3  Monthly orders, revenue, AOV and month-over-month growth (complete months only)
-- LAG() looks at the previous row, so the first month has no growth value.
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
           COUNT(*)            AS orders,
           SUM(s.order_value)  AS revenue
    FROM orders o
    JOIN order_summary s ON s.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND NOT o.is_partial_period
    GROUP BY 1
)
SELECT month,
       orders,
       ROUND(revenue, 0)                      AS revenue,
       ROUND(revenue / orders, 2)             AS aov,
       ROUND((revenue - LAG(revenue) OVER w) / NULLIF(LAG(revenue) OVER w, 0) * 100, 1) AS revenue_mom_pct,
       ROUND((orders::numeric - LAG(orders) OVER w) / NULLIF(LAG(orders) OVER w, 0) * 100, 1) AS orders_mom_pct
FROM monthly
WINDOW w AS (ORDER BY month)
ORDER BY month;


-- Q1.4  Year over year, same month (Jan-Aug only: the months present in both 2017 and 2018)
WITH m AS (
    SELECT o.purchase_month,
           SUM(s.order_value) FILTER (WHERE o.purchase_year = 2017) AS rev_2017,
           SUM(s.order_value) FILTER (WHERE o.purchase_year = 2018) AS rev_2018
    FROM orders o
    JOIN order_summary s ON s.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.purchase_year IN (2017, 2018)
      AND o.purchase_month <= 8
    GROUP BY o.purchase_month
)
SELECT purchase_month,
       ROUND(rev_2017, 0) AS rev_2017,
       ROUND(rev_2018, 0) AS rev_2018,
       ROUND((rev_2018 / rev_2017 - 1) * 100, 1) AS yoy_growth_pct
FROM m
UNION ALL
SELECT NULL, ROUND(SUM(rev_2017), 0), ROUND(SUM(rev_2018), 0),
       ROUND((SUM(rev_2018) / SUM(rev_2017) - 1) * 100, 1)
FROM m
ORDER BY purchase_month NULLS LAST;           -- last row = Jan-Aug total


-- Q1.5  Order status distribution (all orders, not only delivered)
SELECT order_status,
       COUNT(*) AS orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS pct
FROM orders
GROUP BY order_status
ORDER BY orders DESC;


-- Q1.6  Busiest days (check the Black Friday hypothesis: expect 2017-11-24 near the top)
SELECT o.order_purchase_timestamp::date AS day,
       COUNT(*)                         AS orders,
       ROUND(SUM(s.order_value), 0)     AS revenue
FROM orders o
JOIN order_summary s ON s.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY 1
ORDER BY orders DESC
LIMIT 10;


-- Q1.7  Orders by weekday (ISO: 1 = Monday)
SELECT EXTRACT(ISODOW FROM o.order_purchase_timestamp)::int AS iso_weekday,
       o.purchase_dow,
       COUNT(*) AS orders,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1) AS pct
FROM orders o
JOIN order_summary s ON s.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY 1, 2
ORDER BY 1;


-- Q1.8  Orders by hour of day
SELECT o.purchase_hour, COUNT(*) AS orders
FROM orders o
JOIN order_summary s ON s.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY 1
ORDER BY 1;