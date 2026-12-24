SET search_path TO hotel, public;

TRUNCATE room_types, rooms, amenities, room_amenities, services, guests, employees, tariffs, bookings, booking_guests, booking_services, payments RESTART IDENTITY CASCADE;

\copy hotel.room_types FROM 'data/room_types.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.rooms FROM 'data/rooms.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.amenities FROM 'data/amenities.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.room_amenities FROM 'data/room_amenities.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.services FROM 'data/services.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.guests FROM 'data/guests.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.employees FROM 'data/employees.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.tariffs FROM 'data/tariffs.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.bookings FROM 'data/bookings.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.booking_guests FROM 'data/booking_guests.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.booking_services FROM 'data/booking_services.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')
\copy hotel.payments FROM 'data/payments.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8')

SELECT setval(pg_get_serial_sequence('hotel.room_types', 'room_type_id'), COALESCE((SELECT MAX(room_type_id) FROM hotel.room_types), 1), true);
SELECT setval(pg_get_serial_sequence('hotel.rooms', 'room_id'), COALESCE((SELECT MAX(room_id) FROM hotel.rooms), 1), true);
SELECT setval(pg_get_serial_sequence('hotel.amenities', 'amenity_id'), COALESCE((SELECT MAX(amenity_id) FROM hotel.amenities), 1), true);
SELECT setval(pg_get_serial_sequence('hotel.services', 'service_id'), COALESCE((SELECT MAX(service_id) FROM hotel.services), 1), true);
SELECT setval(pg_get_serial_sequence('hotel.guests', 'guest_id'), COALESCE((SELECT MAX(guest_id) FROM hotel.guests), 1), true);
SELECT setval(pg_get_serial_sequence('hotel.employees', 'employee_id'), COALESCE((SELECT MAX(employee_id) FROM hotel.employees), 1), true);
SELECT setval(pg_get_serial_sequence('hotel.tariffs', 'tariff_id'), COALESCE((SELECT MAX(tariff_id) FROM hotel.tariffs), 1), true);
SELECT setval(pg_get_serial_sequence('hotel.bookings', 'booking_id'), COALESCE((SELECT MAX(booking_id) FROM hotel.bookings), 1), true);
SELECT setval(pg_get_serial_sequence('hotel.payments', 'payment_id'), COALESCE((SELECT MAX(payment_id) FROM hotel.payments), 1), true);
