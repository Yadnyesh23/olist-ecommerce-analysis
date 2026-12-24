-- =====================================================================
-- 07_crosscheck.sql
-- Re-computes the headline numbers from the EDA notebook (pandas) in SQL.
-- Every row has an expected value and a PASS / CHECK status. Differences of a few units
-- can come from rounding; a bigger gap is a real discrepancy to investigate.
-- Expected values come from the EDA output of this project. Update them if your cleaning changes.
-- Run after the data is loaded and the views are created (06_views.sql).
-- =====================================================================

WITH sales AS (
    SELECT o.order_id, o.customer_id, o.is_late, s.order_value, s.items_value, s.total_freight
    FROM orders o
    JOIN order_summary s ON s.order_id = o.order_id
    WHERE o.order_status = 'delivered'
),
cust AS (
    SELECT c.customer_unique_id, COUNT(*) AS n
    FROM sales
    JOIN customers c ON c.customer_id = sales.customer_id
    GROUP BY 1
),
rev_cat AS (
    SELECT COUNT(DISTINCT p.product_category_name_english) AS n_categories
    FROM order_items i
    JOIN orders o   ON o.order_id = i.order_id AND o.order_status = 'delivered'
    JOIN products p ON p.product_id = i.product_id
),
checks AS (
    SELECT 'Delivered orders (with items)'      AS metric, 96478::numeric AS expected,
           (SELECT COUNT(*) FROM sales)::numeric AS actual, 0::numeric AS tolerance
    UNION ALL SELECT 'Unique customers (delivered)', 93358,
           (SELECT COUNT(*) FROM cust), 0
    UNION ALL SELECT 'Revenue incl. freight (BRL)', 15419774,
           (SELECT ROUND(SUM(order_value), 0) FROM sales), 5
    UNION ALL SELECT 'Product revenue excl. freight (BRL)', 13221498,
           (SELECT ROUND(SUM(items_value), 0) FROM sales), 5
    UNION ALL SELECT 'AOV mean (BRL)', 159.83,
           (SELECT ROUND(AVG(order_value), 2) FROM sales), 0.01
    UNION ALL SELECT 'AOV median (BRL)', 105.28,
           (SELECT ROUND((PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY order_value))::numeric, 2) FROM sales), 0.01
    UNION ALL SELECT 'Freight % of product revenue', 16.6,
           (SELECT ROUND(SUM(total_freight) * 100.0 / SUM(items_value), 1) FROM sales), 0.1
    UNION ALL SELECT 'Repeat customers (delivered)', 2801,
           (SELECT COUNT(*) FROM cust WHERE n >= 2), 0
    UNION ALL SELECT 'Repeat rate % (delivered)', 3.00,
           (SELECT ROUND(COUNT(*) FILTER (WHERE n >= 2) * 100.0 / COUNT(*), 2) FROM cust), 0.01
    UNION ALL SELECT 'Late delivery % (valid rows)', 8.1,
           (SELECT ROUND(COUNT(*) FILTER (WHERE is_late) * 100.0 / COUNT(*), 1) FROM sales WHERE is_late IS NOT NULL), 0.1
    UNION ALL SELECT 'Avg review, on time / early', 4.29,
           (SELECT ROUND(AVG(r.review_score), 2) FROM sales s JOIN review_summary r ON r.order_id = s.order_id
            WHERE s.is_late IS NOT NULL AND NOT s.is_late), 0.01
    UNION ALL SELECT 'Avg review, late', 2.57,
           (SELECT ROUND(AVG(r.review_score), 2) FROM sales s JOIN review_summary r ON r.order_id = s.order_id
            WHERE s.is_late), 0.01
    UNION ALL SELECT '1-2 star share of reviews (%)', 12.8,
           (SELECT ROUND(COUNT(*) FILTER (WHERE r.review_score <= 2) * 100.0 / COUNT(*), 1)
            FROM sales s JOIN review_summary r ON r.order_id = s.order_id), 0.1
    UNION ALL SELECT 'Categories with delivered sales', 74,
           (SELECT n_categories FROM rev_cat), 0
    UNION ALL SELECT 'Peak month revenue (BRL), 2017-11', 1153364,
           (SELECT ROUND(SUM(s.order_value), 0) FROM orders o JOIN order_summary s ON s.order_id = o.order_id
            WHERE o.order_status = 'delivered' AND o.year_month = '2017-11'), 5
    UNION ALL SELECT 'Peak month orders, 2017-11', 7289,
           (SELECT COUNT(*) FROM orders o JOIN order_summary s ON s.order_id = o.order_id
            WHERE o.order_status = 'delivered' AND o.year_month = '2017-11'), 0
)
SELECT metric, expected, actual,
       CASE WHEN ABS(expected - actual) <= tolerance THEN 'PASS' ELSE 'CHECK' END AS status
FROM checks;


-- Row counts of every table (compare with the cleaning notebook and the loader output)
SELECT 'geolocation' AS tbl, COUNT(*) FROM geolocation UNION ALL
SELECT 'customers', COUNT(*) FROM customers UNION ALL
SELECT 'sellers', COUNT(*) FROM sellers UNION ALL
SELECT 'products', COUNT(*) FROM products UNION ALL
SELECT 'orders', COUNT(*) FROM orders UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items UNION ALL
SELECT 'order_payments', COUNT(*) FROM order_payments UNION ALL
SELECT 'order_reviews', COUNT(*) FROM order_reviews UNION ALL
SELECT 'customer_summary', COUNT(*) FROM customer_summary UNION ALL
SELECT 'order_summary', COUNT(*) FROM order_summary UNION ALL
SELECT 'payment_summary', COUNT(*) FROM payment_summary UNION ALL
SELECT 'review_summary', COUNT(*) FROM review_summary;


-- Views agree with the base queries
SELECT 'vw_order_facts rows (expect 98,666)'      AS check_name, COUNT(*) AS value FROM vw_order_facts
UNION ALL SELECT 'vw_customer_rfm rows (expect 93,358)',      COUNT(*) FROM vw_customer_rfm
UNION ALL SELECT 'vw_customer_rfm repeat customers (2,801)',  COUNT(*) FROM vw_customer_rfm WHERE is_repeat_customer
UNION ALL SELECT 'vw_seller_performance rows (expect 2,970)', COUNT(*) FROM vw_seller_performance
UNION ALL SELECT 'vw_category_performance rows (74)',         COUNT(*) FROM vw_category_performance
UNION ALL SELECT 'vw_delivery_performance orders (96,470)',   COALESCE(SUM(orders), 0) FROM vw_delivery_performance;


-- Integrity: these should all return 0
SELECT 'order_items without an order' AS problem, COUNT(*) AS n
FROM order_items i LEFT JOIN orders o ON o.order_id = i.order_id WHERE o.order_id IS NULL
UNION ALL SELECT 'orders whose order_value differs from items + freight',
       COUNT(*) FROM order_summary WHERE ABS(order_value - (items_value + total_freight)) > 0.01
UNION ALL SELECT 'duplicate order_ids in vw_order_facts',
       COUNT(*) - COUNT(DISTINCT order_id) FROM vw_order_facts;
