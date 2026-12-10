-- Миграция, промокоды
-- Новые объекты:
--    promo_codes (определения)
--    promo_code_usages (журнал применений)
--    orders.discount_amount (кэш для быстрых отчётов)

BEGIN;

CREATE TABLE promo_codes (
    promo_code_id      INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT promo_codes_pk PRIMARY KEY,
    code               VARCHAR(32) NOT NULL
        CONSTRAINT promo_codes_code_key UNIQUE,
    description        TEXT,
    discount_type      VARCHAR(10) NOT NULL
        CONSTRAINT promo_codes_discount_type_check
        CHECK (discount_type IN ('percent', 'fixed')),
    discount_value     NUMERIC(10, 2) NOT NULL
        CONSTRAINT promo_codes_discount_value_check CHECK (discount_value > 0),
    min_order_amount   NUMERIC(10, 2) NOT NULL DEFAULT 0
        CONSTRAINT promo_codes_min_order_amount_check CHECK (min_order_amount >= 0),
    valid_from         TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    valid_to           TIMESTAMPTZ,
    max_uses           INTEGER
        CONSTRAINT promo_codes_max_uses_check CHECK (max_uses IS NULL OR max_uses > 0),
    current_uses       INTEGER NOT NULL DEFAULT 0
        CONSTRAINT promo_codes_current_uses_check CHECK (current_uses >= 0),
    is_active          BOOLEAN NOT NULL DEFAULT TRUE,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT promo_codes_validity_check
        CHECK (valid_to IS NULL OR valid_to > valid_from),
    CONSTRAINT promo_codes_percent_range_check
        CHECK (discount_type <> 'percent' OR discount_value BETWEEN 0 AND 100),
    CONSTRAINT promo_codes_max_uses_consistency_check
        CHECK (max_uses IS NULL OR current_uses <= max_uses)
);


CREATE TABLE promo_code_usages (
    usage_id         INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT promo_code_usages_pk PRIMARY KEY,
    fk_promo_code    INTEGER NOT NULL,
    fk_order         INTEGER NOT NULL,
    fk_consumer      INTEGER NOT NULL,
    discount_applied NUMERIC(10, 2) NOT NULL
        CONSTRAINT promo_code_usages_discount_applied_check CHECK (discount_applied > 0),
    used_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT promo_code_usages_fk_promo_code_fkey
        FOREIGN KEY (fk_promo_code) REFERENCES promo_codes (promo_code_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT promo_code_usages_fk_order_fkey
        FOREIGN KEY (fk_order) REFERENCES orders (order_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT promo_code_usages_fk_consumer_fkey
        FOREIGN KEY (fk_consumer) REFERENCES consumers (consumer_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,

    CONSTRAINT promo_code_usages_order_key UNIQUE (fk_order),

    CONSTRAINT promo_code_usages_promo_consumer_key
        UNIQUE (fk_promo_code, fk_consumer)
);

ALTER TABLE orders
    ADD COLUMN discount_amount NUMERIC(10, 2) NOT NULL DEFAULT 0
        CONSTRAINT orders_discount_amount_check
        CHECK (discount_amount >= 0 AND discount_amount <= total_amount);


-- Промокоды

INSERT INTO promo_codes
    (code, description, discount_type, discount_value, min_order_amount,
     valid_from, valid_to, max_uses, is_active)
VALUES
    ('WELCOME10', 'Приветственная скидка 10%', 'percent', 10.00, 1000.00,
        NOW() - INTERVAL '180 days', NOW() + INTERVAL '180 days', NULL, TRUE),
    ('SUMMER300', 'Летняя фикс-скидка 300 руб.', 'fixed', 300.00, 1500.00,
        NOW() - INTERVAL '90 days', NOW() + INTERVAL '90 days', 500, TRUE),
    ('VIP20',     'VIP 20% на заказ от 5000', 'percent', 20.00, 5000.00,
        NOW() - INTERVAL '30 days', NOW() + INTERVAL '365 days', 100, TRUE),
    ('BLACKFRIDAY', 'Чёрная пятница: 15%', 'percent', 15.00, 2000.00,
        NOW() - INTERVAL '60 days', NOW() - INTERVAL '10 days', 1000, TRUE),
    ('FUTURE25',  'Будущая акция 25%', 'percent', 25.00, 3000.00,
        NOW() + INTERVAL '30 days', NOW() + INTERVAL '60 days', 500, TRUE),
    ('DISABLED50','Отключённый промокод', 'percent', 50.00, 1000.00,
        NOW() - INTERVAL '30 days', NOW() + INTERVAL '30 days', NULL, FALSE),
    ('NEWYEAR500','Новогодняя скидка 500', 'fixed', 500.00, 2000.00,
        NOW() - INTERVAL '365 days', NOW() - INTERVAL '340 days', 10000, TRUE),
    ('FIRSTFIX200','Первый заказ 200', 'fixed', 200.00, 500.00,
        NOW() - INTERVAL '90 days', NOW() + INTERVAL '90 days', NULL, TRUE),
    ('LOYAL5',    'Постоянным клиентам 5%', 'percent', 5.00, 0.00,
        NOW() - INTERVAL '180 days', NOW() + INTERVAL '180 days', NULL, TRUE),
    ('THANKS10K', 'Юбилейная 10%', 'percent', 10.00, 1000.00,
        NOW() - INTERVAL '60 days', NOW() + INTERVAL '30 days', 5000, TRUE);


-- Применение промокодов к существующим заказам (только к delivered и shipped)
DO $$
DECLARE
    v_promo_welcome   INT;
    v_promo_summer    INT;
    v_promo_blackfri  INT;
BEGIN
    SELECT promo_code_id INTO v_promo_welcome  FROM promo_codes WHERE code = 'WELCOME10';
    SELECT promo_code_id INTO v_promo_summer   FROM promo_codes WHERE code = 'SUMMER300';
    SELECT promo_code_id INTO v_promo_blackfri FROM promo_codes WHERE code = 'BLACKFRIDAY';

    WITH picked AS (
        SELECT o.order_id, o.fk_consumer, o.total_amount,
               ROUND(o.total_amount * 0.10, 2) AS discount
        FROM orders o
        WHERE o.status = 'delivered'
          AND o.total_amount >= 1000
          AND NOT EXISTS (SELECT 1 FROM promo_code_usages u WHERE u.fk_order = o.order_id)
        ORDER BY o.order_id
        LIMIT 20
    )
    INSERT INTO promo_code_usages (fk_promo_code, fk_order, fk_consumer,
                                   discount_applied, used_at)
    SELECT v_promo_welcome, p.order_id, p.fk_consumer, p.discount,
           NOW() - INTERVAL '15 days'
    FROM picked p;

    WITH picked AS (
        SELECT o.order_id, o.fk_consumer,
               LEAST(300.00, o.total_amount) AS discount
        FROM orders o
        WHERE o.status = 'delivered'
          AND o.total_amount >= 1500
          AND NOT EXISTS (SELECT 1 FROM promo_code_usages u WHERE u.fk_order = o.order_id)
        ORDER BY o.order_id
        LIMIT 10
    )
    INSERT INTO promo_code_usages (fk_promo_code, fk_order, fk_consumer,
                                   discount_applied, used_at)
    SELECT v_promo_summer, p.order_id, p.fk_consumer, p.discount,
           NOW() - INTERVAL '40 days'
    FROM picked p;

    WITH picked AS (
        SELECT o.order_id, o.fk_consumer, o.total_amount,
               ROUND(o.total_amount * 0.15, 2) AS discount
        FROM orders o
        WHERE o.status = 'shipped'
          AND o.total_amount >= 2000
          AND NOT EXISTS (SELECT 1 FROM promo_code_usages u WHERE u.fk_order = o.order_id)
        ORDER BY o.order_id
        LIMIT 8
    )
    INSERT INTO promo_code_usages (fk_promo_code, fk_order, fk_consumer,
                                   discount_applied, used_at)
    SELECT v_promo_blackfri, p.order_id, p.fk_consumer, p.discount,
           NOW() - INTERVAL '45 days'
    FROM picked p;

    UPDATE orders o
    SET discount_amount = u.discount_applied
    FROM promo_code_usages u
    WHERE u.fk_order = o.order_id;

    UPDATE promo_codes pc
    SET current_uses = (SELECT COUNT(*) FROM promo_code_usages u
                        WHERE u.fk_promo_code = pc.promo_code_id);
END $$;

COMMIT;