BEGIN;

CREATE VIEW v_order_summary AS
WITH item_agg AS (
    SELECT
        fk_order,
        COUNT(*)      AS distinct_items,
        SUM(quantity) AS units_count
    FROM order_items
    GROUP BY fk_order
)
SELECT
    o.order_id,
    o.fk_consumer,
    o.status,
    o.payment_status,
    o.total_amount,
    o.created_at,
    COALESCE(ia.distinct_items, 0) AS distinct_items,
    COALESCE(ia.units_count, 0)    AS units_count
FROM orders o
LEFT JOIN item_agg ia ON ia.fk_order = o.order_id;

COMMIT;