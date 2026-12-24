-- =====================================================================
-- 04_rfm.sql
-- Business question: Which customers are most valuable, and who is slipping away? (Q1, Q4)
--
-- SCOPE: delivered orders, one row per customer_unique_id.
--   Recency   = days since the last order, measured from the day AFTER the last order in the data
--               (not today's date: the dataset ends in 2018)
--   Frequency = number of delivered orders
--   Monetary  = total order_value (items + freight)
--
-- Scoring: R and M use NTILE(5) (5 = best). About 97% of customers have exactly one order, so
-- NTILE on frequency would be meaningless; F uses fixed rules instead: 1 order = 1, 2 orders = 3, 3+ = 5.
-- NTILE splits tied values across buckets by row order (the customer_unique_id tie-break just makes
-- the result repeatable). For production use you might score by fixed value ranges instead.
-- =====================================================================

DROP TABLE IF EXISTS tmp_rfm;
CREATE TEMP TABLE tmp_rfm AS
WITH ref AS (
    SELECT MAX(o.order_purchase_timestamp)::date + 1 AS ref_date
    FROM orders o
    JOIN order_summary s ON s.order_id = o.order_id
    WHERE o.order_status = 'delivered'
),
cust AS (
    SELECT c.customer_unique_id,
           MAX(o.order_purchase_timestamp)::date AS last_order_date,
           COUNT(*)                              AS frequency,
           SUM(s.order_value)                    AS monetary
    FROM orders o
    JOIN customers c     ON c.customer_id = o.customer_id
    JOIN order_summary s ON s.order_id    = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
scored AS (
    SELECT cu.customer_unique_id, cu.last_order_date, cu.frequency, cu.monetary,
           (ref.ref_date - cu.last_order_date) AS recency_days,
           NTILE(5) OVER (ORDER BY (ref.ref_date - cu.last_order_date) DESC, cu.customer_unique_id) AS r_score,
           CASE WHEN cu.frequency = 1 THEN 1 WHEN cu.frequency = 2 THEN 3 ELSE 5 END               AS f_score,
           NTILE(5) OVER (ORDER BY cu.monetary, cu.customer_unique_id)                              AS m_score
    FROM cust cu
    CROSS JOIN ref
)
SELECT scored.*,
       CASE WHEN f_score >= 3 AND r_score >= 4 THEN 'Champions'
            WHEN f_score >= 3                  THEN 'Loyal repeaters'
            WHEN r_score >= 4 AND m_score >= 4 THEN 'New high-value'
            WHEN r_score >= 4                  THEN 'New customers'
            WHEN m_score >= 4                  THEN 'At-risk high-value'
            WHEN r_score >= 3                  THEN 'Cooling'
            ELSE 'Lost / hibernating' END      AS segment
FROM scored;

CREATE INDEX ON tmp_rfm (customer_unique_id);
ANALYZE tmp_rfm;


-- Q4.1  Segment summary: size, revenue share and behaviour
SELECT segment,
       COUNT(*)                                              AS customers,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 1)    AS pct_customers,
       ROUND(SUM(monetary), 0)                               AS revenue,
       ROUND(SUM(monetary) * 100.0 / SUM(SUM(monetary)) OVER (), 1) AS pct_revenue,
       ROUND(AVG(monetary), 1)                               AS avg_spend,
       ROUND(AVG(frequency), 2)                              AS avg_orders,
       ROUND(AVG(recency_days), 0)                           AS avg_recency_days
FROM tmp_rfm
GROUP BY segment
ORDER BY revenue DESC;


-- Q4.2  Sanity check on the scores: boundaries of each R and M bucket
SELECT 'recency_days' AS metric, r_score AS score,
       MIN(recency_days) AS min_value, MAX(recency_days) AS max_value, COUNT(*) AS customers
FROM tmp_rfm GROUP BY r_score
UNION ALL
SELECT 'monetary', m_score, ROUND(MIN(monetary), 0), ROUND(MAX(monetary), 0), COUNT(*)
FROM tmp_rfm GROUP BY m_score
ORDER BY metric, score;


-- Q4.3  Top 20% of customers by spend: share of revenue (Pareto on customers)
WITH ranked AS (
    SELECT monetary,
           NTILE(5) OVER (ORDER BY monetary DESC, customer_unique_id) AS quintile
    FROM tmp_rfm
)
SELECT quintile,
       COUNT(*)                                                     AS customers,
       ROUND(SUM(monetary), 0)                                      AS revenue,
       ROUND(SUM(monetary) * 100.0 / SUM(SUM(monetary)) OVER (), 1) AS pct_revenue
FROM ranked
GROUP BY quintile
ORDER BY quintile;


-- Q4.4  Segment mix by customer region
SELECT c.customer_region,
       r.segment,
       COUNT(*)                                                          AS customers,
       ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (PARTITION BY c.customer_region), 1) AS pct_of_region
FROM tmp_rfm r
JOIN LATERAL (
    SELECT customer_region
    FROM customers cc
    WHERE cc.customer_unique_id = r.customer_unique_id
    ORDER BY cc.customer_id
    LIMIT 1
) c ON TRUE
GROUP BY c.customer_region, r.segment
ORDER BY c.customer_region, customers DESC;