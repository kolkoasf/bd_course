-- Триггеры
-- Применять после функций и процедур

BEGIN;

-- 1. orders.status_history - обновляет журнал при смене статуса заказа

CREATE FUNCTION trg_orders_status_history() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO status_history (fk_order, status, changed_at)
        VALUES (NEW.order_id, NEW.status, NEW.created_at);
        RETURN NEW;
    END IF;

    IF TG_OP = 'UPDATE' AND OLD.status <> NEW.status THEN
        INSERT INTO status_history (fk_order, status, changed_at)
        VALUES (NEW.order_id, NEW.status, CURRENT_TIMESTAMP);
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_orders_status_history ON orders;
CREATE TRIGGER trg_orders_status_history
    AFTER INSERT OR UPDATE OF status ON orders
    FOR EACH ROW EXECUTE FUNCTION trg_orders_status_history();

-- 2. orders - проверяет допустимость перехода статуса (UPDATE)

CREATE FUNCTION trg_orders_status_transition() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF TG_OP = 'UPDATE' AND OLD.status <> NEW.status THEN
        IF NOT (
            (OLD.status = 'pending' AND NEW.status IN ('paid', 'cancelled')) OR
            (OLD.status = 'paid'    AND NEW.status IN ('shipped', 'cancelled')) OR
            (OLD.status = 'shipped' AND NEW.status = 'delivered')
        ) THEN
            RAISE EXCEPTION 'invalid status transition for order %: % -> %',
                NEW.order_id, OLD.status, NEW.status;
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_orders_status_transition
    BEFORE UPDATE OF status ON orders
    FOR EACH ROW EXECUTE FUNCTION trg_orders_status_transition();

-- 3. orders - согласованность payment_status / paid_at.

CREATE FUNCTION trg_orders_payment_consistency() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.payment_status = 'completed' AND NEW.paid_at IS NULL THEN
        RAISE EXCEPTION 'order %: payment_status=completed requires paid_at', NEW.order_id;
    END IF;
    IF NEW.payment_status = 'refunded' AND NEW.paid_at IS NULL THEN
        RAISE EXCEPTION 'order %: payment_status=refunded requires paid_at', NEW.order_id;
    END IF;
    IF NEW.payment_status IN ('pending', 'failed') AND NEW.paid_at IS NOT NULL THEN
        RAISE EXCEPTION 'order %: payment_status=% forbids paid_at', NEW.order_id, NEW.payment_status;
    END IF;
    IF NEW.status IN ('paid', 'shipped', 'delivered') AND NEW.payment_status <> 'completed' THEN
        RAISE EXCEPTION 'order %: status=% requires payment_status=completed',
            NEW.order_id, NEW.status;
    END IF;
    IF NEW.payment_status = 'completed' AND NEW.status NOT IN ('paid', 'shipped', 'delivered') THEN
        RAISE EXCEPTION 'order %: payment_status=completed requires status IN (paid,shipped,delivered)',
            NEW.order_id;
    END IF;
    IF NEW.payment_status = 'refunded' AND NEW.status <> 'cancelled' THEN
        RAISE EXCEPTION 'order %: payment_status=refunded requires status=cancelled',
            NEW.order_id;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_orders_payment_consistency
    BEFORE INSERT OR UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION trg_orders_payment_consistency();

-- 4. orders - pending требует reservation_expires_at.

CREATE FUNCTION trg_orders_reservation_expires() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.status = 'pending' AND NEW.reservation_expires_at IS NULL THEN
        RAISE EXCEPTION 'order %: pending must have reservation_expires_at', NEW.order_id;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_orders_reservation_expires
    BEFORE INSERT OR UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION trg_orders_reservation_expires();


-- 5. orders.total_amount = SUM(order_items) - 
--    сработает на COMMIT, когда все позиции уже вставлены

CREATE FUNCTION trg_order_items_total_check() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_order_id INTEGER := COALESCE(NEW.fk_order, OLD.fk_order);
    v_calc     NUMERIC(10, 2);
    v_stored   NUMERIC(10, 2);
BEGIN
    SELECT total_amount INTO v_stored FROM orders WHERE order_id = v_order_id;
    IF v_stored IS NULL THEN
        RETURN NULL;
    END IF;

    SELECT COALESCE(SUM(quantity * price_at_purchase), 0) INTO v_calc
    FROM order_items WHERE fk_order = v_order_id;

    IF v_calc <> v_stored THEN
        RAISE EXCEPTION 'orders.total_amount mismatch for order_id=%: stored=%, calc=%',
            v_order_id, v_stored, v_calc;
    END IF;
    RETURN NULL;
END;
$$;

CREATE CONSTRAINT TRIGGER trg_order_items_total_check
    AFTER INSERT OR UPDATE OR DELETE ON order_items
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION trg_order_items_total_check();


-- 6. returns - сумма активных возвратов <= количества позиции.

CREATE FUNCTION trg_returns_quantity_check() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_ordered   INTEGER;
    v_returned  INTEGER;
BEGIN
    SELECT quantity INTO v_ordered
    FROM order_items
    WHERE fk_order = NEW.fk_order AND fk_variant = NEW.fk_variant;

    SELECT COALESCE(SUM(quantity), 0) INTO v_returned
    FROM returns
    WHERE fk_order = NEW.fk_order
      AND fk_variant = NEW.fk_variant
      AND status IN ('requested', 'approved', 'received', 'completed');

    IF v_returned > v_ordered THEN
        RAISE EXCEPTION 'returns for order %/variant %: % > ordered %',
            NEW.fk_order, NEW.fk_variant, v_returned, v_ordered;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_returns_quantity_check
    BEFORE INSERT OR UPDATE ON returns
    FOR EACH ROW EXECUTE FUNCTION trg_returns_quantity_check();


-- 7. carts.updated_at - при изменении cart_items.

CREATE FUNCTION trg_carts_updated_at() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    UPDATE carts SET updated_at = CURRENT_TIMESTAMP
    WHERE cart_id = COALESCE(NEW.fk_cart, OLD.fk_cart);
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_carts_updated_at
    AFTER INSERT OR UPDATE OR DELETE ON cart_items
    FOR EACH ROW EXECUTE FUNCTION trg_carts_updated_at();

-- 8. carts.converted_at - при создании заказа из корзины.

CREATE FUNCTION trg_carts_converted_at() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF NEW.fk_cart IS NOT NULL THEN
        UPDATE carts SET converted_at = NEW.created_at
        WHERE cart_id = NEW.fk_cart AND converted_at IS NULL;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_carts_converted_at
    AFTER INSERT ON orders
    FOR EACH ROW EXECUTE FUNCTION trg_carts_converted_at();

-- 9. Списание остатков при переходе в "shipped"

CREATE FUNCTION trg_orders_ship_destock() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
DECLARE
    v_item RECORD;
BEGIN
    IF OLD.status = 'paid' AND NEW.status = 'shipped' THEN
        FOR v_item IN
            SELECT fk_variant, quantity
            FROM order_items
            WHERE fk_order = NEW.order_id
        LOOP
            UPDATE product_variants
            SET stock_quantity    = stock_quantity    - v_item.quantity,
                reserved_quantity = reserved_quantity - v_item.quantity
            WHERE variant_id = v_item.fk_variant;
        END LOOP;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_orders_ship_destock
    AFTER UPDATE OF status ON orders
    FOR EACH ROW EXECUTE FUNCTION trg_orders_ship_destock();

-- 10. Возврат остатков при завершенном возврате заказа

CREATE FUNCTION trg_returns_complete_restock() RETURNS TRIGGER
LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.status <> 'completed' AND NEW.status = 'completed' THEN
        UPDATE product_variants
        SET stock_quantity = stock_quantity + NEW.quantity
        WHERE variant_id = NEW.fk_variant;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_returns_complete_restock
    AFTER UPDATE OF status ON returns
    FOR EACH ROW EXECUTE FUNCTION trg_returns_complete_restock();

COMMIT;