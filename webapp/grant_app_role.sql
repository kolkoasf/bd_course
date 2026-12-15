DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'bd_app') THEN
        EXECUTE 'CREATE ROLE bd_app LOGIN';
    END IF;
END;
$$;

DO $$
BEGIN
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO bd_app', current_database());
END;
$$;
GRANT USAGE ON SCHEMA public TO bd_app;

GRANT SELECT ON categories, brands, delivery_services TO bd_app;

GRANT SELECT, INSERT, UPDATE, DELETE
    ON consumers, products, product_variants
    TO bd_app;

GRANT SELECT, INSERT, UPDATE
    ON carts, cart_items
    TO bd_app;

GRANT SELECT, INSERT, UPDATE
    ON orders
    TO bd_app;

GRANT SELECT, INSERT
    ON order_items, status_history
    TO bd_app;

GRANT SELECT, INSERT, UPDATE
    ON returns
    TO bd_app;

GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO bd_app;

DO $$
BEGIN
    IF to_regclass('public.audit_log') IS NOT NULL THEN
        EXECUTE 'GRANT INSERT ON audit_log TO bd_app';
    END IF;
END;
$$;

GRANT EXECUTE ON FUNCTION
    create_order_from_cart(INTEGER, INTEGER, TEXT, TEXT, TEXT, TEXT)
    TO bd_app;
GRANT EXECUTE ON PROCEDURE cancel_order(INTEGER) TO bd_app;
