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
