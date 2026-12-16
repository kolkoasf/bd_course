DROP INDEX IF EXISTS performance_orders_pending_expiry_idx;
DROP INDEX IF EXISTS performance_status_history_pending_order_idx;
DROP INDEX IF EXISTS performance_orders_consumer_created_idx;
DROP INDEX IF EXISTS performance_orders_valid_created_idx;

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