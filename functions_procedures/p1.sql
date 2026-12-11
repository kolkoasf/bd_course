-- cancel_order
-- Атомарно: отмена + освобождение резерва + status_history
-- Возврат средств, если payment_status="completed" -> "refunded"
BEGIN;

CREATE PROCEDURE cancel_order(p_order_id INTEGER)
LANGUAGE plpgsql AS $$
DECLARE
    v_order RECORD;
    v_item  RECORD;
BEGIN
    SELECT order_id, status, payment_status
    INTO v_order
    FROM orders
    WHERE order_id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'cancel_order: order % not found', p_order_id;
    END IF;

    IF v_order.status NOT IN ('pending', 'paid') THEN
        RAISE EXCEPTION 'cancel_order: cannot cancel order % in status %', p_order_id, v_order.status;
    END IF;

    FOR v_item IN
        SELECT fk_variant, quantity
        FROM order_items
        WHERE fk_order = p_order_id
    LOOP
        UPDATE product_variants
        SET reserved_quantity = reserved_quantity - v_item.quantity
        WHERE variant_id = v_item.fk_variant;
    END LOOP;

    IF v_order.payment_status = 'completed' THEN
        UPDATE orders
        SET status = 'cancelled', payment_status = 'refunded'
        WHERE order_id = p_order_id;
    ELSE
        UPDATE orders
        SET status = 'cancelled'
        WHERE order_id = p_order_id;
    END IF;
END;
$$;

COMMIT;