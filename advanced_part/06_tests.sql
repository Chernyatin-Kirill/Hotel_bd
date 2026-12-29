SET search_path TO hotel, public;

BEGIN;
-- RESTART внутри транзакции позволяет откатить и тестовые значения IDENTITY.
DO $$
DECLARE
    id bigint;
    hist bigint;
    before_sum numeric;
BEGIN
    EXECUTE format('ALTER TABLE bookings ALTER COLUMN booking_id RESTART WITH %s',
                   (SELECT max(booking_id) + 1 FROM bookings));
    EXECUTE format('ALTER TABLE tariffs ALTER COLUMN tariff_id RESTART WITH %s',
                   (SELECT max(tariff_id) + 1 FROM tariffs));

    ASSERT fn_is_room_available(2, '2025-07-01', '2025-07-04');
    ASSERT NOT fn_is_room_available(2, '2025-07-04', '2025-07-01');
    ASSERT NOT fn_is_room_available(3, '2025-07-01', '2025-07-04');
    ASSERT NOT fn_is_room_available(2, '2024-06-11', '2024-06-12');
    ASSERT fn_calculate_booking_total(1) = 6800;
    ASSERT fn_calculate_booking_total(-1) IS NULL;
    ASSERT EXISTS (SELECT 1 FROM fn_get_available_rooms('2025-07-01','2025-07-04',2::smallint)
                   WHERE room_id = 2 AND estimated_stay_cost = 7200);
    ASSERT NOT EXISTS (SELECT 1 FROM fn_get_available_rooms('2025-07-01','2025-07-04',7::smallint));
    RAISE NOTICE 'OK: 3 функции';

    CALL sp_create_booking(1, 2, 1, '2025-07-01', '2025-07-04', id);
    ASSERT (SELECT total_amount = 7200 AND tariff_id = 2 FROM bookings WHERE booking_id = id);
    ASSERT EXISTS (SELECT 1 FROM booking_guests WHERE booking_id = id AND guest_id = 1 AND age = 25 AND NOT is_child);
    BEGIN
        CALL sp_create_booking(1, 2, 1, '2025-07-01', '2025-07-04', id);
        ASSERT false;
    EXCEPTION WHEN raise_exception THEN ASSERT SQLERRM = 'Номер недоступен';
    END;
    BEGIN
        CALL sp_create_booking(1, 2, 1, '2023-07-01', '2023-07-04', id);
        ASSERT false;
    EXCEPTION WHEN raise_exception THEN ASSERT SQLERRM = 'Нет действующего тарифа';
    END;
    BEGIN
        UPDATE bookings SET tariff_id = 1 WHERE booking_id = id;
        ASSERT false;
    EXCEPTION WHEN raise_exception THEN ASSERT SQLERRM = 'Тариф не соответствует номеру или дате заезда';
    END;
    BEGIN
        UPDATE bookings SET tariff_id = 52 WHERE booking_id = id;
        ASSERT false;
    EXCEPTION WHEN raise_exception THEN ASSERT SQLERRM = 'Тариф не соответствует номеру или дате заезда';
    END;
    INSERT INTO booking_guests VALUES (id, 65, 10, true);
    BEGIN
        INSERT INTO booking_guests VALUES (id, 66, 10, true);
        ASSERT false;
    EXCEPTION WHEN raise_exception THEN ASSERT SQLERRM = 'Превышена вместимость номера';
    END;
    RAISE NOTICE 'OK: создание брони, тариф и вместимость';

    SELECT total_amount INTO before_sum FROM bookings WHERE booking_id = 1;
    INSERT INTO booking_services VALUES (id, 2, 1, 100);
    ASSERT (SELECT total_amount FROM bookings WHERE booking_id = id) = 7300;
    UPDATE booking_services SET booking_id = 1, quantity = 2 WHERE booking_id = id;
    ASSERT (SELECT total_amount FROM bookings WHERE booking_id = id) = 7200;
    ASSERT (SELECT total_amount FROM bookings WHERE booking_id = 1) = before_sum + 200;
    DELETE FROM booking_services WHERE booking_id = 1 AND service_id = 2;
    ASSERT (SELECT total_amount FROM bookings WHERE booking_id = 1) = before_sum;
    BEGIN
        INSERT INTO booking_services VALUES (id, 2, 0, 100);
        ASSERT false;
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    ASSERT (SELECT total_amount FROM bookings WHERE booking_id = id) = 7200;
    RAISE NOTICE 'OK: добавление, перенос, удаление и отказ по количеству';

    UPDATE tariffs SET price_per_night = 2600, valid_from = '2025-07-15' WHERE tariff_id = 2;
    SELECT tariff_id INTO STRICT hist FROM tariffs WHERE tariff_code = 'T2' AND NOT is_current
        AND valid_from = '2025-01-01' AND valid_to = '2025-07-15' AND price_per_night = 2400;
    ASSERT (SELECT tariff_id FROM bookings WHERE booking_id = id) = hist;
    ASSERT fn_calculate_booking_total(id) = 7200;
    ASSERT (SELECT tariff_id FROM bookings WHERE booking_id = 62) = 2;
    BEGIN
        UPDATE tariffs SET price_per_night = 5 WHERE tariff_id = hist;
        ASSERT false;
    EXCEPTION WHEN raise_exception THEN ASSERT SQLERRM = 'Архивная версия неизменяема';
    END;
    BEGIN
        UPDATE tariffs SET tariff_code = 'X' WHERE tariff_id = 2;
        ASSERT false;
    EXCEPTION WHEN raise_exception THEN ASSERT SQLERRM = 'Нельзя менять код или тип номера';
    END;
    RAISE NOTICE 'OK: SCD Type 2';

    CALL sp_cancel_booking(id);
    ASSERT (SELECT status FROM bookings WHERE booking_id = id) = 'cancelled';
    ASSERT (SELECT status FROM rooms WHERE room_id = 2) = 'available';
    BEGIN
        CALL sp_cancel_booking(id);
        ASSERT false;
    EXCEPTION WHEN raise_exception THEN ASSERT SQLERRM = 'Бронь отсутствует или отмена невозможна';
    END;
    RAISE NOTICE 'OK: отмена брони';
END;
$$;
ROLLBACK;
