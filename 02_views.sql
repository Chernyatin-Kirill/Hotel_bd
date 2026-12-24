SET search_path TO hotel, public;

-- Обычное обновляемое представление прайса запрещает скрывать версии при записи.
CREATE OR REPLACE VIEW v_current_tariffs AS
SELECT * FROM tariffs WHERE is_current = TRUE
WITH LOCAL CHECK OPTION;

-- Обычная необновляемая сводка броней для стойки регистрации.
CREATE OR REPLACE VIEW v_active_bookings AS
SELECT b.booking_id, concat_ws(' ', g.last_name, g.first_name, g.middle_name) AS guest_name,
       r.room_number, rt.name AS room_type,
       concat_ws(' ', e.last_name, e.first_name, e.middle_name) AS employee_name,
       b.check_in_date, b.check_out_date, b.check_out_date - b.check_in_date AS nights,
       b.status, b.total_amount
FROM bookings b JOIN guests g USING (guest_id)
JOIN rooms r USING (room_id) JOIN room_types rt USING (room_type_id)
JOIN employees e USING (employee_id)
WHERE b.status <> 'cancelled';

-- Обычное необновляемое представление для сверки начислений с оплатами.
CREATE OR REPLACE VIEW v_booking_balances AS
SELECT b.booking_id, b.guest_id, b.status, b.total_amount,
       coalesce(sum(p.amount), 0) AS paid_amount,
       b.total_amount - coalesce(sum(p.amount), 0) AS balance_due
FROM bookings b LEFT JOIN payments p USING (booking_id)
GROUP BY b.booking_id;

-- Обычный необновляемый каталог для подбора номера по цене и удобствам.
CREATE OR REPLACE VIEW v_room_catalog AS
SELECT r.room_id, r.room_number, r.floor, r.status, rt.name AS room_type,
       rt.capacity, rt.area_m2, rt.beds_count, min(t.price_per_night) AS min_current_price,
       string_agg(DISTINCT a.name, ', ' ORDER BY a.name) AS amenities_list
FROM rooms r JOIN room_types rt USING (room_type_id)
LEFT JOIN tariffs t ON t.room_type_id = rt.room_type_id AND t.is_current
LEFT JOIN room_amenities ra USING (room_id)
LEFT JOIN amenities a USING (amenity_id)
GROUP BY r.room_id, rt.room_type_id;

-- Обычное обновляемое представление контактов без паспортов и дат рождения.
CREATE OR REPLACE VIEW v_guest_contacts AS
SELECT guest_id, last_name, first_name, middle_name, phone, email FROM guests;

-- Материализованная необновляемая сводка для ежемесячных отчётов.
DROP MATERIALIZED VIEW IF EXISTS mv_monthly_revenue;
CREATE MATERIALIZED VIEW mv_monthly_revenue AS
SELECT date_trunc('month', paid_at)::date AS month, count(*) AS payments_count,
       count(DISTINCT booking_id) AS unique_bookings, sum(amount) AS total_revenue,
       avg(amount) AS avg_payment
FROM payments GROUP BY 1
WITH DATA;

-- Уникальный месяц позволяет обновлять сводку без блокировки чтения.
CREATE UNIQUE INDEX uq_mv_monthly_revenue_month ON mv_monthly_revenue (month);
