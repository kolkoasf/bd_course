-- ABC-анализ товаров по выручке
-- Возвращает: строку на товар с revenue, rank,
-- revenue_share_pct (доля в общей выручке), cumulative_share_pct (накопленная доля)
-- и abc_class ("A" - до 80%, "B" - 80..95%, "C" - 95..100%)

WITH product_revenue AS (
    SELECT
        p.product_id,
        p.name                                  AS product_name,
        SUM(oi.quantity * oi.price_at_purchase) AS revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.fk_order
    JOIN product_variants pv ON pv.variant_id = oi.fk_variant
    JOIN products p ON p.product_id = pv.fk_product
    WHERE o.status IN ('paid', 'shipped', 'delivered')
    GROUP BY p.product_id, p.name
),
ranked AS (
    SELECT
        pr.product_id,
        pr.product_name,
        pr.revenue,
        SUM(pr.revenue) OVER () AS total_revenue,
        SUM(pr.revenue) OVER (
            ORDER BY pr.revenue DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_revenue,
        ROW_NUMBER() OVER (ORDER BY pr.revenue DESC) AS revenue_rank
    FROM product_revenue pr
)
SELECT
    r.product_id,
    r.product_name,
    r.revenue,
    r.revenue_rank,
    ROUND(100.0 * r.revenue / NULLIF(r.total_revenue, 0), 2)            AS revenue_share_pct,
    ROUND(100.0 * r.cumulative_revenue / NULLIF(r.total_revenue, 0), 2) AS cumulative_share_pct,
    CASE
        WHEN 100.0 * r.cumulative_revenue / NULLIF(r.total_revenue, 0) <= 80 THEN 'A'
        WHEN 100.0 * r.cumulative_revenue / NULLIF(r.total_revenue, 0) <= 95 THEN 'B'
        ELSE 'C'
    END                                                                 AS abc_class
FROM ranked r
ORDER BY r.revenue_rank;