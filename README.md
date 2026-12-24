# Система бронирования отеля на PostgreSQL

База хранит номерной фонд, удобства, историю тарифов и бронирования. Сотрудник может подобрать номер, оформить или отменить бронь, учесть проживающих, дополнительные услуги и платежи.

## Структура проекта

```text
├── schemas/
│   ├── conceptual_schema.png       Предметная область
│   ├── logical_schema.png          Сущности, ключи и связи
│   └── physical_schema.png         Таблицы и типы PostgreSQL
├── data/
│   ├── generate_data.mjs           Генератор данных
│   └── <имя таблицы>.csv           12 файлов из таблицы ниже
├── base_part/
│   ├── 01_ddl.sql                  Схема, таблицы и ограничения
│   ├── 02_load_data.sql            Импорт CSV и настройка последовательностей
│   └── 03_select_queries.sql       15 запросов для анализа
├── advanced_part/
│   ├── 01_indexes.sql              Индексы
│   ├── 02_views.sql                Представления
│   ├── 03_functions_procedures.sql Функции и процедуры
│   ├── 04_triggers.sql             Проверки и пересчёт суммы
│   ├── 05_versioning_scd2.sql      История тарифов
│   └── 06_tests.sql                Проверки с откатом
└── README.md                       Инструкция по запуску
```

## Схемы и нормализация

[Концептуальная](schemas/conceptual_schema.png) · [Логическая](schemas/logical_schema.png) · [Физическая](schemas/physical_schema.png)

Основа модели соответствует 3НФ. Описание типа номера, данные гостя и сведения об услуге хранятся отдельно. Связи многие ко многим вынесены в таблицы с составными ключами. Например, количество услуги относится к паре «бронь и услуга».

`booking_services.unit_price` фиксирует цену при заказе. Изменение справочника услуг не меняет старый счёт. `bookings.total_amount` — намеренно сохранённый итог. При создании брони процедура учитывает стоимость ночей, при изменении заказанных услуг триггер пересчитывает сумму.

## Генерация данных

Готовые CSV входят в проект. Для повторной генерации выполните `node data/generate_data.mjs`. [Скрипт](data/generate_data.mjs) использует фиксированное начальное значение 42 и стандартную библиотеку Node.js. Во время генерации он не обращается к LLM или внешним сервисам.

| Таблица и файл | Содержание | Строк |
|---|---|---:|
| [room_types](data/room_types.csv) | Типы номеров | 50 |
| [rooms](data/rooms.csv) | Номера | 60 |
| [amenities](data/amenities.csv) | Удобства | 50 |
| [room_amenities](data/room_amenities.csv) | Оснащение номеров | 180 |
| [services](data/services.csv) | Услуги | 50 |
| [guests](data/guests.csv) | Гости | 80 |
| [employees](data/employees.csv) | Сотрудники | 50 |
| [tariffs](data/tariffs.csv) | Версии тарифов | 70 |
| [bookings](data/bookings.csv) | Брони | 90 |
| [booking_guests](data/booking_guests.csv) | Проживающие | 156 |
| [booking_services](data/booking_services.csv) | Заказы услуг | 100 |
| [payments](data/payments.csv) | Платежи | 95 |

## Развёртывание и проверка

Используйте отдельную тестовую базу PostgreSQL 14+ с доступным расширением `btree_gist` и правом его создания. Укажите базу и пользователя через `PGDATABASE` и `PGUSER`. Запускайте команды из корня проекта в указанном порядке. Клиент psql читает CSV через `\copy`.

**Первый скрипт удаляет схему hotel со всеми объектами и данными. Второй очищает таблицы перед импортом.**

```sh
psql -v ON_ERROR_STOP=1 -f base_part/01_ddl.sql
psql -v ON_ERROR_STOP=1 -f base_part/02_load_data.sql
psql -v ON_ERROR_STOP=1 -f base_part/03_select_queries.sql
psql -v ON_ERROR_STOP=1 -f advanced_part/01_indexes.sql
psql -v ON_ERROR_STOP=1 -f advanced_part/02_views.sql
psql -v ON_ERROR_STOP=1 -f advanced_part/03_functions_procedures.sql
psql -v ON_ERROR_STOP=1 -f advanced_part/04_triggers.sql
psql -v ON_ERROR_STOP=1 -f advanced_part/05_versioning_scd2.sql
psql -v ON_ERROR_STOP=1 -f advanced_part/06_tests.sql
```

При успешной проверке последний скрипт завершится командой `ROLLBACK`. Тесты рассчитаны на исходный набор CSV.

## Дополнительная часть

### Индексы

| Индекс | Тип и назначение |
|---|---|
| idx_bookings_guest_id | B-tree для истории броней гостя |
| idx_bookings_employee_id | B-tree для поиска броней сотрудника |
| idx_bookings_active_dates | Частичный B-tree по датам заезда и выезда без отмен |
| idx_payments_booking_inc | Покрывающий B-tree по брони с суммой платежа |
| idx_tariffs_room_type_current | Частичный покрывающий B-tree по типу номера с актуальной ценой |
| idx_guests_phone_hash | Hash для точного поиска телефона |

### Представления

| Имя | Тип | Изменение строк через представление | Назначение |
|---|---|---|---|
| v_current_tariffs | Обычное | Да, LOCAL CHECK OPTION | Только актуальные тарифы |
| v_active_bookings | Обычное | Нет | Карточки неотменённых броней |
| v_booking_balances | Обычное | Нет | Суммы, оплаты и долг |
| v_room_catalog | Обычное | Нет | Вместимость, удобства и минимальная цена |
| v_guest_contacts | Обычное | Да | Контакты без паспортов и дат рождения |
| mv_monthly_revenue | Материализованное | Нет | Поступления по месяцам |

После изменения платежей обновите сводку командой `REFRESH MATERIALIZED VIEW CONCURRENTLY hotel.mv_monthly_revenue`. Уникальный индекс по месяцу позволяет читать сводку во время обновления.

### Функции и процедуры

- `fn_is_room_available` проверяет даты, состояние номера и пересечения броней.
- `fn_calculate_booking_total` складывает стоимость ночей и услуг.
- `fn_get_available_rooms` подбирает номера по датам и вместимости, рассчитывает цену проживания.
- `sp_create_booking` создаёт бронь и запись основного гостя, возвращает идентификатор брони.
- `sp_cancel_booking` отменяет бронь и освобождает занятый номер, если других заселённых броней нет.

### Бизнес-триггеры

Обычный CHECK проверяет одну строку. Здесь нужны данные других строк и таблиц или изменение связанной записи.

- `trg_bookings_validate_tariff` сверяет тип номера, период действия тарифа и сезон с датой заезда.
- `trg_booking_guests_check_capacity` сравнивает число проживающих с вместимостью номера.
- `trg_booking_services_recalc_total` пересчитывает итог при изменении услуг. При переносе услуги обновляет обе брони.

### История тарифов (SCD Type 2)

Для аудита нужна цена, действовавшая на дату заезда. Каждая версия имеет свой `tariff_id`, а версии одного тарифа объединяет `tariff_code`. Дата начала входит в период, дата окончания исключается.

Перед изменением цены или сезона триггер `trg_tariffs_scd2_before` задаёт начало новой версии и защищает архив от правок. После изменения `trg_tariffs_scd2_after` сохраняет прежние значения отдельной архивной строкой. Брони с заездом до начала новой версии получают идентификатор архивной строки и сохраняют прежнюю цену.
