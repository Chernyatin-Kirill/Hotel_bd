SET search_path TO hotel, public;

-- Запрос 1: карточки неотменённых броней для администратора.
SELECT b.booking_id, concat_ws(' ', g.last_name, g.first_name, g.middle_name) AS guest,
       r.room_number, rt.name, concat_ws(' ', e.last_name, e.first_name, e.middle_name) AS employee,
       t.season_name, b.check_out_date - b.check_in_date AS nights, b.total_amount
FROM bookings b
JOIN guests g USING (guest_id)
JOIN rooms r USING (room_id)
JOIN room_types rt USING (room_type_id)
JOIN employees e USING (employee_id)
JOIN tariffs t USING (tariff_id)
WHERE b.status <> 'cancelled';

-- Запрос 2: номерной фонд, средняя текущая цена и спрос по типам.
SELECT rt.room_type_id, rt.name, count(DISTINCT r.room_id) AS rooms_count,
       avg(t.price_per_night) AS avg_price, count(DISTINCT b.booking_id) AS bookings_count
FROM room_types rt
LEFT JOIN rooms r USING (room_type_id)
LEFT JOIN bookings b ON b.room_id = r.room_id AND b.status <> 'cancelled'
LEFT JOIN tariffs t ON t.room_type_id = rt.room_type_id AND t.is_current
GROUP BY rt.room_type_id;

-- Запрос 3: неоплаченные остатки по неотменённым броням.
SELECT b.booking_id, b.total_amount, coalesce(sum(p.amount), 0) AS paid,
       b.total_amount - coalesce(sum(p.amount), 0) AS debt
FROM bookings b LEFT JOIN payments p USING (booking_id)
WHERE b.status <> 'cancelled'
GROUP BY b.booking_id
HAVING coalesce(sum(p.amount), 0) < b.total_amount OR count(p.payment_id) = 0;

-- Запрос 4: популярность и выручка услуг с учётом услуг без продаж.
SELECT s.name, count(b.booking_id) AS orders,
       coalesce(sum(bs.quantity) FILTER (WHERE b.booking_id IS NOT NULL), 0) AS units,
       coalesce(sum(bs.quantity * bs.unit_price) FILTER (WHERE b.booking_id IS NOT NULL), 0) AS revenue
FROM services s
LEFT JOIN booking_services bs USING (service_id)
LEFT JOIN bookings b ON b.booking_id = bs.booking_id AND b.status <> 'cancelled'
GROUP BY s.service_id
ORDER BY orders DESC, revenue DESC;

-- Запрос 5: номера с тремя и более удобствами для подбора размещения.
SELECT r.room_number, count(*) AS amenities_count, string_agg(a.name, ', ' ORDER BY a.name) AS amenities
FROM rooms r JOIN room_amenities ra USING (room_id) JOIN amenities a USING (amenity_id)
GROUP BY r.room_id
HAVING count(*) >= 3;

-- Запрос 6: свободные номера на три ночи с 10 июня.
SELECT r.room_number, r.floor
FROM rooms r
WHERE r.status <> 'maintenance' AND NOT EXISTS (
    SELECT 1 FROM bookings b
    WHERE b.room_id = r.room_id AND b.status <> 'cancelled'
      AND daterange(b.check_in_date, b.check_out_date, '[)') && daterange('2025-06-10', '2025-06-13', '[)')
);

-- Запрос 7: гости с суммой броней выше средней среди заказчиков.
SELECT g.guest_id, g.last_name, g.first_name, sum(b.total_amount) AS spent
FROM guests g JOIN bookings b USING (guest_id)
WHERE b.status <> 'cancelled'
GROUP BY g.guest_id
HAVING sum(b.total_amount) > (
    SELECT avg(spending) FROM (
        SELECT sum(total_amount) AS spending FROM bookings WHERE status <> 'cancelled' GROUP BY guest_id
    ) totals
);

-- Запрос 8: процент изменения цены относительно предыдущей версии тарифа.
WITH history AS (
    SELECT tariff_code, price_per_night, is_current,
           lag(price_per_night) OVER (PARTITION BY tariff_code ORDER BY valid_from) AS old_price
    FROM tariffs
)
SELECT tariff_code, old_price, price_per_night, round(100 * (price_per_night - old_price) / old_price, 2) AS change_pct
FROM history WHERE is_current AND old_price IS NOT NULL;

-- Запрос 9: состав семейных броней и контроль вместимости.
SELECT b.booking_id, count(*) FILTER (WHERE NOT bg.is_child) AS adults,
       count(*) FILTER (WHERE bg.is_child) AS children, rt.capacity, count(*) <= rt.capacity AS fits
FROM bookings b JOIN rooms r USING (room_id) JOIN room_types rt USING (room_type_id)
JOIN booking_guests bg USING (booking_id)
WHERE EXISTS (SELECT 1 FROM booking_guests c WHERE c.booking_id = b.booking_id AND c.is_child)
GROUP BY b.booking_id, rt.capacity;

-- Запрос 10: доля отмен и выручка сотрудников с нагрузкой выше средней.
WITH stats AS (
    SELECT e.employee_id, e.last_name, count(b.booking_id) AS n,
           count(*) FILTER (WHERE b.status = 'cancelled') AS cancelled,
           coalesce(sum(b.total_amount) FILTER (WHERE b.status IN ('confirmed','checked_out')), 0) AS revenue
    FROM employees e LEFT JOIN bookings b USING (employee_id)
    GROUP BY e.employee_id
)
SELECT employee_id, last_name, n, round(100.0 * cancelled / n, 2) AS cancelled_pct, revenue
FROM stats WHERE n > (SELECT avg(n) FROM stats);

-- Запрос 11: сезонный рейтинг типов номеров по стоимости броней.
SELECT t.season_name, rt.name, sum(b.total_amount) AS revenue,
       dense_rank() OVER (PARTITION BY t.season_name ORDER BY sum(b.total_amount) DESC) AS place
FROM bookings b JOIN tariffs t USING (tariff_id) JOIN room_types rt USING (room_type_id)
WHERE b.status <> 'cancelled'
GROUP BY t.season_name, rt.name;

-- Запрос 12: две самые дорогие брони каждого типа номера.
WITH ranked AS (
    SELECT r.room_type_id, b.booking_id, b.total_amount,
           row_number() OVER (PARTITION BY r.room_type_id ORDER BY b.total_amount DESC, b.booking_id) AS rn
    FROM bookings b JOIN rooms r USING (room_id)
    WHERE b.status <> 'cancelled'
)
SELECT * FROM ranked WHERE rn <= 2;

-- Запрос 13: поступления по месяцам, предыдущий месяц с оплатами и накопленная сумма.
WITH monthly AS (
    SELECT date_trunc('month', paid_at) AS month, sum(amount) AS revenue
    FROM payments GROUP BY 1
)
SELECT month, revenue, lag(revenue) OVER (ORDER BY month) AS previous,
       sum(revenue) OVER (ORDER BY month) AS running_total
FROM monthly ORDER BY month;

-- Запрос 14: история тарифов и абсолютное изменение цены.
WITH versions AS (
    SELECT tariff_code, valid_from, price_per_night,
           lag(price_per_night) OVER (PARTITION BY tariff_code ORDER BY valid_from) AS previous
    FROM tariffs
)
SELECT *, price_per_night - previous AS difference FROM versions;

-- Запрос 15: доля и средний размер платежа по способу оплаты.
SELECT payment_id, payment_method, amount,
       round(100 * amount / sum(amount) OVER (PARTITION BY payment_method), 2) AS share_pct,
       avg(amount) OVER (PARTITION BY payment_method) AS avg_payment
FROM payments;
