\set ON_ERROR_STOP on
\timing on

DROP INDEX IF EXISTS performance_orders_pending_expiry_idx;
DROP INDEX IF EXISTS performance_status_history_pending_order_idx;
DROP INDEX IF EXISTS performance_orders_consumer_created_idx;
DROP INDEX IF EXISTS performance_orders_valid_created_idx;

DO $$
DECLARE
    v_row_count BIGINT;
BEGIN
    SELECT SUM(row_count)
    INTO v_row_count
    FROM (
        SELECT COUNT(*) AS row_count FROM consumers
        UNION ALL SELECT COUNT(*) FROM products
        UNION ALL SELECT COUNT(*) FROM product_variants
        UNION ALL SELECT COUNT(*) FROM carts
        UNION ALL SELECT COUNT(*) FROM cart_items
        UNION ALL SELECT COUNT(*) FROM orders
        UNION ALL SELECT COUNT(*) FROM order_items
        UNION ALL SELECT COUNT(*) FROM status_history
        UNION ALL SELECT COUNT(*) FROM returns
        UNION ALL SELECT COUNT(*) FROM reviews
    ) AS operational_rows;

    IF v_row_count < 100000 THEN
        RAISE EXCEPTION
            'Performance benchmark needs at least 100000 operational rows; found %. Apply data/scale_data.sql first.',
            v_row_count;
    END IF;
END $$;

ANALYZE orders, order_items, status_history;

\echo 'BASELINE 1: overdue pending reservations'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    o.order_id,
    o.fk_consumer,
    o.total_amount,
    o.created_at,
    o.reservation_expires_at,
    NOW() - o.reservation_expires_at AS overdue
FROM orders o
WHERE o.status = 'pending'
  AND o.reservation_expires_at IS NOT NULL
  AND o.reservation_expires_at < NOW()
  AND EXISTS (
      SELECT 1
      FROM status_history sh
      WHERE sh.fk_order = o.order_id
        AND sh.status = 'pending'
  )
ORDER BY o.reservation_expires_at;

\echo 'BASELINE 2: one customer order history page'
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, created_at, status, total_amount
FROM orders
WHERE fk_consumer = 1
  AND status IN ('paid', 'shipped', 'delivered')
ORDER BY created_at DESC
LIMIT 20;

\echo 'BASELINE 3: top products by sales in the last 90 days'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    p.product_id,
    p.name AS product_name,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.quantity * oi.price_at_purchase) AS revenue
FROM order_items oi
JOIN orders o ON o.order_id = oi.fk_order
JOIN product_variants pv ON pv.variant_id = oi.fk_variant
JOIN products p ON p.product_id = pv.fk_product
WHERE o.created_at >= NOW() - INTERVAL '90 days'
  AND o.status IN ('paid', 'shipped', 'delivered')
GROUP BY p.product_id, p.name
HAVING SUM(oi.quantity) >= 2
ORDER BY revenue DESC
LIMIT 10;

CREATE INDEX performance_orders_pending_expiry_idx
    ON orders (reservation_expires_at)
    WHERE status = 'pending'
      AND reservation_expires_at IS NOT NULL;

CREATE INDEX performance_status_history_pending_order_idx
    ON status_history (fk_order)
    WHERE status = 'pending';

CREATE INDEX performance_orders_consumer_created_idx
    ON orders (fk_consumer, created_at DESC);

CREATE INDEX performance_orders_valid_created_idx
    ON orders (created_at)
    WHERE status IN ('paid', 'shipped', 'delivered');

ANALYZE orders, order_items, status_history;

\echo 'OPTIMIZED 1: overdue pending reservations'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    o.order_id,
    o.fk_consumer,
    o.total_amount,
    o.created_at,
    o.reservation_expires_at,
    NOW() - o.reservation_expires_at AS overdue
FROM orders o
WHERE o.status = 'pending'
  AND o.reservation_expires_at IS NOT NULL
  AND o.reservation_expires_at < NOW()
  AND EXISTS (
      SELECT 1
      FROM status_history sh
      WHERE sh.fk_order = o.order_id
        AND sh.status = 'pending'
  )
ORDER BY o.reservation_expires_at;

\echo 'OPTIMIZED 2: one customer order history page'
EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, created_at, status, total_amount
FROM orders
WHERE fk_consumer = 1
  AND status IN ('paid', 'shipped', 'delivered')
ORDER BY created_at DESC
LIMIT 20;

\echo 'OPTIMIZED 3: top products by sales in the last 90 days'
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    p.product_id,
    p.name AS product_name,
    SUM(oi.quantity) AS units_sold,
    SUM(oi.quantity * oi.price_at_purchase) AS revenue
FROM order_items oi
JOIN orders o ON o.order_id = oi.fk_order
JOIN product_variants pv ON pv.variant_id = oi.fk_variant
JOIN products p ON p.product_id = pv.fk_product
WHERE o.created_at >= NOW() - INTERVAL '90 days'
  AND o.status IN ('paid', 'shipped', 'delivered')
GROUP BY p.product_id, p.name
HAVING SUM(oi.quantity) >= 2
ORDER BY revenue DESC
LIMIT 10;
