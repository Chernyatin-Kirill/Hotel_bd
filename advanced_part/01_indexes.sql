SET search_path TO hotel, public;

-- B-tree для поиска истории гостя по внешнему ключу.
CREATE INDEX IF NOT EXISTS idx_bookings_guest_id ON bookings (guest_id);

-- B-tree для соединения броней с сотрудниками.
CREATE INDEX IF NOT EXISTS idx_bookings_employee_id ON bookings (employee_id);

-- Частичный B-tree для отбора заездов и выездов без отмен.
CREATE INDEX IF NOT EXISTS idx_bookings_active_dates ON bookings (check_in_date, check_out_date) WHERE status <> 'cancelled';

-- Покрывающий B-tree позволяет суммировать оплаты брони по индексу.
CREATE INDEX IF NOT EXISTS idx_payments_booking_inc ON payments (booking_id) INCLUDE (amount);

-- Частичный B-tree хранит текущую цену по типу без истории.
CREATE INDEX IF NOT EXISTS idx_tariffs_room_type_current ON tariffs (room_type_id) INCLUDE (price_per_night) WHERE is_current;

-- Hash для точного поиска по телефону.
CREATE INDEX IF NOT EXISTS idx_guests_phone_hash ON guests USING hash (phone);
