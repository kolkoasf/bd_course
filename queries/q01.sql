-- Витрина каталога: товары с ценовым диапазоном, остатком, рейтингом

SELECT
    p.product_id,
    p.name                                        AS product_name,
    c.name                                        AS category,
    b.name                                        AS brand,
    COUNT(pv.variant_id)                          AS variants_total,
    MIN(pv.price)                                 AS min_price,
    MAX(pv.price)                                 AS max_price,
    SUM(pv.stock_quantity - pv.reserved_quantity) AS available_total,
    ROUND(AVG(r.score)::numeric, 2)               AS avg_rating
FROM products p
JOIN categories c ON c.category_id = p.fk_category
JOIN brands b ON b.brand_id = p.fk_brand
LEFT JOIN product_variants pv ON pv.fk_product = p.product_id
LEFT JOIN reviews r ON r.fk_product = p.product_id
GROUP BY p.product_id, p.name, c.name, b.name
HAVING SUM(pv.stock_quantity - pv.reserved_quantity) > 0
ORDER BY available_total DESC, p.name
LIMIT 50;