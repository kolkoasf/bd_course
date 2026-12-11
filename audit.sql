-- Аудит изменений значимых сущностей
-- Одна служебная таблица audit_log
-- Триггеры на orders и product_variants

BEGIN;

CREATE TABLE audit_log (
    audit_id        BIGINT GENERATED ALWAYS AS IDENTITY
        CONSTRAINT audit_log_pk PRIMARY KEY,
    table_name      TEXT NOT NULL,
    operation       TEXT NOT NULL
        CONSTRAINT audit_log_operation_check
        CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    row_pk          JSONB NOT NULL,
    changed_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    changed_by      TEXT NOT NULL DEFAULT session_user,
    old_row         JSONB,
    new_row         JSONB,
    changed_fields  TEXT[]
);

CREATE INDEX audit_log_table_pk_idx ON audit_log (table_name, row_pk);
CREATE INDEX audit_log_changed_at_idx ON audit_log (changed_at DESC);


-- Универсальная функция аудита.
CREATE FUNCTION audit_trigger_func() RETURNS TRIGGER 
LANGUAGE plpgsql AS $$
DECLARE
    v_old    JSONB;
    v_new    JSONB;
    v_fields TEXT[];
    v_pk     JSONB;
    v_pk_col TEXT := TG_ARGV[0];
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_new := to_jsonb(NEW);
        v_pk  := jsonb_build_object(v_pk_col, v_new->>v_pk_col);
    ELSIF TG_OP = 'UPDATE' THEN
        v_old := to_jsonb(OLD);
        v_new := to_jsonb(NEW);
        SELECT array_agg(n.key ORDER BY n.key) INTO v_fields
        FROM jsonb_each(v_new) n
        WHERE v_old->n.key IS DISTINCT FROM n.value;
        v_pk := jsonb_build_object(v_pk_col, v_new->>v_pk_col);
    ELSE
        v_old := to_jsonb(OLD);
        v_pk  := jsonb_build_object(v_pk_col, v_old->>v_pk_col);
    END IF;

    INSERT INTO audit_log (table_name, operation, row_pk,
                           old_row, new_row, changed_fields)
    VALUES (TG_TABLE_NAME, TG_OP, v_pk, v_old, v_new, v_fields);

    RETURN COALESCE(NEW, OLD);
END;
$$;

-- Привязка к значимым сущностям.
CREATE TRIGGER trg_audit_orders
    AFTER INSERT OR UPDATE OR DELETE ON orders
    FOR EACH ROW EXECUTE FUNCTION audit_trigger_func('order_id');

CREATE TRIGGER trg_audit_product_variants
    AFTER INSERT OR UPDATE OR DELETE ON product_variants
    FOR EACH ROW EXECUTE FUNCTION audit_trigger_func('variant_id');

COMMIT;