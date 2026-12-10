-- Последние 3 заказа покупателей + накопленная сумма

WITH customer_orders AS (
    SELECT
        o.fk_consumer,
        o.order_id,
        o.created_at,
        o.total_amount
    FROM orders o
    WHERE o.status IN ('paid', 'shipped', 'delivered')
),
ranked AS (
    SELECT
        co.fk_consumer,
        co.order_id,
        co.created_at,
        co.total_amount,
        ROW_NUMBER() OVER (PARTITION BY co.fk_consumer ORDER BY co.created_at DESC) AS rn,
        RANK()       OVER (PARTITION BY co.fk_consumer ORDER BY co.total_amount DESC) AS amount_rank,
        LAG(co.total_amount) OVER (PARTITION BY co.fk_consumer ORDER BY co.created_at) AS prev_amount,
        SUM(co.total_amount) OVER (PARTITION BY co.fk_consumer) AS lifetime_value
    FROM customer_orders co
)
SELECT
    r.fk_consumer,
    r.order_id,
    r.created_at,
    r.total_amount,
    r.prev_amount,
    r.lifetime_value,
    r.amount_rank
FROM ranked r
WHERE r.rn <= 3
ORDER BY r.fk_consumer, r.rn;