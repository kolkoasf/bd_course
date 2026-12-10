-- Сколько корзин стали заказами
-- COUNT(converted_at) считает только не-NULL, поэтому отдельный счётчик
-- активных корзин = total − converted

WITH totals AS (
    SELECT
        COUNT(*)              AS carts_total,
        COUNT(c.converted_at) AS carts_converted
    FROM carts c
)
SELECT
    t.carts_converted,
    t.carts_total - t.carts_converted AS carts_active,
    t.carts_total,
    ROUND(100.0 * t.carts_converted / NULLIF(t.carts_total, 0), 2) AS conversion_pct
FROM totals t;