BEGIN;

CREATE VIEW v_order_items AS
SELECT
    oi.fk_order,
    oi.fk_variant,
    oi.quantity,
    oi.price_at_purchase,
    (oi.quantity * oi.price_at_purchase) AS line_total,
    pv.sku,
    pv.size,
    pv.color,
    pv.image_url,
    pv.fk_product,
    p.name                               AS product_name
FROM order_items oi
JOIN product_variants pv ON pv.variant_id = oi.fk_variant
JOIN products p ON p.product_id = pv.fk_product;

COMMIT;