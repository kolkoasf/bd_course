BEGIN;

-- Одна активная корзина на покупателя
-- Новая корзина создаётся только после конверсии текущей
CREATE UNIQUE INDEX carts_one_active_per_consumer
    ON carts (fk_consumer)
    WHERE converted_at IS NULL;

COMMIT;