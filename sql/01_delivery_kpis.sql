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
