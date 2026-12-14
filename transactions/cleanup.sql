\set ON_ERROR_STOP on

BEGIN;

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

COMMIT;
