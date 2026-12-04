-- ============================================================
-- База данных «Учёт заявок сервисного центра»
-- Полный скрипт создания + тестовые данные
-- СУБД: PostgreSQL 13+
-- ============================================================

CREATE DATABASE service_center;

-- Далее подключиться к базе service_center
\c service_center


-- ============================================================
-- 2. Таблицы
-- ============================================================

CREATE TABLE clients (
    client_id   SERIAL PRIMARY KEY,
    full_name   VARCHAR(100) NOT NULL,
    phone       VARCHAR(20)  NOT NULL UNIQUE,
    email       VARCHAR(100),
    created_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE devices (
    device_id   SERIAL PRIMARY KEY,
    type        VARCHAR(50)  NOT NULL,
    model       VARCHAR(100) NOT NULL,
    description TEXT
);

CREATE TABLE executors (
    executor_id SERIAL PRIMARY KEY,
    full_name   VARCHAR(100) NOT NULL,
    position    VARCHAR(50),
    phone       VARCHAR(20),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE statuses (
    status_id   SERIAL PRIMARY KEY,
    name        VARCHAR(50) NOT NULL UNIQUE,
    description TEXT
);

CREATE TABLE requests (
    request_id      SERIAL PRIMARY KEY,
    client_id       INT NOT NULL REFERENCES clients(client_id),
    device_id       INT NOT NULL REFERENCES devices(device_id),
    executor_id     INT REFERENCES executors(executor_id),
    status_id       INT NOT NULL REFERENCES statuses(status_id),
    description     TEXT NOT NULL,
    warranty        BOOLEAN NOT NULL DEFAULT FALSE,
    price           NUMERIC(10, 2) CHECK (price >= 0),
    created_at      TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completion_date DATE
);

CREATE TABLE status_history (
    history_id  SERIAL PRIMARY KEY,
    request_id  INT NOT NULL REFERENCES requests(request_id) ON DELETE CASCADE,
    status_id   INT NOT NULL REFERENCES statuses(status_id),
    executor_id INT REFERENCES executors(executor_id),
    changed_at  TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 3. Индексы и комментарии
-- ============================================================

CREATE INDEX idx_requests_status  ON requests(status_id);
CREATE INDEX idx_requests_created ON requests(created_at);
CREATE INDEX idx_requests_client  ON requests(client_id);
CREATE INDEX idx_clients_phone    ON clients(phone);

COMMENT ON TABLE  clients          IS 'Клиенты сервисного центра';
COMMENT ON TABLE  devices          IS 'Справочник устройств';
COMMENT ON TABLE  executors        IS 'Исполнители (мастера)';
COMMENT ON TABLE  statuses         IS 'Справочник статусов заявок';
COMMENT ON TABLE  requests         IS 'Заявки на ремонт';
COMMENT ON TABLE  status_history   IS 'История смены статусов заявок';
COMMENT ON COLUMN requests.warranty IS 'TRUE — гарантийный случай (скидка 50%)';

-- ============================================================
-- 4. Тестовые данные
-- ============================================================

INSERT INTO statuses (name, description) VALUES
('Новая',     'Заявка зарегистрирована, исполнитель не назначен'),
('В работе',  'Исполнитель назначен, ремонт выполняется'),
('Выполнена', 'Ремонт завершён, стоимость зафиксирована'),
('Отклонена', 'Заявка отклонена (неисправимость, отказ клиента)'),
('Архив',     'Заявка перенесена в архив');

INSERT INTO executors (full_name, position, phone) VALUES
('Иванов А.А.',   'Мастер по ремонту ПК',       '89991234567'),
('Петров Б.Б.',   'Специалист по смартфонам',   '89997654321'),
('Сидорова В.В.', 'Мастер по ноутбукам',        '89991112233'),
('Кузнецов Г.Г.', 'Мастер по ремонту ПК',       '89995554433'),
('Смирнова Д.Д.', 'Оператор приёмки',           '89996667788');

INSERT INTO devices (type, model, description) VALUES
('Смартфон', 'iPhone 13',        'Apple iPhone 13 128GB'),
('Ноутбук',  'Dell XPS 13',      'Dell XPS 13 2020, i7/16GB'),
('ПК',       'Gaming PC Custom', 'Сборный игровой ПК, Ryzen 5'),
('Планшет',  'iPad Pro 12.9',    'Apple iPad Pro 2021'),
('Смартфон', 'Samsung S22',      'Samsung Galaxy S22 256GB'),
('Ноутбук',  'Lenovo IdeaPad 3', 'Lenovo IdeaPad 3 15ITL6');

INSERT INTO clients (full_name, phone, email) VALUES
('Петров Пётр Петрович',     '89001112233', 'petrov@example.com'),
('Ильина Мария Сергеевна',   '89004445566', 'ilina@example.com'),
('Волков Сергей Иванович',   '89007778899', 'volkov@example.com'),
('Зайцева Анна Дмитриевна',  '890023456789', 'zaytseva@example.com'),
('Козлов Дмитрий Олегович',  '89005556677', 'kozlov@example.com'),
('Морозова Ольга Павловна',  '89008889900', 'morozova@example.com'),
('Никитин Артём Валерьевич', '89001231234', 'nikitin@example.com'),
('Орлова Екатерина Львовна', '89004324321', 'orlova@example.com');

INSERT INTO requests
    (client_id, device_id, executor_id, status_id, description, warranty, price, created_at, completion_date)
VALUES
    (1, 1, 1, 3, 'Не работает фронтальная камера',          TRUE,  2500.00, '2025-11-03 10:15:00', '2025-11-06'),
    (2, 2, 3, 3, 'Перегрев, шумит вентилятор',              FALSE, 4800.00, '2025-11-04 12:30:00', '2025-11-07'),
    (3, 3, 4, 2, 'Не включается после скачка напряжения',    FALSE,   NULL,  '2025-11-10 09:00:00', NULL),
    (4, 4, 2, 2, 'Разбит экран после падения',              FALSE,  NULL,   '2025-11-12 14:45:00', NULL),
    (5, 5, NULL, 1, 'Быстро разряжается аккумулятор',        FALSE,  NULL,   '2025-11-20 11:20:00', NULL),
    (6, 6, 3, 1, 'Не заряжается через основной разъём',       TRUE,  NULL,   '2025-11-24 16:05:00', NULL),
    (7, 1, 1, 4, 'Утоплен в воде, ремонт нецелесообразен',    FALSE,  500.00, '2025-11-26 10:00:00', '2025-11-26'),
    (8, 2, NULL, 5, 'Требуется диагностика, клиент забрал устройство', FALSE, NULL, '2025-10-15 13:40:00', NULL),
    (1, 6, 2, 2, 'Замена дисплея после падения',             FALSE,  NULL,   '2025-12-01 09:30:00', NULL),
    (2, 3, 4, 1, 'Плановая чистка и замена термопасты',       FALSE,  NULL,   '2025-12-03 15:10:00', NULL);

INSERT INTO status_history (request_id, status_id, executor_id, changed_at) VALUES
    (1, 1, 1, '2025-11-03 10:15:00'),
    (1, 2, 1, '2025-11-03 14:00:00'),
    (1, 3, 1, '2025-11-06 17:30:00'),
    (2, 1, 3, '2025-11-04 12:30:00'),
    (2, 2, 3, '2025-11-04 15:00:00'),
    (2, 3, 3, '2025-11-07 18:00:00'),
    (3, 1, 4, '2025-11-10 09:00:00'),
    (3, 2, 4, '2025-11-10 11:15:00'),
    (4, 1, 2, '2025-11-12 14:45:00'),
    (4, 2, 2, '2025-11-13 10:00:00'),
    (5, 1, NULL, '2025-11-20 11:20:00'),
    (6, 1, NULL, '2025-11-24 16:05:00'),
    (7, 1, 1, '2025-11-26 10:00:00'),
    (7, 4, 1, '2025-11-26 12:30:00'),
    (8, 1, NULL, '2025-10-15 13:40:00'),
    (8, 5, NULL, '2025-10-20 10:00:00'),
    (9, 1, 2, '2025-12-01 09:30:00'),
    (9, 2, 2, '2025-12-01 11:00:00'),
    (10, 1, NULL, '2025-12-03 15:10:00');

-- ============================================================
-- 5. Представление v_requests_full
-- ============================================================

CREATE VIEW v_requests_full AS
SELECT
    r.request_id,
    r.created_at,
    c.full_name   AS client_name,
    c.phone       AS client_phone,
    d.type        AS device_type,
    d.model       AS device_model,
    r.description,
    r.warranty,
    r.price,
    r.completion_date,
    s.name        AS status_name,
    e.full_name   AS executor_name
FROM requests r
JOIN clients  c ON c.client_id = r.client_id
JOIN devices  d ON d.device_id = r.device_id
JOIN statuses s ON s.status_id = r.status_id
LEFT JOIN executors e ON e.executor_id = r.executor_id;

COMMENT ON VIEW v_requests_full IS 'Развёрнутый список заявок со связями из всех справочников';

-- ============================================================
-- 6. Триггер: автоматическая запись в status_history
-- ============================================================

CREATE OR REPLACE FUNCTION fn_log_status_change()
RETURNS TRIGGER AS $$
BEGIN
    -- Запись добавляется только при фактической смене статуса
    IF NEW.status_id IS DISTINCT FROM OLD.status_id THEN
        INSERT INTO status_history (request_id, status_id, executor_id, changed_at)
        VALUES (NEW.request_id, NEW.status_id, NEW.executor_id, CURRENT_TIMESTAMP);
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_status_history
    AFTER UPDATE OF status_id ON requests
    FOR EACH ROW
    EXECUTE FUNCTION fn_log_status_change();

COMMENT ON TRIGGER trg_status_history ON requests IS 'Автоматически добавляет запись в историю при смене статуса заявки';

-- ============================================================
-- 7. Контрольные проверки (выполняются отдельно)
-- ============================================================

-- Сколько записей в каждой таблице (должно быть: 8/6/5/5/10/19)
SELECT 'clients'  AS tbl, COUNT(*) FROM clients
UNION ALL SELECT 'devices',        COUNT(*) FROM devices
UNION ALL SELECT 'executors',      COUNT(*) FROM executors
UNION ALL SELECT 'statuses',       COUNT(*) FROM statuses
UNION ALL SELECT 'requests',       COUNT(*) FROM requests
UNION ALL SELECT 'status_history', COUNT(*) FROM status_history;

-- Проверка триггера: смените статус заявки 5 — в историю добавится запись
UPDATE requests SET status_id = 2, executor_id = 1 WHERE request_id = 5;
SELECT * FROM status_history WHERE request_id = 5 ORDER BY changed_at;

-- Проверка представления
SELECT * FROM v_requests_full ORDER BY request_id;
