
-- =====================================================================
-- 06_views.sql
-- Views for Power BI. Each view has a documented grain.
-- Re-runnable: views are dropped and recreated.
--
-- SCOPE (same as the EDA and the analysis scripts):
--   revenue orders = order_status 'delivered'
--   revenue        = order_value (items + freight)
--   product revenue = price only
--   customers      = customer_unique_id
--
-- ROUND() STANDARD:
--   Cast expressions to NUMERIC before ROUND(value, decimal_places).
-- =====================================================================


DROP VIEW IF EXISTS
    vw_order_facts,
    vw_monthly_kpis,
    vw_category_performance,
    vw_seller_performance,
    vw_customer_rfm,
    vw_cohort_retention,
    vw_delivery_performance
CASCADE;


-- =====================================================================
-- 1. VW_ORDER_FACTS
-- One row per order that has items (98,666)
-- Main fact table for Power BI.
-- Filter is_revenue_order = TRUE for revenue measures.
-- =====================================================================

CREATE VIEW vw_order_facts AS

SELECT
    o.order_id,
    o.order_purchase_timestamp::date AS order_date,
    o.year_month,
    o.purchase_year,
    o.purchase_month,
    o.is_partial_period,
    o.order_status,
    (o.order_status = 'delivered') AS is_revenue_order,

    c.customer_unique_id,
    c.customer_city,
    c.customer_state,

    s.items_value,
    s.total_freight,
    s.order_value,
    s.item_count,

    o.delivery_days,
    o.estimated_days,
    o.delay_days,
    o.is_late,
    o.delay_bucket,

    r.review_score,
    ps.primary_payment_type,
    ps.max_installments

FROM orders o

JOIN order_summary s
    ON s.order_id = o.order_id

JOIN customers c
    ON c.customer_id = o.customer_id

LEFT JOIN review_summary r
    ON r.order_id = o.order_id

LEFT JOIN payment_summary ps
    ON ps.order_id = o.order_id;


-- =====================================================================
-- 2. VW_MONTHLY_KPIS
-- One row per month (delivered orders)
-- MoM growth is shown only when this month and the previous month
-- are both complete.
-- =====================================================================

CREATE VIEW vw_monthly_kpis AS

WITH m AS (

    SELECT
        DATE_TRUNC(
            'month',
            o.order_purchase_timestamp
        )::date AS month_start,

        BOOL_OR(o.is_partial_period) AS is_partial_period,

        COUNT(*) AS orders,

        SUM(s.order_value) AS revenue,

        SUM(s.items_value) AS product_revenue,

        SUM(s.total_freight) AS freight,

        COUNT(*) FILTER (
            WHERE o.is_late
        ) AS late_orders,

        COUNT(*) FILTER (
            WHERE o.is_late IS NOT NULL
        ) AS orders_with_delivery,

        AVG(r.review_score) AS avg_review

    FROM orders o

    JOIN order_summary s
        ON s.order_id = o.order_id

    LEFT JOIN review_summary r
        ON r.order_id = o.order_id

    WHERE o.order_status = 'delivered'

    GROUP BY 1
)

SELECT
    month_start,

    TO_CHAR(month_start, 'YYYY-MM') AS year_month,

    is_partial_period,

    orders,

    ROUND(revenue::numeric, 2) AS revenue,

    ROUND(product_revenue::numeric, 2) AS product_revenue,

    ROUND(freight::numeric, 2) AS freight,

    ROUND(
        (revenue / NULLIF(orders, 0))::numeric,
        2
    ) AS aov,

    CASE
        WHEN NOT is_partial_period
         AND NOT COALESCE(
             LAG(is_partial_period) OVER w,
             TRUE
         )
        THEN ROUND(
            (
                (
                    revenue - LAG(revenue) OVER w
                )
                / NULLIF(LAG(revenue) OVER w, 0) * 100
            )::numeric,
            1
        )
    END AS revenue_mom_pct,

    ROUND(
        (
            late_orders * 100.0
            / NULLIF(orders_with_delivery, 0)
        )::numeric,
        1
    ) AS late_pct,

    ROUND(avg_review::numeric, 2) AS avg_review

FROM m

WINDOW w AS (ORDER BY month_start);


-- =====================================================================
-- 3. VW_CATEGORY_PERFORMANCE
-- One row per product category (delivered orders)
-- =====================================================================

CREATE VIEW vw_category_performance AS

WITH cat_items AS (

    SELECT
        p.product_category_name_english AS category,
        i.order_id,
        i.price,
        i.freight_value

    FROM order_items i

    JOIN orders o
        ON o.order_id = i.order_id

    JOIN products p
        ON p.product_id = i.product_id

    WHERE o.order_status = 'delivered'
),

cat_rev AS (

    SELECT
        category,

        SUM(price) AS revenue,

        SUM(freight_value) AS freight,

        COUNT(*) AS items,

        COUNT(DISTINCT order_id) AS orders

    FROM cat_items

    GROUP BY category
),

cat_review AS (

    SELECT
        d.category,

        AVG(r.review_score) AS avg_review

    FROM (
        SELECT DISTINCT
            category,
            order_id
        FROM cat_items
    ) d

    JOIN review_summary r
        ON r.order_id = d.order_id

    GROUP BY d.category
),

ranked AS (

    SELECT
        cr.*,

        rv.avg_review,

        RANK() OVER (
            ORDER BY cr.revenue DESC
        ) AS revenue_rank,

        cr.revenue * 100.0
            / SUM(cr.revenue) OVER () AS revenue_share,

        SUM(cr.revenue) OVER (
            ORDER BY cr.revenue DESC, cr.category
        ) * 100.0
            / SUM(cr.revenue) OVER () AS cum_share

    FROM cat_rev cr

    LEFT JOIN cat_review rv
        ON rv.category = cr.category
)

SELECT
    category,

    revenue_rank,

    ROUND(revenue::numeric, 2) AS product_revenue,

    ROUND(freight::numeric, 2) AS freight,

    orders,

    items,

    ROUND(
        (revenue / NULLIF(orders, 0))::numeric,
        2
    ) AS revenue_per_order,

    ROUND(
        (
            freight / NULLIF(revenue, 0) * 100
        )::numeric,
        1
    ) AS freight_pct_of_revenue,

    ROUND(avg_review::numeric, 2) AS avg_review,

    ROUND(revenue_share::numeric, 2) AS revenue_share_pct,

    ROUND(cum_share::numeric, 2) AS cum_share_pct,

    CASE
        WHEN cum_share - revenue_share < 80
            THEN 'A (first 80%)'

        WHEN cum_share - revenue_share < 95
            THEN 'B (next 15%)'

        ELSE 'C (last 5%)'
    END AS pareto_class

FROM ranked;


-- =====================================================================
-- 4. VW_SELLER_PERFORMANCE
-- One row per seller with at least one delivered sale
-- =====================================================================

CREATE VIEW vw_seller_performance AS

WITH seller_orders AS (

    SELECT DISTINCT
        i.seller_id,
        i.order_id

    FROM order_items i

    JOIN orders o
        ON o.order_id = i.order_id

    WHERE o.order_status = 'delivered'
),

seller_rev AS (

    SELECT
        i.seller_id,

        SUM(i.price) AS revenue,

        SUM(i.freight_value) AS freight,

        COUNT(*) AS items

    FROM order_items i

    JOIN orders o
        ON o.order_id = i.order_id

    WHERE o.order_status = 'delivered'

    GROUP BY i.seller_id
),

seller_quality AS (

    SELECT
        so.seller_id,

        COUNT(*) AS orders,

        AVG(r.review_score) AS avg_review,

        COUNT(*) FILTER (
            WHERE o.is_late
        ) AS late_orders,

        COUNT(*) FILTER (
            WHERE o.is_late IS NOT NULL
        ) AS orders_with_delivery

    FROM seller_orders so

    JOIN orders o
        ON o.order_id = so.order_id

    LEFT JOIN review_summary r
        ON r.order_id = so.order_id

    GROUP BY so.seller_id
),

ranked AS (

    SELECT
        sr.seller_id,
        sr.revenue,
        sr.freight,
        sr.items,

        ROW_NUMBER() OVER (
            ORDER BY sr.revenue DESC, sr.seller_id
        ) AS revenue_rank,

        COUNT(*) OVER () AS n_sellers,

        SUM(sr.revenue) OVER (
            ORDER BY sr.revenue DESC, sr.seller_id
        ) * 100.0
            / SUM(sr.revenue) OVER () AS cum_share

    FROM seller_rev sr
)

SELECT
    s.seller_id,

    s.seller_city,

    s.seller_state,

    s.seller_region,

    sq.orders,

    ROUND(rk.revenue::numeric, 2) AS product_revenue,

    ROUND(rk.freight::numeric, 2) AS freight,

    rk.items,

    ROUND(sq.avg_review::numeric, 2) AS avg_review,

    ROUND(
        (
            sq.late_orders * 100.0
            / NULLIF(sq.orders_with_delivery, 0)
        )::numeric,
        1
    ) AS late_pct,

    rk.revenue_rank,

    ROUND(rk.cum_share::numeric, 2) AS cum_share_pct,

    (
        rk.revenue_rank <= FLOOR(rk.n_sellers * 0.2)
    ) AS is_top20pct_seller

FROM ranked rk

JOIN seller_quality sq
    ON sq.seller_id = rk.seller_id

JOIN sellers s
    ON s.seller_id = rk.seller_id;


-- =====================================================================
-- 5. VW_CUSTOMER_RFM
-- One row per customer_unique_id with a delivered order
-- Scoring rules are explained in 04_rfm.sql.
-- =====================================================================

CREATE VIEW vw_customer_rfm AS

WITH ref AS (

    SELECT
        MAX(o.order_purchase_timestamp)::date + 1 AS ref_date

    FROM orders o

    JOIN order_summary s
        ON s.order_id = o.order_id

    WHERE o.order_status = 'delivered'
),

cust AS (

    SELECT
        c.customer_unique_id,

        MIN(o.order_purchase_timestamp)::date AS first_order_date,

        MAX(o.order_purchase_timestamp)::date AS last_order_date,

        COUNT(*) AS frequency,

        SUM(s.order_value) AS monetary

    FROM orders o

    JOIN customers c
        ON c.customer_id = o.customer_id

    JOIN order_summary s
        ON s.order_id = o.order_id

    WHERE o.order_status = 'delivered'

    GROUP BY c.customer_unique_id
),

state AS (

    SELECT DISTINCT ON (customer_unique_id)
        customer_unique_id,
        customer_state
    FROM customers

    ORDER BY customer_unique_id, customer_id
),

scored AS (

    SELECT
        cu.*,

        (ref.ref_date - cu.last_order_date) AS recency_days,

        NTILE(5) OVER (
            ORDER BY
                (ref.ref_date - cu.last_order_date) DESC,
                cu.customer_unique_id
        ) AS r_score,

        CASE
            WHEN cu.frequency = 1 THEN 1
            WHEN cu.frequency = 2 THEN 3
            ELSE 5
        END AS f_score,

        NTILE(5) OVER (
            ORDER BY cu.monetary, cu.customer_unique_id
        ) AS m_score

    FROM cust cu

    CROSS JOIN ref
)

SELECT
    sc.customer_unique_id,

    st.customer_state,

    TO_CHAR(
        sc.first_order_date,
        'YYYY-MM'
    ) AS first_order_month,

    sc.last_order_date,

    sc.recency_days,

    sc.frequency,

    ROUND(sc.monetary::numeric, 2) AS monetary,

    sc.r_score,

    sc.f_score,

    sc.m_score,

    (sc.frequency >= 2) AS is_repeat_customer,

    CASE
        WHEN sc.f_score >= 3 AND sc.r_score >= 4
            THEN 'Champions'

        WHEN sc.f_score >= 3
            THEN 'Loyal repeaters'

        WHEN sc.r_score >= 4 AND sc.m_score >= 4
            THEN 'New high-value'

        WHEN sc.r_score >= 4
            THEN 'New customers'

        WHEN sc.m_score >= 4
            THEN 'At-risk high-value'

        WHEN sc.r_score >= 3
            THEN 'Cooling'

        ELSE 'Lost / hibernating'
    END AS segment

FROM scored sc

JOIN state st
    ON st.customer_unique_id = sc.customer_unique_id;


-- =====================================================================
-- 6. VW_COHORT_RETENTION
-- One row per (first-order month, months since)
-- retention_pct = share of cohort ordering in exactly that month.
-- Complete cohorts only.
-- =====================================================================

CREATE VIEW vw_cohort_retention AS

WITH cust_months AS (

    SELECT DISTINCT
        c.customer_unique_id,

        DATE_TRUNC(
            'month',
            o.order_purchase_timestamp
        )::date AS order_month

    FROM orders o

    JOIN customers c
        ON c.customer_id = o.customer_id

    JOIN order_summary s
        ON s.order_id = o.order_id

    WHERE o.order_status = 'delivered'
),

cohort AS (

    SELECT
        customer_unique_id,

        MIN(order_month) AS cohort_month

    FROM cust_months

    GROUP BY customer_unique_id
),

activity AS (

    SELECT
        cm.customer_unique_id,

        ch.cohort_month,

        (
            (
                EXTRACT(YEAR FROM cm.order_month)
                - EXTRACT(YEAR FROM ch.cohort_month)
            ) * 12

            +

            EXTRACT(MONTH FROM cm.order_month)
            - EXTRACT(MONTH FROM ch.cohort_month)
        )::int AS month_index

    FROM cust_months cm

    JOIN cohort ch
        ON ch.customer_unique_id = cm.customer_unique_id
),

sizes AS (

    SELECT
        cohort_month,

        COUNT(*) AS cohort_size

    FROM activity

    WHERE month_index = 0

    GROUP BY cohort_month
)

SELECT
    TO_CHAR(a.cohort_month, 'YYYY-MM') AS cohort,

    a.cohort_month,

    a.month_index,

    sz.cohort_size,

    COUNT(*) AS active_customers,

    ROUND(
        (
            COUNT(*) * 100.0
            / NULLIF(sz.cohort_size, 0)
        )::numeric,
        2
    ) AS retention_pct

FROM activity a

JOIN sizes sz
    ON sz.cohort_month = a.cohort_month

WHERE a.cohort_month BETWEEN
    DATE '2017-01-01' AND DATE '2018-08-01'

GROUP BY
    a.cohort_month,
    a.month_index,
    sz.cohort_size;


-- =====================================================================
-- 7. VW_DELIVERY_PERFORMANCE
-- One row per (month, customer state, delay bucket)
-- Counts and sums, so Power BI can calculate late %, average review,
-- etc. at any level.
-- Only delivered orders with valid delivery timing.
-- =====================================================================

CREATE VIEW vw_delivery_performance AS

SELECT
    o.year_month,

    o.is_partial_period,

    c.customer_state,


    o.delay_bucket,

    COUNT(*) AS orders,

    COUNT(*) FILTER (
        WHERE o.is_late
    ) AS late_orders,

    ROUND(
        AVG(o.delivery_days)::numeric,
        2
    ) AS avg_delivery_days,

    ROUND(
        AVG(o.estimated_days)::numeric,
        2
    ) AS avg_estimated_days,

    COUNT(r.review_score) AS reviewed_orders,

    SUM(r.review_score) AS review_score_sum,

    COUNT(*) FILTER (
        WHERE r.review_score <= 2
    ) AS low_review_orders

FROM orders o

JOIN customers c
    ON c.customer_id = o.customer_id

LEFT JOIN review_summary r
    ON r.order_id = o.order_id

WHERE o.order_status = 'delivered'
  AND o.is_late IS NOT NULL

GROUP BY
    o.year_month,
    o.is_partial_period,
    c.customer_state,
    o.delay_bucket;


-- =====================================================================
-- END OF 06_views.sql
-- =====================================================================
