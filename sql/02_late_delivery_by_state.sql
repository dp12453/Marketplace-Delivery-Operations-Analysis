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
