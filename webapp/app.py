from __future__ import annotations

import hashlib
import hmac
import logging
import os
import re
import secrets
from math import ceil
from decimal import Decimal, InvalidOperation
from typing import Any

import psycopg
from flask import (
    Flask,
    abort,
    flash,
    g,
    redirect,
    render_template,
    request,
    session,
    url_for,
)
from psycopg.rows import dict_row


app = Flask(__name__)
app.config["SECRET_KEY"] = os.environ.get("SESSION_SECRET") or secrets.token_hex(32)
app.config["MAX_CONTENT_LENGTH"] = 1024 * 1024
app.logger.setLevel(logging.INFO)

DEFAULT_PAGE_SIZE = 20
MAX_PAGE_SIZE = 100
PASSWORD_ITERATIONS = 310_000
ORDER_STATUSES = ("pending", "paid", "shipped", "delivered", "cancelled")
PAYMENT_METHODS = ("card", "cash", "online", "bank_transfer")


def get_db() -> psycopg.Connection[dict[str, Any]]:
    connection = g.get("db")
    if connection is None:
        database_url = os.environ.get("DATABASE_URL")
        if database_url:
            connection = psycopg.connect(
                database_url, autocommit=True, row_factory=dict_row
            )
        else:
            connection = psycopg.connect(
                host=os.environ.get("PGHOST", "127.0.0.1"),
                port=os.environ.get("PGPORT", "5432"),
                dbname=os.environ.get("PGDATABASE", "bd_course"),
                user=os.environ.get("PGUSER", "bd_app"),
                password=os.environ.get("PGPASSWORD"),
                autocommit=True,
                row_factory=dict_row,
            )
        g.db = connection
    return connection


@app.teardown_appcontext
def close_db(_error: BaseException | None = None) -> None:
    connection = g.pop("db", None)
    if connection is not None:
        connection.close()


def csrf_token() -> str:
    token = session.get("_csrf_token")
    if token is None:
        token = secrets.token_urlsafe(32)
        session["_csrf_token"] = token
    return token


@app.context_processor
def inject_template_helpers() -> dict[str, Any]:
    return {"csrf_token": csrf_token}


@app.before_request
def protect_form_submissions() -> None:
    if request.method == "POST":
        expected = session.get("_csrf_token", "")
        supplied = request.form.get("_csrf_token", "")
        if not expected or not hmac.compare_digest(expected, supplied):
            abort(400, description="Форма устарела или токен проверки отсутствует. Обновите страницу.")


@app.errorhandler(psycopg.Error)
def handle_database_error(error: psycopg.Error) -> tuple[str, int]:
    app.logger.exception("Database operation failed", exc_info=error)
    return (
        render_template(
            "error.html",
            title="Ошибка базы данных",
            message=(
                "Операция не выполнена. Проверьте подключение и ограничения данных. "
                "Подробности записаны в журнал приложения."
            ),
        ),
        500,
    )


def parse_positive_int(value: str | None, field: str, *, maximum: int | None = None) -> int:
    try:
        parsed = int(value or "")
    except ValueError as exc:
        raise ValueError(f"Поле «{field}» должно быть целым числом.") from exc
    if parsed <= 0 or (maximum is not None and parsed > maximum):
        bound = f" от 1 до {maximum}" if maximum is not None else " больше нуля"
        raise ValueError(f"Поле «{field}» должно быть{bound}.")
    return parsed


def parse_non_negative_int(value: str | None, field: str, *, maximum: int | None = None) -> int:
    try:
        parsed = int(value if value is not None else "")
    except ValueError as exc:
        raise ValueError(f"Поле «{field}» должно быть целым числом.") from exc
    if parsed < 0 or (maximum is not None and parsed > maximum):
        bound = f" от 0 до {maximum}" if maximum is not None else " не меньше нуля"
        raise ValueError(f"Поле «{field}» должно быть{bound}.")
    return parsed


def form_text(name: str, label: str, *, required: bool = True, max_length: int | None = None) -> str | None:
    value = request.form.get(name, "").strip()
    if not value:
        if required:
            raise ValueError(f"Заполните поле «{label}».")
        return None
    if max_length is not None and len(value) > max_length:
        raise ValueError(f"Поле «{label}» должно содержать не более {max_length} символов.")
    return value


def form_email(name: str) -> str:
    email = form_text(name, "электронная почта", max_length=100)
    if not email or not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
        raise ValueError("Введите корректный адрес электронной почты.")
    return email


def form_decimal(name: str, label: str, *, minimum: Decimal = Decimal("0")) -> Decimal:
    value = form_text(name, label)
    try:
        parsed = Decimal(value or "")
    except InvalidOperation as exc:
        raise ValueError(f"Поле «{label}» должно быть числом.") from exc
    if not parsed.is_finite():
        raise ValueError(f"Поле «{label}» должно быть конечным числом.")
    if parsed < minimum:
        raise ValueError(f"Поле «{label}» должно быть не меньше {minimum}.")
    return parsed


def password_hash(password: str) -> str:
    salt = secrets.token_bytes(16)
    digest = hashlib.pbkdf2_hmac(
        "sha256", password.encode("utf-8"), salt, PASSWORD_ITERATIONS
    )
    return "pbkdf2_sha256${}${}${}".format(
        PASSWORD_ITERATIONS, salt.hex(), digest.hex()
    )


def pagination(total: int) -> dict[str, int]:
    page = parse_positive_int(request.args.get("page", "1"), "страница")
    page_size = parse_positive_int(
        request.args.get("per_page", str(DEFAULT_PAGE_SIZE)),
        "размер страницы",
        maximum=MAX_PAGE_SIZE,
    )
    pages = max(1, ceil(total / page_size))
    page = min(page, pages)
    return {
        "page": page,
        "per_page": page_size,
        "pages": pages,
        "total": total,
        "offset": (page - 1) * page_size,
    }


def render_listing(
    template: str,
    *,
    title: str,
    rows: list[dict[str, Any]],
    total: int,
    extra: dict[str, Any] | None = None,
) -> str:
    page_info = pagination(total)
    args = request.args.to_dict(flat=True)
    args.pop("page", None)
    args.pop("per_page", None)
    context: dict[str, Any] = {
        "title": title,
        "rows": rows,
        "pagination": page_info,
        "query_args": args,
        "prev_page_url": (
            url_for(request.endpoint, **args, page=page_info["page"] - 1, per_page=page_info["per_page"])
            if page_info["page"] > 1 else None
        ),
        "next_page_url": (
            url_for(request.endpoint, **args, page=page_info["page"] + 1, per_page=page_info["per_page"])
            if page_info["page"] < page_info["pages"] else None
        ),
    }
    if extra:
        context.update(extra)
    return render_template(template, **context)

REPORTS_DIR = os.path.join(os.path.dirname(__file__), "queries")
REPORT_FILE_RE = re.compile(r"^(q\d+|complex\d*)\.sql$", re.IGNORECASE)
MAX_REPORT_ROWS = 500


def _load_report_queries() -> dict[str, str]:
    queries: dict[str, str] = {}
    if not os.path.isdir(REPORTS_DIR):
        app.logger.warning("Report queries directory not found: %s", REPORTS_DIR)
        return queries
    for fname in sorted(os.listdir(REPORTS_DIR)):
        if not REPORT_FILE_RE.match(fname):
            continue
        qid = fname[:-4]
        try:
            with open(os.path.join(REPORTS_DIR, fname), "r", encoding="utf-8") as handle:
                queries[qid] = handle.read()
        except OSError as error:
            app.logger.warning("Cannot read report query %s: %s", fname, error)
    return queries


REPORT_QUERIES = _load_report_queries()


@app.get("/")
def index() -> str:
    db = get_db()
    stats = db.execute(
        """
        SELECT
            (SELECT COUNT(*) FROM products) AS products,
            (SELECT COUNT(*) FROM consumers WHERE role = 'customer') AS customers,
            (SELECT COUNT(*) FROM orders) AS orders,
            (SELECT COUNT(*) FROM orders WHERE status = 'pending') AS pending_orders
        """
    ).fetchone()
    recent_orders = db.execute(
        """
        SELECT o.order_id, o.created_at, o.status, o.total_amount,
               c.first_name, c.last_name
        FROM orders o
        JOIN consumers c ON c.consumer_id = o.fk_consumer
        ORDER BY o.created_at DESC, o.order_id DESC
        LIMIT 8
        """
    ).fetchall()
    return render_template("index.html", title="Главная", stats=stats, rows=recent_orders)


@app.get("/products")
def products() -> str:
    db = get_db()
    category_id = parse_non_negative_int(
        request.args.get("category", "0"), "категория"
    )
    page = pagination(
        db.execute(
            """
            SELECT COUNT(*)
            FROM products p
            WHERE (%s::text = '' OR p.name ILIKE %s)
              AND (%s = 0 OR p.fk_category = %s)
            """,
            (
                request.args.get("q", "").strip(),
                f"%{request.args.get('q', '').strip()}%",
                category_id,
                category_id,
            ),
        ).fetchone()["count"]
    )
    sort_options = {
        "name": "p.name",
        "category": "c.name",
        "price": "min_price",
        "stock": "available",
    }
    sort = request.args.get("sort", "name")
    if sort not in sort_options:
        sort = "name"
    direction = "DESC" if request.args.get("direction") == "desc" else "ASC"
    rows = db.execute(
        f"""
        SELECT p.product_id, p.name, c.name AS category, b.name AS brand,
               COUNT(pv.variant_id) AS variants,
               MIN(pv.price) AS min_price,
               COALESCE(SUM(pv.stock_quantity - pv.reserved_quantity), 0) AS available
        FROM products p
        JOIN categories c ON c.category_id = p.fk_category
        JOIN brands b ON b.brand_id = p.fk_brand
        LEFT JOIN product_variants pv ON pv.fk_product = p.product_id
        WHERE (%s::text = '' OR p.name ILIKE %s)
          AND (%s = 0 OR p.fk_category = %s)
        GROUP BY p.product_id, p.name, c.name, b.name
        ORDER BY {sort_options[sort]} {direction} NULLS LAST, p.product_id
        LIMIT %s OFFSET %s
        """,
        (
            request.args.get("q", "").strip(),
            f"%{request.args.get('q', '').strip()}%",
            category_id,
            category_id,
            page["per_page"],
            page["offset"],
        ),
    ).fetchall()
    categories = db.execute("SELECT category_id, name FROM categories ORDER BY name").fetchall()
    return render_listing(
        "products.html",
        title="Каталог",
        rows=rows,
        total=page["total"],
        extra={"categories": categories, "sort": sort},
    )


@app.route("/products/new", methods=["GET", "POST"])
def product_new():
    db = get_db()
    categories = db.execute("SELECT category_id, name FROM categories ORDER BY name").fetchall()
    brands = db.execute("SELECT brand_id, name FROM brands ORDER BY name").fetchall()
    if request.method == "POST":
        try:
            name = form_text("name", "название", max_length=100)
            category_id = parse_positive_int(request.form.get("category_id"), "категория")
            brand_id = parse_positive_int(request.form.get("brand_id"), "бренд")
            description = form_text("description", "описание", required=False)
            with db.transaction():
                db.execute(
                    """
                    INSERT INTO products (name, fk_category, fk_brand, description)
                    VALUES (%s, %s, %s, %s)
                    """,
                    (name, category_id, brand_id, description),
                )
            flash("Товар создан.", "success")
            return redirect(url_for("products"))
        except ValueError as error:
            flash(str(error), "error")
    return render_template(
        "product_form.html",
        title="Новый товар",
        product=None,
        categories=categories,
        brands=brands,
    )


@app.route("/products/<int:product_id>/edit", methods=["GET", "POST"])
def product_edit(product_id: int):
    db = get_db()
    product = db.execute(
        "SELECT * FROM products WHERE product_id = %s", (product_id,)
    ).fetchone()
    if product is None:
        abort(404)
    categories = db.execute("SELECT category_id, name FROM categories ORDER BY name").fetchall()
    brands = db.execute("SELECT brand_id, name FROM brands ORDER BY name").fetchall()
    if request.method == "POST":
        try:
            values = (
                form_text("name", "название", max_length=100),
                parse_positive_int(request.form.get("category_id"), "категория"),
                parse_positive_int(request.form.get("brand_id"), "бренд"),
                form_text("description", "описание", required=False),
                product_id,
            )
            with db.transaction():
                db.execute(
                    """
                    UPDATE products
                    SET name = %s, fk_category = %s, fk_brand = %s, description = %s
                    WHERE product_id = %s
                    """,
                    values,
                )
            flash("Товар обновлён.", "success")
            return redirect(url_for("products"))
        except ValueError as error:
            flash(str(error), "error")
    return render_template(
        "product_form.html",
        title="Редактирование товара",
        product=product,
        categories=categories,
        brands=brands,
    )


@app.post("/products/<int:product_id>/delete")
def product_delete(product_id: int):
    with get_db().transaction():
        result = get_db().execute(
            "DELETE FROM products WHERE product_id = %s", (product_id,)
        )
        if result.rowcount == 0:
            abort(404)
    flash("Товар удалён.", "success")
    return redirect(url_for("products"))


@app.get("/products/<int:product_id>/variants")
def variants(product_id: int) -> str:
    db = get_db()
    product = db.execute(
        "SELECT product_id, name FROM products WHERE product_id = %s", (product_id,)
    ).fetchone()
    if product is None:
        abort(404)
    rows = db.execute(
        """
        SELECT variant_id, sku, size, color, price, stock_quantity,
               reserved_quantity, stock_quantity - reserved_quantity AS available
        FROM product_variants
        WHERE fk_product = %s
        ORDER BY size, color
        """,
        (product_id,),
    ).fetchall()
    return render_template(
        "variants.html",
        title="Варианты товара",
        product=product,
        rows=rows,
    )


@app.route("/products/<int:product_id>/variants/new", methods=["GET", "POST"])
@app.route(
    "/products/<int:product_id>/variants/<int:variant_id>/edit",
    methods=["GET", "POST"],
)
def variant_form(product_id: int, variant_id: int | None = None):
    db = get_db()
    product = db.execute(
        "SELECT product_id, name FROM products WHERE product_id = %s", (product_id,)
    ).fetchone()
    if product is None:
        abort(404)
    variant = None
    if variant_id is not None:
        variant = db.execute(
            "SELECT * FROM product_variants WHERE variant_id = %s AND fk_product = %s",
            (variant_id, product_id),
        ).fetchone()
        if variant is None:
            abort(404)
    if request.method == "POST":
        try:
            sku = form_text("sku", "SKU", max_length=64)
            size = form_text("size", "размер", max_length=10)
            color = form_text("color", "цвет", max_length=50)
            image_url = form_text("image_url", "URL изображения", max_length=500)
            price = form_decimal("price", "цена", minimum=Decimal("0.01"))
            stock = parse_non_negative_int(
                request.form.get("stock_quantity"),
                "остаток",
                maximum=2_000_000_000,
            )
            if variant and stock < variant["reserved_quantity"]:
                raise ValueError("Остаток не может быть меньше уже зарезервированного количества.")
            with db.transaction():
                if variant is None:
                    db.execute(
                        """
                        INSERT INTO product_variants
                            (fk_product, sku, size, color, price, stock_quantity, image_url)
                        VALUES (%s, %s, %s, %s, %s, %s, %s)
                        """,
                        (product_id, sku, size, color, price, stock, image_url),
                    )
                else:
                    db.execute(
                        """
                        UPDATE product_variants
                        SET sku = %s, size = %s, color = %s, price = %s,
                            stock_quantity = %s, image_url = %s
                        WHERE variant_id = %s AND fk_product = %s
                        """,
                        (sku, size, color, price, stock, image_url, variant_id, product_id),
                    )
            flash("Вариант сохранён.", "success")
            return redirect(url_for("variants", product_id=product_id))
        except ValueError as error:
            flash(str(error), "error")
    return render_template(
        "variant_form.html",
        title="Новый вариант" if variant is None else "Редактирование варианта",
        product=product,
        variant=variant,
    )


@app.post("/products/<int:product_id>/variants/<int:variant_id>/delete")
def variant_delete(product_id: int, variant_id: int):
    with get_db().transaction():
        result = get_db().execute(
            "DELETE FROM product_variants WHERE variant_id = %s AND fk_product = %s",
            (variant_id, product_id),
        )
        if result.rowcount == 0:
            abort(404)
    flash("Вариант удалён.", "success")
    return redirect(url_for("variants", product_id=product_id))


@app.get("/customers")
def customers() -> str:
    db = get_db()
    query = request.args.get("q", "").strip()
    total = db.execute(
        """
        SELECT COUNT(*) FROM consumers
        WHERE role = 'customer'
          AND (%s::text = '' OR first_name ILIKE %s OR last_name ILIKE %s OR email ILIKE %s)
        """,
        (query, f"%{query}%", f"%{query}%", f"%{query}%"),
    ).fetchone()["count"]
    page = pagination(total)
    rows = db.execute(
        """
        SELECT consumer_id, first_name, last_name, middle_name, email, phone, created_at
        FROM consumers
        WHERE role = 'customer'
          AND (%s::text = '' OR first_name ILIKE %s OR last_name ILIKE %s OR email ILIKE %s)
        ORDER BY created_at DESC, consumer_id DESC
        LIMIT %s OFFSET %s
        """,
        (query, f"%{query}%", f"%{query}%", f"%{query}%", page["per_page"], page["offset"]),
    ).fetchall()
    return render_listing("customers.html", title="Покупатели", rows=rows, total=total)


@app.route("/customers/new", methods=["GET", "POST"])
def customer_new():
    if request.method == "POST":
        try:
            password = request.form.get("password", "")
            if not password:
                raise ValueError("Заполните поле «пароль».")
            if len(password) < 10:
                raise ValueError("Пароль должен содержать не менее 10 символов.")
            values = (
                form_text("first_name", "имя", max_length=100),
                form_text("last_name", "фамилия", required=False, max_length=100),
                form_text("middle_name", "отчество", required=False, max_length=100),
                form_email("email"),
                form_text("phone", "телефон", max_length=50),
                password_hash(password),
                form_text("saved_address", "адрес", required=False, max_length=500),
            )
            with get_db().transaction():
                get_db().execute(
                    """
                    INSERT INTO consumers
                        (first_name, last_name, middle_name, email, phone,
                         password_hash, saved_address, role)
                    VALUES (%s, %s, %s, %s, %s, %s, %s, 'customer')
                    """,
                    values,
                )
            flash("Покупатель создан.", "success")
            return redirect(url_for("customers"))
        except ValueError as error:
            flash(str(error), "error")
    return render_template("customer_form.html", title="Новый покупатель", customer=None)


@app.route("/customers/<int:customer_id>/edit", methods=["GET", "POST"])
def customer_edit(customer_id: int):
    db = get_db()
    customer = db.execute(
        """
        SELECT consumer_id, first_name, last_name, middle_name,
               email, phone, saved_address
        FROM consumers WHERE consumer_id = %s AND role = 'customer'
        """,
        (customer_id,),
    ).fetchone()
    if customer is None:
        abort(404)
    if request.method == "POST":
        try:
            new_password = request.form.get("password", "")
            if new_password and len(new_password) < 10:
                raise ValueError("Новый пароль должен содержать не менее 10 символов.")
            values = (
                form_text("first_name", "имя", max_length=100),
                form_text("last_name", "фамилия", required=False, max_length=100),
                form_text("middle_name", "отчество", required=False, max_length=100),
                form_email("email"),
                form_text("phone", "телефон", max_length=50),
                form_text("saved_address", "адрес", required=False, max_length=500),
                password_hash(new_password) if new_password else None,
                customer_id,
            )
            with db.transaction():
                db.execute(
                    """
                    UPDATE consumers
                    SET first_name = %s, last_name = %s, middle_name = %s,
                        email = %s, phone = %s, saved_address = %s,
                        password_hash = COALESCE(%s, password_hash)
                    WHERE consumer_id = %s
                    """,
                    values,
                )
            flash("Данные покупателя обновлены.", "success")
            return redirect(url_for("customers"))
        except ValueError as error:
            flash(str(error), "error")
    return render_template(
        "customer_form.html", title="Редактирование покупателя", customer=customer
    )


@app.post("/customers/<int:customer_id>/delete")
def customer_delete(customer_id: int):
    with get_db().transaction():
        result = get_db().execute(
            "DELETE FROM consumers WHERE consumer_id = %s AND role = 'customer'",
            (customer_id,),
        )
        if result.rowcount == 0:
            abort(404)
    flash("Покупатель удалён.", "success")
    return redirect(url_for("customers"))


@app.get("/orders")
def orders() -> str:
    db = get_db()
    status = request.args.get("status", "")
    if status and status not in ORDER_STATUSES:
        status = ""
    query = request.args.get("q", "").strip()
    total = db.execute(
        """
        SELECT COUNT(*)
        FROM orders o JOIN consumers c ON c.consumer_id = o.fk_consumer
        WHERE (%s::text = '' OR o.status = %s)
          AND (%s::text = '' OR o.order_id::text = %s OR c.email ILIKE %s)
        """,
        (status, status, query, query, f"%{query}%"),
    ).fetchone()["count"]
    page = pagination(total)
    rows = db.execute(
        """
        SELECT o.order_id, o.created_at, o.status, o.payment_status,
               o.total_amount, c.first_name, c.last_name, c.email
        FROM orders o JOIN consumers c ON c.consumer_id = o.fk_consumer
        WHERE (%s::text = '' OR o.status = %s)
          AND (%s::text = '' OR o.order_id::text = %s OR c.email ILIKE %s)
        ORDER BY o.created_at DESC, o.order_id DESC
        LIMIT %s OFFSET %s
        """,
        (
            status, status, query, query, f"%{query}%",
            page["per_page"], page["offset"],
        ),
    ).fetchall()
    return render_listing(
        "orders.html",
        title="Заказы",
        rows=rows,
        total=total,
        extra={"selected_status": status},
    )


@app.get("/orders/<int:order_id>")
def order_detail(order_id: int) -> str:
    db = get_db()
    order = db.execute(
        """
        SELECT o.*, c.first_name, c.last_name, c.email,
               ds.name AS delivery_service
        FROM orders o
        JOIN consumers c ON c.consumer_id = o.fk_consumer
        JOIN delivery_services ds ON ds.service_id = o.fk_delivery_service
        WHERE o.order_id = %s
        """,
        (order_id,),
    ).fetchone()
    if order is None:
        abort(404)
    items = db.execute(
        """
        SELECT oi.fk_variant, oi.quantity, oi.price_at_purchase,
               pv.sku, pv.size, pv.color, p.name AS product_name
        FROM order_items oi
        JOIN product_variants pv ON pv.variant_id = oi.fk_variant
        JOIN products p ON p.product_id = pv.fk_product
        WHERE oi.fk_order = %s
        ORDER BY p.name, pv.size, pv.color
        """,
        (order_id,),
    ).fetchall()
    history = db.execute(
        """
        SELECT status, changed_at FROM status_history
        WHERE fk_order = %s ORDER BY changed_at, status_history_id
        """,
        (order_id,),
    ).fetchall()
    returns = db.execute(
        """
        SELECT r.*, p.name AS product_name, pv.sku
        FROM returns r
        JOIN product_variants pv ON pv.variant_id = r.fk_variant
        JOIN products p ON p.product_id = pv.fk_product
        WHERE r.fk_order = %s
        ORDER BY r.created_at DESC
        """,
        (order_id,),
    ).fetchall()
    return render_template(
        "order_detail.html",
        title=f"Заказ №{order_id}",
        order=order,
        items=items,
        history=history,
        returns=returns,
    )


@app.route("/checkout", methods=["GET", "POST"])
def checkout():
    db = get_db()

    consumer_raw = request.form.get("consumer_id") if request.method == "POST" else request.args.get("consumer_id")

    selected_consumer = None
    if consumer_raw:
        try:
            selected_id = parse_positive_int(str(consumer_raw), "покупатель")
            selected_consumer = db.execute(
                """
                SELECT consumer_id, first_name, last_name, email, phone, saved_address
                FROM consumers
                WHERE consumer_id = %s AND role = 'customer'
                """,
                (selected_id,),
            ).fetchone()
        except ValueError:
            pass

    current_cart_items = []
    if selected_consumer is not None:
        current_cart_items = db.execute(
            """
            SELECT ci.fk_variant, ci.quantity, pv.sku, pv.size, pv.color, pv.price,
                   p.name AS product_name
            FROM carts c
            JOIN cart_items ci ON ci.fk_cart = c.cart_id
            JOIN product_variants pv ON pv.variant_id = ci.fk_variant
            JOIN products p ON p.product_id = pv.fk_product
            WHERE c.fk_consumer = %s AND c.converted_at IS NULL
            ORDER BY p.name, pv.size, pv.color
            """,
            (selected_consumer["consumer_id"],),
        ).fetchall()

    if request.method == "POST":
        try:
            if selected_consumer is None:
                raise ValueError("Выберите покупателя.")

            raw_variant_ids = request.form.getlist("item_variant_id")
            raw_quantities = request.form.getlist("item_quantity")
            if len(raw_variant_ids) != len(raw_quantities):
                raise ValueError("Некорректные данные формы.")

            items: list[tuple[int, int]] = []
            for raw_variant, raw_quantity in zip(raw_variant_ids, raw_quantities):
                raw_variant = (raw_variant or "").strip()
                raw_quantity = (raw_quantity or "").strip()
                if not raw_variant:
                    continue
                if not raw_quantity:
                    raise ValueError("Укажите количество в каждой строке.")
                variant_id = parse_positive_int(raw_variant, "вариант товара")
                quantity = parse_positive_int(raw_quantity, "количество", maximum=1_000_000)
                items.append((variant_id, quantity))

            if not items and not current_cart_items:
                raise ValueError("Добавьте хотя бы одну позицию в заказ.")

            service_id = parse_positive_int(request.form.get("delivery_service_id"), "служба доставки")
            address = form_text("shipping_address", "адрес доставки", max_length=500)
            payment_method = form_text("payment_method", "способ оплаты")
            if payment_method not in PAYMENT_METHODS:
                raise ValueError("Выбран неизвестный способ оплаты.")

            with db.transaction():
                cart = db.execute(
                    "SELECT cart_id FROM carts WHERE fk_consumer = %s AND converted_at IS NULL FOR UPDATE",
                    (selected_consumer["consumer_id"],),
                ).fetchone()
                if cart is None:
                    cart = db.execute(
                        "INSERT INTO carts (fk_consumer) VALUES (%s) RETURNING cart_id",
                        (selected_consumer["consumer_id"],),
                    ).fetchone()
                for variant_id, quantity in items:
                    db.execute(
                        """
                        INSERT INTO cart_items (fk_cart, fk_variant, quantity)
                        VALUES (%s, %s, %s)
                        ON CONFLICT (fk_cart, fk_variant)
                        DO UPDATE SET quantity = cart_items.quantity + EXCLUDED.quantity
                        """,
                        (cart["cart_id"], variant_id, quantity),
                    )
                order_id = db.execute(
                    "SELECT create_order_from_cart(%s, %s, %s, %s, %s, %s) AS order_id",
                    (
                        selected_consumer["consumer_id"],
                        service_id,
                        address,
                        selected_consumer["phone"],
                        selected_consumer["email"],
                        payment_method,
                    ),
                ).fetchone()["order_id"]

            flash(f"Заказ №{order_id} оформлен; остаток зарезервирован на 30 минут.", "success")
            return redirect(url_for("order_detail", order_id=order_id))
        except ValueError as error:
            flash(str(error), "error")
        except psycopg.Error as error:
            app.logger.exception("Checkout database error", exc_info=error)
            first_line = str(error).splitlines()[0] if str(error) else "ошибка БД"
            flash(f"Операция отклонена базой данных: {first_line}", "error")

    consumers = db.execute(
        """
        SELECT consumer_id, first_name, last_name, email, phone, saved_address
        FROM consumers WHERE role = 'customer'
        ORDER BY last_name, first_name
        """
    ).fetchall()
    variants_list = db.execute(
        """
        SELECT pv.variant_id, pv.sku, pv.size, pv.color, pv.price,
               pv.stock_quantity - pv.reserved_quantity AS available,
               p.name AS product_name
        FROM product_variants pv JOIN products p ON p.product_id = pv.fk_product
        WHERE pv.stock_quantity > pv.reserved_quantity
        ORDER BY p.name, pv.size, pv.color
        """
    ).fetchall()
    services = db.execute("SELECT service_id, name FROM delivery_services ORDER BY name").fetchall()

    if request.method == "POST":
        raw_ids = request.form.getlist("item_variant_id")
        raw_qtys = request.form.getlist("item_quantity")
        form_items = list(zip(raw_ids, raw_qtys))
    else:
        form_items = []

    require_new_items = not current_cart_items
    if require_new_items and not form_items:
        form_items = [("", "1")]

    return render_template(
        "checkout.html",
        title="Оформить заказ",
        consumers=consumers,
        variants=variants_list,
        services=services,
        payment_methods=PAYMENT_METHODS,
        selected_consumer=selected_consumer,
        current_cart_items=current_cart_items,
        form_items=form_items,
        require_new_items=require_new_items,
    )


@app.post("/orders/<int:order_id>/pay")
def order_pay(order_id: int):
    with get_db().transaction():
        result = get_db().execute(
            """
            UPDATE orders
            SET status = 'paid', payment_status = 'completed', paid_at = CURRENT_TIMESTAMP
            WHERE order_id = %s AND status = 'pending'
            """,
            (order_id,),
        )
        if result.rowcount == 0:
            raise ValueError("Оплатить можно только существующий ожидающий заказ.")
    flash("Заказ отмечен как оплаченный.", "success")
    return redirect(url_for("order_detail", order_id=order_id))


@app.post("/orders/<int:order_id>/ship")
def order_ship(order_id: int):
    with get_db().transaction():
        result = get_db().execute(
            "UPDATE orders SET status = 'shipped' WHERE order_id = %s AND status = 'paid'",
            (order_id,),
        )
        if result.rowcount == 0:
            raise ValueError("Отгрузить можно только оплаченный заказ.")
    flash("Заказ отгружен; складской остаток списан триггером БД.", "success")
    return redirect(url_for("order_detail", order_id=order_id))


@app.post("/orders/<int:order_id>/deliver")
def order_deliver(order_id: int):
    with get_db().transaction():
        result = get_db().execute(
            """
            UPDATE orders SET status = 'delivered'
            WHERE order_id = %s AND status = 'shipped'
            """,
            (order_id,),
        )
        if result.rowcount == 0:
            raise ValueError("Завершить доставку можно только для отгруженного заказа.")
    flash("Заказ отмечен как доставленный.", "success")
    return redirect(url_for("order_detail", order_id=order_id))


@app.post("/orders/<int:order_id>/cancel")
def order_cancel(order_id: int):
    with get_db().transaction():
        get_db().execute("CALL cancel_order(%s)", (order_id,))
    flash("Заказ отменён; резерв освобождён процедурой БД.", "success")
    return redirect(url_for("order_detail", order_id=order_id))


@app.post("/orders/<int:order_id>/returns")
def return_create(order_id: int):
    try:
        variant_id = parse_positive_int(request.form.get("variant_id"), "вариант товара")
        quantity = parse_positive_int(
            request.form.get("quantity"), "количество", maximum=1_000_000
        )
        reason = form_text("reason", "причина", required=False)
        db = get_db()
        with db.transaction():
            order = db.execute(
                "SELECT status FROM orders WHERE order_id = %s FOR UPDATE",
                (order_id,),
            ).fetchone()
            if order is None:
                abort(404)
            if order["status"] != "delivered":
                raise ValueError("Создать заявку на возврат можно только по доставленному заказу.")
            db.execute(
                """
                INSERT INTO returns (fk_order, fk_variant, quantity, reason)
                VALUES (%s, %s, %s, %s)
                """,
                (order_id, variant_id, quantity, reason),
            )
        flash("Заявка на возврат создана.", "success")
    except ValueError as error:
        flash(str(error), "error")
    return redirect(url_for("order_detail", order_id=order_id))


@app.post("/returns/<int:return_id>/<action>")
def return_progress(return_id: int, action: str):
    transitions = {
        "approve": ("requested", "approved", "Заявка на возврат одобрена."),
        "receive": ("approved", "received", "Возвращённый товар отмечен как полученный."),
        "complete": ("received", "completed", "Возврат завершён; товар возвращён на склад."),
    }
    transition = transitions.get(action)
    if transition is None:
        abort(404)
    expected_status, new_status, message = transition
    with get_db().transaction():
        return_row = get_db().execute(
            "SELECT fk_order FROM returns WHERE return_id = %s FOR UPDATE",
            (return_id,),
        ).fetchone()
        if return_row is None:
            abort(404)
        result = get_db().execute(
            """
            UPDATE returns
            SET status = %s,
                resolved_at = CASE
                    WHEN %s = 'completed' THEN CURRENT_TIMESTAMP
                    ELSE resolved_at
                END
            WHERE return_id = %s AND status = %s
            """,
            (new_status, new_status, return_id, expected_status),
        )
        if result.rowcount == 0:
            raise ValueError(
                f"Нельзя перевести возврат из статуса, отличного от {expected_status}."
            )
    flash(message, "success")
    return redirect(url_for("order_detail", order_id=return_row["fk_order"]))


@app.get("/reports")
def reports():
    db = get_db()
    query_ids = list(REPORT_QUERIES.keys())
    selected_id = request.args.get("run")

    result_columns: list[str] = []
    result_rows: list[dict[str, Any]] = []
    total_rows = 0
    truncated = False
    error: str | None = None
    ran = False

    if selected_id:
        sql = REPORT_QUERIES.get(selected_id)
        if sql is None:
            error = "Отчёт не найден."
        else:
            ran = True
            try:
                cur = db.execute(sql)
                fetched = cur.fetchall()
                result_columns = [col.name for col in cur.description] if cur.description else []
                total_rows = len(fetched)
                if total_rows > MAX_REPORT_ROWS:
                    result_rows = fetched[:MAX_REPORT_ROWS]
                    truncated = True
                else:
                    result_rows = fetched
            except psycopg.Error as error_obj:
                app.logger.exception("Report query %s failed", selected_id, exc_info=error_obj)
                first_line = str(error_obj).splitlines()[0] if str(error_obj) else "ошибка БД"
                error = first_line

    return render_template(
        "reports.html",
        title="Отчёты",
        query_ids=query_ids,
        selected_id=selected_id if ran else None,
        result_columns=result_columns,
        result_rows=result_rows,
        total_rows=total_rows,
        truncated=truncated,
        error=error,
    )


@app.get("/health")
def health() -> tuple[dict[str, str], int]:
    get_db().execute("SELECT 1")
    return {"status": "ok"}, 200


@app.errorhandler(ValueError)
def handle_validation_error(error: ValueError) -> tuple[str, int]:
    return (
        render_template(
            "error.html", title="Операция не выполнена", message=str(error)
        ),
        400,
    )


if __name__ == "__main__":
    app.run(
        host=os.environ.get("APP_HOST", "127.0.0.1"),
        port=int(os.environ.get("APP_PORT", "5000")),
        debug=os.environ.get("APP_DEBUG", "false").lower() == "true",
    )
