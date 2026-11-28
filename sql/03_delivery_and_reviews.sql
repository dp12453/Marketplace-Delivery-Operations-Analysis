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
