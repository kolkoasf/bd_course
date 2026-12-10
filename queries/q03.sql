-- Покупатели без заказов

SELECT
    c.consumer_id,
    c.first_name,
    c.last_name,
    c.middle_name,
    c.email,
    c.created_at
FROM consumers c
WHERE c.role = 'customer'
  AND NOT EXISTS (
      SELECT 1
      FROM orders o
      WHERE o.fk_consumer = c.consumer_id
  )
ORDER BY c.created_at;