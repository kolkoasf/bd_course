BEGIN;

CREATE VIEW v_product_variants_available AS
SELECT
    pv.variant_id,
    pv.fk_product,
    pv.sku,
    pv.size,
    pv.color,
    pv.price,
    pv.image_url,
    pv.stock_quantity,
    pv.reserved_quantity,
    (pv.stock_quantity - pv.reserved_quantity) AS available_quantity
FROM product_variants pv;

COMMIT;