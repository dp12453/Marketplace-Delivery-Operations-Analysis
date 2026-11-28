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
