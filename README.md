# Информационная система интернет-магазина одежды

PostgreSQL 16 + веб-приложение Flask.

## Требования

- Docker Desktop (Docker Compose v2)
- Либо локально: PostgreSQL 16, Python 3.10+, `psql`

## Быстрый запуск (Docker Compose)

1. Создать `.env` в корне проекта (по примеру `.env.example`):

```env
POSTGRES_DB=bd_course
POSTGRES_USER=postgres
POSTGRES_PASSWORD=postgres
BD_APP_PASSWORD=bd_app_password
SESSION_SECRET=change-me-in-production
APPLY_SCALE=1
```

`APPLY_SCALE=1` загружает базовый seed и масштабный набор (`data/scale_data.sql`, 100k+ строк, 2–5 минут).  
`APPLY_SCALE=0` — только базовый seed (`data/data.sql`).

2. Запуск:

```powershell
docker compose up -d --build
```

3. Проверка:

```powershell
docker compose ps
docker compose logs db
Invoke-RestMethod http://localhost:5000/health
```

Ожидаемо: `db` — healthy, `webapp` — Up, `/health` → `{"status":"ok"}`.  
Приложение: `http://localhost:5000`.

Остановка и полный сброс БД:

```powershell
docker compose down
docker compose down -v
```

## Ручное развёртывание БД (psql)

Порядок применения:

```powershell
psql -U postgres -d bd_course -f schema.sql
psql -U postgres -d bd_course -f data/data.sql
# опционально, для benchmark:
psql -U postgres -d bd_course -f data/scale_data.sql
psql -U postgres -d bd_course -f functions_procedures/f1.sql
psql -U postgres -d bd_course -f functions_procedures/p1.sql
psql -U postgres -d bd_course -f triggers/triggers.sql
psql -U postgres -d bd_course -f audit.sql
psql -U postgres -d bd_course -f views/v_product_variants.sql
psql -U postgres -d bd_course -f views/v_orders_list.sql
psql -U postgres -d bd_course -f views/v_order_items.sql
psql -U postgres -d bd_course -f views/mv_product_sales_stats.sql
psql -U postgres -d bd_course -f idx_constraint.sql
# опционально:
psql -U postgres -d bd_course -f performance/indexes.sql
psql -U postgres -d bd_course -f webapp/grant_app_role.sql
```

Задать пароль роли приложения:

```sql
ALTER ROLE bd_app WITH PASSWORD 'bd_app_password';
```

Обновить материализованное представление:

```sql
SELECT refresh_product_sales_stats();
```

> `scale_data.sql` применяется до триггеров: скрипт вставляет записи `orders`/`status_history` напрямую, и при активном триггере `trg_orders_status_history` возможны дубли.

## Запуск веб-приложения вручную

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r webapp/requirements.txt
```

Переменные окружения (PowerShell):

```powershell
$env:PGHOST = "127.0.0.1"
$env:PGPORT = "5432"
$env:PGDATABASE = "bd_course"
$env:PGUSER = "bd_app"
$env:PGPASSWORD = "bd_app_password"
$env:SESSION_SECRET = "change-me-in-production"
$env:APP_HOST = "127.0.0.1"
$env:APP_PORT = "5000"
```

Запуск:

```powershell
python webapp/app.py
```

> Шаблоны и статика должны находиться в `webapp/templates/` и `webapp/static/`.

## Тесты и проверки

### Автотесты БД (обёрнуты в `BEGIN ... ROLLBACK`)

```powershell
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f tests.sql
```

Ожидаемо: `All tests.sql tests passed. Database rolled back.`

### Модульные тесты Python

В Docker:

```powershell
docker compose exec webapp python -m unittest discover -s /app/tests -v
```

Локально:

```powershell
$env:PYTHONPATH = (Resolve-Path .\webapp).Path
python -m unittest discover -s .\webapp\tests -v
```

### Атомарность транзакций

```powershell
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f transactions/setup.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f transactions/atomicity.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f transactions/cleanup.sql
```

### Конкурентный доступ

Запустить в двух отдельных окнах:

```powershell
# Окно 1
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f transactions/session_a.sql
```

```powershell
# Окно 2 (в течение 20 секунд, пока первая сессия удерживает транзакцию)
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f transactions/session_b.sql
```

После — очистка:

```powershell
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f transactions/cleanup.sql
```

### Бенчмарк и `EXPLAIN (ANALYZE, BUFFERS)`

Требует масштабный набор (`data/scale_data.sql`, ≥100 000 строк):

```powershell
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f performance/benchmark.sql
```

Скрипт снимает индексы, снимает baseline, подключает `performance/indexes.sql` и снимает optimized-планы.

### Аналитические запросы

```powershell
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/q01.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/q02.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/q03.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/q04.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/q05.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/q06.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/q07.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/q08.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/complex1.sql
psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f queries/complex2.sql
```

## Миграция и пакетная загрузка

- `migration.sql` — предусмотренная миграция (таблицы `promo_codes`, `promo_code_usages`, поле `orders.discount_amount`). В базовом развёртывании не применяется; `queries/q09migration.sql` относится к ней и на базовой БД не запускается.
- `data/bulk_load.sql` — демонстрация пакетной загрузки `product_variants` через staging-таблицу с валидацией и обработкой ошибок. Применяется отдельно, после основной схемы.

## Вклад участников команды

| Участник | Индивидуальный вклад |
|---|---|
| Лукашов А.Е. | Анализ предметной области; оформление модели и её обоснования; тестовые данные; представления; транзакционные и конкурентные сценарии; анализ производительности и оптимизация; веб-приложение и интеграция с PostgreSQL; создание документации. |
| Маркелов А.В. | Анализ предметной области; проектирование ER-модели и схемы; функции, процедура и триггеры; ограничения и миграции; аналитические запросы; аудит; анализ производительности; тестирование, контейнерный запуск; доработка веб-приложения; создание документации. |

## Структура репозитория

```text
.
├── schema.sql                     — базовая схема (13 таблиц)
├── idx_constraint.sql             — partial unique index на carts
├── audit.sql                      — audit_log + триггеры аудита
├── migration.sql                  — миграция промокодов (не применяется по умолчанию)
├── tests.sql                      — SQL-автотесты
├── docker-compose.yml
├── .env.example
├── ER_project.png
├── init/                          — SQL-скрипты инициализации для Docker
├── data/
│   ├── data.sql                   — базовый seed
│   ├── scale_data.sql             — масштабный набор (≥100k)
│   └── bulk_load.sql              — пакетная загрузка product_variants
├── functions_procedures/
│   ├── f1.sql                     — create_order_from_cart
│   └── p1.sql                     — cancel_order
├── triggers/
│   └── triggers.sql               — бизнес-триггеры
├── views/
│   ├── v_product_variants.sql
│   ├── v_orders_list.sql
│   ├── v_order_items.sql
│   └── mv_product_sales_stats.sql — MATERIALIZED VIEW + refresh_product_sales_stats()
├── queries/
│   ├── q01.sql … q08.sql
│   ├── complex1.sql, complex2.sql
│   └── q09migration.sql
├── transactions/
│   ├── setup.sql, atomicity.sql, cleanup.sql
│   └── session_a.sql, session_b.sql
├── performance/
│   ├── benchmark.sql
│   └── indexes.sql
└── webapp/
    ├── app.py
    ├── Dockerfile
    ├── requirements.txt
    ├── grant_app_role.sql
    ├── templates/
    ├── static/
    └── tests/test_helpers.py
```

## Полезные команды Docker

- Логи БД: `docker compose logs -f db`
- Логи webapp: `docker compose logs -f webapp`
- psql внутри контейнера: `docker compose exec db psql -U postgres -d bd_course`
- Запуск SQL-файла в контейнере: `docker compose exec -T db psql -v ON_ERROR_STOP=1 -U postgres -d bd_course -f /repo/tests.sql`
- Пересобрать только webapp: `docker compose up -d --build webapp`