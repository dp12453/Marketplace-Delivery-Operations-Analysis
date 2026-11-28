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
