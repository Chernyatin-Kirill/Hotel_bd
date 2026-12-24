SET search_path TO hotel, public;

CREATE OR REPLACE FUNCTION fn_is_room_available(p_room_id bigint, p_check_in date, p_check_out date)
RETURNS boolean LANGUAGE sql STABLE AS $$
    SELECT CASE WHEN p_check_out > p_check_in THEN
        EXISTS (SELECT 1 FROM hotel.rooms WHERE room_id = p_room_id AND status <> 'maintenance')
        AND NOT EXISTS (
            SELECT 1 FROM hotel.bookings
            WHERE room_id = p_room_id AND status <> 'cancelled'
              AND daterange(check_in_date, check_out_date) && daterange(p_check_in, p_check_out)
        )
    ELSE false END;
$$;

CREATE OR REPLACE FUNCTION fn_calculate_booking_total(p_booking_id bigint)
RETURNS numeric(12,2) LANGUAGE sql STABLE AS $$
    SELECT (b.check_out_date - b.check_in_date) * t.price_per_night
           + coalesce((SELECT sum(quantity * unit_price) FROM hotel.booking_services
                       WHERE booking_id = p_booking_id), 0)
    FROM hotel.bookings b JOIN hotel.tariffs t USING (tariff_id)
    WHERE b.booking_id = p_booking_id;
$$;

CREATE OR REPLACE FUNCTION fn_get_available_rooms(
    p_check_in date, p_check_out date, p_min_capacity smallint DEFAULT 1
) RETURNS TABLE (room_id bigint, room_number varchar, room_type varchar,
                 capacity smallint, price_per_night numeric, estimated_stay_cost numeric)
LANGUAGE sql STABLE AS $$
    SELECT r.room_id, r.room_number, rt.name, rt.capacity, t.price_per_night,
           (p_check_out - p_check_in) * t.price_per_night
    FROM hotel.rooms r JOIN hotel.room_types rt USING (room_type_id)
    JOIN hotel.tariffs t USING (room_type_id)
    WHERE rt.capacity >= p_min_capacity AND t.is_current
      AND p_check_in >= t.valid_from AND p_check_in BETWEEN t.season_start AND t.season_end
      AND hotel.fn_is_room_available(r.room_id, p_check_in, p_check_out);
$$;

CREATE OR REPLACE PROCEDURE sp_create_booking(
    p_guest_id bigint, p_room_id bigint, p_employee_id bigint,
    p_check_in date, p_check_out date, OUT p_booking_id bigint, p_guest_age smallint DEFAULT 25
) LANGUAGE plpgsql AS $$
DECLARE
    rate hotel.tariffs%ROWTYPE;
BEGIN
    IF NOT hotel.fn_is_room_available(p_room_id, p_check_in, p_check_out) THEN
        RAISE EXCEPTION 'Номер недоступен';
    END IF;
    SELECT t.* INTO rate FROM hotel.tariffs t JOIN hotel.rooms r USING (room_type_id)
    WHERE r.room_id = p_room_id AND t.is_current AND p_check_in >= t.valid_from
      AND p_check_in BETWEEN t.season_start AND t.season_end
    ORDER BY t.price_per_night, t.tariff_id LIMIT 1;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Нет действующего тарифа';
    END IF;
    INSERT INTO hotel.bookings (guest_id, room_id, employee_id, tariff_id, check_in_date, check_out_date, total_amount)
    VALUES (p_guest_id, p_room_id, p_employee_id, rate.tariff_id, p_check_in, p_check_out,
            (p_check_out - p_check_in) * rate.price_per_night)
    RETURNING booking_id INTO p_booking_id;
    INSERT INTO hotel.booking_guests (booking_id, guest_id, age, is_child)
    VALUES (p_booking_id, p_guest_id, p_guest_age, p_guest_age < 18);
END;
$$;

CREATE OR REPLACE PROCEDURE sp_cancel_booking(p_booking_id bigint)
LANGUAGE plpgsql AS $$
DECLARE
    room bigint;
BEGIN
    UPDATE hotel.bookings SET status = 'cancelled'
    WHERE booking_id = p_booking_id AND status NOT IN ('cancelled', 'checked_out')
    RETURNING room_id INTO room;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Бронь отсутствует или отмена невозможна';
    END IF;
    UPDATE hotel.rooms SET status = 'available'
    WHERE room_id = room AND status = 'occupied'
      AND NOT EXISTS (SELECT 1 FROM hotel.bookings WHERE room_id = room AND status = 'checked_in');
END;
$$;
