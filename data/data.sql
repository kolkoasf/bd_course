BEGIN;

TRUNCATE TABLE
    reviews, returns, status_history, order_items, orders,
    cart_items, carts, product_variants, products,
    consumers, delivery_services, brands, categories
RESTART IDENTITY CASCADE;


INSERT INTO categories (name) VALUES
('Мужская одежда'),('Женская одежда'),('Детская одежда'),
('Обувь мужская'),('Обувь женская'),('Аксессуары'),
('Верхняя одежда'),('Нижнее бельё'),('Спортивная одежда'),('Домашняя одежда');

INSERT INTO brands (name) VALUES
('Zara'),('H&M'),('Uniqlo'),('Nike'),('Adidas'),
('Levi''s'),('Calvin Klein'),('Tommy Hilfiger'),('Mango'),
('Bershka'),('Pull&Bear'),('Massimo Dutti'),('Befree'),
('Gloria Jeans'),('LIME');

INSERT INTO delivery_services (name) VALUES
('СДЭК'),('Почта России'),('Boxberry'),('DPD'),('Яндекс.Доставка');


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
    'user' || g || '@example.com',
    '+79' || LPAD((100000000 + g)::text, 9, '0'),
    'pbkdf2$hash_' || g,
    CASE WHEN g <= 58 THEN 'customer' WHEN g = 59 THEN 'manager' ELSE 'admin' END,
    (ARRAY['Москва','Санкт-Петербург','Казань','Екатеринбург','Новосибирск',
           'Нижний Новгород','Самара','Ростов-на-Дону','Краснодар','Воронеж'])[1 + (g % 10)]
      || ', ул. ' || (ARRAY['Ленина','Мира','Советская','Центральная','Садовая','Пушкина','Гагарина','Чехова'])[1 + (g % 8)]
      || ', д. ' || (1 + (g % 99)) || ', кв. ' || (1 + (g % 150)),
    '2026-06-01 09:00:00+03'::timestamptz + (g * 11 || ' hours')::interval
FROM generate_series(1, 60) AS g;


INSERT INTO products (name, fk_category, fk_brand, description) VALUES
('Футболка базовая хлопок',1,3,'Классическая футболка из 100% хлопка, плотность 180 г/м²'),
('Джинсы slim fit',1,6,'Зауженные джинсы из денима 12 oz'),
('Рубашка Oxford',1,8,'Классическая рубашка из хлопка Oxford'),
('Брюки чинос',1,1,'Прямые брюки из хлопкового твила'),
('Худи оверсайз',1,4,'Худи с капюшоном, начёс изнутри'),
('Поло классическое',1,8,'Поло из пике с коротким рукавом'),
('Шорты карго',1,2,'Шорты с накладными карманами'),
('Свитер шерстяной',1,12,'Свитер из мериносовой шерсти'),
('Платье миди',2,1,'Платье длины миди из вискозы'),
('Блузка шёлковая',2,9,'Блузка из натурального шёлка'),
('Юбка плиссе',2,9,'Плиссированная юбка длины миди'),
('Джинсы mom fit',2,6,'Джинсы с высокой посадкой'),
('Костюм брючный',2,12,'Брючный костюм из костюмной ткани'),
('Сарафан летний',2,10,'Лёгкий сарафан из штапеля'),
('Топ кроп',2,11,'Укороченный топ в рубчик'),
('Кардиган длинный',2,3,'Удлинённый кардиган на пуговицах'),
('Комбинезон детский',3,14,'Утеплённый комбинезон до -25°C'),
('Футболка детская с принтом',3,2,'Футболка с ярким принтом'),
('Джинсы детские',3,6,'Джинсы с регулируемой резинкой'),
('Куртка детская',3,15,'Демисезонная куртка на молнии'),
('Кроссовки беговые',4,4,'Кроссовки с амортизацией для бега'),
('Кеды классические',4,5,'Текстильные кеды на вулканизированной подошве'),
('Ботинки челси',4,12,'Кожаные ботинки челси'),
('Туфли оксфорд',4,8,'Классические туфли из гладкой кожи'),
('Балетки кожаные',5,1,'Мягкие балетки из натуральной кожи'),
('Ботильоны на каблуке',5,9,'Ботильоны на устойчивом каблуке 6 см'),
('Кроссовки женские',5,4,'Городские кроссовки на платформе'),
('Лоферы',5,12,'Лоферы с металлической пряжкой'),
('Сапоги зимние',5,14,'Зимние сапоги на натуральном меху'),
('Ремень кожаный',6,7,'Ремень из натуральной кожи, ширина 35 мм'),
('Шарф шерстяной',6,3,'Шарф из шерсти мериноса'),
('Сумка кросс-боди',6,1,'Компактная сумка через плечо'),
('Рюкзак городской',6,11,'Рюкзак с отделением для ноутбука 15"'),
('Кепка бейсболка',6,4,'Бейсболка с вышитым логотипом'),
('Перчатки кожаные',6,12,'Перчатки на кашемировой подкладке'),
('Пуховик зимний мужской',7,4,'Пуховик до -30°C, наполнитель 90/10'),
('Пальто женское шерстяное',7,12,'Пальто из шерсти 80%'),
('Куртка-бомбер',7,1,'Бомбер на подкладке'),
('Тренч женский',7,1,'Классический тренч с поясом'),
('Парка мужская',7,5,'Удлинённая парка с капюшоном'),
('Ветровка лёгкая',7,10,'Лёгкая ветровка с водоотталкивающей пропиткой'),
('Комплект белья женский',8,7,'Кружевной комплект белья'),
('Термобельё мужское',8,3,'Термобельё из мериносовой шерсти'),
('Пижама хлопковая',8,2,'Пижама из мягкого хлопка'),
('Легинсы спортивные',9,4,'Эластичные легинсы с высокой посадкой'),
('Спортивный костюм',9,5,'Костюм из футболки и брюк'),
('Шорты спортивные',9,4,'Лёгкие шорты для бега'),
('Пижама семейная',10,14,'Парная пижама в клетку'),
('Халат домашний',10,3,'Махровый халат с капюшоном'),
('Брюки домашние',10,2,'Мягкие трикотажные брюки');


INSERT INTO product_variants (fk_product, sku, size, color, price,
                              stock_quantity, reserved_quantity, image_url)
SELECT
    p.product_id,
    'SKU-' || LPAD(p.product_id::text, 3, '0') || '-' || sz.n || '-' || cl.n,
    (CASE p.fk_category
        WHEN 1 THEN ARRAY['M','L']
        WHEN 2 THEN ARRAY['S','M']
        WHEN 3 THEN ARRAY['98','122']
        WHEN 4 THEN ARRAY['41','43']
        WHEN 5 THEN ARRAY['37','39']
        WHEN 6 THEN ARRAY['S/M','L/XL']
        WHEN 7 THEN ARRAY['M','L']
        WHEN 8 THEN ARRAY['M','L']
        WHEN 9 THEN ARRAY['S','M']
        ELSE        ARRAY['M','L']
     END)[sz.n],
    (CASE p.fk_category
        WHEN 1 THEN ARRAY['black','white']
        WHEN 2 THEN ARRAY['pink','beige']
        WHEN 3 THEN ARRAY['blue','yellow']
        WHEN 4 THEN ARRAY['black','brown']
        WHEN 5 THEN ARRAY['black','beige']
        WHEN 6 THEN ARRAY['black','brown']
        WHEN 7 THEN ARRAY['black','navy']
        WHEN 8 THEN ARRAY['black','white']
        WHEN 9 THEN ARRAY['black','grey']
        ELSE        ARRAY['pink','blue']
     END)[cl.n],
    (CASE p.fk_category
        WHEN 1 THEN 2000 WHEN 2 THEN 3500 WHEN 3 THEN 1500
        WHEN 4 THEN 6000 WHEN 5 THEN 5500 WHEN 6 THEN 1500
        WHEN 7 THEN 12000 WHEN 8 THEN 2500 WHEN 9 THEN 3000
        ELSE 2000
     END)::numeric
     + ((p.product_id * 37 + sz.n * 11 + cl.n * 5) % 20) * 100,
    20 + ((p.product_id * 7 + sz.n * 3 + cl.n) % 40),
    0,
    '/img/' || p.product_id || '-' || sz.n || '-' || cl.n || '.jpg'
FROM products p
CROSS JOIN (VALUES (1),(2)) AS sz(n)
CROSS JOIN (VALUES (1),(2)) AS cl(n);

INSERT INTO carts (fk_consumer, created_at, updated_at, converted_at)
SELECT
    consumer_id,
    '2026-09-01 10:00:00+03'::timestamptz + (consumer_id * 17 || ' hours')::interval,
    '2026-09-01 10:00:00+03'::timestamptz + (consumer_id * 17 || ' hours')::interval + interval '30 minutes',
    CASE WHEN consumer_id % 10 < 7
         THEN '2026-09-01 10:00:00+03'::timestamptz + (consumer_id * 17 || ' hours')::interval + interval '2 hours'
         ELSE NULL END
FROM consumers
WHERE role = 'customer'
  AND consumer_id % 11 <> 0;

INSERT INTO carts (fk_consumer, created_at, updated_at, converted_at)
SELECT
    1 + (g % 50),
    '2026-08-01 10:00:00+03'::timestamptz + (g * 17 || ' hours')::interval,
    '2026-08-01 10:00:00+03'::timestamptz + (g * 17 || ' hours')::interval + interval '30 minutes',
    '2026-08-01 10:00:00+03'::timestamptz + (g * 17 || ' hours')::interval + interval '2 hours'
FROM generate_series(1, 72) AS g
WHERE (1 + (g % 50)) % 11 <> 0;


INSERT INTO cart_items (fk_cart, fk_variant, quantity, added_at)
SELECT
    c.cart_id,
    v.variant_id,
    1 + ((c.cart_id + k.n) % 3),
    c.created_at + (k.n * 5 || ' minutes')::interval
FROM carts c
CROSS JOIN (VALUES (1),(2),(3)) AS k(n)
JOIN product_variants v
     ON v.variant_id = 1 + ((c.cart_id * 7 + k.n * 23) % 200)
WHERE k.n <= 2 + (c.cart_id % 2);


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
         THEN 'TRK-' || LPAD(c.cart_id::text, 6, '0') ELSE NULL END,
    c.converted_at + interval '2 hours',
    0,
    c.converted_at
FROM carts c
JOIN consumers cu ON cu.consumer_id = c.fk_consumer
CROSS JOIN LATERAL (
    SELECT (ARRAY['delivered','delivered','delivered','shipped','paid','pending','cancelled'])[1 + (c.cart_id % 7)] AS status
) st
WHERE c.converted_at IS NOT NULL;


INSERT INTO order_items (fk_order, fk_variant, quantity, price_at_purchase)
SELECT
    o.order_id,
    ci.fk_variant,
    ci.quantity,
    CASE WHEN o.fk_cart % 5 = 0 THEN ROUND(pv.price * 0.9, 2) ELSE pv.price END
FROM orders o
JOIN carts c             ON c.cart_id = o.fk_cart
JOIN cart_items ci       ON ci.fk_cart = c.cart_id
JOIN product_variants pv ON pv.variant_id = ci.fk_variant;

UPDATE orders o
SET total_amount = sub.tot
FROM (SELECT fk_order, SUM(quantity * price_at_purchase) AS tot
      FROM order_items GROUP BY fk_order) sub
WHERE sub.fk_order = o.order_id;


INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'pending', created_at FROM orders;

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'paid', paid_at FROM orders WHERE paid_at IS NOT NULL;

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'shipped', paid_at + interval '1 day' + (order_id % 12 || ' hours')::interval
FROM orders WHERE status IN ('shipped','delivered');

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'delivered', paid_at + interval '3 days' + (order_id % 24 || ' hours')::interval
FROM orders WHERE status = 'delivered';

INSERT INTO status_history (fk_order, status, changed_at)
SELECT order_id, 'cancelled', created_at + interval '1 hour'
FROM orders WHERE status = 'cancelled';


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
ORDER BY oi.fk_order, oi.fk_variant
LIMIT 25;


INSERT INTO reviews (fk_consumer, fk_product, comment, score, created_at)
SELECT DISTINCT ON (o.fk_consumer, pv.fk_product)
    o.fk_consumer,
    pv.fk_product,
    (ARRAY['Не подошло, маломерит','Качество так себе за эти деньги','Нормально, но ожидал большего',
           'Хорошая ткань, размер подошёл','Отлично! Швы аккуратные, ношу постоянно'])[sc.score],
    sc.score,
    o.created_at + interval '7 days'
FROM orders o
JOIN order_items oi      ON oi.fk_order = o.order_id
JOIN product_variants pv ON pv.variant_id = oi.fk_variant
CROSS JOIN LATERAL (SELECT 1 + ((o.fk_consumer * 3 + pv.fk_product) % 5) AS score) sc
WHERE o.status = 'delivered'
ORDER BY o.fk_consumer, pv.fk_product
LIMIT 60;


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

COMMIT;