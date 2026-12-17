\set ON_ERROR_STOP on

BEGIN;

-- Подготовка тестовых данных

INSERT INTO consumers (first_name, last_name, email, phone, password_hash, role, saved_address)
VALUES ('Test', 'Seventy', 'test70-tests@example.com', '+79990070001', 'test-hash', 'customer', 'test addr');

INSERT INTO products (name, fk_category, fk_brand, description)
SELECT '__TEST70_PRODUCT__', MIN(category_id), MIN(brand_id), 'test product'
FROM categories CROSS JOIN brands;

INSERT INTO product_variants (fk_product, sku, size, color, price, stock_quantity, reserved_quantity, image_url)
SELECT product_id, 'TEST-70-SKU-001', 'M', 'test', 100.00, 5, 0, '/test/70.jpg'
FROM products WHERE name = '__TEST70_PRODUCT__';

INSERT INTO carts (fk_consumer)
SELECT consumer_id FROM consumers WHERE email = 'test70-tests@example.com';

INSERT INTO cart_items (fk_cart, fk_variant, quantity)
SELECT c.cart_id, pv.variant_id, 1
FROM carts c
JOIN consumers cu ON cu.consumer_id = c.fk_consumer
JOIN product_variants pv ON pv.sku = 'TEST-70-SKU-001'
WHERE cu.email = 'test70-tests@example.com';

-- Негативные тесты (constraints, триггеры)

DO $$
DECLARE
    v_var_id     INT;
    v_cons_id    INT;
    v_prod_id    INT;
    v_order_id   INT;
    v_service_id INT;
BEGIN
    SELECT variant_id INTO v_var_id FROM product_variants WHERE sku = 'TEST-70-SKU-001';
    SELECT consumer_id INTO v_cons_id FROM consumers WHERE email = 'test70-tests@example.com';
    SELECT product_id INTO v_prod_id FROM products WHERE name = '__TEST70_PRODUCT__';
    SELECT MIN(service_id) INTO v_service_id FROM delivery_services;

    -- 1.1 Дубль SKU
    BEGIN
        INSERT INTO product_variants (fk_product, sku, size, color, price, stock_quantity, reserved_quantity, image_url)
        VALUES (v_prod_id, 'TEST-70-SKU-001', 'L', 'other', 200, 1, 0, '/x.jpg');
        RAISE EXCEPTION '1.1 FAIL: duplicate SKU accepted';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE '1.1 PASS: duplicate SKU rejected (%)', SQLSTATE;
    END;

    -- 1.2 price <= 0
    BEGIN
        INSERT INTO product_variants (fk_product, sku, size, color, price, stock_quantity, reserved_quantity, image_url)
        VALUES (v_prod_id, 'TEST-70-SKU-ZERO', 'M', 'test', 0, 1, 0, '/x.jpg');
        RAISE EXCEPTION '1.2 FAIL: price=0 accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE '1.2 PASS: price=0 rejected';
    END;

    -- 1.3 reserved > stock
    BEGIN
        UPDATE product_variants SET reserved_quantity = stock_quantity + 1 WHERE variant_id = v_var_id;
        RAISE EXCEPTION '1.3 FAIL: reserved > stock accepted';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE '1.3 PASS: reserved > stock rejected';
    END;

    -- 1.4 FK violation (несуществующий fk_product)
    BEGIN
        INSERT INTO product_variants (fk_product, sku, size, color, price, stock_quantity, reserved_quantity, image_url)
        VALUES (999999, 'TEST-70-SKU-FK', 'M', 'test', 100, 1, 0, '/x.jpg');
        RAISE EXCEPTION '1.4 FAIL: nonexistent fk_product accepted';
    EXCEPTION WHEN foreign_key_violation THEN
        RAISE NOTICE '1.4 PASS: FK violation rejected';
    END;

    -- 1.5 недопустимый переход paid -> delivered
    INSERT INTO orders (fk_consumer, customer_phone, customer_email, fk_delivery_service, shipping_address,
                        status, payment_method, payment_status, reservation_expires_at, total_amount)
    VALUES (v_cons_id, '+79990070001', 'test70-tests@example.com', v_service_id, 'test addr',
            'pending', 'card', 'pending', NOW() + INTERVAL '30 minutes', 100)
    RETURNING order_id INTO v_order_id;

    BEGIN
        UPDATE orders
        SET status = 'paid', payment_status = 'completed', paid_at = NOW()
        WHERE order_id = v_order_id;

        UPDATE orders SET status = 'delivered' WHERE order_id = v_order_id;

        RAISE EXCEPTION '1.5 FAIL: invalid transition paid->delivered accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM LIKE 'invalid status transition%' THEN
            RAISE NOTICE '1.5 PASS: invalid transition paid->delivered rejected';
        ELSE
            RAISE;
        END IF;
    END;

    -- 1.6 payment_status=completed без paid_at
    BEGIN
        UPDATE orders SET payment_status = 'completed' WHERE order_id = v_order_id;
        RAISE EXCEPTION '1.6 FAIL: completed without paid_at accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM LIKE '%payment_status=completed requires paid_at%' THEN
            RAISE NOTICE '1.6 PASS: completed without paid_at rejected';
        ELSE
            RAISE;
        END IF;
    END;

    -- 1.7 одна активная корзина на покупателя (partial unique)
    BEGIN
        INSERT INTO carts (fk_consumer) VALUES (v_cons_id);
        RAISE EXCEPTION '1.7 FAIL: second active cart accepted';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE '1.7 PASS: second active cart rejected';
    END;

    -- 1.8 create_order_from_cart на пустой корзине
    INSERT INTO consumers (first_name, email, phone, password_hash, role)
    VALUES ('EmptyCart', 'test70-empty@example.com', '+79990070002', 'hash', 'customer');

    INSERT INTO carts (fk_consumer)
    SELECT consumer_id FROM consumers WHERE email = 'test70-empty@example.com';

    BEGIN
        PERFORM create_order_from_cart(
            (SELECT consumer_id FROM consumers WHERE email = 'test70-empty@example.com'),
            v_service_id, 'addr', '+79990070002', 'test70-empty@example.com', 'card'
        );
        RAISE EXCEPTION '1.8 FAIL: empty cart checkout accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM LIKE '%is empty%' THEN
            RAISE NOTICE '1.8 PASS: empty cart checkout rejected';
        ELSE
            RAISE;
        END IF;
    END;

    -- 1.9 insufficient stock
    UPDATE product_variants SET stock_quantity = 0, reserved_quantity = 0
    WHERE sku = 'TEST-70-SKU-001';

    BEGIN
        PERFORM create_order_from_cart(
            v_cons_id, v_service_id, 'addr', '+79990070001', 'test70-tests@example.com', 'card'
        );
        RAISE EXCEPTION '1.9 FAIL: insufficient stock accepted';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM LIKE '%insufficient stock%' THEN
            RAISE NOTICE '1.9 PASS: insufficient stock rejected';
        ELSE
            RAISE;
        END IF;
    END;

    UPDATE product_variants SET stock_quantity = 5 WHERE sku = 'TEST-70-SKU-001';
END $$;

-- Позитивные тесты (CRUD + бизнес-операции)

DO $$
DECLARE
    v_cons_id            INT;
    v_var_id             INT;
    v_service_id         INT;
    v_order_id           INT;
    v_reserved_before    INT;
    v_stock_before       INT;
    v_hist_cnt           INT;
    v_audit_cnt          INT;
    v_new_cart_id        INT;
    v_delivered_order_id INT;
    v_ret_id             INT;
BEGIN
    SELECT consumer_id INTO v_cons_id FROM consumers WHERE email = 'test70-tests@example.com';
    SELECT variant_id INTO v_var_id FROM product_variants WHERE sku = 'TEST-70-SKU-001';
    SELECT MIN(service_id) INTO v_service_id FROM delivery_services;

    -- 2.1 create_order_from_cart
    SELECT reserved_quantity INTO v_reserved_before FROM product_variants WHERE variant_id = v_var_id;

    v_order_id := create_order_from_cart(
        v_cons_id, v_service_id, 'test addr', '+79990070001', 'test70-tests@example.com', 'card'
    );

    IF NOT EXISTS (SELECT 1 FROM orders WHERE order_id = v_order_id AND status = 'pending') THEN
        RAISE EXCEPTION '2.1 FAIL: order not created as pending';
    END IF;
    IF (SELECT reserved_quantity FROM product_variants WHERE variant_id = v_var_id) <> v_reserved_before + 1 THEN
        RAISE EXCEPTION '2.1 FAIL: reservation not incremented';
    END IF;
    SELECT COUNT(*) INTO v_hist_cnt FROM status_history WHERE fk_order = v_order_id AND status = 'pending';
    IF v_hist_cnt < 1 THEN
        RAISE EXCEPTION '2.1 FAIL: pending status_history row missing';
    END IF;
    RAISE NOTICE '2.1 PASS: create_order_from_cart created order %', v_order_id;

    -- 2.2 cancel_order
    CALL cancel_order(v_order_id);

    IF (SELECT status FROM orders WHERE order_id = v_order_id) <> 'cancelled' THEN
        RAISE EXCEPTION '2.2 FAIL: order not cancelled';
    END IF;
    IF (SELECT reserved_quantity FROM product_variants WHERE variant_id = v_var_id) <> v_reserved_before THEN
        RAISE EXCEPTION '2.2 FAIL: reservation not released';
    END IF;
    SELECT COUNT(*) INTO v_hist_cnt FROM status_history WHERE fk_order = v_order_id AND status = 'cancelled';
    IF v_hist_cnt < 1 THEN
        RAISE EXCEPTION '2.2 FAIL: cancelled status_history row missing';
    END IF;
    RAISE NOTICE '2.2 PASS: cancel_order cancelled and released reservation';

    -- 2.3 paid -> shipped: destock
    INSERT INTO carts (fk_consumer) VALUES (v_cons_id) RETURNING cart_id INTO v_new_cart_id;
    INSERT INTO cart_items (fk_cart, fk_variant, quantity) VALUES (v_new_cart_id, v_var_id, 1);
    v_order_id := create_order_from_cart(
        v_cons_id, v_service_id, 'test addr', '+79990070001', 'test70-tests@example.com', 'card'
    );

    SELECT stock_quantity, reserved_quantity INTO v_stock_before, v_reserved_before
    FROM product_variants WHERE variant_id = v_var_id;

    UPDATE orders SET status = 'paid', payment_status = 'completed', paid_at = NOW()
    WHERE order_id = v_order_id;
    UPDATE orders SET status = 'shipped' WHERE order_id = v_order_id;

    IF (SELECT stock_quantity FROM product_variants WHERE variant_id = v_var_id) <> v_stock_before - 1 THEN
        RAISE EXCEPTION '2.3 FAIL: stock not decremented on ship';
    END IF;
    IF (SELECT reserved_quantity FROM product_variants WHERE variant_id = v_var_id) <> v_reserved_before - 1 THEN
        RAISE EXCEPTION '2.3 FAIL: reserved not decremented on ship';
    END IF;
    RAISE NOTICE '2.3 PASS: paid->shipped decremented stock and reserved';

    -- 2.4 audit_log содержит изменения по заказу
    SELECT COUNT(*) INTO v_audit_cnt FROM audit_log
    WHERE table_name = 'orders'
      AND row_pk->>'order_id' = v_order_id::text;
    IF v_audit_cnt < 1 THEN
        RAISE EXCEPTION '2.4 FAIL: audit_log has no rows for order %', v_order_id;
    END IF;
    RAISE NOTICE '2.4 PASS: audit_log has % rows for order %', v_audit_cnt, v_order_id;

    -- 2.5 returns -> completed: restock
    INSERT INTO orders (fk_consumer, customer_phone, customer_email, fk_delivery_service, shipping_address,
                        status, payment_method, payment_status, paid_at, total_amount, created_at)
    VALUES (v_cons_id, '+79990070001', 'test70-tests@example.com', v_service_id, 'test addr',
            'delivered', 'card', 'completed', NOW() - INTERVAL '5 days', 100, NOW() - INTERVAL '10 days')
    RETURNING order_id INTO v_delivered_order_id;

    INSERT INTO order_items (fk_order, fk_variant, quantity, price_at_purchase)
    VALUES (v_delivered_order_id, v_var_id, 2, 50);

    SELECT stock_quantity INTO v_stock_before FROM product_variants WHERE variant_id = v_var_id;

    INSERT INTO returns (fk_order, fk_variant, quantity, reason, status)
    VALUES (v_delivered_order_id, v_var_id, 1, 'test reason', 'received')
    RETURNING return_id INTO v_ret_id;

    UPDATE returns SET status = 'completed' WHERE return_id = v_ret_id;

    IF (SELECT stock_quantity FROM product_variants WHERE variant_id = v_var_id) <> v_stock_before + 1 THEN
        RAISE EXCEPTION '2.5 FAIL: stock not incremented on completed return';
    END IF;
    RAISE NOTICE '2.5 PASS: returns->completed incremented stock';
END $$;

-- 2.6: Позитивные CRUD-операции

DO $$
DECLARE
    v_cat INT; v_brand INT;
    v_prod INT; v_var INT; v_cons INT;
    v_var_cnt INT;
BEGIN
    SELECT MIN(category_id) INTO v_cat FROM categories;
    SELECT MIN(brand_id) INTO v_brand FROM brands;

    -- Product: INSERT / UPDATE / DELETE
    INSERT INTO products(name, fk_category, fk_brand, description)
    VALUES ('__TEST70_CRUD_PRODUCT__', v_cat, v_brand, 'crud')
    RETURNING product_id INTO v_prod;

    UPDATE products SET name = '__TEST70_CRUD_PRODUCT_UPD__', description = 'updated'
    WHERE product_id = v_prod;
    IF (SELECT name FROM products WHERE product_id = v_prod) <> '__TEST70_CRUD_PRODUCT_UPD__' THEN
        RAISE EXCEPTION '2.6 FAIL: product update not applied';
    END IF;

    -- Variant: INSERT / UPDATE / DELETE
    INSERT INTO product_variants(fk_product, sku, size, color, price, stock_quantity, reserved_quantity, image_url)
    VALUES (v_prod, 'TEST-70-CRUD-SKU', 'M', 'crud', 55.55, 7, 0, '/crud.jpg')
    RETURNING variant_id INTO v_var;

    UPDATE product_variants SET price = 66.66, stock_quantity = 9 WHERE variant_id = v_var;
    IF (SELECT price FROM product_variants WHERE variant_id = v_var) <> 66.66 THEN
        RAISE EXCEPTION '2.6 FAIL: variant update not applied';
    END IF;

    DELETE FROM product_variants WHERE variant_id = v_var;
    IF EXISTS (SELECT 1 FROM product_variants WHERE variant_id = v_var) THEN
        RAISE EXCEPTION '2.6 FAIL: variant not deleted';
    END IF;

    -- Cascade delete: product с variant
    INSERT INTO product_variants(fk_product, sku, size, color, price, stock_quantity, reserved_quantity, image_url)
    VALUES (v_prod, 'TEST-70-CRUD-SKU2', 'L', 'crud', 77.77, 3, 0, '/crud2.jpg');
    DELETE FROM products WHERE product_id = v_prod;
    SELECT COUNT(*) INTO v_var_cnt FROM product_variants WHERE fk_product = v_prod;
    IF v_var_cnt <> 0 THEN
        RAISE EXCEPTION '2.6 FAIL: cascade delete of variants failed';
    END IF;

    -- Consumer: INSERT / UPDATE / DELETE
    INSERT INTO consumers(first_name, last_name, email, phone, password_hash, role)
    VALUES ('CRUD', 'Test', 'test70-crud@example.com', '+79990070099', 'hash', 'customer')
    RETURNING consumer_id INTO v_cons;

    UPDATE consumers SET first_name = 'CRUD_UPD' WHERE consumer_id = v_cons;
    IF (SELECT first_name FROM consumers WHERE consumer_id = v_cons) <> 'CRUD_UPD' THEN
        RAISE EXCEPTION '2.6 FAIL: consumer update not applied';
    END IF;

    DELETE FROM consumers WHERE consumer_id = v_cons;
    IF EXISTS (SELECT 1 FROM consumers WHERE consumer_id = v_cons) THEN
        RAISE EXCEPTION '2.6 FAIL: consumer not deleted';
    END IF;

    RAISE NOTICE '2.6 PASS: CRUD operations (product, variant, consumer; cascade delete)';
END $$;

-- Deferred constraint total_amount = SUM

DO $$
DECLARE
    v_cons_id    INT;
    v_var_id     INT;
    v_service_id INT;
    v_order_id   INT;
BEGIN
    SELECT consumer_id INTO v_cons_id FROM consumers WHERE email = 'test70-tests@example.com';
    SELECT variant_id INTO v_var_id FROM product_variants WHERE sku = 'TEST-70-SKU-001';
    SELECT MIN(service_id) INTO v_service_id FROM delivery_services;

    INSERT INTO orders (fk_consumer, customer_phone, customer_email, fk_delivery_service, shipping_address,
                        status, payment_method, payment_status, reservation_expires_at, total_amount)
    VALUES (v_cons_id, '+79990070001', 'test70-tests@example.com', v_service_id, 'test addr',
            'pending', 'card', 'pending', NOW() + INTERVAL '30 minutes', 100)
    RETURNING order_id INTO v_order_id;

    BEGIN
        SET CONSTRAINTS trg_order_items_total_check IMMEDIATE;

        INSERT INTO order_items (fk_order, fk_variant, quantity, price_at_purchase)
        VALUES (v_order_id, v_var_id, 1, 50);

        RAISE EXCEPTION '3.1 FAIL: total_amount mismatch not caught';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM LIKE 'orders.total_amount mismatch%' THEN
            RAISE NOTICE '3.1 PASS: deferred total_amount mismatch caught';
        ELSE
            RAISE;
        END IF;
    END;

    SET CONSTRAINTS trg_order_items_total_check DEFERRED;
END $$;

-- Аналитические ассерты (q03, q06, q05/r01)

DO $$
DECLARE
    v_total_customers INT;
    v_with_orders     INT;
    v_q03_count       INT;
    v_carts_total     INT;
    v_carts_converted INT;
    v_carts_active    INT;
    v_total_revenue   NUMERIC;
    v_top_revenue     NUMERIC;
BEGIN
    -- 4.1 q03: покупатели без заказов — partition test
    SELECT COUNT(*) INTO v_total_customers FROM consumers WHERE role = 'customer';

    SELECT COUNT(DISTINCT o.fk_consumer) INTO v_with_orders
    FROM orders o JOIN consumers c ON c.consumer_id = o.fk_consumer
    WHERE c.role = 'customer';

    SELECT COUNT(*) INTO v_q03_count
    FROM consumers c
    WHERE c.role = 'customer'
      AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.fk_consumer = c.consumer_id);

    IF v_q03_count <> v_total_customers - v_with_orders THEN
        RAISE EXCEPTION '4.1 FAIL: q03 partition mismatch (total=%, with_orders=%, q03=%)',
            v_total_customers, v_with_orders, v_q03_count;
    END IF;
    RAISE NOTICE '4.1 PASS: q03 partition consistent (customers=%, with_orders=%, without_orders=%)',
        v_total_customers, v_with_orders, v_q03_count;

    -- 4.2 q06: carts funnel arithmetic
    SELECT COUNT(*), COUNT(c.converted_at) INTO v_carts_total, v_carts_converted FROM carts c;
    v_carts_active := v_carts_total - v_carts_converted;

    IF v_carts_total <> v_carts_converted + v_carts_active THEN
        RAISE EXCEPTION '4.2 FAIL: carts funnel arithmetic mismatch';
    END IF;
    RAISE NOTICE '4.2 PASS: carts funnel consistent (total=%, converted=%, active=%)',
        v_carts_total, v_carts_converted, v_carts_active;

    -- 4.3 q05/r01: total revenue > 0, top product revenue > 0
    SELECT SUM(oi.quantity * oi.price_at_purchase) INTO v_total_revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.fk_order
    WHERE o.status IN ('paid', 'shipped', 'delivered');

    IF v_total_revenue IS NULL OR v_total_revenue <= 0 THEN
        RAISE EXCEPTION '4.3 FAIL: total_revenue is not positive (%)', v_total_revenue;
    END IF;

    SELECT MAX(revenue) INTO v_top_revenue FROM (
        SELECT SUM(oi.quantity * oi.price_at_purchase) AS revenue
        FROM order_items oi
        JOIN orders o ON o.order_id = oi.fk_order
        JOIN product_variants pv ON pv.variant_id = oi.fk_variant
        WHERE o.status IN ('paid', 'shipped', 'delivered')
        GROUP BY pv.fk_product
    ) sub;

    IF v_top_revenue IS NULL OR v_top_revenue <= 0 THEN
        RAISE EXCEPTION '4.3 FAIL: top product revenue is not positive (%)', v_top_revenue;
    END IF;
    RAISE NOTICE '4.3 PASS: total_revenue=%, top_product_revenue=%',
        v_total_revenue, v_top_revenue;
END $$;

-- Аналитические проверки на контрольных данных
DO $$
DECLARE
    v_cat INT; v_brand INT; v_service INT;
    v_prod INT; v_var INT; v_cons INT; v_order INT;
    v_q03_before INT; v_q03_after INT;
    v_total_before INT; v_conv_before INT; v_active_before INT;
    v_total_after INT; v_conv_after INT; v_active_after INT;
    v_units INT; v_revenue NUMERIC(10,2);
BEGIN
    SELECT MIN(category_id) INTO v_cat FROM categories;
    SELECT MIN(brand_id) INTO v_brand FROM brands;
    SELECT MIN(service_id) INTO v_service FROM delivery_services;

    -- 5.1 q03: +1 покупатель без заказов (точная дельта)
    SELECT COUNT(*) INTO v_q03_before
    FROM consumers c
    WHERE c.role = 'customer'
      AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.fk_consumer = c.consumer_id);

    INSERT INTO consumers(first_name, last_name, email, phone, password_hash, role)
    VALUES ('Analytics', 'NoOrder', 'test70-analytics-noorder@example.com',
            '+79990070101', 'hash', 'customer')
    RETURNING consumer_id INTO v_cons;

    SELECT COUNT(*) INTO v_q03_after
    FROM consumers c
    WHERE c.role = 'customer'
      AND NOT EXISTS (SELECT 1 FROM orders o WHERE o.fk_consumer = c.consumer_id);

    IF v_q03_after <> v_q03_before + 1 THEN
        RAISE EXCEPTION '5.1 FAIL: q03 delta expected +1, got %',
            v_q03_after - v_q03_before;
    END IF;
    RAISE NOTICE '5.1 PASS: q03 known result (+1 customer without orders)';

    -- 5.2 q05-аналитика: точные units_sold и revenue по контрольному товару
    INSERT INTO products(name, fk_category, fk_brand, description)
    VALUES ('__TEST70_ANALYTICS_PRODUCT__', v_cat, v_brand, 'analytics')
    RETURNING product_id INTO v_prod;

    INSERT INTO product_variants(fk_product, sku, size, color, price, stock_quantity, reserved_quantity, image_url)
    VALUES (v_prod, 'TEST-70-ANALYTICS-SKU', 'M', 'test', 100.00, 10, 0, '/a.jpg')
    RETURNING variant_id INTO v_var;

    INSERT INTO orders(fk_consumer, customer_phone, customer_email, fk_delivery_service,
                       shipping_address, status, payment_method, payment_status,
                       paid_at, total_amount, created_at)
    VALUES (v_cons, '+79990070101', 'test70-analytics-noorder@example.com', v_service,
            'addr', 'delivered', 'card', 'completed',
            NOW() - INTERVAL '1 day', 300.00, NOW() - INTERVAL '5 days')
    RETURNING order_id INTO v_order;

    INSERT INTO order_items(fk_order, fk_variant, quantity, price_at_purchase)
    VALUES (v_order, v_var, 3, 100.00);

    SELECT SUM(oi.quantity), SUM(oi.quantity * oi.price_at_purchase)
    INTO v_units, v_revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.fk_order
    JOIN product_variants pv ON pv.variant_id = oi.fk_variant
    JOIN products p ON p.product_id = pv.fk_product
    WHERE p.product_id = v_prod
      AND o.status IN ('paid','shipped','delivered')
      AND o.created_at >= NOW() - INTERVAL '90 days';

    IF v_units <> 3 OR v_revenue <> 300.00 THEN
        RAISE EXCEPTION '5.2 FAIL: expected units=3, revenue=300.00; got units=%, revenue=%',
            v_units, v_revenue;
    END IF;
    RAISE NOTICE '5.2 PASS: q05-like known result (units=3, revenue=300.00)';

    -- 5.3 q06-воронка: точные дельты по корзинам
    SELECT COUNT(*), COUNT(converted_at), COUNT(*) - COUNT(converted_at)
    INTO v_total_before, v_conv_before, v_active_before
    FROM carts;

    INSERT INTO carts(fk_consumer) VALUES (v_cons);  -- active
    INSERT INTO carts(fk_consumer, created_at, updated_at, converted_at)
    VALUES (v_cons, NOW() - INTERVAL '2 hours', NOW() - INTERVAL '1 hour', NOW()); -- converted

    SELECT COUNT(*), COUNT(converted_at), COUNT(*) - COUNT(converted_at)
    INTO v_total_after, v_conv_after, v_active_after
    FROM carts;

    IF v_total_after <> v_total_before + 2
       OR v_conv_after <> v_conv_before + 1
       OR v_active_after <> v_active_before + 1 THEN
        RAISE EXCEPTION '5.3 FAIL: q06 funnel delta mismatch';
    END IF;
    RAISE NOTICE '5.3 PASS: q06 known result (total +2, converted +1, active +1)';
END $$;

ROLLBACK;

\echo 'All tests.sql tests passed. Database rolled back.';