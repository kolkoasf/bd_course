-- Карточка товара: варианты с доступным остатком

SELECT
    pv.variant_id,
    pv.sku,
    pv.size,
    pv.color,
    pv.price,
    pv.stock_quantity,
    pv.reserved_quantity,
    (pv.stock_quantity - pv.reserved_quantity) AS available
FROM product_variants pv
WHERE pv.fk_product = 1
ORDER BY pv.size, pv.color;