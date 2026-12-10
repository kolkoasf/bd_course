-- Возвраты по причинам, отчёт качества

WITH base AS (
    SELECT
        COALESCE(r.reason, '—') AS reason,
        COUNT(*)                AS returns_count,
        SUM(r.quantity)         AS units_returned
    FROM returns r
    GROUP BY r.reason
),
completed AS (
    SELECT
        COALESCE(r.reason, '—') AS reason,
        COUNT(*)                AS cnt
    FROM returns r
    WHERE r.status = 'completed'
    GROUP BY r.reason
),
negative AS (
    SELECT
        COALESCE(r.reason, '—') AS reason,
        COUNT(*)                AS cnt
    FROM returns r
    WHERE r.status IN ('rejected', 'cancelled')
    GROUP BY r.reason
)
SELECT
    b.reason,
    b.returns_count,
    COALESCE(c.cnt, 0) AS completed,
    COALESCE(n.cnt, 0) AS closed_negative,
    b.units_returned
FROM base b
LEFT JOIN completed c ON c.reason = b.reason
LEFT JOIN negative n ON n.reason = b.reason
ORDER BY b.returns_count DESC;