
-- ==================== 00_setup_and_quality.sql ====================

-- Run first. Requires imported Olist source tables; see docs/SQL_SETUP.md.
-- Create reusable order-grain views. Timestamp comparisons preserve time-of-day.
DROP VIEW IF EXISTS vw_reviews_by_order;
CREATE VIEW vw_reviews_by_order AS
SELECT order_id,
       AVG(CAST(review_score AS REAL)) AS avg_review_score,
       COUNT(*) AS review_count
FROM olist_order_reviews_dataset
GROUP BY order_id;

DROP VIEW IF EXISTS vw_order_delivery;
CREATE VIEW vw_order_delivery AS
SELECT o.order_id, o.customer_id, o.order_status,
       o.order_purchase_timestamp,
       o.order_delivered_customer_date,
       o.order_estimated_delivery_date,
       c.customer_state, c.customer_city,
       (julianday(o.order_delivered_customer_date) - julianday(o.order_purchase_timestamp)) AS delivery_days,
       (julianday(o.order_delivered_customer_date) - julianday(o.order_estimated_delivery_date)) AS delay_days,
       CASE WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date THEN 1 ELSE 0 END AS is_late,
       CASE WHEN o.order_delivered_customer_date > o.order_estimated_delivery_date THEN 'Late'
            WHEN o.order_delivered_customer_date = o.order_estimated_delivery_date THEN 'On Time'
            ELSE 'Early' END AS delivery_status,
       r.avg_review_score, r.review_count
FROM olist_orders_dataset o
LEFT JOIN olist_customers_dataset c ON o.customer_id = c.customer_id
LEFT JOIN vw_reviews_by_order r ON o.order_id = r.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
  AND o.order_purchase_timestamp IS NOT NULL
  AND o.order_estimated_delivery_date IS NOT NULL;

-- Basic source quality checks
SELECT 'orders' AS table_name, COUNT(*) AS row_count,
       COUNT(DISTINCT order_id) AS distinct_order_ids
FROM olist_orders_dataset;
SELECT order_status, COUNT(*) AS orders
FROM olist_orders_dataset GROUP BY order_status ORDER BY orders DESC;
SELECT COUNT(*) AS missing_actual_delivery_timestamp
FROM olist_orders_dataset WHERE order_status='delivered' AND order_delivered_customer_date IS NULL;


-- ==================== 01_delivery_kpis.sql ====================

-- Overall delivery KPIs (one row per order)
SELECT COUNT(*) AS eligible_delivered_orders,
       SUM(is_late) AS late_orders,
       ROUND(100.0 * SUM(is_late) / COUNT(*), 2) AS late_delivery_rate_pct,
       ROUND(AVG(delivery_days), 2) AS avg_delivery_days,
       ROUND(AVG(delivery_days) * 1.0, 2) AS avg_delivery_days_check,
       ROUND(AVG(CASE WHEN is_late=1 THEN avg_review_score END), 2) AS avg_review_late,
       ROUND(AVG(CASE WHEN is_late=0 THEN avg_review_score END), 2) AS avg_review_not_late
FROM vw_order_delivery;

-- Order-status distribution (includes non-delivered statuses)
SELECT order_status, COUNT(*) AS order_count
FROM olist_orders_dataset
GROUP BY order_status ORDER BY order_count DESC;


-- ==================== 02_late_delivery_by_state.sql ====================

-- Regional performance; minimum-volume filter reduces unstable rates.
SELECT customer_state,
       COUNT(*) AS delivered_orders,
       SUM(is_late) AS late_orders,
       ROUND(100.0 * SUM(is_late) / COUNT(*), 2) AS late_delivery_rate_pct,
       ROUND(AVG(delivery_days), 2) AS avg_delivery_days,
       ROUND(AVG(avg_review_score), 2) AS avg_review_score
FROM vw_order_delivery
WHERE customer_state IS NOT NULL
GROUP BY customer_state
HAVING COUNT(*) >= 100
ORDER BY late_delivery_rate_pct DESC;


-- ==================== 03_delivery_and_reviews.sql ====================

-- Reviews were aggregated to order grain in vw_reviews_by_order before joining.
SELECT delivery_status,
       COUNT(*) AS delivered_orders,
       ROUND(AVG(avg_review_score), 2) AS avg_review_score,
       ROUND(100.0 * AVG(CASE WHEN avg_review_score <= 2 THEN 1.0 ELSE 0.0 END), 2) AS low_review_rate_pct
FROM vw_order_delivery
WHERE avg_review_score IS NOT NULL
GROUP BY delivery_status
ORDER BY CASE delivery_status WHEN 'Early' THEN 1 WHEN 'On Time' THEN 2 ELSE 3 END;

-- Review-score distribution by delivery outcome
SELECT delivery_status, avg_review_score, COUNT(*) AS orders
FROM vw_order_delivery
WHERE avg_review_score IS NOT NULL
GROUP BY delivery_status, avg_review_score
ORDER BY delivery_status, avg_review_score;


-- ==================== 04_seller_scorecard_window_functions.sql ====================

-- Seller delivery is measured at seller-order grain, not item-line grain.
WITH seller_order AS (
    SELECT DISTINCT oi.seller_id, d.order_id, d.delivery_days, d.is_late, d.avg_review_score
    FROM olist_order_items_dataset oi
    INNER JOIN vw_order_delivery d ON oi.order_id = d.order_id
), seller_metrics AS (
    SELECT seller_id,
           COUNT(*) AS delivered_seller_orders,
           SUM(is_late) AS late_seller_orders,
           100.0 * SUM(is_late) / COUNT(*) AS late_rate_pct,
           AVG(delivery_days) AS avg_delivery_days,
           AVG(avg_review_score) AS avg_review_score
    FROM seller_order
    GROUP BY seller_id
    HAVING COUNT(*) >= 50
), ranked AS (
    SELECT *,
           DENSE_RANK() OVER (ORDER BY late_rate_pct DESC) AS late_rate_rank,
           DENSE_RANK() OVER (ORDER BY delivered_seller_orders DESC) AS volume_rank
    FROM seller_metrics
)
SELECT r.seller_id, s.seller_city, s.seller_state,
       r.delivered_seller_orders, r.late_seller_orders,
       ROUND(r.late_rate_pct, 2) AS late_rate_pct,
       ROUND(r.avg_delivery_days, 2) AS avg_delivery_days,
       ROUND(r.avg_review_score, 2) AS avg_review_score,
       r.late_rate_rank, r.volume_rank
FROM ranked r
LEFT JOIN olist_sellers_dataset s ON r.seller_id = s.seller_id
ORDER BY r.late_rate_rank, r.delivered_seller_orders DESC;


-- ==================== 05_category_freight_analysis.sql ====================

-- Item-grain metrics: freight and item sales are summed once per order-item.
WITH item_enriched AS (
    SELECT oi.order_id, oi.order_item_id, oi.price, oi.freight_value,
           p.product_category_name,
           COALESCE(t.product_category_name_english, p.product_category_name, 'unknown') AS category,
           d.delivery_days, d.is_late
    FROM olist_order_items_dataset oi
    LEFT JOIN olist_products_dataset p ON oi.product_id = p.product_id
    LEFT JOIN product_category_name_translation t ON p.product_category_name = t.product_category_name
    INNER JOIN vw_order_delivery d ON oi.order_id = d.order_id
)
SELECT category,
       COUNT(*) AS order_lines,
       COUNT(DISTINCT order_id) AS delivered_orders,
       ROUND(AVG(CAST(freight_value AS REAL)), 2) AS avg_freight_per_line,
       ROUND(SUM(CAST(freight_value AS REAL)), 2) AS freight_total,
       ROUND(100.0 * AVG(is_late), 2) AS late_line_rate_pct,
       ROUND(AVG(delivery_days), 2) AS avg_delivery_days
FROM item_enriched
GROUP BY category
HAVING COUNT(*) >= 100
ORDER BY freight_total DESC;


-- ==================== 06_monthly_trends_lag.sql ====================

-- Monthly trend with LAG() to compare late-delivery rate with prior month.
WITH monthly AS (
    SELECT substr(order_purchase_timestamp, 1, 7) AS purchase_month,
           COUNT(*) AS delivered_orders,
           100.0 * SUM(is_late) / COUNT(*) AS late_rate_pct,
           AVG(delivery_days) AS avg_delivery_days,
           AVG(avg_review_score) AS avg_review_score
    FROM vw_order_delivery
    GROUP BY substr(order_purchase_timestamp, 1, 7)
), trend AS (
    SELECT *,
           LAG(late_rate_pct) OVER (ORDER BY purchase_month) AS previous_month_late_rate_pct,
           late_rate_pct - LAG(late_rate_pct) OVER (ORDER BY purchase_month) AS mom_change_pp
    FROM monthly
)
SELECT purchase_month, delivered_orders,
       ROUND(late_rate_pct, 2) AS late_rate_pct,
       ROUND(previous_month_late_rate_pct, 2) AS previous_month_late_rate_pct,
       ROUND(mom_change_pp, 2) AS mom_change_percentage_points,
       ROUND(avg_delivery_days, 2) AS avg_delivery_days,
       ROUND(avg_review_score, 2) AS avg_review_score
FROM trend ORDER BY purchase_month;


-- ==================== 07_data_model_join_checks.sql ====================

-- Validate key cardinalities and one-to-many relationships.
SELECT COUNT(*) AS order_rows, COUNT(DISTINCT order_id) AS distinct_orders
FROM olist_orders_dataset;
SELECT COUNT(*) AS item_rows, COUNT(DISTINCT order_id) AS orders_with_items,
       COUNT(DISTINCT seller_id) AS distinct_sellers
FROM olist_order_items_dataset;
SELECT COUNT(*) AS review_rows, COUNT(DISTINCT order_id) AS orders_with_reviews
FROM olist_order_reviews_dataset;

-- Seller-order grain should be smaller than or equal to item-line grain.
SELECT COUNT(*) AS seller_order_pairs
FROM (SELECT DISTINCT seller_id, order_id FROM olist_order_items_dataset);

-- Orders with multiple review rows: aggregate before joining to orders.
SELECT COUNT(*) AS orders_with_multiple_reviews
FROM (SELECT order_id FROM olist_order_reviews_dataset GROUP BY order_id HAVING COUNT(*) > 1);
