\set ON_ERROR_STOP on

BEGIN;

SELECT create_order_from_cart(
    (SELECT consumer_id FROM consumers WHERE email = 'tx-demo-a@example.com'),
    (SELECT MIN(service_id) FROM delivery_services),
    'Concurrent demo address A',
    '+79000000001',
    'tx-demo-a@example.com',
    'card'
);

\echo 'Session A holds its transaction and stock-row lock for 20 seconds.'
\echo 'Start transactions\session_b.sql in a second psql window now.'
SELECT pg_sleep(20);

COMMIT;
\echo 'Session A committed. Session B can now finish and recheck stock.'
