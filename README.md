# Сеть кофеен — семестровая работа по базам данных (PostgreSQL)

База данных небольшой сети кофеен: меню с размерами и модификаторами, техкарты и склад по точкам, сотрудники и смены, заказы, бонусная программа лояльности, складские документы (приход, списание, инвентаризация).

## Файлы

| Файл | Что внутри |
|---|---|
| `schema.sql` | таблицы, ограничения, индексы, представления, функции, триггер |
| `seed.sql` | скрипт, который генерирует тестовые данные (через `create_order`) |
| `data.sql` | дамп данных, снятый `pg_dump --data-only --disable-triggers` |

## Как развернуть

Нужен PostgreSQL 17 или 18 и свежий `psql`: дамп начинается с команды `\restrict`, которую старые версии `psql` не понимают.

```bash
createdb coffee_shop
psql -d coffee_shop -f schema.sql
psql -d coffee_shop -f data.sql
```

`data.sql` нужно загружать от суперпользователя (обычно `postgres`). Дамп отключает триггеры на время загрузки: иначе триггер на `order_items` подставил бы в старые заказы текущие цены.

Вместо `data.sql` можно сгенерировать данные заново, получится то же самое:

```bash
psql -d coffee_shop -f seed.sql
```

## Что посмотреть

```sql
SELECT * FROM v_daily_revenue ORDER BY sale_date, location_id;  -- выручка по дням и точкам
SELECT * FROM v_employee_sales ORDER BY revenue DESC;           -- эффективность сотрудников
SELECT * FROM v_menu_margin ORDER BY margin_pct;                -- себестоимость и маржа меню
SELECT * FROM v_low_stock;                                      -- что пора дозаказать
SELECT * FROM v_customers_public;                               -- клиенты без персональных данных

-- новый заказ на открытой смене «Центра»: капучино с ванилью + тёплый круассан, 50 бонусов
SELECT create_order(
    (SELECT id FROM shifts WHERE status = 'open' AND location_id = 1),
    1,
    '[{"variant_id": 4, "modifiers": [2]}, {"variant_id": 19, "modifiers": [8]}]',
    'card',
    50
);

-- изменение цены с записью в price_history
SELECT * FROM change_variant_price(5, 280, 1, 'Новый прайс');
```
