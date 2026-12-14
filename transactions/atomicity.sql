\set ON_ERROR_STOP on

BEGIN;

DO $$
DECLARE
    v_consumer_a INTEGER;
    v_consumer_b INTEGER;
    v_service_id INTEGER;
    v_variant_id INTEGER;
    v_order_id   INTEGER;
    v_error      TEXT;
BEGIN
    SELECT consumer_id INTO STRICT v_consumer_a
    FROM consumers WHERE email = 'tx-demo-a@example.com';
    SELECT consumer_id INTO STRICT v_consumer_b
    FROM consumers WHERE email = 'tx-demo-b@example.com';
    SELECT MIN(service_id) INTO STRICT v_service_id FROM delivery_services;
    SELECT variant_id INTO STRICT v_variant_id
    FROM product_variants WHERE sku = 'TX-DEMO-VARIANT';

    v_order_id := create_order_from_cart(
        v_consumer_a, v_service_id, 'Demo address A', '+79000000001',
        'tx-demo-a@example.com', 'card'
    );
    RAISE NOTICE 'Successful checkout created order %', v_order_id;

    UPDATE cart_items ci
    SET quantity = 2
    FROM carts c
    WHERE ci.fk_cart = c.cart_id
      AND c.fk_consumer = v_consumer_b
      AND ci.fk_variant = v_variant_id;

    v_error := NULL;
    BEGIN
        PERFORM create_order_from_cart(
            v_consumer_b, v_service_id, 'Demo address B', '+79000000002',
            'tx-demo-b@example.com', 'card'
        );
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_error = MESSAGE_TEXT;
        IF v_error NOT LIKE 'create_order_from_cart: insufficient stock for variant %' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'Expected checkout failure: %', v_error;
    END;

    IF v_error IS NULL THEN
        RAISE EXCEPTION 'Second checkout unexpectedly succeeded';
    END IF;

    IF EXISTS (SELECT 1 FROM orders WHERE fk_consumer = v_consumer_b) THEN
        RAISE EXCEPTION 'Failed checkout left an order behind';
    END IF;
    IF NOT EXISTS (
        SELECT 1
        FROM carts
        WHERE fk_consumer = v_consumer_b
          AND converted_at IS NULL
    ) THEN
        RAISE EXCEPTION 'Failed checkout incorrectly converted the second cart';
    END IF;
    IF (SELECT reserved_quantity FROM product_variants WHERE variant_id = v_variant_id) <> 1 THEN
        RAISE EXCEPTION 'Failed checkout changed the existing stock reservation';
    END IF;

    CALL cancel_order(v_order_id);

    IF NOT EXISTS (
        SELECT 1 FROM orders
        WHERE order_id = v_order_id
          AND status = 'cancelled'
    ) THEN
        RAISE EXCEPTION 'Cancellation did not update the order status';
    END IF;
    IF (SELECT reserved_quantity FROM product_variants WHERE variant_id = v_variant_id) <> 0 THEN
        RAISE EXCEPTION 'Cancellation did not release the reserved stock';
    END IF;
    IF (SELECT COUNT(*) FROM status_history
        WHERE fk_order = v_order_id
          AND status IN ('pending', 'cancelled')) <> 2 THEN
        RAISE EXCEPTION 'Expected pending and cancelled entries in status history';
    END IF;

    RAISE NOTICE 'Cancellation released the reservation and appended status history';
END;
$$;

COMMIT;
