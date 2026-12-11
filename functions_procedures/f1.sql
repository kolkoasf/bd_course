-- create_order_from_cart
-- Атомарно: active cart -> orders + order_items + резерв остатков
-- + status_history + carts.converted_at (триггерами)
-- Возвращает order_id

BEGIN;

CREATE FUNCTION create_order_from_cart(
    p_consumer_id          INTEGER,
    p_delivery_service_id  INTEGER,
    p_shipping_address     TEXT,
    p_customer_phone       TEXT,
    p_customer_email       TEXT,
    p_payment_method       TEXT DEFAULT 'card'
)
RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    v_cart_id       INTEGER;
    v_order_id      INTEGER;
    v_item          RECORD;
    v_total         NUMERIC(10, 2) := 0;
    v_updated_rows  INTEGER;
BEGIN
    SELECT cart_id INTO v_cart_id
    FROM carts
    WHERE fk_consumer = p_consumer_id
      AND converted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'create_order_from_cart: no active cart for consumer %', p_consumer_id;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM cart_items WHERE fk_cart = v_cart_id) THEN
        RAISE EXCEPTION 'create_order_from_cart: cart % is empty', v_cart_id;
    END IF;

    INSERT INTO orders (
        fk_consumer, fk_cart,
        customer_phone, customer_email,
        fk_delivery_service, shipping_address,
        status, payment_method, payment_status,
        reservation_expires_at, total_amount
    ) VALUES (
        p_consumer_id, v_cart_id,
        p_customer_phone, p_customer_email,
        p_delivery_service_id, p_shipping_address,
        'pending', p_payment_method, 'pending',
        NOW() + INTERVAL '30 minutes', 0
    )
    RETURNING order_id INTO v_order_id;

    FOR v_item IN
        SELECT ci.fk_variant, ci.quantity, pv.price
        FROM cart_items ci
        JOIN product_variants pv ON pv.variant_id = ci.fk_variant
        WHERE ci.fk_cart = v_cart_id
        ORDER BY ci.fk_variant
    LOOP
        UPDATE product_variants
        SET reserved_quantity = reserved_quantity + v_item.quantity
        WHERE variant_id = v_item.fk_variant
          AND stock_quantity - reserved_quantity >= v_item.quantity;

        GET DIAGNOSTICS v_updated_rows = ROW_COUNT;
        IF v_updated_rows = 0 THEN
            RAISE EXCEPTION 'create_order_from_cart: insufficient stock for variant %', v_item.fk_variant;
        END IF;

        INSERT INTO order_items (fk_order, fk_variant, quantity, price_at_purchase)
        VALUES (v_order_id, v_item.fk_variant, v_item.quantity, v_item.price);

        v_total := v_total + v_item.quantity * v_item.price;
    END LOOP;

    UPDATE orders SET total_amount = v_total WHERE order_id = v_order_id;

    RETURN v_order_id;
END;
$$;

COMMIT;