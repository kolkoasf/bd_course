-- Расширение БД до 100k записей поверх data.sql
-- !!!Применять после data.sql!!!

BEGIN;

DO $$
DECLARE
    v_max_cart INT;
BEGIN
    SELECT COALESCE(MAX(cart_id), 0) INTO v_max_cart FROM carts;
    IF v_max_cart < 100 THEN
        RAISE EXCEPTION 'data.sql must be applied first. max(cart_id)=% looks too small', v_max_cart;
    END IF;
    IF v_max_cart >= 1000 THEN
        RAISE EXCEPTION 'Scale dataset already applied. max(cart_id)=%', v_max_cart;
    END IF;
    IF EXISTS (SELECT 1 FROM consumers WHERE email LIKE 'scale%@example.com') THEN
        RAISE EXCEPTION 'Scale dataset already applied. Truncate or recreate DB.';
    END IF;
END $$;

CREATE TEMP TABLE _scale_base AS
SELECT MAX(cart_id) AS max_cart_id FROM carts;

INSERT INTO consumers (first_name, last_name, middle_name, email, phone,
                       password_hash, role, saved_address, created_at)
SELECT
    CASE WHEN (g % 30) >= 20
         THEN (ARRAY['Мария','Анна','София','Полина','Алиса',
                     'Виктория','Дарья','Екатерина','Арина','Ольга'])[1 + (g % 10)]
         ELSE (ARRAY['Александр','Дмитрий','Максим','Сергей','Андрей','Алексей','Михаил','Иван','Денис','Евгений',
                     'Николай','Павел','Виктор','Артём','Илья','Кирилл','Матвей','Роман','Егор','Никита'])[1 + (g % 20)]
    END,
    CASE WHEN (g % 30) >= 20
         THEN (ARRAY['Иванова','Смирнова','Кузнецова','Попова','Васильева','Петрова','Соколова','Михайлова','Новикова','Фёдорова',
                     'Морозова','Волкова','Алексеева','Лебедева','Семёнова','Егорова','Павлова','Козлова','Степанова','Николаева'])[1 + (g % 20)]
         ELSE (ARRAY['Иванов','Смирнов','Кузнецов','Попов','Васильев','Петров','Соколов','Михайлов','Новиков','Фёдоров',
                     'Морозов','Волков','Алексеев','Лебедев','Семёнов','Егоров','Павлов','Козлов','Степанов','Николаев'])[1 + (g % 20)]
    END,
    CASE WHEN (g % 30) >= 20
         THEN (ARRAY['Ивановна','Петровна','Сергеевна','Андреевна','Михайловна','Алексеевна','Дмитриевна','Николаевна'])[1 + (g % 8)]
         ELSE (ARRAY['Иванович','Петрович','Сергеевич','Андреевич','Михайлович','Алексеевич','Дмитриевич','Николаевич'])[1 + (g % 8)]
    END,
    'scale' || g || '@example.com',
    '+79' || LPAD((500000000 + g)::text, 9, '0'),
    'pbkdf2$scalehash_' || g,
    'customer',
    (ARRAY['Москва','Санкт-Петербург','Казань','Екатеринбург','Новосибирск',
           'Нижний Новгород','Самара','Ростов-на-Дону','Краснодар','Воронеж'])[1 + (g % 10)]
      || ', ул. ' || (ARRAY['Ленина','Мира','Советская','Центральная','Садовая','Пушкина','Гагарина','Чехова'])[1 + (g % 8)]
      || ', д. ' || (1 + (g % 99)) || ', кв. ' || (1 + (g % 150)),
    '2026-09-15 09:00:00+03'::timestamptz + (g * 5 || ' minutes')::interval
FROM generate_series(1, 4000) AS g;

INSERT INTO carts (fk_consumer, created_at, updated_at, converted_at)
SELECT
    CASE WHEN 1 + (g % 4050) <= 50 THEN 1 + (g % 4050) ELSE 1 + (g % 4050) + 10 END,
    '2026-10-01 10:00:00+03'::timestamptz + (g * 13 || ' hours')::interval,
    '2026-10-01 10:00:00+03'::timestamptz + (g * 13 || ' hours')::interval + interval '30 minutes',
    '2026-10-01 10:00:00+03'::timestamptz + (g * 13 || ' hours')::interval + interval '2 hours'
FROM generate_series(1, 10000) AS g
WHERE (CASE WHEN 1 + (g % 4050) <= 50 THEN 1 + (g % 4050) ELSE 1 + (g % 4050) + 10 END) % 11 <> 0;

INSERT INTO carts (fk_consumer, created_at, updated_at, converted_at)
SELECT
    consumer_id,
    '2026-11-01 10:00:00+03'::timestamptz + (consumer_id * 5 || ' hours')::interval,
    '2026-11-01 10:00:00+03'::timestamptz + (consumer_id * 5 || ' hours')::interval + interval '30 minutes',
    NULL
FROM consumers
WHERE consumer_id BETWEEN 61 AND 4060
  AND consumer_id % 10 IN (7, 8, 9);

INSERT INTO cart_items (fk_cart, fk_variant, quantity, added_at)
SELECT
    c.cart_id,
    v.variant_id,
    1 + ((c.cart_id + k.n) % 3),
    c.created_at + (k.n * 5 || ' minutes')::interval
FROM carts c
CROSS JOIN (VALUES (1),(2),(3)) AS k(n)
JOIN product_variants v ON v.variant_id = 1 + ((c.cart_id * 7 + k.n * 23) % 200)
WHERE c.cart_id > (SELECT max_cart_id FROM _scale_base)
  AND k.n <= 2 + (c.cart_id % 2);

INSERT INTO orders (fk_consumer, fk_cart, customer_phone, customer_email,
                    fk_delivery_service, shipping_address, status,
                    payment_method, payment_status, paid_at, tracking_number,
                    reservation_expires_at, total_amount, created_at)
SELECT
    c.fk_consumer,
    c.cart_id,
    cu.phone,
    cu.email,
    1 + (c.cart_id % 5),
    COALESCE(cu.saved_address, 'Москва, ул. Ленина, д. 1'),
    st.status,
    (ARRAY['card','cash','online','bank_transfer'])[1 + (c.cart_id % 4)],
    CASE WHEN st.status IN ('delivered','shipped','paid') THEN 'completed'
         WHEN st.status = 'cancelled' AND c.cart_id % 2 = 0 THEN 'refunded'
         ELSE 'pending' END,
    CASE WHEN st.status IN ('delivered','shipped','paid')
         THEN c.converted_at + interval '30 minutes'
         WHEN st.status = 'cancelled' AND c.cart_id % 2 = 0
         THEN c.converted_at + interval '30 minutes'
         ELSE NULL END,
    CASE WHEN st.status IN ('delivered','shipped')
         THEN 'TRK-S' || LPAD(c.cart_id::text, 6, '0') ELSE NULL END,
    c.converted_at + interval '2 hours',
    0,
    c.converted_at
FROM carts c
JOIN consumers cu ON cu.consumer_id = c.fk_consumer
CROSS JOIN LATERAL (
    SELECT (ARRAY['delivered','delivered','delivered','shipped','paid','pending','cancelled'])[1 + (c.cart_id % 7)] AS status
) st
WHERE c.converted_at IS NOT NULL
  AND c.cart_id > (SELECT max_cart_id FROM _scale_base);

INSERT INTO order_items (fk_order, fk_variant, quantity, price_at_purchase)
SELECT
    o.order_id,
    ci.fk_variant,
    ci.quantity,
    CASE WHEN o.fk_cart % 5 = 0 THEN ROUND(pv.price * 0.9, 2) ELSE pv.price END
FROM orders o
JOIN carts c ON c.cart_id = o.fk_cart
JOIN cart_items ci ON ci.fk_cart = c.cart_id
JOIN product_variants pv ON pv.variant_id = ci.fk_variant
WHERE o.fk_cart > (SELECT max_cart_id FROM _scale_base);

UPDATE orders o
SET total_amount = sub.tot
FROM (
    SELECT fk_order, SUM(quantity * price_at_purchase) AS tot
    FROM order_items GROUP BY fk_order
) sub
WHERE sub.fk_order = o.order_id
  AND o.total_amount <> sub.tot;

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'pending', created_at
FROM orders
WHERE fk_cart > (SELECT max_cart_id FROM _scale_base);

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'paid', paid_at
FROM orders
WHERE fk_cart > (SELECT max_cart_id FROM _scale_base)
  AND paid_at IS NOT NULL;

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'shipped', paid_at + interval '1 day' + (order_id % 12 || ' hours')::interval
FROM orders
WHERE fk_cart > (SELECT max_cart_id FROM _scale_base)
  AND status IN ('shipped','delivered');

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'delivered', paid_at + interval '3 days' + (order_id % 24 || ' hours')::interval
FROM orders
WHERE fk_cart > (SELECT max_cart_id FROM _scale_base)
  AND status = 'delivered';

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'cancelled', created_at + interval '1 hour'
FROM orders
WHERE fk_cart > (SELECT max_cart_id FROM _scale_base)
  AND status = 'cancelled';

INSERT INTO returns (fk_order, fk_variant, quantity, reason, status, created_at, resolved_at)
SELECT
    oi.fk_order,
    oi.fk_variant,
    LEAST(oi.quantity, 1 + (oi.fk_order % 2)),
    (ARRAY['Не подошёл размер','Брак по шву','Передумал','Не соответствует описанию','Повреждена упаковка'])[1 + (oi.fk_order % 5)],
    (ARRAY['requested','approved','received','completed','rejected'])[1 + (oi.fk_order % 5)],
    o.paid_at + interval '5 days',
    CASE WHEN oi.fk_order % 5 IN (3,4) THEN o.paid_at + interval '8 days' ELSE NULL END
FROM order_items oi
JOIN orders o ON o.order_id = oi.fk_order
WHERE o.status = 'delivered'
  AND o.fk_cart > (SELECT max_cart_id FROM _scale_base)
  AND (oi.fk_order * 7 + oi.fk_variant) % 15 = 0
LIMIT 2000;

INSERT INTO reviews (fk_consumer, fk_product, comment, score, created_at)
SELECT DISTINCT ON (o.fk_consumer, pv.fk_product)
    o.fk_consumer,
    pv.fk_product,
    (ARRAY['Не подошло, маломерит','Качество так себе за эти деньги','Нормально, но ожидал большего',
           'Хорошая ткань, размер подошёл','Отлично! Швы аккуратные, ношу постоянно'])[sc.score],
    sc.score,
    o.created_at + interval '7 days'
FROM orders o
JOIN order_items oi ON oi.fk_order = o.order_id
JOIN product_variants pv ON pv.variant_id = oi.fk_variant
CROSS JOIN LATERAL (SELECT 1 + ((o.fk_consumer * 3 + pv.fk_product) % 5) AS score) sc
WHERE o.status = 'delivered'
  AND o.fk_cart > (SELECT max_cart_id FROM _scale_base)
  AND NOT EXISTS (SELECT 1 FROM reviews r WHERE r.fk_consumer = o.fk_consumer AND r.fk_product = pv.fk_product)
ORDER BY o.fk_consumer, pv.fk_product
LIMIT 3000;

UPDATE product_variants pv
SET reserved_quantity = COALESCE(sub.reserved, 0),
    stock_quantity    = GREATEST(pv.stock_quantity, COALESCE(sub.sold, 0) + COALESCE(sub.reserved, 0) + 5)
FROM (
    SELECT oi.fk_variant,
           SUM(oi.quantity) AS sold,
           SUM(oi.quantity) FILTER (WHERE o.status IN ('pending','paid','shipped')) AS reserved
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.fk_order
    GROUP BY oi.fk_variant
) sub
WHERE sub.fk_variant = pv.variant_id;

DROP TABLE _scale_base;

COMMIT;