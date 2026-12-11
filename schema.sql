-- =====================================================================
--  Семестровая работа «Базы данных»: сеть кофеен
--  schema.sql — таблицы, ограничения, индексы, представления,
--               хранимые функции и триггер (PostgreSQL 14+)
--
--  Скрипт рассчитан на запуск в пустой базе:
--    createdb coffee_shop
--    psql -d coffee_shop -f schema.sql
-- =====================================================================


-- =====================================================================
-- 1. СПРАВОЧНИКИ (НСИ)
-- =====================================================================

-- Точки сети. Точек мало, поэтому SMALLINT.
CREATE TABLE locations (
    id          SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(100) NOT NULL UNIQUE,
    address     VARCHAR(255) NOT NULL,
    phone       VARCHAR(20),
    opened_on   DATE         NOT NULL,
    closed_on   DATE,
    is_active   BOOLEAN      NOT NULL DEFAULT TRUE,
    CONSTRAINT chk_locations_dates  CHECK (closed_on IS NULL OR closed_on >= opened_on),
    CONSTRAINT chk_locations_closed CHECK (is_active OR closed_on IS NOT NULL)
);

-- Должности: ставка и права в системе.
CREATE TABLE positions (
    id                 SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title              VARCHAR(60)  NOT NULL UNIQUE,
    hourly_rate        NUMERIC(8,2) NOT NULL,
    can_take_orders    BOOLEAN      NOT NULL DEFAULT FALSE,  -- может пробивать заказы
    can_manage_prices  BOOLEAN      NOT NULL DEFAULT FALSE,  -- может менять цены меню
    CONSTRAINT chk_positions_rate CHECK (hourly_rate > 0)
);

-- Категории меню.
CREATE TABLE menu_categories (
    id           SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name         VARCHAR(60) NOT NULL UNIQUE,
    sort_order   SMALLINT    NOT NULL DEFAULT 100,
    is_beverage  BOOLEAN     NOT NULL DEFAULT TRUE,
    CONSTRAINT chk_menu_categories_sort CHECK (sort_order >= 0)
);

-- Уровни программы лояльности: от суммы покупок зависит процент кешбэка бонусами.
CREATE TABLE loyalty_tiers (
    id            SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name          VARCHAR(30)   NOT NULL UNIQUE,
    min_spent     NUMERIC(10,2) NOT NULL UNIQUE,
    cashback_pct  NUMERIC(4,2)  NOT NULL,
    CONSTRAINT chk_loyalty_tiers_min_spent CHECK (min_spent >= 0),
    CONSTRAINT chk_loyalty_tiers_cashback  CHECK (cashback_pct BETWEEN 0 AND 30)
);

-- Единицы измерения ингредиентов (г, мл, шт).
CREATE TABLE units (
    id    SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code  VARCHAR(5)  NOT NULL UNIQUE,  -- короткое обозначение: 'г', 'мл', 'шт'
    name  VARCHAR(30) NOT NULL UNIQUE   -- полное название: 'грамм'
);

-- Ингредиенты (сырьё).
CREATE TABLE ingredients (
    id             INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name           VARCHAR(100)  NOT NULL UNIQUE,
    unit_id        SMALLINT      NOT NULL REFERENCES units (id) ON DELETE RESTRICT,
    cost_per_unit  NUMERIC(10,4) NOT NULL,          -- ₽ за одну единицу (1 г / 1 мл / 1 шт)
    min_stock      NUMERIC(12,3) NOT NULL DEFAULT 0, -- порог «заканчивается»
    is_deleted     BOOLEAN       NOT NULL DEFAULT FALSE,
    CONSTRAINT chk_ingredients_cost      CHECK (cost_per_unit >= 0),
    CONSTRAINT chk_ingredients_min_stock CHECK (min_stock >= 0)
);

-- Модификаторы: доп. шот, сироп, альтернативное молоко...
-- Модификатор может расходовать ингредиент со склада.
CREATE TABLE modifiers (
    id              INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name            VARCHAR(60)  NOT NULL UNIQUE,
    price           NUMERIC(8,2) NOT NULL DEFAULT 0,
    ingredient_id   INTEGER REFERENCES ingredients (id) ON DELETE RESTRICT,
    ingredient_qty  NUMERIC(8,3),
    is_deleted      BOOLEAN      NOT NULL DEFAULT FALSE,
    CONSTRAINT chk_modifiers_price CHECK (price >= 0),
    -- ингредиент и его количество задаются только вместе
    CONSTRAINT chk_modifiers_ingredient CHECK (
        (ingredient_id IS NULL AND ingredient_qty IS NULL)
        OR (ingredient_id IS NOT NULL AND ingredient_qty > 0)
    )
);


-- =====================================================================
-- 2. ОСНОВНЫЕ СУЩНОСТИ
-- =====================================================================

CREATE TABLE employees (
    id                INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name         VARCHAR(150) NOT NULL,
    phone             VARCHAR(20)  NOT NULL UNIQUE,
    pin_hash          VARCHAR(100) NOT NULL,  -- хэш PIN-кода для входа в кассу
    position_id       SMALLINT     NOT NULL REFERENCES positions (id) ON DELETE RESTRICT,
    home_location_id  SMALLINT     NOT NULL REFERENCES locations (id) ON DELETE RESTRICT,
    hired_on          DATE         NOT NULL DEFAULT CURRENT_DATE,
    fired_on          DATE,
    is_deleted        BOOLEAN      NOT NULL DEFAULT FALSE,
    CONSTRAINT chk_employees_dates CHECK (fired_on IS NULL OR fired_on >= hired_on)
);

-- Клиенты с картой лояльности.
-- Бонусный баланс НЕ хранится: он вычисляется по bonus_transactions (3НФ).
CREATE TABLE customers (
    id             INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    card_no        VARCHAR(16)  NOT NULL UNIQUE,
    full_name      VARCHAR(150) NOT NULL,
    phone          VARCHAR(20)  NOT NULL UNIQUE,
    email          VARCHAR(254),
    birth_date     DATE,
    tier_id        SMALLINT     NOT NULL DEFAULT 1 REFERENCES loyalty_tiers (id) ON DELETE RESTRICT,
    registered_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    is_deleted     BOOLEAN      NOT NULL DEFAULT FALSE,
    CONSTRAINT chk_customers_birth CHECK (birth_date IS NULL OR birth_date >= DATE '1900-01-01')
);

-- Позиция меню («Капучино»).
CREATE TABLE menu_items (
    id           INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category_id  SMALLINT     NOT NULL REFERENCES menu_categories (id) ON DELETE RESTRICT,
    name         VARCHAR(100) NOT NULL UNIQUE,
    description  VARCHAR(500),
    is_deleted   BOOLEAN      NOT NULL DEFAULT FALSE
);

-- Вариант позиции = то, что реально продаётся («Капучино 300 мл»).
-- У каждого варианта своя цена, артикул и техкарта.
CREATE TABLE menu_item_variants (
    id            INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    menu_item_id  INTEGER      NOT NULL REFERENCES menu_items (id) ON DELETE RESTRICT,
    size_label    VARCHAR(10)  NOT NULL,        -- 'S', 'M', 'L', 'шт'
    volume_ml     SMALLINT,                     -- NULL для еды
    price         NUMERIC(8,2) NOT NULL,        -- текущая цена
    sku           VARCHAR(20)  NOT NULL UNIQUE, -- артикул
    is_available  BOOLEAN      NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_variants_item_size UNIQUE (menu_item_id, size_label),
    CONSTRAINT chk_variants_price  CHECK (price > 0),
    CONSTRAINT chk_variants_volume CHECK (volume_ml IS NULL OR volume_ml BETWEEN 20 AND 1000)
);


-- =====================================================================
-- 3. СВЯЗУЮЩИЕ ТАБЛИЦЫ M:M (естественный составной PK)
-- =====================================================================

-- Техкарта: сколько ингредиента уходит на один вариант.
CREATE TABLE recipe_items (
    variant_id     INTEGER       NOT NULL REFERENCES menu_item_variants (id) ON DELETE RESTRICT,
    ingredient_id  INTEGER       NOT NULL REFERENCES ingredients (id) ON DELETE RESTRICT,
    quantity       NUMERIC(8,3)  NOT NULL,
    PRIMARY KEY (variant_id, ingredient_id),
    CONSTRAINT chk_recipe_quantity CHECK (quantity > 0)
);

-- Какие модификаторы допустимы для позиции меню.
CREATE TABLE menu_item_modifiers (
    menu_item_id  INTEGER NOT NULL REFERENCES menu_items (id) ON DELETE RESTRICT,
    modifier_id   INTEGER NOT NULL REFERENCES modifiers (id) ON DELETE RESTRICT,
    PRIMARY KEY (menu_item_id, modifier_id)
);

-- Текущий остаток ингредиента на складе точки.
CREATE TABLE location_stock (
    location_id    SMALLINT      NOT NULL REFERENCES locations (id) ON DELETE RESTRICT,
    ingredient_id  INTEGER       NOT NULL REFERENCES ingredients (id) ON DELETE RESTRICT,
    quantity       NUMERIC(12,3) NOT NULL DEFAULT 0,
    updated_at     TIMESTAMPTZ   NOT NULL DEFAULT now(),
    PRIMARY KEY (location_id, ingredient_id),
    CONSTRAINT chk_location_stock_qty CHECK (quantity >= 0)
);


-- =====================================================================
-- 4. ТРАНЗАКЦИОННЫЕ ТАБЛИЦЫ (факты и события)
-- =====================================================================

-- Смена сотрудника на точке.
CREATE TABLE shifts (
    id           INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_id  INTEGER     NOT NULL REFERENCES employees (id) ON DELETE RESTRICT,
    location_id  SMALLINT    NOT NULL REFERENCES locations (id) ON DELETE RESTRICT,
    starts_at    TIMESTAMPTZ NOT NULL,
    ends_at      TIMESTAMPTZ NOT NULL,
    status       VARCHAR(10) NOT NULL DEFAULT 'planned',
    CONSTRAINT chk_shifts_interval CHECK (ends_at > starts_at),
    CONSTRAINT chk_shifts_length   CHECK (ends_at - starts_at <= INTERVAL '14 hours'),
    CONSTRAINT chk_shifts_status   CHECK (status IN ('planned', 'open', 'closed', 'missed'))
);

-- Номер чека генерируется из отдельной последовательности: ORD-000001.
CREATE SEQUENCE order_no_seq;

-- Заказ. Точка и кассир определяются через смену (не дублируем — 3НФ).
-- Сумма заказа не хранится: считается по строкам в v_order_totals.
CREATE TABLE orders (
    id              INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_no        VARCHAR(20)   NOT NULL UNIQUE
                    DEFAULT ('ORD-' || lpad(nextval('order_no_seq')::TEXT, 6, '0')),
    shift_id        INTEGER       NOT NULL REFERENCES shifts (id) ON DELETE RESTRICT,
    customer_id     INTEGER       REFERENCES customers (id) ON DELETE RESTRICT, -- NULL = гость без карты
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT now(),
    paid_at         TIMESTAMPTZ,
    status          VARCHAR(10)   NOT NULL DEFAULT 'open',
    payment_method  VARCHAR(10),
    bonus_paid      NUMERIC(10,2) NOT NULL DEFAULT 0,  -- оплачено бонусами (1 бонус = 1 ₽)
    CONSTRAINT chk_orders_status   CHECK (status IN ('open', 'paid', 'cancelled')),
    CONSTRAINT chk_orders_payment  CHECK (payment_method IN ('cash', 'card', 'sbp')),
    CONSTRAINT chk_orders_paid     CHECK (status <> 'paid' OR (paid_at IS NOT NULL AND payment_method IS NOT NULL)),
    CONSTRAINT chk_orders_paid_at  CHECK (paid_at IS NULL OR paid_at >= created_at),
    CONSTRAINT chk_orders_bonus    CHECK (bonus_paid >= 0),
    CONSTRAINT chk_orders_bonus_customer CHECK (bonus_paid = 0 OR customer_id IS NOT NULL)
);

-- Строка заказа. unit_price — СНИМОК цены на момент продажи (заполняет триггер).
CREATE TABLE order_items (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id    INTEGER      NOT NULL REFERENCES orders (id) ON DELETE RESTRICT,
    variant_id  INTEGER      NOT NULL REFERENCES menu_item_variants (id) ON DELETE RESTRICT,
    quantity    SMALLINT     NOT NULL DEFAULT 1,
    unit_price  NUMERIC(8,2) NOT NULL,
    CONSTRAINT chk_order_items_qty   CHECK (quantity BETWEEN 1 AND 50),
    CONSTRAINT chk_order_items_price CHECK (unit_price >= 0)
);

-- Модификаторы, выбранные в строке заказа. price — СНИМОК цены модификатора.
CREATE TABLE order_item_modifiers (
    order_item_id  BIGINT       NOT NULL REFERENCES order_items (id) ON DELETE RESTRICT,
    modifier_id    INTEGER      NOT NULL REFERENCES modifiers (id) ON DELETE RESTRICT,
    price          NUMERIC(8,2) NOT NULL,
    PRIMARY KEY (order_item_id, modifier_id),
    CONSTRAINT chk_order_item_modifiers_price CHECK (price >= 0)
);

-- Движение бонусов. Баланс клиента = SUM(amount).
CREATE TABLE bonus_transactions (
    id           BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id  INTEGER       NOT NULL REFERENCES customers (id) ON DELETE RESTRICT,
    order_id     INTEGER       REFERENCES orders (id) ON DELETE RESTRICT,
    tx_type      VARCHAR(10)   NOT NULL,
    amount       NUMERIC(10,2) NOT NULL,
    created_at   TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CONSTRAINT chk_bonus_type   CHECK (tx_type IN ('accrual', 'redeem', 'expire', 'manual')),
    CONSTRAINT chk_bonus_amount CHECK (amount <> 0),
    -- знак суммы зависит от типа операции
    CONSTRAINT chk_bonus_sign CHECK (
        (tx_type = 'accrual' AND amount > 0)
        OR (tx_type IN ('redeem', 'expire') AND amount < 0)
        OR tx_type = 'manual'
    ),
    -- начисление и списание всегда привязаны к заказу
    CONSTRAINT chk_bonus_order CHECK (tx_type NOT IN ('accrual', 'redeem') OR order_id IS NOT NULL)
);

-- Складской документ: приход, акт списания или инвентаризация.
CREATE TABLE stock_documents (
    id           INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    doc_no       VARCHAR(20)  NOT NULL UNIQUE,
    location_id  SMALLINT     NOT NULL REFERENCES locations (id) ON DELETE RESTRICT,
    employee_id  INTEGER      NOT NULL REFERENCES employees (id) ON DELETE RESTRICT,
    doc_type     VARCHAR(10)  NOT NULL,
    status       VARCHAR(10)  NOT NULL DEFAULT 'draft',
    doc_date     DATE         NOT NULL DEFAULT CURRENT_DATE,
    posted_at    TIMESTAMPTZ,
    comment      VARCHAR(500),
    CONSTRAINT chk_stock_documents_type   CHECK (doc_type IN ('receipt', 'write_off', 'inventory')),
    CONSTRAINT chk_stock_documents_status CHECK (status IN ('draft', 'posted', 'cancelled')),
    CONSTRAINT chk_stock_documents_posted CHECK ((status = 'posted') = (posted_at IS NOT NULL))
);

-- Строки складского документа.
--   receipt   — quantity = сколько пришло;
--   write_off — quantity = сколько списано, reason обязателен;
--   inventory — quantity = фактически посчитано, expected_qty = по учёту.
-- ON DELETE CASCADE допустим: строки — детали документа, а физически удалять
-- разрешено только черновики (проведённые документы отменяются статусом).
CREATE TABLE stock_document_lines (
    id             INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    document_id    INTEGER       NOT NULL REFERENCES stock_documents (id) ON DELETE CASCADE,
    ingredient_id  INTEGER       NOT NULL REFERENCES ingredients (id) ON DELETE RESTRICT,
    quantity       NUMERIC(12,3) NOT NULL,
    expected_qty   NUMERIC(12,3),
    unit_cost      NUMERIC(10,4) NOT NULL,  -- СНИМОК себестоимости на дату документа
    reason         VARCHAR(20),
    CONSTRAINT uq_stock_lines_doc_ingredient UNIQUE (document_id, ingredient_id),
    CONSTRAINT chk_stock_lines_qty      CHECK (quantity >= 0),
    CONSTRAINT chk_stock_lines_expected CHECK (expected_qty IS NULL OR expected_qty >= 0),
    CONSTRAINT chk_stock_lines_cost     CHECK (unit_cost >= 0),
    CONSTRAINT chk_stock_lines_reason   CHECK (reason IN ('expired', 'damaged', 'spoiled', 'staff_meal', 'other'))
);

-- Журнал изменения цен (аудит). Пишется функцией change_variant_price.
CREATE TABLE price_history (
    id          INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    variant_id  INTEGER      NOT NULL REFERENCES menu_item_variants (id) ON DELETE RESTRICT,
    old_price   NUMERIC(8,2) NOT NULL,
    new_price   NUMERIC(8,2) NOT NULL,
    changed_by  INTEGER      NOT NULL REFERENCES employees (id) ON DELETE RESTRICT,
    changed_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    reason      VARCHAR(200),
    CONSTRAINT chk_price_history_diff  CHECK (old_price <> new_price),
    CONSTRAINT chk_price_history_price CHECK (old_price > 0 AND new_price > 0)
);


-- =====================================================================
-- 5. ИНДЕКСЫ
-- PostgreSQL не создаёт индексы на внешние ключи сам — добавляем
-- для колонок, по которым идут соединения и фильтры в отчётах.
-- =====================================================================

CREATE INDEX idx_employees_position     ON employees (position_id);
CREATE INDEX idx_employees_location     ON employees (home_location_id);
CREATE INDEX idx_ingredients_unit       ON ingredients (unit_id);
CREATE INDEX idx_customers_tier        ON customers (tier_id);
CREATE INDEX idx_menu_items_category    ON menu_items (category_id);
CREATE INDEX idx_variants_menu_item     ON menu_item_variants (menu_item_id);
CREATE INDEX idx_recipe_ingredient      ON recipe_items (ingredient_id);
CREATE INDEX idx_shifts_employee        ON shifts (employee_id, starts_at);
CREATE INDEX idx_shifts_location        ON shifts (location_id, starts_at);
CREATE INDEX idx_orders_shift           ON orders (shift_id);
CREATE INDEX idx_orders_customer        ON orders (customer_id);
CREATE INDEX idx_orders_paid_at         ON orders (paid_at);
CREATE INDEX idx_order_items_order      ON order_items (order_id);
CREATE INDEX idx_order_items_variant    ON order_items (variant_id);
CREATE INDEX idx_bonus_customer         ON bonus_transactions (customer_id);
CREATE INDEX idx_stock_docs_location    ON stock_documents (location_id, doc_date);
CREATE INDEX idx_stock_lines_ingredient ON stock_document_lines (ingredient_id);
CREATE INDEX idx_price_history_variant  ON price_history (variant_id, changed_at);

-- У сотрудника не может быть двух открытых смен одновременно.
CREATE UNIQUE INDEX uq_shifts_one_open_per_employee ON shifts (employee_id) WHERE status = 'open';


-- =====================================================================
-- 6. ТРИГГЕР: снимок цены и защита строк заказа
--
-- BEFORE INSERT OR UPDATE ON order_items:
--   * INSERT — подставляет в NEW.unit_price текущую цену варианта
--     (то, что передал клиент, игнорируется), проверяет, что позиция
--     не удалена и доступна к продаже;
--   * UPDATE — запрещает менять заказ, вариант и зафиксированную цену;
--   * в обоих случаях запрещает трогать заказ не в статусе 'open'.
-- Значения меняются только присваиванием в NEW.*, команд UPDATE внутри
-- нет, поэтому рекурсия невозможна.
-- =====================================================================

CREATE FUNCTION trg_order_items_before_write()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_status  orders.status%TYPE;
    v_price         menu_item_variants.price%TYPE;
    v_available     BOOLEAN;
    v_item_deleted  BOOLEAN;
    v_item_name     menu_items.name%TYPE;
BEGIN
    SELECT status INTO v_order_status
    FROM orders
    WHERE id = NEW.order_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Заказ с id=% не существует', NEW.order_id;
    END IF;

    IF v_order_status <> 'open' THEN
        RAISE EXCEPTION 'Заказ id=% в статусе "%": менять его позиции нельзя', NEW.order_id, v_order_status
            USING HINT = 'Изменять можно только открытый заказ (status = ''open'').';
    END IF;

    IF TG_OP = 'INSERT' THEN
        SELECT v.price, v.is_available, mi.is_deleted, mi.name
          INTO v_price, v_available, v_item_deleted, v_item_name
        FROM menu_item_variants v
        JOIN menu_items mi ON mi.id = v.menu_item_id
        WHERE v.id = NEW.variant_id;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Вариант меню с id=% не существует', NEW.variant_id;
        END IF;

        IF v_item_deleted THEN
            RAISE EXCEPTION 'Позиция "%" удалена из меню', v_item_name;
        END IF;

        IF NOT v_available THEN
            RAISE EXCEPTION 'Позиция "%" (вариант id=%) сейчас недоступна к продаже', v_item_name, NEW.variant_id;
        END IF;

        -- Снимок цены: фиксируем цену на момент продажи.
        NEW.unit_price := v_price;

    ELSIF TG_OP = 'UPDATE' THEN
        IF NEW.order_id <> OLD.order_id THEN
            RAISE EXCEPTION 'Нельзя перенести позицию id=% в другой заказ', OLD.id;
        END IF;

        IF NEW.variant_id <> OLD.variant_id THEN
            RAISE EXCEPTION 'Нельзя заменить товар в позиции id=%: удалите её и добавьте новую', OLD.id;
        END IF;

        IF NEW.unit_price <> OLD.unit_price THEN
            RAISE EXCEPTION 'Цена позиции id=% зафиксирована при продаже (% ₽) и не может быть изменена',
                OLD.id, OLD.unit_price;
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER order_items_before_write
BEFORE INSERT OR UPDATE ON order_items
FOR EACH ROW
EXECUTE FUNCTION trg_order_items_before_write();


-- =====================================================================
-- 7. ПРЕДСТАВЛЕНИЯ
-- =====================================================================

-- 7.0 Базовая витрина: суммы по каждому заказу.
-- Модификаторы предварительно агрегируются в CTE, поэтому строки
-- заказа не размножаются при соединении.
CREATE VIEW v_order_totals AS
WITH mods AS (
    SELECT order_item_id, SUM(price) AS mods_price
    FROM order_item_modifiers
    GROUP BY order_item_id
),
lines AS (
    SELECT oi.order_id,
           SUM(oi.quantity) AS items_count,
           SUM((oi.unit_price + COALESCE(m.mods_price, 0)) * oi.quantity) AS subtotal
    FROM order_items oi
    LEFT JOIN mods m ON m.order_item_id = oi.id
    GROUP BY oi.order_id
)
SELECT o.id                                   AS order_id,
       o.order_no,
       o.shift_id,
       o.customer_id,
       o.status,
       o.created_at,
       o.paid_at,
       o.payment_method,
       COALESCE(l.items_count, 0)             AS items_count,
       COALESCE(l.subtotal, 0)::NUMERIC(10,2) AS subtotal,
       o.bonus_paid,
       (COALESCE(l.subtotal, 0) - o.bonus_paid)::NUMERIC(10,2) AS amount_paid
FROM orders o
LEFT JOIN lines l ON l.order_id = o.id;


-- 7.1 АГРЕГИРУЮЩЕЕ: выручка по дням и точкам.
CREATE VIEW v_daily_revenue AS
SELECT t.paid_at::DATE            AS sale_date,
       l.id                       AS location_id,
       l.name                     AS location_name,
       COUNT(*)                   AS orders_count,
       SUM(t.items_count)         AS items_sold,
       SUM(t.subtotal)            AS gross_revenue,
       SUM(t.bonus_paid)          AS paid_by_bonuses,
       SUM(t.amount_paid)         AS cash_revenue,
       ROUND(AVG(t.subtotal), 2)  AS avg_check
FROM v_order_totals t
JOIN shifts s    ON s.id = t.shift_id
JOIN locations l ON l.id = s.location_id
WHERE t.status = 'paid'
GROUP BY t.paid_at::DATE, l.id, l.name;


-- 7.2 АНАЛИТИКА (JOIN 3+ таблиц): эффективность сотрудников.
-- employees → positions → locations + смены + заказы.
-- Смены и заказы — две ветви 1:M от сотрудника, поэтому каждая
-- агрегируется отдельно в CTE до соединения (нет декартова произведения).
CREATE VIEW v_employee_sales AS
WITH shift_stats AS (
    SELECT employee_id,
           COUNT(*) AS worked_shifts,
           SUM(EXTRACT(EPOCH FROM (ends_at - starts_at)) / 3600) AS worked_hours
    FROM shifts
    WHERE status IN ('open', 'closed')
    GROUP BY employee_id
),
order_stats AS (
    SELECT s.employee_id,
           COUNT(*)        AS orders_count,
           SUM(t.subtotal) AS revenue
    FROM v_order_totals t
    JOIN shifts s ON s.id = t.shift_id
    WHERE t.status = 'paid'
    GROUP BY s.employee_id
)
SELECT e.id                                  AS employee_id,
       e.full_name,
       p.title                               AS position,
       l.name                                AS home_location,
       COALESCE(ss.worked_shifts, 0)         AS worked_shifts,
       ROUND(COALESCE(ss.worked_hours, 0), 1) AS worked_hours,
       COALESCE(os.orders_count, 0)          AS orders_count,
       COALESCE(os.revenue, 0)               AS revenue,
       ROUND(os.revenue / NULLIF(ss.worked_hours, 0), 2) AS revenue_per_hour,
       ROUND(os.revenue / NULLIF(os.orders_count, 0), 2) AS avg_check
FROM employees e
JOIN positions p   ON p.id = e.position_id
JOIN locations l   ON l.id = e.home_location_id
LEFT JOIN shift_stats ss ON ss.employee_id = e.id
LEFT JOIN order_stats os ON os.employee_id = e.id
WHERE e.is_deleted = FALSE;


-- 7.3 ВЫЧИСЛЯЕМЫЕ ПОЛЯ: себестоимость и маржинальность меню.
CREATE VIEW v_menu_margin AS
WITH cost AS (
    SELECT ri.variant_id,
           SUM(ri.quantity * i.cost_per_unit) AS cost_price
    FROM recipe_items ri
    JOIN ingredients i ON i.id = ri.ingredient_id
    GROUP BY ri.variant_id
)
SELECT v.id                                         AS variant_id,
       v.sku,
       mi.name || ' ' || v.size_label               AS title,
       c.name                                       AS category,
       v.price,
       ROUND(COALESCE(cost.cost_price, 0), 2)       AS cost_price,
       ROUND(v.price - COALESCE(cost.cost_price, 0), 2) AS margin,
       ROUND((v.price - COALESCE(cost.cost_price, 0)) / v.price * 100, 1) AS margin_pct,
       ROUND(v.price / NULLIF(v.volume_ml, 0) * 100, 2) AS price_per_100ml,
       v.is_available
FROM menu_item_variants v
JOIN menu_items mi      ON mi.id = v.menu_item_id
JOIN menu_categories c  ON c.id = mi.category_id
LEFT JOIN cost          ON cost.variant_id = v.id
WHERE mi.is_deleted = FALSE;


-- 7.4 КОМПЛЕКСНАЯ ФИЛЬТРАЦИЯ: что пора заказывать.
-- Ингредиент закончился или ниже порога, точка работает, ингредиент
-- не удалён и реально используется в техкарте доступной позиции меню.
CREATE VIEW v_low_stock AS
SELECT l.id          AS location_id,
       l.name        AS location_name,
       i.id          AS ingredient_id,
       i.name        AS ingredient_name,
       u.code        AS unit,
       ls.quantity   AS in_stock,
       i.min_stock,
       i.min_stock - ls.quantity AS shortage,
       CASE
           WHEN ls.quantity = 0                 THEN 'out_of_stock'
           WHEN ls.quantity < i.min_stock * 0.5 THEN 'critical'
           ELSE 'low'
       END           AS stock_level,
       ls.updated_at
FROM location_stock ls
JOIN locations l   ON l.id = ls.location_id
JOIN ingredients i ON i.id = ls.ingredient_id
JOIN units u       ON u.id = i.unit_id
WHERE l.is_active = TRUE
  AND i.is_deleted = FALSE
  AND (ls.quantity = 0 OR ls.quantity < i.min_stock)
  AND (
        EXISTS (  -- входит в техкарту позиции, которая сейчас продаётся
            SELECT 1
            FROM recipe_items ri
            JOIN menu_item_variants v ON v.id = ri.variant_id
            JOIN menu_items mi        ON mi.id = v.menu_item_id
            WHERE ri.ingredient_id = i.id
              AND v.is_available = TRUE
              AND mi.is_deleted = FALSE
        )
        OR EXISTS (  -- или расходуется действующим модификатором
            SELECT 1
            FROM modifiers m
            WHERE m.ingredient_id = i.id
              AND m.is_deleted = FALSE
        )
  );


-- 7.5 БЕЗОПАСНАЯ ВИТРИНА: клиенты для показа на кассе/в приложении.
-- Скрыты телефон (только последние 4 цифры), email, дата рождения;
-- логически удалённые клиенты отсекаются.
CREATE VIEW v_customers_public AS
SELECT c.id                         AS customer_id,
       c.card_no,
       c.full_name,
       '*** ' || right(c.phone, 4)  AS phone_masked,
       t.name                       AS tier,
       t.cashback_pct,
       COALESCE(b.balance, 0)       AS bonus_balance,
       c.registered_at::DATE        AS member_since
FROM customers c
JOIN loyalty_tiers t ON t.id = c.tier_id
LEFT JOIN (
    SELECT customer_id, SUM(amount) AS balance
    FROM bonus_transactions
    GROUP BY customer_id
) b ON b.customer_id = c.id
WHERE c.is_deleted = FALSE;


-- =====================================================================
-- 8. ХРАНИМЫЕ ФУНКЦИИ
-- =====================================================================

-- ---------------------------------------------------------------------
-- 8.1 create_order — оформление и оплата заказа одной транзакцией.
--
-- p_items — JSON-массив позиций:
--   [{"variant_id": 3, "quantity": 2, "modifiers": [1, 4]}, ...]
--
-- Алгоритм:
--   1) проверка аргументов, смены, кассира, клиента и его бонусов;
--   2) INSERT orders;
--   3) INSERT order_items (цену ставит триггер) + order_item_modifiers
--      (снимок цены модификатора; модификатор должен быть разрешён);
--   4) списание ингредиентов по техкартам со склада точки;
--   5) списание и начисление бонусов (bonus_transactions);
--   6) перевод заказа в статус 'paid';
--   7) повышение уровня лояльности по сумме оплаченных заказов
--      (только вверх).
-- Любая ошибка откатывает все шаги. Возвращает id заказа.
-- ---------------------------------------------------------------------
CREATE FUNCTION create_order(
    p_shift_id        INTEGER,
    p_customer_id     INTEGER,
    p_items           JSONB,
    p_payment_method  VARCHAR,
    p_bonus_to_spend  NUMERIC DEFAULT 0
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_shift          shifts%ROWTYPE;
    v_order_id       orders.id%TYPE;
    v_order_item_id  order_items.id%TYPE;
    v_item           JSONB;
    v_variant_id     INTEGER;
    v_mod_id         INTEGER;
    v_need           RECORD;
    v_cashback_pct   loyalty_tiers.cashback_pct%TYPE;
    v_balance        NUMERIC(10,2) := 0;
    v_subtotal       NUMERIC(10,2);
    v_accrual        NUMERIC(10,2);
    v_total_spent    NUMERIC(12,2);
BEGIN
    -- ---------- 1. Валидация входных данных ----------
    IF p_items IS NULL OR jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Заказ должен содержать хотя бы одну позицию';
    END IF;

    IF p_payment_method IS NULL OR p_payment_method NOT IN ('cash', 'card', 'sbp') THEN
        RAISE EXCEPTION 'Неизвестный способ оплаты: %', COALESCE(p_payment_method, 'NULL')
            USING HINT = 'Допустимо: cash, card, sbp';
    END IF;

    p_bonus_to_spend := COALESCE(p_bonus_to_spend, 0);
    IF p_bonus_to_spend < 0 OR p_bonus_to_spend <> round(p_bonus_to_spend, 2) THEN
        RAISE EXCEPTION 'Некорректная сумма бонусов: %', p_bonus_to_spend;
    END IF;

    IF p_bonus_to_spend > 0 AND p_customer_id IS NULL THEN
        RAISE EXCEPTION 'Списать бонусы можно только у клиента с картой лояльности';
    END IF;

    SELECT * INTO v_shift FROM shifts WHERE id = p_shift_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Смена id=% не найдена', p_shift_id;
    END IF;
    IF v_shift.status <> 'open' THEN
        RAISE EXCEPTION 'Смена id=% не открыта (статус "%")', p_shift_id, v_shift.status;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM employees e
        JOIN positions p ON p.id = e.position_id
        WHERE e.id = v_shift.employee_id
          AND e.is_deleted = FALSE
          AND p.can_take_orders = TRUE
    ) THEN
        RAISE EXCEPTION 'Сотрудник смены id=% не имеет права принимать заказы', p_shift_id;
    END IF;

    IF p_customer_id IS NOT NULL THEN
        -- FOR UPDATE блокирует клиента: два параллельных заказа
        -- не смогут потратить одни и те же бонусы.
        SELECT t.cashback_pct INTO v_cashback_pct
        FROM customers c
        JOIN loyalty_tiers t ON t.id = c.tier_id
        WHERE c.id = p_customer_id AND c.is_deleted = FALSE
        FOR UPDATE OF c;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Клиент id=% не найден или удалён', p_customer_id;
        END IF;

        SELECT COALESCE(SUM(amount), 0) INTO v_balance
        FROM bonus_transactions
        WHERE customer_id = p_customer_id;
    END IF;

    -- ---------- 2. Шапка заказа ----------
    INSERT INTO orders (shift_id, customer_id)
    VALUES (p_shift_id, p_customer_id)
    RETURNING id INTO v_order_id;

    -- ---------- 3. Строки заказа и модификаторы ----------
    FOR v_item IN SELECT value FROM jsonb_array_elements(p_items) LOOP
        v_variant_id := (v_item ->> 'variant_id')::INTEGER;

        -- unit_price не передаём: его подставит триггер
        INSERT INTO order_items (order_id, variant_id, quantity)
        VALUES (v_order_id, v_variant_id, COALESCE((v_item ->> 'quantity')::SMALLINT, 1))
        RETURNING id INTO v_order_item_id;

        FOR v_mod_id IN
            SELECT value::INTEGER
            FROM jsonb_array_elements_text(COALESCE(v_item -> 'modifiers', '[]'::JSONB))
        LOOP
            INSERT INTO order_item_modifiers (order_item_id, modifier_id, price)
            SELECT v_order_item_id, m.id, m.price          -- снимок цены
            FROM modifiers m
            JOIN menu_item_variants v   ON v.id = v_variant_id
            JOIN menu_item_modifiers mm ON mm.menu_item_id = v.menu_item_id
                                       AND mm.modifier_id = m.id
            WHERE m.id = v_mod_id
              AND m.is_deleted = FALSE;

            IF NOT FOUND THEN
                RAISE EXCEPTION 'Модификатор id=% недоступен для варианта меню id=%', v_mod_id, v_variant_id;
            END IF;
        END LOOP;
    END LOOP;

    -- ---------- 4. Списание ингредиентов со склада точки ----------
    FOR v_need IN
        SELECT n.ingredient_id, i.name, u.code AS unit, SUM(n.qty) AS qty
        FROM (
            SELECT ri.ingredient_id, ri.quantity * oi.quantity AS qty
            FROM order_items oi
            JOIN recipe_items ri ON ri.variant_id = oi.variant_id
            WHERE oi.order_id = v_order_id
            UNION ALL
            SELECT m.ingredient_id, m.ingredient_qty * oi.quantity
            FROM order_items oi
            JOIN order_item_modifiers oim ON oim.order_item_id = oi.id
            JOIN modifiers m              ON m.id = oim.modifier_id
            WHERE oi.order_id = v_order_id
              AND m.ingredient_id IS NOT NULL
        ) n
        JOIN ingredients i ON i.id = n.ingredient_id
        JOIN units u       ON u.id = i.unit_id
        GROUP BY n.ingredient_id, i.name, u.code
    LOOP
        UPDATE location_stock
           SET quantity = quantity - v_need.qty,
               updated_at = now()
         WHERE location_id = v_shift.location_id
           AND ingredient_id = v_need.ingredient_id
           AND quantity >= v_need.qty;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Недостаточно ингредиента "%" на складе точки: нужно % %',
                v_need.name, v_need.qty, v_need.unit;
        END IF;
    END LOOP;

    -- ---------- 5. Бонусы ----------
    SELECT subtotal INTO v_subtotal FROM v_order_totals WHERE order_id = v_order_id;

    IF p_bonus_to_spend > 0 THEN
        IF p_bonus_to_spend > v_balance THEN
            RAISE EXCEPTION 'Недостаточно бонусов: доступно %, запрошено %', v_balance, p_bonus_to_spend;
        END IF;
        IF p_bonus_to_spend > v_subtotal * 0.5 THEN
            RAISE EXCEPTION 'Бонусами можно оплатить не более 50%% заказа (максимум % из %)',
                round(v_subtotal * 0.5, 2), v_subtotal;
        END IF;

        INSERT INTO bonus_transactions (customer_id, order_id, tx_type, amount)
        VALUES (p_customer_id, v_order_id, 'redeem', -p_bonus_to_spend);
    END IF;

    IF p_customer_id IS NOT NULL THEN
        -- кешбэк начисляется только на часть, оплаченную деньгами
        v_accrual := round((v_subtotal - p_bonus_to_spend) * v_cashback_pct / 100, 2);
        IF v_accrual > 0 THEN
            INSERT INTO bonus_transactions (customer_id, order_id, tx_type, amount)
            VALUES (p_customer_id, v_order_id, 'accrual', v_accrual);
        END IF;
    END IF;

    -- ---------- 6. Оплата ----------
    UPDATE orders
       SET status = 'paid',
           paid_at = now(),
           payment_method = p_payment_method,
           bonus_paid = p_bonus_to_spend
     WHERE id = v_order_id;

    -- ---------- 7. Повышение уровня лояльности ----------
    IF p_customer_id IS NOT NULL THEN
        SELECT COALESCE(SUM(t.subtotal), 0) INTO v_total_spent
        FROM v_order_totals t
        WHERE t.customer_id = p_customer_id AND t.status = 'paid';

        -- уровень только повышается: клиента, которому уровень
        -- присвоили вручную, функция не понизит
        UPDATE customers c
           SET tier_id = nt.id
          FROM (SELECT id, min_spent
                FROM loyalty_tiers
                WHERE min_spent <= v_total_spent
                ORDER BY min_spent DESC
                LIMIT 1) nt,
               loyalty_tiers ct
         WHERE c.id = p_customer_id
           AND ct.id = c.tier_id
           AND nt.min_spent > ct.min_spent;
    END IF;

    RETURN v_order_id;

EXCEPTION
    -- Ошибки, которые мы бросаем сами (RAISE EXCEPTION, SQLSTATE P0001),
    -- сюда не попадают и уходят наружу как есть. Здесь переводим
    -- системные ошибки в понятные сообщения. Всё, что функция успела
    -- вставить, откатывается автоматически.
    WHEN invalid_text_representation OR numeric_value_out_of_range THEN
        RAISE EXCEPTION 'Некорректный формат позиций заказа: %', SQLERRM;
    WHEN foreign_key_violation THEN
        RAISE EXCEPTION 'Ссылка на несуществующую запись: %', SQLERRM;
    WHEN unique_violation THEN
        RAISE EXCEPTION 'Один и тот же модификатор указан в позиции дважды';
    WHEN check_violation THEN
        RAISE EXCEPTION 'Нарушено ограничение данных: %', SQLERRM;
END;
$$;


-- ---------------------------------------------------------------------
-- 8.2 change_variant_price — изменение цены варианта меню с аудитом.
--
--   1) вариант существует и позиция не удалена (строка блокируется);
--   2) сотрудник существует и имеет право менять цены;
--   3) бизнес-правила: цена > 0, не больше 2 знаков после запятой,
--      отличается от текущей, меняется не более чем на ±50 %
--      и не ниже себестоимости по техкарте;
--   4) UPDATE + запись в price_history;
--   5) возврат обновлённой строки.
-- Уже проданные позиции не меняются: у них своя цена-снимок.
-- ---------------------------------------------------------------------
CREATE FUNCTION change_variant_price(
    p_variant_id   INTEGER,
    p_new_price    NUMERIC,
    p_employee_id  INTEGER,
    p_reason       VARCHAR DEFAULT NULL
)
RETURNS menu_item_variants
LANGUAGE plpgsql
AS $$
DECLARE
    v_old       menu_item_variants%ROWTYPE;
    v_new       menu_item_variants%ROWTYPE;
    v_cost      NUMERIC(10,2);
    v_deleted   BOOLEAN;
BEGIN
    -- 1. Существование записи
    SELECT * INTO v_old
    FROM menu_item_variants
    WHERE id = p_variant_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Вариант меню id=% не найден', p_variant_id;
    END IF;

    SELECT is_deleted INTO v_deleted FROM menu_items WHERE id = v_old.menu_item_id;
    IF v_deleted THEN
        RAISE EXCEPTION 'Позиция меню удалена, менять цену нельзя';
    END IF;

    -- 2. Права сотрудника
    IF NOT EXISTS (
        SELECT 1
        FROM employees e
        JOIN positions p ON p.id = e.position_id
        WHERE e.id = p_employee_id
          AND e.is_deleted = FALSE
          AND p.can_manage_prices = TRUE
    ) THEN
        RAISE EXCEPTION 'Сотрудник id=% не найден или не может менять цены', p_employee_id;
    END IF;

    -- 3. Бизнес-правила
    IF p_new_price IS NULL OR p_new_price <= 0 THEN
        RAISE EXCEPTION 'Цена должна быть больше нуля';
    END IF;

    IF p_new_price <> round(p_new_price, 2) THEN
        RAISE EXCEPTION 'Цена указывается с точностью до копеек: %', p_new_price;
    END IF;

    IF p_new_price = v_old.price THEN
        RAISE EXCEPTION 'Новая цена совпадает с текущей (% ₽)', v_old.price;
    END IF;

    IF p_new_price > v_old.price * 1.5 OR p_new_price < v_old.price * 0.5 THEN
        RAISE EXCEPTION 'Цена меняется более чем на 50%%: было %, предлагается %', v_old.price, p_new_price
            USING HINT = 'Крупные изменения проводите в несколько этапов.';
    END IF;

    SELECT COALESCE(SUM(ri.quantity * i.cost_per_unit), 0) INTO v_cost
    FROM recipe_items ri
    JOIN ingredients i ON i.id = ri.ingredient_id
    WHERE ri.variant_id = p_variant_id;

    IF p_new_price < v_cost THEN
        RAISE EXCEPTION 'Цена % ниже себестоимости по техкарте (%)', p_new_price, v_cost;
    END IF;

    -- 4. Изменение и аудит
    UPDATE menu_item_variants
       SET price = p_new_price
     WHERE id = p_variant_id
    RETURNING * INTO v_new;

    INSERT INTO price_history (variant_id, old_price, new_price, changed_by, reason)
    VALUES (p_variant_id, v_old.price, v_new.price, p_employee_id, p_reason);

    -- 5. Возврат обновлённых данных
    RETURN v_new;
END;
$$;
