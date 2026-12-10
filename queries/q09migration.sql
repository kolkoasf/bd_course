-- Эффективность промокодов

SELECT
    pc.code,
    pc.discount_percent,
    pc.max_uses,
    pc.current_uses,
    COUNT(u.usage_id)                    AS usages_count,
    COALESCE(SUM(u.discount_applied), 0) AS total_discount
FROM promo_codes pc
LEFT JOIN promo_code_usages u ON u.fk_promo_code = pc.promo_code_id
GROUP BY pc.promo_code_id, pc.code, pc.discount_percent, pc.max_uses, pc.current_uses
ORDER BY total_discount DESC, usages_count DESC;