-- Просроченные резервы pending-заказов: освободитель резервов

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