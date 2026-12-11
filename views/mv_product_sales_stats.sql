BEGIN;

CREATE MATERIALIZED VIEW mv_product_sales_stats AS
WITH valid_orders AS (
    SELECT order_id
    FROM orders
    WHERE status IN ('paid', 'shipped', 'delivered')
),
sales AS (
    SELECT
        pv.fk_product,
        SUM(oi.quantity)                        AS units_sold,
        SUM(oi.quantity * oi.price_at_purchase) AS revenue,
        COUNT(DISTINCT oi.fk_order)             AS orders_count
    FROM order_items oi
    JOIN valid_orders vo ON vo.order_id = oi.fk_order
    JOIN product_variants pv ON pv.variant_id = oi.fk_variant
    GROUP BY pv.fk_product
),
rating AS (
    SELECT
        r.fk_product,
        AVG(r.score)::numeric(4, 2) AS avg_rating,
        COUNT(*)                    AS reviews_count
    FROM reviews r
    GROUP BY r.fk_product
)
SELECT
    p.product_id,
    p.name                       AS product_name,
    COALESCE(s.units_sold, 0)    AS units_sold,
    COALESCE(s.revenue, 0)       AS revenue,
    COALESCE(s.orders_count, 0)  AS orders_count,
    COALESCE(r.avg_rating, 0)    AS avg_rating,
    COALESCE(r.reviews_count, 0) AS reviews_count
FROM products p
LEFT JOIN sales s ON s.fk_product = p.product_id
LEFT JOIN rating r ON r.fk_product = p.product_id;

CREATE UNIQUE INDEX mv_product_sales_stats_product_id_key
    ON mv_product_sales_stats (product_id);

CREATE INDEX mv_product_sales_stats_revenue_idx
    ON mv_product_sales_stats (revenue DESC);

CREATE FUNCTION refresh_product_sales_stats()
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_product_sales_stats;
END $$;

COMMIT;