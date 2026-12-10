-- Топ-10 товаров по продажам за 90 дней

SELECT
    p.product_id,
    p.name                                  AS product_name,
    SUM(oi.quantity)                        AS units_sold,
    SUM(oi.quantity * oi.price_at_purchase) AS revenue
FROM order_items oi
JOIN orders o ON o.order_id = oi.fk_order
JOIN product_variants pv ON pv.variant_id = oi.fk_variant
JOIN products p ON p.product_id = pv.fk_product
WHERE o.created_at >= NOW() - INTERVAL '90 days'
  AND o.status IN ('paid', 'shipped', 'delivered')
GROUP BY p.product_id, p.name
HAVING SUM(oi.quantity) >= 2
ORDER BY revenue DESC
LIMIT 10;