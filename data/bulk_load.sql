-- Пакетная загрузка product_variants
-- 3 корректные + 4 ошибочные 
-- Применять после data.sql

BEGIN;

CREATE OR REPLACE PROCEDURE bulk_load_product_variants(p_staging TEXT)
LANGUAGE plpgsql
AS $$
DECLARE
    v_rec  RECORD;
    v_err  TEXT;
    v_ok   INT := 0;
    v_fail INT := 0;
BEGIN
    FOR v_rec IN EXECUTE format('SELECT * FROM %I', p_staging) LOOP
        BEGIN
            INSERT INTO product_variants (
                fk_product, sku, size, color, price,
                stock_quantity, reserved_quantity, image_url
            ) VALUES (
                v_rec.fk_product, v_rec.sku, v_rec.size, v_rec.color, v_rec.price,
                v_rec.stock_quantity, v_rec.reserved_quantity, v_rec.image_url
            );
            v_ok := v_ok + 1;
        EXCEPTION WHEN OTHERS THEN
            GET STACKED DIAGNOSTICS v_err = MESSAGE_TEXT;
            v_fail := v_fail + 1;
            RAISE NOTICE 'Skip SKU=%: %', v_rec.sku, v_err;
        END;
    END LOOP;
    RAISE NOTICE 'Bulk load done: % ok, % failed', v_ok, v_fail;
END $$;

CREATE TEMP TABLE stg_variants (
    fk_product        INT,
    sku               TEXT,
    size              TEXT,
    color             TEXT,
    price             NUMERIC,
    stock_quantity    INT,
    reserved_quantity INT,
    image_url         TEXT
) ON COMMIT DROP;

INSERT INTO stg_variants VALUES
    (1, 'BULK-001',    'S',  'чёрный',  999.99, 10, 0, '/img/bulk-001.jpg'),
    (1, 'BULK-002',    'M',  'белый',  1099.99,  5, 0, '/img/bulk-002.jpg'),
    (2, 'BULK-003',    'L',  'синий',  1199.99,  3, 0, '/img/bulk-003.jpg'),
    (1, 'SKU-001-1-1', 'S',  'красный', 500.00,  5, 0, '/x.jpg'),
    (1, 'BULK-004',    'S',  'красный',-100.00,  5, 0, '/x.jpg'),
    (99999, 'BULK-005','M',  'серый',   999.99,  5, 0, '/x.jpg'),
    (1, 'BULK-006',    'XL', 'зелёный',1999.99,  5,10, '/x.jpg');

CALL bulk_load_product_variants('stg_variants');

COMMIT;