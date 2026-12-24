-- 1) Customers
CREATE TABLE customers (
    customer_id TEXT PRIMARY KEY,
    customer_unique_id TEXT,
    customer_zip_code_prefix BIGINT,
    customer_city TEXT,
    customer_state TEXT
);

-- 2) Customer summary
CREATE TABLE customer_summary (
    customer_unique_id TEXT PRIMARY KEY,
    total_orders BIGINT,
    first_order_date TIMESTAMP,
    last_order_date TIMESTAMP,
    is_repeat_customer BOOLEAN,
    first_order_month TEXT,
    customer_lifespan_days BIGINT,
    days_since_last_order BIGINT
);

-- 3) Geolocation
CREATE TABLE geolocation (
    geolocation_zip_code_prefix BIGINT,
    geolocation_lat DOUBLE PRECISION,
    geolocation_lng DOUBLE PRECISION,
    geolocation_city TEXT,
    geolocation_state TEXT,
    n_raw_records BIGINT
);

-- 4) Orders
CREATE TABLE orders (
    order_id TEXT PRIMARY KEY,
    customer_id TEXT,
    order_status TEXT,
    order_purchase_timestamp TIMESTAMP,
    order_approved_at TIMESTAMP,
    order_delivered_carrier_date TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP,
    carrier_date_anomaly BOOLEAN,
    status_date_conflict BOOLEAN,
    delivery_days DOUBLE PRECISION,
    estimated_days DOUBLE PRECISION,
    delay_days DOUBLE PRECISION,
    is_late BOOLEAN,
    delay_bucket TEXT,
    purchase_year INTEGER,
    purchase_month INTEGER,
    year_month TEXT,
    purchase_dow TEXT,
    purchase_hour INTEGER,
    is_partial_period BOOLEAN
);

-- 5) Order Items
CREATE TABLE order_items (
    order_id TEXT,
    order_item_id BIGINT,
    product_id TEXT,
    seller_id TEXT,
    shipping_limit_date TIMESTAMP,
    price DOUBLE PRECISION,
    freight_value DOUBLE PRECISION,
    item_total DOUBLE PRECISION,
    freight_ratio DOUBLE PRECISION,
    is_free_shipping BOOLEAN
);

-- 6) Order Payments
CREATE TABLE order_payments (
    order_id TEXT,
    payment_sequential BIGINT,
    payment_type TEXT,
    payment_installments BIGINT,
    payment_value DOUBLE PRECISION
);

-- 7) Order Reviews
CREATE TABLE order_reviews (
    review_id TEXT,
    order_id TEXT,
    review_score BIGINT,
    review_comment_title TEXT,
    review_comment_message TEXT,
    review_creation_date TIMESTAMP,
    review_answer_timestamp TIMESTAMP,
    review_before_purchase BOOLEAN,
    review_before_delivery BOOLEAN,
    shared_review_id BOOLEAN,
    is_latest_review BOOLEAN,
    has_title BOOLEAN,
    has_comment BOOLEAN,
    comment_length DOUBLE PRECISION,
    response_days DOUBLE PRECISION,
    score_band TEXT
);

-- 8) Order Summary
CREATE TABLE order_summary (
    order_id TEXT PRIMARY KEY,
    items_value DOUBLE PRECISION,
    total_freight DOUBLE PRECISION,
    item_count BIGINT,
    n_distinct_products BIGINT,
    n_sellers BIGINT,
    order_value DOUBLE PRECISION
);

-- 9) Payment Summary
CREATE TABLE payment_summary (
    order_id TEXT PRIMARY KEY,
    payment_total DOUBLE PRECISION,
    n_payments BIGINT,
    n_payment_types BIGINT,
    max_installments BIGINT,
    uses_voucher BOOLEAN,
    has_sequence_anomaly BOOLEAN,
    primary_payment_type TEXT,
    payment_diff DOUBLE PRECISION,
    has_amount_mismatch BOOLEAN
);

-- 10) Products
CREATE TABLE products (
    product_id TEXT PRIMARY KEY,
    product_category_name TEXT,
    product_weight_g DOUBLE PRECISION,
    product_length_cm DOUBLE PRECISION,
    product_height_cm DOUBLE PRECISION,
    product_width_cm DOUBLE PRECISION,
    product_volume_cm3 DOUBLE PRECISION,
    product_category_name_english TEXT
);

-- 11) Review Summary
CREATE TABLE review_summary (
    order_id TEXT PRIMARY KEY,
    review_id TEXT,
    review_score BIGINT,
    score_band TEXT,
    has_comment BOOLEAN,
    comment_length DOUBLE PRECISION,
    n_reviews BIGINT,
    review_scores_differ BOOLEAN,
    review_before_delivery BOOLEAN,
    review_answer_timestamp TIMESTAMP
);

-- 12) Sellers
CREATE TABLE sellers (
    seller_id TEXT PRIMARY KEY,
    seller_zip_code_prefix BIGINT,
    seller_city TEXT,
    seller_state TEXT,
    seller_region TEXT
);