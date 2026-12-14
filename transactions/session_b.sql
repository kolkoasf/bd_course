\set ON_ERROR_STOP on

BEGIN;

DO $$
DECLARE
    v_consumer_b INTEGER;
    v_service_id INTEGER;
    v_error      TEXT;
BEGIN
    SELECT consumer_id INTO STRICT v_consumer_b
    FROM consumers WHERE email = 'tx-demo-b@example.com';
    SELECT MIN(service_id) INTO STRICT v_service_id FROM delivery_services;

    v_error := NULL;
    BEGIN
        PERFORM create_order_from_cart(
            v_consumer_b, v_service_id, 'Concurrent demo address B',
            '+79000000002', 'tx-demo-b@example.com', 'card'
        );
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
        IF v_error NOT LIKE 'create_order_from_cart: insufficient stock for variant %' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'Expected concurrency conflict: %', v_error;
    END;

    IF v_error IS NULL THEN
        RAISE EXCEPTION 'Concurrent checkout unexpectedly succeeded';
    END IF;
END;
$$;

SELECT
    (SELECT COUNT(*)
     FROM orders o
     JOIN consumers c ON c.consumer_id = o.fk_consumer
     WHERE c.email = 'tx-demo-a@example.com') AS orders_for_consumer_a,
    (SELECT COUNT(*)
     FROM orders o
     JOIN consumers c ON c.consumer_id = o.fk_consumer
     WHERE c.email = 'tx-demo-b@example.com') AS orders_for_consumer_b,
    (SELECT stock_quantity FROM product_variants WHERE sku = 'TX-DEMO-VARIANT') AS stock,
    (SELECT reserved_quantity FROM product_variants WHERE sku = 'TX-DEMO-VARIANT') AS reserved;

DO $$
BEGIN
    IF (SELECT COUNT(*)
        FROM orders o
        JOIN consumers c ON c.consumer_id = o.fk_consumer
        WHERE c.email = 'tx-demo-a@example.com') <> 1 THEN
        RAISE EXCEPTION 'Expected exactly one committed order for consumer A';
    END IF;
    IF EXISTS (
        SELECT 1
        FROM orders o
        JOIN consumers c ON c.consumer_id = o.fk_consumer
        WHERE c.email = 'tx-demo-b@example.com'
    ) THEN
        RAISE EXCEPTION 'Consumer B must not have an order after the stock conflict';
    END IF;
    IF (SELECT reserved_quantity FROM product_variants WHERE sku = 'TX-DEMO-VARIANT') <> 1 THEN
        RAISE EXCEPTION 'Expected exactly one unit to be reserved';
    END IF;
END;
$$;

COMMIT;
