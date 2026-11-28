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
