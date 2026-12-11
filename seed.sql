-- =====================================================================
--  seed.sql — генерация тестовых данных для сети кофеен.
--
--  Запускается один раз на чистой базе ПОСЛЕ schema.sql:
--    psql -d coffee_shop -f schema.sql
--    psql -d coffee_shop -f seed.sql
--
--  Справочники заполняются обычными INSERT. История продаж
--  (01.12–10.12.2026) создаётся вызовами create_order, то есть
--  проходит через хранимую функцию и триггер, как в реальной кассе.
--  Генератор случайных чисел зафиксирован (setseed), поэтому при
--  каждом запуске получаются одни и те же данные.
--
--  Из этой базы снимается дамп data.sql (pg_dump --data-only).
-- =====================================================================

\set ON_ERROR_STOP on
BEGIN;

-- ---------------------------------------------------------------------
-- Справочники
-- ---------------------------------------------------------------------

INSERT INTO units (code, name) VALUES
    ('г',  'грамм'),
    ('мл', 'миллилитр'),
    ('шт', 'штука');

INSERT INTO locations (name, address, phone, opened_on, closed_on, is_active) VALUES
    ('Центр',       'ул. Пушкина, 12',             '+74951110001', '2023-05-20', NULL,         TRUE),
    ('Университет', 'пр. Ленинский, 48, корп. 2',   '+74951110002', '2024-02-15', NULL,         TRUE),
    ('Технопарк',   'ул. Инженерная, 7, 1 этаж',    '+74951110003', '2025-04-01', NULL,         TRUE),
    ('Вокзал',      'пл. Привокзальная, 1, павильон 5', '+74951110004', '2024-03-01', '2025-09-30', FALSE);

INSERT INTO positions (title, hourly_rate, can_take_orders, can_manage_prices) VALUES
    ('Бариста-стажёр',     220.00, TRUE,  FALSE),
    ('Бариста',            280.00, TRUE,  FALSE),
    ('Старший бариста',    330.00, TRUE,  FALSE),
    ('Управляющий точкой', 450.00, TRUE,  TRUE),
    ('Кладовщик',          260.00, FALSE, FALSE);

INSERT INTO menu_categories (name, sort_order, is_beverage) VALUES
    ('Классический кофе',  10, TRUE),
    ('Авторские напитки',  20, TRUE),
    ('Чай',                30, TRUE),
    ('Холодные напитки',   40, TRUE),
    ('Выпечка',            50, FALSE),
    ('Десерты',            60, FALSE);

INSERT INTO loyalty_tiers (name, min_spent, cashback_pct) VALUES
    ('Базовый',      0.00,  3.00),
    ('Серебро',   2000.00,  5.00),
    ('Золото',    5000.00,  7.00),
    ('Платина',  12000.00, 10.00);

INSERT INTO ingredients (name, unit_id, cost_per_unit, min_stock, is_deleted) VALUES
    ('Эспрессо-смесь (зерно)',      1,  2.2000,  2000, FALSE),  -- 1
    ('Зерно для фильтра',           1,  2.8000,  1000, FALSE),  -- 2
    ('Молоко 3,2%',                 2,  0.0950, 10000, FALSE),  -- 3
    ('Молоко овсяное',              2,  0.2800,  3000, FALSE),  -- 4
    ('Сливки 10%',                  2,  0.1800,  2000, FALSE),  -- 5
    ('Сироп ванильный',             2,  0.9000,   500, FALSE),  -- 6
    ('Сироп карамельный',           2,  0.9000,   500, FALSE),  -- 7
    ('Сироп лесной орех',           2,  0.9500,   500, FALSE),  -- 8
    ('Какао-порошок',               1,  1.1000,   500, FALSE),  -- 9
    ('Матча',                       1, 12.0000,   100, FALSE),  -- 10
    ('Чай чёрный листовой',         1,  3.0000,   200, FALSE),  -- 11
    ('Чай зелёный листовой',        1,  3.5000,   200, FALSE),  -- 12
    ('Лёд пищевой',                 1,  0.0100,  5000, FALSE),  -- 13
    ('Стакан 300 мл с крышкой',     3,  6.5000,   200, FALSE),  -- 14
    ('Стакан 400 мл с крышкой',     3,  7.5000,   200, FALSE),  -- 15
    ('Круассан (заготовка)',        3, 45.0000,    20, FALSE),  -- 16
    ('Чизкейк Нью-Йорк, порция',    3, 95.0000,    10, FALSE),  -- 17
    ('Лимон',                       3, 15.0000,    10, FALSE),  -- 18
    ('Сироп мятный',                2,  0.9000,   200, TRUE);   -- 19 снят с закупки

INSERT INTO modifiers (name, price, ingredient_id, ingredient_qty, is_deleted) VALUES
    ('Дополнительный шот',   60.00,    1,   9.000, FALSE),  -- 1
    ('Сироп ванильный',      50.00,    6,  20.000, FALSE),  -- 2
    ('Сироп карамельный',    50.00,    7,  20.000, FALSE),  -- 3
    ('Сироп лесной орех',    50.00,    8,  20.000, FALSE),  -- 4
    ('Овсяное молоко',       70.00,    4, 200.000, FALSE),  -- 5
    ('Корица',                0.00, NULL,    NULL, FALSE),  -- 6 расход не учитываем
    ('Сироп мятный',         50.00,   19,  20.000, TRUE),   -- 7 снят с продажи
    ('Подогреть',             0.00, NULL,    NULL, FALSE),  -- 8
    ('Долька лимона',        30.00,   18,   0.250, FALSE);  -- 9

-- ---------------------------------------------------------------------
-- Меню
-- ---------------------------------------------------------------------

INSERT INTO menu_items (category_id, name, description, is_deleted) VALUES
    (1, 'Эспрессо',         'Двойная порция на эспрессо-смеси',                     FALSE),  -- 1
    (1, 'Американо',        'Эспрессо, разбавленный горячей водой',                 FALSE),  -- 2
    (1, 'Капучино',         'Эспрессо и вспененное молоко с плотной пеной',         FALSE),  -- 3
    (1, 'Латте',            'Эспрессо и много молока с тонким слоем пены',          FALSE),  -- 4
    (1, 'Флэт уайт',        'Двойной эспрессо и бархатистое молоко',                FALSE),  -- 5
    (2, 'Раф ванильный',    'Эспрессо, сливки и ванильный сироп, взбитые вместе',   FALSE),  -- 6
    (2, 'Матча латте',      'Японский чай матча на молоке',                         FALSE),  -- 7
    (2, 'Какао',            'Какао на молоке',                                      FALSE),  -- 8
    (3, 'Чай чёрный',       'Листовой чёрный чай, заваренный в чайнике',            FALSE),  -- 9
    (3, 'Чай зелёный',      'Листовой зелёный чай, заваренный в чайнике',           FALSE),  -- 10
    (4, 'Айс латте',        'Латте со льдом',                                       FALSE),  -- 11
    (1, 'Фильтр-кофе',      'Кофе, заваренный в воронке',                           FALSE),  -- 12
    (5, 'Круассан',         'Сливочный круассан собственной выпечки',               FALSE),  -- 13
    (6, 'Чизкейк Нью-Йорк', 'Классический запечённый чизкейк',                      FALSE),  -- 14
    (2, 'Мятный латте',     'Сезонный напиток лета 2026',                           TRUE);   -- 15 снят

INSERT INTO menu_item_variants (menu_item_id, size_label, volume_ml, price, sku, is_available) VALUES
    ( 1, 'S',   30, 140.00, 'ESP-S', TRUE),   -- 1
    ( 2, 'S',  300, 180.00, 'AME-S', TRUE),   -- 2
    ( 2, 'L',  400, 210.00, 'AME-L', TRUE),   -- 3
    ( 3, 'S',  300, 220.00, 'CAP-S', TRUE),   -- 4
    ( 3, 'L',  400, 260.00, 'CAP-L', TRUE),   -- 5
    ( 4, 'S',  300, 230.00, 'LAT-S', TRUE),   -- 6
    ( 4, 'L',  400, 270.00, 'LAT-L', TRUE),   -- 7
    ( 5, 'M',  250, 240.00, 'FLW-M', TRUE),   -- 8
    ( 6, 'S',  300, 290.00, 'RAF-S', TRUE),   -- 9
    ( 6, 'L',  400, 330.00, 'RAF-L', TRUE),   -- 10
    ( 7, 'S',  300, 310.00, 'MAT-S', TRUE),   -- 11
    ( 7, 'L',  400, 350.00, 'MAT-L', TRUE),   -- 12
    ( 8, 'S',  300, 210.00, 'COC-S', TRUE),   -- 13
    ( 9, 'L',  400, 160.00, 'TEB-L', TRUE),   -- 14
    (10, 'L',  400, 170.00, 'TEG-L', TRUE),   -- 15
    (11, 'L',  400, 280.00, 'ICL-L', TRUE),   -- 16
    (12, 'S',  300, 190.00, 'FLT-S', TRUE),   -- 17
    (12, 'L',  400, 220.00, 'FLT-L', FALSE),  -- 18 временно нет большой воронки
    (13, 'шт', NULL, 150.00, 'CRS-1', TRUE),  -- 19
    (14, 'шт', NULL, 290.00, 'CHC-1', TRUE),  -- 20
    (15, 'S',  300, 280.00, 'MNT-S', FALSE);  -- 21

-- Техкарты: (вариант, ингредиент, количество в единицах ингредиента)
INSERT INTO recipe_items (variant_id, ingredient_id, quantity) VALUES
    ( 1,  1,  18),
    ( 2,  1,  18), ( 2, 14,   1),
    ( 3,  1,  27), ( 3, 15,   1),
    ( 4,  1,  18), ( 4,  3, 180), ( 4, 14,  1),
    ( 5,  1,  27), ( 5,  3, 250), ( 5, 15,  1),
    ( 6,  1,  18), ( 6,  3, 220), ( 6, 14,  1),
    ( 7,  1,  18), ( 7,  3, 320), ( 7, 15,  1),
    ( 8,  1,  36), ( 8,  3, 150), ( 8, 14,  1),
    ( 9,  1,  18), ( 9,  5, 200), ( 9,  6, 20), ( 9, 14, 1),
    (10,  1,  27), (10,  5, 280), (10,  6, 30), (10, 15, 1),
    (11, 10,   4), (11,  3, 250), (11, 14,  1),
    (12, 10,   6), (12,  3, 330), (12, 15,  1),
    (13,  9,  25), (13,  3, 250), (13, 14,  1),
    (14, 11,   5), (14, 15,   1),
    (15, 12,   5), (15, 15,   1),
    (16,  1,  18), (16,  3, 200), (16, 13, 150), (16, 15, 1),
    (17,  2,  18), (17, 14,   1),
    (18,  2,  25), (18, 15,   1),
    (19, 16,   1),
    (20, 17,   1),
    (21,  1,  18), (21,  3, 220), (21, 19, 20), (21, 14, 1);

-- Какие модификаторы можно добавить к какой позиции
INSERT INTO menu_item_modifiers (menu_item_id, modifier_id) VALUES
    ( 1, 1),
    ( 2, 1), ( 2, 2), ( 2, 3), ( 2, 4), ( 2, 6),
    ( 3, 1), ( 3, 2), ( 3, 3), ( 3, 4), ( 3, 5), ( 3, 6),
    ( 4, 1), ( 4, 2), ( 4, 3), ( 4, 4), ( 4, 5), ( 4, 6),
    ( 5, 1), ( 5, 5),
    ( 6, 1), ( 6, 3), ( 6, 4),
    ( 7, 2), ( 7, 5),
    ( 8, 2), ( 8, 3), ( 8, 5), ( 8, 6),
    ( 9, 9),
    (10, 9),
    (11, 1), (11, 2), (11, 3), (11, 4), (11, 5),
    (13, 8),
    (15, 7);

-- ---------------------------------------------------------------------
-- Персонал
-- PIN-коды хранятся только в виде SHA-256-хэша.
-- ---------------------------------------------------------------------

INSERT INTO employees (full_name, phone, pin_hash, position_id, home_location_id, hired_on, fired_on, is_deleted)
SELECT full_name, phone, encode(sha256(convert_to('pin:' || phone, 'UTF8')), 'hex'),
       position_id, home_location_id, hired_on::DATE, fired_on::DATE, is_deleted
FROM (VALUES
    ('Смирнова Анна Сергеевна',     '+79031000001', 4, 1, '2023-05-01', NULL,         FALSE),  -- 1
    ('Ковалёв Дмитрий Игоревич',    '+79031000002', 3, 1, '2023-05-10', NULL,         FALSE),  -- 2
    ('Лебедева Ксения Андреевна',   '+79031000003', 2, 1, '2024-09-02', NULL,         FALSE),  -- 3
    ('Орлов Максим Павлович',       '+79031000004', 2, 1, '2025-01-15', NULL,         FALSE),  -- 4
    ('Зайцева Вероника Олеговна',   '+79031000005', 4, 2, '2024-02-01', NULL,         FALSE),  -- 5
    ('Морозов Артём Валерьевич',    '+79031000006', 3, 2, '2024-02-05', NULL,         FALSE),  -- 6
    ('Никитина Дарья Романовна',    '+79031000007', 2, 2, '2024-11-11', NULL,         FALSE),  -- 7
    ('Фёдоров Илья Константинович', '+79031000008', 1, 2, '2026-10-20', NULL,         FALSE),  -- 8
    ('Волкова Екатерина Денисовна', '+79031000009', 4, 3, '2025-03-10', NULL,         FALSE),  -- 9
    ('Соколов Никита Алексеевич',   '+79031000010', 2, 3, '2025-03-20', NULL,         FALSE),  -- 10
    ('Павлова Алина Евгеньевна',    '+79031000011', 2, 3, '2025-06-01', NULL,         FALSE),  -- 11
    ('Григорьев Сергей Петрович',   '+79031000012', 5, 1, '2023-06-01', NULL,         FALSE),  -- 12
    ('Белова Мария Ильинична',      '+79031000013', 2, 4, '2024-03-01', '2025-09-30', TRUE),   -- 13 уволена, точка закрыта
    ('Тихонов Роман Сергеевич',     '+79031000014', 1, 3, '2026-11-01', NULL,         FALSE)   -- 14
) AS e(full_name, phone, position_id, home_location_id, hired_on, fired_on, is_deleted);

-- ---------------------------------------------------------------------
-- Клиенты программы лояльности
-- ---------------------------------------------------------------------

INSERT INTO customers (card_no, full_name, phone, email, birth_date, tier_id, registered_at, is_deleted) VALUES
    ('CF00000001', 'Иванова Ольга Викторовна',      '+79161234501', 'olga.ivanova@example.com',  '1990-03-14', 1, '2024-02-20 10:15+03', FALSE),
    ('CF00000002', 'Петров Алексей Николаевич',     '+79161234502', NULL,                        '1985-07-02', 1, '2024-03-05 08:40+03', FALSE),
    ('CF00000003', 'Сидорова Елена Михайловна',     '+79161234503', 'e.sidorova@example.com',    '2001-11-23', 1, '2024-06-17 13:02+03', FALSE),
    ('CF00000004', 'Кузнецов Игорь Андреевич',      '+79161234504', NULL,                        NULL,         1, '2024-09-01 09:30+03', FALSE),
    ('CF00000005', 'Попова Анастасия Сергеевна',    '+79161234505', 'nastya.p@example.com',      '2004-05-08', 1, '2024-09-03 12:11+03', FALSE),
    ('CF00000006', 'Васильев Денис Олегович',       '+79161234506', NULL,                        '1979-01-30', 1, '2025-01-12 18:45+03', FALSE),
    ('CF00000007', 'Новикова Татьяна Юрьевна',      '+79161234507', 'tanya.novikova@example.com','1995-09-19', 1, '2025-02-28 07:55+03', FALSE),
    ('CF00000008', 'Михайлов Артур Ренатович',      '+79161234508', NULL,                        '2003-12-01', 1, '2025-04-03 16:20+03', FALSE),
    -- уровень «Золото» перенесён со старой бумажной карты
    ('CF00000009', 'Федорова Наталья Ивановна',     '+79161234509', 'n.fedorova@example.com',    '1968-04-27', 3, '2025-04-10 11:00+03', FALSE),
    ('CF00000010', 'Алексеев Кирилл Вадимович',     '+79161234510', NULL,                        '1999-08-15', 1, '2025-05-21 09:05+03', FALSE),
    ('CF00000011', 'Морозова Юлия Павловна',        '+79161234511', 'yulia.m@example.com',       '1992-02-11', 1, '2025-07-07 14:33+03', FALSE),
    ('CF00000012', 'Лебедев Павел Григорьевич',     '+79161234512', NULL,                        NULL,         1, '2025-09-15 10:10+03', FALSE),
    ('CF00000013', 'Козлова Виктория Артёмовна',    '+79161234513', 'vika.kozlova@example.com',  '2005-10-02', 1, '2025-10-01 17:48+03', FALSE),
    ('CF00000014', 'Степанов Глеб Ильич',           '+79161234514', NULL,                        '1988-06-06', 1, '2026-01-19 08:12+03', FALSE),
    ('CF00000015', 'Егорова Софья Максимовна',      '+79161234515', 'sofia.egorova@example.com', '2002-03-29', 1, '2026-11-02 15:27+03', FALSE),
    -- клиент попросил удалить данные: запись скрыта мягким удалением
    ('CF00000016', 'Романов Олег Дмитриевич',       '+79161234516', NULL,                        '1983-12-12', 1, '2024-05-14 12:00+03', TRUE);

-- Приветственные 100 бонусов при регистрации
INSERT INTO bonus_transactions (customer_id, order_id, tx_type, amount, created_at)
SELECT id, NULL, 'manual', 100.00, registered_at
FROM customers;

-- ---------------------------------------------------------------------
-- Склад: остатки на начало декабря
-- ---------------------------------------------------------------------

INSERT INTO location_stock (location_id, ingredient_id, quantity, updated_at)
SELECT l.id, b.ingredient_id,
       CASE l.id WHEN 3 THEN round(b.qty * 0.7, 3) ELSE b.qty END,
       TIMESTAMPTZ '2026-12-01 07:00+03'
FROM locations l
CROSS JOIN (VALUES
    ( 1,  5000), ( 2, 2500), ( 3, 40000), ( 4, 6000), ( 5, 5000),
    ( 6,  2000), ( 7, 2000), ( 8,  2000), ( 9, 1500), (10,  600),
    (11,   800), (12,  800), (13, 20000), (14,  600), (15,  600),
    (16,    80), (17,   30), (18,    20)
) AS b(ingredient_id, qty)
WHERE l.is_active;

-- Закрытая точка: остатки обнулены после закрытия
INSERT INTO location_stock (location_id, ingredient_id, quantity, updated_at)
SELECT 4, id, 0, TIMESTAMPTZ '2025-09-30 20:00+03'
FROM ingredients
WHERE id <= 5;

-- Снятый с закупки мятный сироп остался только в «Центре»
INSERT INTO location_stock (location_id, ingredient_id, quantity, updated_at)
VALUES (1, 19, 0, TIMESTAMPTZ '2026-09-01 10:00+03');

-- Позиции, которые к концу периода должны оказаться «на исходе»
UPDATE location_stock SET quantity =  520 WHERE location_id = 1 AND ingredient_id = 7;   -- карамель
UPDATE location_stock SET quantity =   14 WHERE location_id = 1 AND ingredient_id = 17;  -- чизкейк
UPDATE location_stock SET quantity =  110 WHERE location_id = 2 AND ingredient_id = 10;  -- матча
UPDATE location_stock SET quantity =    4 WHERE location_id = 2 AND ingredient_id = 18;  -- лимоны
UPDATE location_stock SET quantity =   23 WHERE location_id = 3 AND ingredient_id = 16;  -- круассаны
UPDATE location_stock SET quantity = 0.25 WHERE location_id = 3 AND ingredient_id = 18;  -- последняя долька лимона

-- ---------------------------------------------------------------------
-- Смены 01.12–10.12.2026: две смены в день на каждой работающей точке,
-- бариста чередуются.
-- ---------------------------------------------------------------------

INSERT INTO shifts (employee_id, location_id, starts_at, ends_at, status)
WITH staff(location_id, baristas) AS (
    VALUES (1, ARRAY[2, 3, 4]),
           (2, ARRAY[6, 7, 8]),
           (3, ARRAY[10, 11, 14])
),
days AS (
    SELECT d::DATE AS day, row_number() OVER (ORDER BY d) AS n
    FROM generate_series(DATE '2026-12-01', DATE '2026-12-10', INTERVAL '1 day') AS d
),
slots(slot, start_t, end_t) AS (
    VALUES (0, TIME '07:30', TIME '15:30'),
           (1, TIME '15:00', TIME '23:00')
)
SELECT st.baristas[((dy.n + sl.slot) % 3) + 1],
       st.location_id,
       (dy.day + sl.start_t) AT TIME ZONE 'Europe/Moscow',
       (dy.day + sl.end_t)   AT TIME ZONE 'Europe/Moscow',
       'closed'
FROM days dy
CROSS JOIN staff st
CROSS JOIN slots sl
ORDER BY dy.day, sl.slot, st.location_id;

-- ---------------------------------------------------------------------
-- История продаж. Каждая смена по очереди открывается, в ней
-- пробиваются 2–4 заказа через create_order, затем смена закрывается.
-- Время заказов переносится внутрь смены. Перед 06.12 управляющие
-- поднимают цены — в старых заказах остаются старые цены (snapshot).
-- ---------------------------------------------------------------------

DO $$
DECLARE
    -- популярные позиции встречаются в пуле несколько раз
    c_pool CONSTANT INTEGER[] := ARRAY[
        4, 4, 4, 5, 5, 6, 6, 6, 7, 2, 2, 3, 1, 8, 8, 9, 10,
        11, 12, 13, 14, 15, 16, 16, 17, 19, 19, 20
    ];
    v_shift          RECORD;
    v_orders_count   INTEGER;
    v_lines_count    INTEGER;
    v_items          JSONB;
    v_variant_id     INTEGER;
    v_modifier_id    INTEGER;
    v_customer_id    INTEGER;
    v_balance        NUMERIC;
    v_bonus          NUMERIC;
    v_method         TEXT;
    v_order_id       INTEGER;
    v_paid_at        TIMESTAMPTZ;
    v_prices_changed BOOLEAN := FALSE;
BEGIN
    PERFORM setseed(0.42);

    FOR v_shift IN
        SELECT * FROM shifts WHERE status = 'closed' ORDER BY starts_at, location_id
    LOOP
        -- повышение цен вечером 05.12
        IF NOT v_prices_changed AND v_shift.starts_at >= TIMESTAMPTZ '2026-12-06 00:00+03' THEN
            PERFORM change_variant_price(4,  240.00, 1, 'Поставщик поднял цену на молоко');
            PERFORM change_variant_price(6,  250.00, 1, 'Поставщик поднял цену на молоко');
            PERFORM change_variant_price(11, 330.00, 5, 'Рост закупочной цены матчи');
            UPDATE price_history SET changed_at = TIMESTAMPTZ '2026-12-05 22:10+03';
            v_prices_changed := TRUE;
        END IF;

        UPDATE shifts SET status = 'open' WHERE id = v_shift.id;
        v_orders_count := 2 + floor(random() * 3)::INTEGER;  -- 2..4 заказа

        FOR i IN 1 .. v_orders_count LOOP
            -- позиции заказа
            v_items := '[]'::JSONB;
            v_lines_count := CASE WHEN random() < 0.6 THEN 1
                                  WHEN random() < 0.75 THEN 2
                                  ELSE 3 END;
            FOR j IN 1 .. v_lines_count LOOP
                v_variant_id := c_pool[1 + floor(random() * array_length(c_pool, 1))::INTEGER];
                v_modifier_id := NULL;
                IF random() < 0.3 THEN
                    SELECT mm.modifier_id INTO v_modifier_id
                    FROM menu_item_variants v
                    JOIN menu_item_modifiers mm ON mm.menu_item_id = v.menu_item_id
                    JOIN modifiers m            ON m.id = mm.modifier_id
                    WHERE v.id = v_variant_id AND m.is_deleted = FALSE
                    ORDER BY random()
                    LIMIT 1;
                END IF;
                v_items := v_items || jsonb_build_array(jsonb_build_object(
                    'variant_id', v_variant_id,
                    'quantity',   CASE WHEN random() < 0.15 THEN 2 ELSE 1 END,
                    'modifiers',  CASE WHEN v_modifier_id IS NULL THEN '[]'::JSONB
                                       ELSE jsonb_build_array(v_modifier_id) END
                ));
            END LOOP;

            -- 60 % гостей с картой; постоянные клиенты (малые id) приходят чаще
            v_customer_id := NULL;
            v_bonus := 0;
            IF random() < 0.6 THEN
                v_customer_id := 1 + floor(power(random(), 2) * 15)::INTEGER;
                SELECT COALESCE(SUM(amount), 0) INTO v_balance
                FROM bonus_transactions WHERE customer_id = v_customer_id;
                IF v_balance >= 30 AND random() < 0.3 THEN
                    v_bonus := LEAST(floor(v_balance), 60);
                END IF;
            END IF;

            v_method := CASE WHEN random() < 0.55 THEN 'card'
                             WHEN random() < 0.7  THEN 'sbp'
                             ELSE 'cash' END;

            v_order_id := create_order(v_shift.id, v_customer_id, v_items, v_method, v_bonus);

            -- переносим время заказа внутрь смены
            v_paid_at := v_shift.starts_at
                       + (v_shift.ends_at - v_shift.starts_at) * i / (v_orders_count + 1);
            UPDATE orders
               SET created_at = v_paid_at - INTERVAL '3 minutes',
                   paid_at    = v_paid_at
             WHERE id = v_order_id;
            UPDATE bonus_transactions SET created_at = v_paid_at WHERE order_id = v_order_id;
        END LOOP;

        UPDATE shifts SET status = 'closed' WHERE id = v_shift.id;
    END LOOP;
END;
$$;

-- Время последнего движения по складу = конец истории
UPDATE location_stock
   SET updated_at = TIMESTAMPTZ '2026-12-10 23:00+03'
 WHERE updated_at > TIMESTAMPTZ '2026-12-10 23:00+03';

-- Один отменённый заказ: гость передумал до оплаты
INSERT INTO orders (shift_id, customer_id, created_at, status)
SELECT id, NULL, starts_at + INTERVAL '2 hours', 'open'
FROM shifts WHERE location_id = 2 AND starts_at = TIMESTAMPTZ '2026-12-09 07:30+03';
INSERT INTO order_items (order_id, variant_id, quantity)
VALUES (currval('orders_id_seq'), 9, 1);
UPDATE orders SET status = 'cancelled' WHERE id = currval('orders_id_seq');

-- Неявка: смена была запланирована, сотрудник не вышел
INSERT INTO shifts (employee_id, location_id, starts_at, ends_at, status) VALUES
    (8, 2, '2026-12-07 11:00+03', '2026-12-07 19:00+03', 'missed');

-- Текущие (открытые) смены 11.12 — на них можно пробивать заказы при демонстрации
INSERT INTO shifts (employee_id, location_id, starts_at, ends_at, status) VALUES
    (3,  1, '2026-12-11 07:30+03', '2026-12-11 15:30+03', 'open'),
    (7,  2, '2026-12-11 07:30+03', '2026-12-11 15:30+03', 'open'),
    (11, 3, '2026-12-11 07:30+03', '2026-12-11 15:30+03', 'open');

-- График на завтра
INSERT INTO shifts (employee_id, location_id, starts_at, ends_at, status) VALUES
    (2,  1, '2026-12-12 07:30+03', '2026-12-12 15:30+03', 'planned'),
    (4,  1, '2026-12-12 15:00+03', '2026-12-12 23:00+03', 'planned'),
    (6,  2, '2026-12-12 07:30+03', '2026-12-12 15:30+03', 'planned'),
    (8,  2, '2026-12-12 15:00+03', '2026-12-12 23:00+03', 'planned'),
    (10, 3, '2026-12-12 07:30+03', '2026-12-12 15:30+03', 'planned'),
    (14, 3, '2026-12-12 15:00+03', '2026-12-12 23:00+03', 'planned');

-- ---------------------------------------------------------------------
-- Складские документы
-- unit_cost — себестоимость на дату документа (снимок): молоко
-- в начале декабря стоило 0.090, сейчас в справочнике 0.095.
-- ---------------------------------------------------------------------

INSERT INTO stock_documents (doc_no, location_id, employee_id, doc_type, status, doc_date, posted_at, comment) VALUES
    ('ПР-2026-0101', 1, 12, 'receipt',   'posted',    '2026-12-01', '2026-12-01 07:05+03', 'Плановая поставка на неделю'),       -- 1
    ('ПР-2026-0102', 2, 12, 'receipt',   'posted',    '2026-12-01', '2026-12-01 08:20+03', 'Плановая поставка на неделю'),       -- 2
    ('ПР-2026-0103', 3, 12, 'receipt',   'posted',    '2026-12-01', '2026-12-01 09:40+03', 'Плановая поставка на неделю'),       -- 3
    ('СП-2026-0041', 1,  1, 'write_off', 'posted',    '2026-12-05', '2026-12-05 23:10+03', 'Истёк срок годности, бой посуды'),   -- 4
    ('СП-2026-0042', 2,  5, 'write_off', 'posted',    '2026-12-08', '2026-12-08 23:05+03', 'Питание персонала, порча'),          -- 5
    ('ИН-2026-0012', 3,  9, 'inventory', 'posted',    '2026-12-08', '2026-12-08 23:30+03', 'Ежемесячная инвентаризация'),        -- 6
    ('ПР-2026-0110', 2, 12, 'receipt',   'draft',     '2026-12-12', NULL,                  'Заявка: матча и лимоны на завтра'),  -- 7
    ('СП-2026-0043', 1,  1, 'write_off', 'cancelled', '2026-12-09', NULL,                  'Создан по ошибке');                  -- 8

INSERT INTO stock_document_lines (document_id, ingredient_id, quantity, expected_qty, unit_cost, reason) VALUES
    -- приходы
    (1,  1,  5000, NULL,  2.1500, NULL),
    (1,  3, 40000, NULL,  0.0900, NULL),
    (1,  5,  5000, NULL,  0.1800, NULL),
    (1, 16,    80, NULL, 45.0000, NULL),
    (2,  1,  5000, NULL,  2.1500, NULL),
    (2,  3, 40000, NULL,  0.0900, NULL),
    (2, 10,   110, NULL, 11.5000, NULL),
    (2, 18,     4, NULL, 15.0000, NULL),
    (3,  1,  3500, NULL,  2.1500, NULL),
    (3,  3, 28000, NULL,  0.0900, NULL),
    (3, 16,    23, NULL, 45.0000, NULL),
    (3, 17,    21, NULL, 95.0000, NULL),
    -- списания
    (4,  3,  2000, NULL,  0.0900, 'expired'),
    (4, 14,     6, NULL,  6.5000, 'damaged'),
    (4, 16,     3, NULL, 45.0000, 'spoiled'),
    (4, 19,   150, NULL,  0.9000, 'expired'),
    (5, 17,     2, NULL, 95.0000, 'staff_meal'),
    (5, 15,     4, NULL,  7.5000, 'damaged'),
    -- инвентаризация: посчитано фактически / числится по учёту
    (6,  1,  2930, 2950,  2.2000, NULL),
    (6,  3, 19650, 19800, 0.0950, NULL),
    (6, 14,   398,  400,  6.5000, 'damaged'),
    (6, 17,    15,   15, 95.0000, NULL),
    -- черновик заявки
    (7, 10,   300, NULL, 12.0000, NULL),
    (7, 18,    40, NULL, 15.0000, NULL),
    -- отменённый акт
    (8,  6,   500, NULL,  0.9000, 'other');

COMMIT;
