-- =====================================================================
-- 02_product_seller.sql
-- Business questions: Which categories and sellers drive revenue? How concentrated is it?
-- Which categories sell steadily and which are spiky? (Q5, Q7)
--
-- SCOPE: delivered orders. Category and seller revenue = SUM(price) (product revenue,
-- freight excluded, because freight is not the seller's or category's sales).
-- Review scores come from review_summary (one latest review per order).
-- =====================================================================


-- Q2.1  Category scorecard with Pareto class
-- SUM() OVER (ORDER BY ...) gives the running total; "A" = categories needed to reach 80%.
-- avg_review is averaged over DISTINCT (category, order) pairs so an order with
-- 3 items of one category counts once, not three times.
WITH cat_items AS (
    SELECT p.product_category_name_english AS category,
           i.order_id, i.price, i.freight_value
    FROM order_items i
    JOIN orders   o ON o.order_id   = i.order_id
    JOIN products p ON p.product_id = i.product_id
    WHERE o.order_status = 'delivered'
),
cat_rev AS (
    SELECT category,
           SUM(price)               AS revenue,
           SUM(freight_value)       AS freight,
           COUNT(*)                 AS items,
           COUNT(DISTINCT order_id) AS orders
    FROM cat_items
    GROUP BY category
),
cat_review AS (
    SELECT d.category, AVG(r.review_score) AS avg_review
    FROM (SELECT DISTINCT category, order_id FROM cat_items) d
    JOIN review_summary r ON r.order_id = d.order_id
    GROUP BY d.category
),
ranked AS (
    SELECT cr.*,
           rv.avg_review,
           RANK() OVER (ORDER BY cr.revenue DESC)                                        AS revenue_rank,
           cr.revenue * 100.0 / SUM(cr.revenue) OVER ()                                  AS revenue_share,
           SUM(cr.revenue) OVER (ORDER BY cr.revenue DESC, cr.category) * 100.0
               / SUM(cr.revenue) OVER ()                                                 AS cum_share
    FROM cat_rev cr
    LEFT JOIN cat_review rv ON rv.category = cr.category
)
SELECT category,
       revenue_rank,
       ROUND(revenue, 0)                      AS product_revenue,
       orders,
       items,
       ROUND(revenue / orders, 0)             AS revenue_per_order,
       ROUND(freight / revenue * 100, 1)      AS freight_pct_of_revenue,
       ROUND(avg_review, 2)                   AS avg_review,
       ROUND(revenue_share, 2)                AS revenue_share_pct,
       ROUND(cum_share, 2)                    AS cum_share_pct,
       CASE WHEN cum_share - revenue_share < 80 THEN 'A (first 80%)'
            WHEN cum_share - revenue_share < 95 THEN 'B (next 15%)'
            ELSE 'C (last 5%)' END            AS pareto_class
FROM ranked
ORDER BY revenue_rank;


-- Q2.2  How many categories make up 80% of revenue?
WITH cat AS (
    SELECT p.product_category_name_english AS category, SUM(i.price) AS revenue
    FROM order_items i
    JOIN orders   o ON o.order_id   = i.order_id
    JOIN products p ON p.product_id = i.product_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1
),
r AS (
    SELECT category, revenue * 100.0 / SUM(revenue) OVER () AS share,
           SUM(revenue) OVER (ORDER BY revenue DESC, category) * 100.0 / SUM(revenue) OVER () AS cum_share
    FROM cat
)
SELECT COUNT(*) FILTER (WHERE cum_share - share < 80) AS categories_for_80pct,
       COUNT(*)                                       AS total_categories
FROM r;


-- Q2.3  Top 10 categories by number of orders (compare with the revenue ranking in Q2.1)
SELECT p.product_category_name_english AS category,
       COUNT(DISTINCT i.order_id)      AS orders,
       ROUND(SUM(i.price), 0)          AS product_revenue
FROM order_items i
JOIN orders   o ON o.order_id   = i.order_id
JOIN products p ON p.product_id = i.product_id
WHERE o.order_status = 'delivered'
GROUP BY 1
ORDER BY orders DESC
LIMIT 10;


-- Q2.4  Seller concentration: what share of revenue do the top 20% / top 10 sellers earn?
WITH seller_rev AS (
    SELECT i.seller_id, SUM(i.price) AS revenue
    FROM order_items i
    JOIN orders o ON o.order_id = i.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY i.seller_id
),
ranked AS (
    SELECT seller_id, revenue,
           ROW_NUMBER() OVER (ORDER BY revenue DESC, seller_id) AS rn,
           COUNT(*) OVER ()                                     AS n,
           SUM(revenue) OVER ()                                 AS total
    FROM seller_rev
)
SELECT MAX(n)                                                                    AS active_sellers,
       ROUND(SUM(revenue) FILTER (WHERE rn <= FLOOR(n * 0.2)) * 100.0 / MAX(total), 1) AS top20pct_share,
       ROUND(SUM(revenue) FILTER (WHERE rn <= 10) * 100.0 / MAX(total), 1)       AS top10_sellers_share
FROM ranked;


-- Q2.5  Revenue by seller decile (NTILE): decile 1 = biggest sellers
WITH seller_rev AS (
    SELECT i.seller_id, SUM(i.price) AS revenue
    FROM order_items i
    JOIN orders o ON o.order_id = i.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY i.seller_id
),
d AS (
    SELECT revenue, NTILE(10) OVER (ORDER BY revenue DESC, seller_id) AS decile
    FROM seller_rev
)
SELECT decile,
       COUNT(*)                                             AS sellers,
       ROUND(SUM(revenue), 0)                               AS revenue,
       ROUND(SUM(revenue) * 100.0 / SUM(SUM(revenue)) OVER (), 1) AS share_pct
FROM d
GROUP BY decile
ORDER BY decile;


-- Q2.6  Seller scorecard: top 20 sellers by revenue, with quality metrics
-- seller_orders is DISTINCT (seller, order): an order with several items from one seller counts once.
-- A multi-seller order's review and lateness are attributed to every seller in it.
WITH seller_orders AS (
    SELECT DISTINCT i.seller_id, i.order_id
    FROM order_items i
    JOIN orders o ON o.order_id = i.order_id
    WHERE o.order_status = 'delivered'
),
seller_rev AS (
    SELECT i.seller_id, SUM(i.price) AS revenue, COUNT(*) AS items
    FROM order_items i
    JOIN orders o ON o.order_id = i.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY i.seller_id
),
seller_quality AS (
    SELECT so.seller_id,
           COUNT(*)                         AS orders,
           AVG(r.review_score)              AS avg_review,
           COUNT(*) FILTER (WHERE o.is_late) * 100.0
               / NULLIF(COUNT(*) FILTER (WHERE o.is_late IS NOT NULL), 0) AS late_pct
    FROM seller_orders so
    JOIN orders o ON o.order_id = so.order_id
    LEFT JOIN review_summary r ON r.order_id = so.order_id
    GROUP BY so.seller_id
)
SELECT s.seller_id, s.seller_state,
       sq.orders,
       ROUND(sr.revenue, 0)   AS product_revenue,
       sr.items,
       ROUND(sq.avg_review, 2) AS avg_review,
       ROUND(sq.late_pct, 1)   AS late_pct
FROM seller_rev sr
JOIN seller_quality sq ON sq.seller_id = sr.seller_id
JOIN sellers s         ON s.seller_id  = sr.seller_id
ORDER BY sr.revenue DESC
LIMIT 20;


-- Q2.7  Seller revenue by seller state (where are sellers located vs where customers are?)
SELECT s.seller_state,
       COUNT(DISTINCT s.seller_id)                                     AS sellers,
       ROUND(SUM(i.price), 0)                                          AS product_revenue,
       ROUND(SUM(i.price) * 100.0 / SUM(SUM(i.price)) OVER (), 1)      AS share_pct
FROM order_items i
JOIN orders  o ON o.order_id  = i.order_id
JOIN sellers s ON s.seller_id = i.seller_id
WHERE o.order_status = 'delivered'
GROUP BY s.seller_state
ORDER BY product_revenue DESC;


-- Q2.8  Category freight burden (ratio of sums, not the average of item ratios)
SELECT p.product_category_name_english                          AS category,
       COUNT(*)                                                 AS items,
       ROUND(SUM(i.freight_value) * 100.0 / SUM(i.price), 1)    AS freight_pct_of_price,
       ROUND(AVG((i.freight_value = 0)::int) * 100, 2)          AS free_shipping_pct
FROM order_items i
JOIN orders   o ON o.order_id   = i.order_id
JOIN products p ON p.product_id = i.product_id
WHERE o.order_status = 'delivered'
GROUP BY 1
HAVING COUNT(*) >= 500
ORDER BY freight_pct_of_price DESC
LIMIT 15;


-- Q2.9  Category demand stability (Q7)
-- Why two variability measures: the marketplace grew roughly tenfold over the period, so the
-- coefficient of variation of raw order counts (cv_orders) is high for EVERY category.
-- cv_share uses each category's share of that month's category-orders, which removes
-- overall growth, so it reflects the category's own volatility.
-- Zero-sales months are included (generate_series + CROSS JOIN) so sparse categories do not look stable.
-- Categories with fewer than 200 orders in total are left out as too sparse to judge.
-- The thresholds (0.25 / 0.5) are a starting point: look at the distribution, then adjust them.
WITH bounds AS (
    SELECT DATE_TRUNC('month', MIN(order_purchase_timestamp))::date AS first_month,
           DATE_TRUNC('month', MAX(order_purchase_timestamp))::date AS last_month
    FROM orders
    WHERE order_status = 'delivered' AND NOT is_partial_period
),
months AS (
    SELECT GENERATE_SERIES(first_month, last_month, INTERVAL '1 month')::date AS month_start
    FROM bounds
),
cat_month AS (
    SELECT p.product_category_name_english AS category,
           DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month_start,
           COUNT(DISTINCT o.order_id) AS orders
    FROM orders o
    JOIN order_items i ON i.order_id   = o.order_id
    JOIN products p    ON p.product_id = i.product_id
    WHERE o.order_status = 'delivered' AND NOT o.is_partial_period
    GROUP BY 1, 2
),
month_total AS (
    SELECT month_start, SUM(orders) AS total_orders FROM cat_month GROUP BY month_start
),
cats AS (
    SELECT category FROM cat_month GROUP BY category HAVING SUM(orders) >= 200
),
grid AS (
    SELECT c.category, m.month_start,
           COALESCE(cm.orders, 0)                              AS orders,
           COALESCE(cm.orders, 0)::numeric / mt.total_orders   AS share
    FROM cats c
    CROSS JOIN months m
    JOIN month_total mt ON mt.month_start = m.month_start
    LEFT JOIN cat_month cm ON cm.category = c.category AND cm.month_start = m.month_start
),
stats AS (
    SELECT category,
           SUM(orders)                              AS total_orders,
           COUNT(*) FILTER (WHERE orders > 0)       AS months_with_sales,
           COUNT(*)                                 AS months_total,
           AVG(orders)                              AS avg_monthly_orders,
           STDDEV_SAMP(orders) / NULLIF(AVG(orders), 0) AS cv_orders,
           STDDEV_SAMP(share)  / NULLIF(AVG(share), 0)  AS cv_share
    FROM grid
    GROUP BY category
)
SELECT category,
       total_orders,
       months_with_sales || ' of ' || months_total AS months_with_sales,
       ROUND(avg_monthly_orders, 1)                AS avg_monthly_orders,
       ROUND(cv_orders, 2)                         AS cv_orders,
       ROUND(cv_share, 2)                          AS cv_share,
       CASE WHEN months_with_sales < months_total  THEN 'Intermittent (months with no sales)'
            WHEN cv_share < 0.25                   THEN 'Stable'
            WHEN cv_share < 0.50                   THEN 'Moderate'
            ELSE 'Volatile / spiky' END            AS demand_pattern
FROM stats
ORDER BY cv_share ASC NULLS LAST;
