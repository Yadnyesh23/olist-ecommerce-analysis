-- =====================================================================
-- 05_delivery_satisfaction.sql
-- Business questions: How often are deliveries late, and what does lateness do to reviews?
-- Where is delivery weakest? (Q3, Q4)
--
-- SCOPE: delivered orders with a VALID delivery timing, i.e. is_late IS NOT NULL.
--   is_late is NULL (not FALSE) for the few delivered orders with no usable delivery date.
--   Never write CASE WHEN is_late THEN 'Late' ELSE 'On time': that turns NULL into "on time".
-- Reviews: review_summary (one latest review per order). Averages ignore orders with no review.
-- =====================================================================


-- Q5.1  Overall delivery performance
SELECT COUNT(*)                                                       AS orders_with_valid_timing,
       COUNT(*) FILTER (WHERE is_late)                                AS late_orders,
       ROUND(COUNT(*) FILTER (WHERE is_late) * 100.0 / COUNT(*), 2)   AS late_pct,
       ROUND((PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY delivery_days))::numeric, 1) AS median_delivery_days,
       ROUND((PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY estimated_days))::numeric, 1) AS median_estimated_days,
       ROUND((PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY delivery_days))::numeric, 1) AS p95_delivery_days,
       ROUND(AVG(delay_days) FILTER (WHERE is_late)::numeric, 1)       AS avg_days_late_when_late
FROM orders
WHERE order_status = 'delivered'
  AND is_late IS NOT NULL;


-- Q5.2  Delay bucket vs review score (the headline analysis)
SELECT o.delay_bucket,
       COUNT(*)                                                          AS orders,
       COUNT(r.review_score)                                             AS reviewed_orders,
       ROUND(AVG(r.review_score), 2)                                     AS avg_review,
       ROUND(COUNT(*) FILTER (WHERE r.review_score <= 2) * 100.0
             / NULLIF(COUNT(r.review_score), 0), 1)                      AS pct_1_2_stars,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days
FROM orders o
LEFT JOIN review_summary r ON r.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.is_late IS NOT NULL
GROUP BY o.delay_bucket
ORDER BY MIN(o.delay_days);


-- Q5.3  On time vs late, and how much of the bad reviews are explained by lateness
WITH v AS (
    SELECT o.is_late, r.review_score
    FROM orders o
    JOIN review_summary r ON r.order_id = o.order_id
    WHERE o.order_status = 'delivered' AND o.is_late IS NOT NULL
)
SELECT CASE WHEN is_late THEN 'Late' ELSE 'On time / early' END AS delivery,
       COUNT(*)                                                 AS reviewed_orders,
       ROUND(AVG(review_score), 2)                              AS avg_review,
       COUNT(*) FILTER (WHERE review_score <= 2)                AS low_reviews,
       ROUND(COUNT(*) FILTER (WHERE review_score <= 2) * 100.0 / COUNT(*), 1) AS pct_low_within_group,
       ROUND(COUNT(*) FILTER (WHERE review_score <= 2) * 100.0
             / SUM(COUNT(*) FILTER (WHERE review_score <= 2)) OVER (), 1)     AS pct_of_all_low_reviews
FROM v
GROUP BY is_late
ORDER BY is_late;


-- Q5.4  Delivery by customer state (states with 300+ orders)
SELECT c.customer_state,
       COUNT(*)                                                            AS orders,
       ROUND(COUNT(*) FILTER (WHERE o.is_late) * 100.0 / COUNT(*), 1)      AS late_pct,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days,
       ROUND(AVG(r.review_score), 2)                                       AS avg_review
FROM orders o
JOIN customers c           ON c.customer_id = o.customer_id
LEFT JOIN review_summary r ON r.order_id    = o.order_id
WHERE o.order_status = 'delivered' AND o.is_late IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(*) >= 300
ORDER BY late_pct DESC;


-- Q5.5  Delivery by region
SELECT c.customer_region,
       COUNT(*)                                                       AS orders,
       ROUND(COUNT(*) FILTER (WHERE o.is_late) * 100.0 / COUNT(*), 1) AS late_pct,
       ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days))::numeric, 1) AS median_delivery_days
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered' AND o.is_late IS NOT NULL
GROUP BY c.customer_region
ORDER BY late_pct DESC;


-- Q5.6  High demand AND slow delivery: states above the national late rate with above-average volume
-- Benchmarks: the national late rate (weighted over all orders) and the average order count per state.
WITH state AS (
    SELECT c.customer_state,
           COUNT(*)                                                       AS orders,
           COUNT(*) FILTER (WHERE o.is_late) * 100.0 / COUNT(*)           AS late_pct,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY o.delivery_days)   AS median_delivery_days
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered' AND o.is_late IS NOT NULL
    GROUP BY c.customer_state
),
nat AS (
    SELECT COUNT(*) FILTER (WHERE is_late) * 100.0 / COUNT(*) AS national_late_pct
    FROM orders WHERE order_status = 'delivered' AND is_late IS NOT NULL
)
SELECT s.customer_state,
       s.orders,
       ROUND(s.late_pct, 1)                    AS late_pct,
       ROUND(n.national_late_pct, 1)           AS national_late_pct,
       ROUND(s.median_delivery_days::numeric, 1) AS median_delivery_days
FROM state s
CROSS JOIN nat n
WHERE s.orders   > (SELECT AVG(orders) FROM state)
  AND s.late_pct > n.national_late_pct
ORDER BY s.orders DESC;


-- Q5.7  Late-delivery rate and average review by month (is delivery getting better or worse?)
SELECT o.year_month,
       COUNT(*)                                                       AS orders,
       ROUND(COUNT(*) FILTER (WHERE o.is_late) * 100.0 / COUNT(*), 1) AS late_pct,
       ROUND(AVG(r.review_score), 2)                                  AS avg_review
FROM orders o
LEFT JOIN review_summary r ON r.order_id = o.order_id
WHERE o.order_status = 'delivered' AND o.is_late IS NOT NULL
  AND NOT o.is_partial_period
GROUP BY o.year_month
ORDER BY o.year_month;


-- Q5.8  Late % and review by product category (categories with 300+ orders)
-- DISTINCT (category, order) so an order is counted once per category.
WITH co AS (
    SELECT DISTINCT p.product_category_name_english AS category, i.order_id
    FROM order_items i
    JOIN products p ON p.product_id = i.product_id
)
SELECT co.category,
       COUNT(*)                                                       AS orders,
       ROUND(COUNT(*) FILTER (WHERE o.is_late) * 100.0 / COUNT(*), 1) AS late_pct,
       ROUND(AVG(r.review_score), 2)                                  AS avg_review
FROM co
JOIN orders o              ON o.order_id = co.order_id
LEFT JOIN review_summary r ON r.order_id = co.order_id
WHERE o.order_status = 'delivered' AND o.is_late IS NOT NULL
GROUP BY co.category
HAVING COUNT(*) >= 300
ORDER BY avg_review ASC
LIMIT 15;


-- Q5.9  Cancellation and unavailability by customer state (all orders; states with 500+ orders)
SELECT c.customer_state,
       COUNT(*)                                                                    AS orders,
       COUNT(*) FILTER (WHERE o.order_status = 'canceled')                         AS canceled,
       COUNT(*) FILTER (WHERE o.order_status = 'unavailable')                      AS unavailable,
       ROUND(COUNT(*) FILTER (WHERE o.order_status IN ('canceled', 'unavailable')) * 100.0 / COUNT(*), 2)
                                                                                   AS canceled_or_unavailable_pct
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
GROUP BY c.customer_state
HAVING COUNT(*) >= 500
ORDER BY canceled_or_unavailable_pct DESC;