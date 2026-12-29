SET search_path TO hotel, public;

CREATE OR REPLACE FUNCTION validate_tariff() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM hotel.rooms r JOIN hotel.tariffs t USING (room_type_id)
        WHERE r.room_id = NEW.room_id AND t.tariff_id = NEW.tariff_id
          AND NEW.check_in_date <@ daterange(t.valid_from, t.valid_to)
          AND NEW.check_in_date BETWEEN t.season_start AND t.season_end
    ) THEN
        RAISE EXCEPTION 'Тариф не соответствует номеру или дате заезда';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_bookings_validate_tariff ON bookings;
CREATE TRIGGER trg_bookings_validate_tariff BEFORE INSERT OR UPDATE ON bookings
FOR EACH ROW EXECUTE FUNCTION validate_tariff();

CREATE OR REPLACE FUNCTION check_capacity() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    places smallint;
BEGIN
    IF TG_OP = 'UPDATE' AND OLD.booking_id = NEW.booking_id THEN
        RETURN NEW;
    END IF;
    SELECT rt.capacity INTO places FROM hotel.bookings b
    JOIN hotel.rooms r USING (room_id) JOIN hotel.room_types rt USING (room_type_id)
    WHERE b.booking_id = NEW.booking_id FOR UPDATE OF b;
    IF (SELECT count(*) FROM hotel.booking_guests WHERE booking_id = NEW.booking_id) >= places THEN
        RAISE EXCEPTION 'Превышена вместимость номера';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_guests_check_capacity ON booking_guests;
CREATE TRIGGER trg_booking_guests_check_capacity BEFORE INSERT OR UPDATE ON booking_guests
FOR EACH ROW EXECUTE FUNCTION check_capacity();

CREATE OR REPLACE FUNCTION recalc_total() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    UPDATE hotel.bookings SET total_amount = hotel.fn_calculate_booking_total(booking_id)
    WHERE booking_id IN (OLD.booking_id, NEW.booking_id);
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_booking_services_recalc_total ON booking_services;
CREATE TRIGGER trg_booking_services_recalc_total AFTER INSERT OR UPDATE OR DELETE ON booking_services
FOR EACH ROW EXECUTE FUNCTION recalc_total();
