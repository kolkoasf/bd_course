-- Помесячная выручка по категориям с динамикой к предыдущему месяцу и долей в месяце
-- Возвращает: строку на (месяц, категория) с revenue, month_total,
-- share_pct (доля категории в выручке месяца, %), prev_revenue
-- (выручка категории в предыдущем месяце), mom_pct (рост/падение к нему, %).

WITH monthly_category AS (
    SELECT
        date_trunc('month', o.created_at)::date AS month,
        c.name                                  AS category,
        SUM(oi.quantity * oi.price_at_purchase) AS revenue
    FROM orders o
    JOIN order_items oi ON oi.fk_order = o.order_id
    JOIN product_variants pv ON pv.variant_id = oi.fk_variant
    JOIN products p ON p.product_id = pv.fk_product
    JOIN categories c ON c.category_id = p.fk_category
    WHERE o.status IN ('paid', 'shipped', 'delivered')
    GROUP BY 1, 2
),
with_total AS (
    SELECT
        mc.month,
        mc.category,
        mc.revenue,
        SUM(mc.revenue) OVER (PARTITION BY mc.month) AS month_total,
        ROUND(
            100.0 * mc.revenue
                  / NULLIF(SUM(mc.revenue) OVER (PARTITION BY mc.month), 0),
            2
        ) AS share_pct,
        LAG(mc.revenue) OVER (PARTITION BY mc.category ORDER BY mc.month) AS prev_revenue
    FROM monthly_category mc
)
SELECT
    wt.month,
    wt.category,
    wt.revenue,
    wt.month_total,
    wt.share_pct,
    wt.prev_revenue,
    CASE
        WHEN wt.prev_revenue IS NULL OR wt.prev_revenue = 0 THEN NULL
        ELSE ROUND(100.0 * (wt.revenue - wt.prev_revenue) / wt.prev_revenue, 2)
    END AS mom_pct
FROM with_total wt
ORDER BY wt.month DESC, wt.revenue DESC;