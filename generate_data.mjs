import { writeFileSync } from 'node:fs';

let seed = 42;
function random(n) {
    seed = (1664525 * seed + 1013904223) >>> 0;
    return seed % n;
}

function save(table, header, rows) {
    const csv = [header, ...rows.map(row => row.join(','))].join('\n');
    writeFileSync(new URL(table + '.csv', import.meta.url), csv + '\n');
}

const range = n => Array.from({length: n}, (_, i) => i + 1);
const types = range(50).map(id => {
    const capacity = (id - 1) % 6 + 1;
    return [id, 'Категория ' + id, capacity, 12 + capacity * 6 + random(6), Math.min(4, capacity)];
});
save('room_types', 'room_type_id,name,capacity,area_m2,beds_count', types);

const rooms = range(60).map(id => {
    const floor = Math.ceil(id / 6);
    return [id, floor * 100 + (id - 1) % 6 + 1, floor,
        ['available','occupied','maintenance','cleaning'][(id - 1) % 4], (id - 1) % 50 + 1];
});
save('rooms', 'room_id,room_number,floor,status,room_type_id', rooms);

const amenities = 'Wi-Fi|Телевизор|Холодильник|Чайник|Фен|Сейф|Мини-бар|Кондиционер|Телефон|Балкон|Терраса|Душ|Ванна|Биде|Халат|Тапочки|Полотенца|Зеркало|Рабочий стол|Шкаф|Диван|Кресло|Утюг|Гладильная доска|Будильник|Кофемашина|Микроволновая печь|Плита|Тостер|Посуда|Обеденный стол|Детская кроватка|Плотные шторы|Шумоизоляция|Тёплый пол|Обогреватель|Вентилятор|Очиститель воздуха|Увлажнитель|Камин|Ночник|Настольная лампа|USB-розетка|Проектор|Спутниковое ТВ|Игровая приставка|Весы|Сушилка|Стиральная машина|Посудомоечная машина'.split('|');
save('amenities', 'amenity_id,name', amenities.map((name,i) => [i+1,name]));
save('room_amenities', 'room_id,amenity_id', rooms.flatMap(([id]) =>
    range(2 + id % 3).map(j => [id, (id + j - 2) % 50 + 1])));

const names = 'Завтрак|Обед|Ужин|Кофе|Доставка еды|Трансфер|Парковка|Прокат велосипеда|Массаж|Сауна|Бассейн|Спа|Химчистка|Стирка|Глажка|Экскурсия|Аренда зала|Печать документов|Ксерокопия|Сканирование|Ранний заезд|Поздний выезд|Хранение багажа|Услуги няни|Доставка цветов|Прокат автомобиля|Тренажёрный зал|Йога|Теннис|Бильярд|Боулинг|Караоке|Прокат лыж|Прокат коньков|Верховая езда|Фотосессия|Украшение номера|Дополнительная уборка|Замена белья|Чистка обуви|Услуги переводчика|Аренда проектора|Аренда ноутбука|Солярий|Маникюр|Стрижка|Косметолог|Зарядка электромобиля|Размещение питомца|Завтрак в номер'.split('|');
const services = names.map((name,i) => [i+1,name,100 + random(40)*50]);
save('services', 'service_id,name,price', services);

function person(id) {
    const surname = 'Смирнов Иванов Соколов Волков Петров Орлов Кузнецов Морозов Белов Попов'.split(' ')[(id-1)%10];
    const first = 'Иван Олег Антон Пётр Павел Роман Илья Андрей'.split(' ')[Math.floor((id-1)/10)];
    return [surname, first, [null,'Иванович','Олегович','Петрович'][id%4]];
}
const guests = range(80).map(id => [id, ...person(id), (id > 64 ? 2015 : 1970 + id%30) + '-01-01',
    '+7999000' + (1000+id), id%5 ? 'guest'+id+'@example.org' : null, '4000', 100000+id]);
save('guests','guest_id,last_name,first_name,middle_name,birth_date,phone,email,passport_series,passport_number', guests);
save('employees','employee_id,last_name,first_name,middle_name,phone,hire_date,position',
    range(50).map(id => [id,...person(id),'+7999100'+(1000+id),'2021-05-01',
        ['Администратор','Менеджер','Портье'][id%3]]));

const tariffs = range(70).map(id => {
    const current = id <= 50;
    const type = current ? id : id-50;
    const year = current ? 2025 : 2024;
    return [id,'T'+type,type,'Круглый год',2000+type*100+(current ? 200 : 0),
        year+'-01-01',year+'-12-31',year+'-01-01',current ? null : '2025-01-01',current];
});
save('tariffs','tariff_id,tariff_code,room_type_id,season_name,price_per_night,season_start,season_end,valid_from,valid_to,is_current', tariffs);

const bookings = [], residents = [], extras = [], payments = [];
for (const id of range(90)) {
    const room = (id-1)%60+1;
    const type = rooms[room-1][4];
    const tariff = id <= 20 ? type+50 : type;
    const year = id <= 20 ? 2024 : 2025;
    const month = id > 60 && id <= 86 ? '08' : '06';
    const date = year+'-'+month;
    const status = id > 86 ? 'cancelled' : ['checked_out','confirmed','checked_in','pending'][(id-1)%4];
    const guest = (id-1)%64+1;
    const capacity = types[type-1][2];
    const group = [guest];
    if (capacity >= 3) group.push(65 + id%16);
    if (capacity >= 5 && id%2 && id <= 48) group.push(guest%64+1);
    for (const g of group) {
        const age = year - Number(guests[g-1][4].slice(0,4));
        residents.push([id,g,age,age < 18]);
    }
    let total = 3 * tariffs[tariff-1][4];
    for (const j of range(id%3 + (id%9 === 2 ? 1 : 0))) {
        const [service,,price] = services[(id+j-2)%50];
        const qty = 1+random(5);
        extras.push([id,service,qty,price]);
        total += qty * price;
    }
    bookings.push([id,guest,room,(id-1)%50+1,tariff,date+'-10',date+'-13',status,total,date+'-01T09:00:00Z']);
    if (status !== 'pending' && status !== 'cancelled') {
        const parts = id <= 39 ? 2 : 1;
        for (const part of range(parts)) {
            const method = ['card','cash','bank_transfer','online'][payments.length%4];
            payments.push([payments.length+1,id,total/parts,method,date+'-0'+(part+1)+'T12:00:00Z']);
        }
    }
}
save('bookings','booking_id,guest_id,room_id,employee_id,tariff_id,check_in_date,check_out_date,status,total_amount,created_at', bookings);
save('booking_guests','booking_id,guest_id,age,is_child', residents);
save('booking_services','booking_id,service_id,quantity,unit_price', extras);
save('payments','payment_id,booking_id,amount,payment_method,paid_at', payments);
