BEGIN;

-- Справочники

CREATE TABLE categories (
    category_id INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT categories_pk PRIMARY KEY,
    name        VARCHAR(100) NOT NULL
        CONSTRAINT categories_name_key UNIQUE
);

CREATE TABLE brands (
    brand_id INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT brands_pk PRIMARY KEY,
    name     VARCHAR(100) NOT NULL
        CONSTRAINT brands_name_key UNIQUE
);

CREATE TABLE delivery_services (
    service_id INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT delivery_services_pk PRIMARY KEY,
    name       VARCHAR(100) NOT NULL
        CONSTRAINT delivery_services_name_key UNIQUE
);

-- Покупатели

CREATE TABLE consumers (
    consumer_id   INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT consumers_pk PRIMARY KEY,
    first_name    VARCHAR(100) NOT NULL,
    last_name     VARCHAR(100),
    middle_name   VARCHAR(100),
    email         VARCHAR(100) NOT NULL
        CONSTRAINT consumers_email_key UNIQUE,
    phone         VARCHAR(50)  NOT NULL
        CONSTRAINT consumers_phone_key UNIQUE,
    password_hash VARCHAR(255) NOT NULL,
    role          VARCHAR(20)  NOT NULL DEFAULT 'customer'
        CONSTRAINT consumers_role_check
        CHECK (role IN ('customer', 'manager', 'admin')),
    saved_address VARCHAR(500),
    created_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Каталог

CREATE TABLE products (
    product_id  INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT products_pk PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    fk_category INTEGER NOT NULL,
    fk_brand    INTEGER NOT NULL,
    description TEXT,
    CONSTRAINT products_fk_category_fkey
        FOREIGN KEY (fk_category) REFERENCES categories (category_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT products_fk_brand_fkey
        FOREIGN KEY (fk_brand) REFERENCES brands (brand_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION
);

CREATE TABLE product_variants (
    variant_id        INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT product_variants_pk PRIMARY KEY,
    fk_product        INTEGER NOT NULL,
    sku               VARCHAR(64) NOT NULL
        CONSTRAINT product_variants_sku_key UNIQUE,
    size              VARCHAR(10) NOT NULL,
    color             VARCHAR(50) NOT NULL,
    price             NUMERIC(10, 2) NOT NULL
        CONSTRAINT product_variants_price_check CHECK (price > 0),
    stock_quantity    INTEGER NOT NULL DEFAULT 0
        CONSTRAINT product_variants_stock_quantity_check
        CHECK (stock_quantity >= 0),
    reserved_quantity INTEGER NOT NULL DEFAULT 0
        CONSTRAINT product_variants_reserved_quantity_check
        CHECK (reserved_quantity >= 0),
    image_url         VARCHAR(500) NOT NULL,
    CONSTRAINT product_variants_fk_product_fkey
        FOREIGN KEY (fk_product) REFERENCES products (product_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT product_variants_product_size_color_key
        UNIQUE (fk_product, size, color),
    CONSTRAINT product_variants_reserved_le_stock_check
        CHECK (reserved_quantity <= stock_quantity)
);

-- Корзина

CREATE TABLE carts (
    cart_id      INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT carts_pk PRIMARY KEY,
    fk_consumer  INTEGER NOT NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at   TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    converted_at TIMESTAMPTZ,
    CONSTRAINT carts_fk_consumer_fkey
        FOREIGN KEY (fk_consumer) REFERENCES consumers (consumer_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT carts_converted_after_created_check
        CHECK (converted_at IS NULL OR converted_at >= created_at)
);

CREATE TABLE cart_items (
    fk_cart    INTEGER NOT NULL,
    fk_variant INTEGER NOT NULL,
    quantity   INTEGER NOT NULL
        CONSTRAINT cart_items_quantity_check CHECK (quantity > 0),
    added_at   TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT cart_items_pk PRIMARY KEY (fk_cart, fk_variant),
    CONSTRAINT cart_items_fk_cart_fkey
        FOREIGN KEY (fk_cart) REFERENCES carts (cart_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT cart_items_fk_variant_fkey
        FOREIGN KEY (fk_variant) REFERENCES product_variants (variant_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION
);

-- Заказы

CREATE TABLE orders (
    order_id               INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT orders_pk PRIMARY KEY,
    fk_consumer            INTEGER NOT NULL,
    fk_cart                INTEGER,
    customer_phone         VARCHAR(50)  NOT NULL,
    customer_email         VARCHAR(100) NOT NULL,
    fk_delivery_service    INTEGER NOT NULL,
    shipping_address       VARCHAR(500) NOT NULL,
    status                 VARCHAR(20)  NOT NULL DEFAULT 'pending'
        CONSTRAINT orders_status_check
        CHECK (status IN ('pending', 'paid', 'shipped', 'delivered', 'cancelled')),
    payment_method         VARCHAR(30)
        CONSTRAINT orders_payment_method_check
        CHECK (payment_method IN ('card', 'cash', 'online', 'bank_transfer')),
    payment_status         VARCHAR(20) NOT NULL DEFAULT 'pending'
        CONSTRAINT orders_payment_status_check
        CHECK (payment_status IN ('pending', 'completed', 'failed', 'refunded')),
    paid_at                TIMESTAMPTZ,
    tracking_number        VARCHAR(100),
    reservation_expires_at TIMESTAMPTZ,
    total_amount           NUMERIC(10, 2) NOT NULL
        CONSTRAINT orders_total_amount_check CHECK (total_amount >= 0),
    created_at             TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT orders_fk_consumer_fkey
        FOREIGN KEY (fk_consumer) REFERENCES consumers (consumer_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT orders_fk_cart_fkey
        FOREIGN KEY (fk_cart) REFERENCES carts (cart_id)
        ON DELETE SET NULL ON UPDATE NO ACTION,
    CONSTRAINT orders_fk_delivery_service_fkey
        FOREIGN KEY (fk_delivery_service) REFERENCES delivery_services (service_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT orders_fk_cart_key UNIQUE (fk_cart),
    CONSTRAINT orders_paid_at_after_created_check
        CHECK (paid_at IS NULL OR paid_at >= created_at)
);

CREATE TABLE order_items (
    fk_order          INTEGER NOT NULL,
    fk_variant        INTEGER NOT NULL,
    quantity          INTEGER NOT NULL
        CONSTRAINT order_items_quantity_check CHECK (quantity > 0),
    price_at_purchase NUMERIC(10, 2) NOT NULL
        CONSTRAINT order_items_price_at_purchase_check CHECK (price_at_purchase > 0),
    CONSTRAINT order_items_pk PRIMARY KEY (fk_order, fk_variant),
    CONSTRAINT order_items_fk_order_fkey
        FOREIGN KEY (fk_order) REFERENCES orders (order_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT order_items_fk_variant_fkey
        FOREIGN KEY (fk_variant) REFERENCES product_variants (variant_id)
        ON DELETE RESTRICT ON UPDATE NO ACTION
);

-- История статусов заказа

CREATE TABLE status_history (
    status_history_id INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT status_history_pk PRIMARY KEY,
    fk_order          INTEGER NOT NULL,
    status            VARCHAR(20) NOT NULL
        CONSTRAINT status_history_status_check
        CHECK (status IN ('pending', 'paid', 'shipped', 'delivered', 'cancelled')),
    changed_at        TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT status_history_fk_order_fkey
        FOREIGN KEY (fk_order) REFERENCES orders (order_id)
        ON DELETE CASCADE ON UPDATE NO ACTION
);

-- Возвраты по позициям заказа

CREATE TABLE returns (
    return_id   INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT returns_pk PRIMARY KEY,
    fk_order    INTEGER NOT NULL,
    fk_variant  INTEGER NOT NULL,
    quantity    INTEGER NOT NULL
        CONSTRAINT returns_quantity_check CHECK (quantity > 0),
    reason      TEXT,
    status      VARCHAR(20) NOT NULL DEFAULT 'requested'
        CONSTRAINT returns_status_check
        CHECK (status IN ('requested', 'approved', 'rejected', 'received', 'completed', 'cancelled')),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    resolved_at TIMESTAMPTZ,
    CONSTRAINT returns_fk_order_item_fkey
        FOREIGN KEY (fk_order, fk_variant)
        REFERENCES order_items (fk_order, fk_variant)
        ON DELETE RESTRICT ON UPDATE NO ACTION,
    CONSTRAINT returns_resolved_at_after_created_check
        CHECK (resolved_at IS NULL OR resolved_at >= created_at)
);

-- Отзывы

CREATE TABLE reviews (
    review_id   INTEGER GENERATED ALWAYS AS IDENTITY
        CONSTRAINT reviews_pk PRIMARY KEY,
    fk_consumer INTEGER NOT NULL,
    fk_product  INTEGER NOT NULL,
    comment     VARCHAR(256),
    score       INTEGER NOT NULL
        CONSTRAINT reviews_score_check CHECK (score BETWEEN 1 AND 5),
    created_at  TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT reviews_fk_consumer_fkey
        FOREIGN KEY (fk_consumer) REFERENCES consumers (consumer_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT reviews_fk_product_fkey
        FOREIGN KEY (fk_product) REFERENCES products (product_id)
        ON DELETE CASCADE ON UPDATE NO ACTION,
    CONSTRAINT reviews_consumer_product_key UNIQUE (fk_consumer, fk_product)
);

COMMIT;