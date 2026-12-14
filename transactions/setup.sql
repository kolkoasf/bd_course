\set ON_ERROR_STOP on

BEGIN;

DO $$
BEGIN
    IF to_regprocedure('create_order_from_cart(integer,integer,text,text,text,text)') IS NULL THEN
        RAISE EXCEPTION 'Apply functions_procedures/f1.sql before the transaction demo';
    END IF;
    IF to_regprocedure('cancel_order(integer)') IS NULL THEN
        RAISE EXCEPTION 'Apply functions_procedures/p1.sql before the transaction demo';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM categories)
       OR NOT EXISTS (SELECT 1 FROM brands)
       OR NOT EXISTS (SELECT 1 FROM delivery_services) THEN
        RAISE EXCEPTION 'Load reference data from data/data.sql before the transaction demo';
    END IF;
END;
$$;

DELETE FROM orders
WHERE fk_consumer IN (
    SELECT consumer_id
    FROM consumers
    WHERE email IN ('tx-demo-a@example.com', 'tx-demo-b@example.com')
);

DELETE FROM carts
WHERE fk_consumer IN (
    SELECT consumer_id
    FROM consumers
    WHERE email IN ('tx-demo-a@example.com', 'tx-demo-b@example.com')
);

DELETE FROM consumers
WHERE email IN ('tx-demo-a@example.com', 'tx-demo-b@example.com');

DELETE FROM products
WHERE name = '__TX_DEMO_CONCURRENCY_PRODUCT__';

INSERT INTO consumers (
    first_name, last_name, email, phone, password_hash, role
)
VALUES
    ('Demo A', 'Transaction', 'tx-demo-a@example.com', '+79000000001',
     'demo-only-not-a-real-password-hash', 'customer'),
    ('Demo B', 'Transaction', 'tx-demo-b@example.com', '+79000000002',
     'demo-only-not-a-real-password-hash', 'customer');

INSERT INTO products (name, fk_category, fk_brand, description)
SELECT '__TX_DEMO_CONCURRENCY_PRODUCT__',
       (SELECT MIN(category_id) FROM categories),
       (SELECT MIN(brand_id) FROM brands),
       'Temporary product used only for transaction and concurrency demonstrations';

INSERT INTO product_variants (
    fk_product, sku, size, color, price, stock_quantity, reserved_quantity, image_url
)
SELECT product_id, 'TX-DEMO-VARIANT', 'M', 'demo', 100.00, 1, 0, '/demo/transaction.jpg'
FROM products
WHERE name = '__TX_DEMO_CONCURRENCY_PRODUCT__';

INSERT INTO carts (fk_consumer)
SELECT consumer_id
FROM consumers
WHERE email IN ('tx-demo-a@example.com', 'tx-demo-b@example.com')
ORDER BY email;

INSERT INTO cart_items (fk_cart, fk_variant, quantity)
SELECT c.cart_id, pv.variant_id, 1
FROM carts c
JOIN consumers cu ON cu.consumer_id = c.fk_consumer
JOIN product_variants pv ON pv.sku = 'TX-DEMO-VARIANT'
WHERE cu.email IN ('tx-demo-a@example.com', 'tx-demo-b@example.com');

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM carts c
        JOIN consumers cu ON cu.consumer_id = c.fk_consumer
        WHERE cu.email IN ('tx-demo-a@example.com', 'tx-demo-b@example.com')
          AND c.converted_at IS NULL) <> 2 THEN
        RAISE EXCEPTION 'Transaction demo setup did not create exactly two active carts';
    END IF;
    IF (SELECT COUNT(*) FROM cart_items ci
        JOIN carts c ON c.cart_id = ci.fk_cart
        JOIN consumers cu ON cu.consumer_id = c.fk_consumer
        WHERE cu.email IN ('tx-demo-a@example.com', 'tx-demo-b@example.com')
          AND ci.fk_variant = (SELECT variant_id FROM product_variants WHERE sku = 'TX-DEMO-VARIANT')
          AND ci.quantity = 1) <> 2 THEN
        RAISE EXCEPTION 'Transaction demo setup did not create the expected cart items';
    END IF;
END;
$$;

COMMIT;
