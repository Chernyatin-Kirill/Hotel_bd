SET search_path TO hotel, public;

-- SCD Type 2 сохраняет историю цен для аудита. Суррогатный tariff_id
-- связывает прошлую бронь с конкретной версией и её ценой.
CREATE OR REPLACE FUNCTION tariffs_scd2_before() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF NOT OLD.is_current THEN
        RAISE EXCEPTION 'Архивная версия неизменяема';
    END IF;
    IF (NEW.tariff_code, NEW.room_type_id) IS DISTINCT FROM (OLD.tariff_code, OLD.room_type_id) THEN
        RAISE EXCEPTION 'Нельзя менять код или тип номера';
    END IF;
    IF (NEW.price_per_night, NEW.season_name, NEW.season_start, NEW.season_end)
       IS DISTINCT FROM (OLD.price_per_night, OLD.season_name, OLD.season_start, OLD.season_end) THEN
        IF NEW.valid_from IS NULL OR NEW.valid_from <= OLD.valid_from THEN
            NEW.valid_from := greatest(current_date, OLD.valid_from + 1);
        END IF;
        NEW.valid_to := NULL;
        NEW.is_current := true;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_tariffs_scd2_before ON tariffs;
CREATE TRIGGER trg_tariffs_scd2_before BEFORE UPDATE ON tariffs
FOR EACH ROW EXECUTE FUNCTION tariffs_scd2_before();

CREATE OR REPLACE FUNCTION tariffs_scd2_after() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_hist_tariff_id bigint;
BEGIN
    INSERT INTO hotel.tariffs (tariff_code, room_type_id, season_name, price_per_night,
                               season_start, season_end, valid_from, valid_to, is_current)
    VALUES (OLD.tariff_code, OLD.room_type_id, OLD.season_name, OLD.price_per_night,
            OLD.season_start, OLD.season_end, OLD.valid_from, NEW.valid_from, false)
    RETURNING tariff_id INTO v_hist_tariff_id;

    UPDATE hotel.bookings SET tariff_id = v_hist_tariff_id
    WHERE tariff_id = OLD.tariff_id AND check_in_date < NEW.valid_from;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_tariffs_scd2_after ON tariffs;
CREATE TRIGGER trg_tariffs_scd2_after AFTER UPDATE ON tariffs
FOR EACH ROW WHEN (OLD.is_current AND
    (NEW.price_per_night, NEW.season_name, NEW.season_start, NEW.season_end)
    IS DISTINCT FROM (OLD.price_per_night, OLD.season_name, OLD.season_start, OLD.season_end))
EXECUTE FUNCTION tariffs_scd2_after();
