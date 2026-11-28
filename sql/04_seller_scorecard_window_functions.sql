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
