-- Лабораторная работа № 2. Вариант 9. Отдел продаж автосалона.
-- Создайте пустую базу dealership_lab, затем подключитесь к ней и выполните файл.
-- Пример: psql -v ON_ERROR_STOP=1 -d dealership_lab -f dealership_3nf_data_vault.sql
-- Кодировка файла UTF-8. Скрипт создаёт схемы dealer_3nf и dealer_dv.
-- Схемы сохраняются. Демонстрационные данные в конце откатываются.

BEGIN;

CREATE SCHEMA dealer_3nf;
CREATE SCHEMA dealer_dv;

-- Часть 1. Оперативная модель в третьей нормальной форме.
CREATE TABLE dealer_3nf.customer (
    customer_no varchar(20) PRIMARY KEY,
    full_name text NOT NULL,
    phone varchar(20) NOT NULL
);

CREATE TABLE dealer_3nf.employee (
    employee_no varchar(20) PRIMARY KEY,
    full_name text NOT NULL
);

CREATE TABLE dealer_3nf.vehicle_model (
    model_code varchar(24) PRIMARY KEY,
    make text NOT NULL,
    model_name text NOT NULL,
    UNIQUE (make, model_name)
);

CREATE TABLE dealer_3nf.vehicle (
    vin varchar(17) PRIMARY KEY CHECK (vin ~ '^[A-HJ-NPR-Z0-9]{17}$'),
    model_code varchar(24) NOT NULL REFERENCES dealer_3nf.vehicle_model (model_code),
    manufacture_year smallint NOT NULL CHECK (manufacture_year BETWEEN 1886 AND 2100),
    color text NOT NULL
);

-- В рамках отдела по одному VIN хранится максимум один оформленный договор.
CREATE TABLE dealer_3nf.sale (
    contract_no varchar(24) PRIMARY KEY,
    vin varchar(17) NOT NULL UNIQUE REFERENCES dealer_3nf.vehicle (vin),
    customer_no varchar(20) NOT NULL REFERENCES dealer_3nf.customer (customer_no),
    employee_no varchar(20) NOT NULL REFERENCES dealer_3nf.employee (employee_no),
    sold_on date NOT NULL,
    amount_rub numeric(12,2) NOT NULL CHECK (amount_rub > 0 AND amount_rub <> 'NaN'::numeric)
);

COMMENT ON TABLE dealer_3nf.customer IS 'Покупатели и их актуальные контактные данные';
COMMENT ON TABLE dealer_3nf.employee IS 'Сотрудники отдела продаж';
COMMENT ON TABLE dealer_3nf.vehicle_model IS 'Справочник марок и моделей по внутреннему коду';
COMMENT ON TABLE dealer_3nf.vehicle IS 'Экземпляры автомобилей, идентифицируемые по VIN';
COMMENT ON TABLE dealer_3nf.sale IS 'Оформленные сделки. Сумма указана в рублях';

-- Часть 2. Data Vault с суррогатными ключами, временем загрузки и источником.
-- Хабы хранят уникальные бизнес-ключи. Описательные поля находятся в спутниках.
CREATE TABLE dealer_dv.hub_customer (
    customer_hk bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_no varchar(20) NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    record_source text NOT NULL
);

CREATE TABLE dealer_dv.hub_employee (
    employee_hk bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    employee_no varchar(20) NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    record_source text NOT NULL
);

CREATE TABLE dealer_dv.hub_vehicle_model (
    model_hk bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    model_code varchar(24) NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    record_source text NOT NULL
);

CREATE TABLE dealer_dv.hub_vehicle (
    vehicle_hk bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vin varchar(17) NOT NULL UNIQUE CHECK (vin ~ '^[A-HJ-NPR-Z0-9]{17}$'),
    loaded_at timestamptz NOT NULL,
    record_source text NOT NULL
);

CREATE TABLE dealer_dv.hub_sale (
    sale_hk bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    contract_no varchar(24) NOT NULL UNIQUE,
    loaded_at timestamptz NOT NULL,
    record_source text NOT NULL
);

-- Связи идентифицируют сочетания участников. UNIQUE защищает от дублирования.
CREATE TABLE dealer_dv.link_vehicle_model (
    vehicle_model_lk bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vehicle_hk bigint NOT NULL REFERENCES dealer_dv.hub_vehicle (vehicle_hk),
    model_hk bigint NOT NULL REFERENCES dealer_dv.hub_vehicle_model (model_hk),
    loaded_at timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (vehicle_hk, model_hk)
);

CREATE TABLE dealer_dv.link_sale (
    sale_lk bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sale_hk bigint NOT NULL REFERENCES dealer_dv.hub_sale (sale_hk),
    vehicle_hk bigint NOT NULL REFERENCES dealer_dv.hub_vehicle (vehicle_hk),
    customer_hk bigint NOT NULL REFERENCES dealer_dv.hub_customer (customer_hk),
    employee_hk bigint NOT NULL REFERENCES dealer_dv.hub_employee (employee_hk),
    loaded_at timestamptz NOT NULL,
    record_source text NOT NULL,
    UNIQUE (sale_hk, vehicle_hk, customer_hk, employee_hk)
);

-- Спутники получают новую строку при изменении атрибутов.
-- PK состоит из ключа родителя и времени версии загрузки.
CREATE TABLE dealer_dv.sat_customer (
    customer_hk bigint REFERENCES dealer_dv.hub_customer (customer_hk),
    loaded_at timestamptz,
    record_source text NOT NULL,
    full_name text NOT NULL,
    phone varchar(20) NOT NULL,
    PRIMARY KEY (customer_hk, loaded_at)
);

CREATE TABLE dealer_dv.sat_employee (
    employee_hk bigint REFERENCES dealer_dv.hub_employee (employee_hk),
    loaded_at timestamptz,
    record_source text NOT NULL,
    full_name text NOT NULL,
    PRIMARY KEY (employee_hk, loaded_at)
);

CREATE TABLE dealer_dv.sat_vehicle_model (
    model_hk bigint REFERENCES dealer_dv.hub_vehicle_model (model_hk),
    loaded_at timestamptz,
    record_source text NOT NULL,
    make text NOT NULL,
    model_name text NOT NULL,
    PRIMARY KEY (model_hk, loaded_at)
);

CREATE TABLE dealer_dv.sat_vehicle (
    vehicle_hk bigint REFERENCES dealer_dv.hub_vehicle (vehicle_hk),
    loaded_at timestamptz,
    record_source text NOT NULL,
    manufacture_year smallint NOT NULL CHECK (manufacture_year BETWEEN 1886 AND 2100),
    color text NOT NULL,
    PRIMARY KEY (vehicle_hk, loaded_at)
);

CREATE TABLE dealer_dv.sat_sale_terms (
    sale_lk bigint REFERENCES dealer_dv.link_sale (sale_lk),
    loaded_at timestamptz,
    record_source text NOT NULL,
    sold_on date NOT NULL,
    amount_rub numeric(12,2) NOT NULL CHECK (amount_rub > 0 AND amount_rub <> 'NaN'::numeric),
    PRIMARY KEY (sale_lk, loaded_at)
);

COMMENT ON TABLE dealer_dv.hub_customer IS 'Бизнес-ключ покупателя: customer_no';
COMMENT ON TABLE dealer_dv.hub_employee IS 'Бизнес-ключ сотрудника: employee_no';
COMMENT ON TABLE dealer_dv.hub_vehicle_model IS 'Бизнес-ключ модели: model_code';
COMMENT ON TABLE dealer_dv.hub_vehicle IS 'Бизнес-ключ автомобиля: VIN';
COMMENT ON TABLE dealer_dv.hub_sale IS 'Бизнес-ключ сделки: номер договора contract_no';
COMMENT ON TABLE dealer_dv.link_vehicle_model IS 'Соответствие экземпляра автомобиля модели';
COMMENT ON TABLE dealer_dv.link_sale IS 'Договор, автомобиль, покупатель и сотрудник';
COMMENT ON TABLE dealer_dv.sat_customer IS 'История имени и телефона покупателя';
COMMENT ON TABLE dealer_dv.sat_employee IS 'История имени сотрудника';
COMMENT ON TABLE dealer_dv.sat_vehicle_model IS 'История марки и названия модели';
COMMENT ON TABLE dealer_dv.sat_vehicle IS 'История года выпуска и цвета по VIN';
COMMENT ON TABLE dealer_dv.sat_sale_terms IS 'История даты и суммы оформленной сделки';
COMMENT ON COLUMN dealer_dv.sat_sale_terms.sold_on IS 'Дата продажи в источнике. loaded_at хранит время её регистрации в хранилище';

COMMIT;

-- Часть 3. Проверка на условном договоре. Транзакция в конце откатывается.
BEGIN;
SET LOCAL TIME ZONE 'UTC';

INSERT INTO dealer_3nf.customer (customer_no, full_name, phone)
VALUES ('C-001', 'Анна Смирнова', '+70000000001');
INSERT INTO dealer_3nf.employee (employee_no, full_name)
VALUES ('E-001', 'Сергей Волков');
INSERT INTO dealer_3nf.vehicle_model (model_code, make, model_name)
VALUES ('M-001', 'Lada', 'Vesta');
INSERT INTO dealer_3nf.vehicle (vin, model_code, manufacture_year, color)
VALUES ('XTA218000P0000001', 'M-001', 2025, 'Белый');
INSERT INTO dealer_3nf.sale (contract_no, vin, customer_no, employee_no, sold_on, amount_rub)
VALUES ('S-001', 'XTA218000P0000001', 'C-001', 'E-001', DATE '2026-03-05', 1500000);

-- Первая загрузка. Сначала хабы, затем связи и спутники.
INSERT INTO dealer_dv.hub_customer (customer_no, loaded_at, record_source)
SELECT customer_no, TIMESTAMPTZ '2026-03-05 10:00:00+00', 'DEALER_3NF' FROM dealer_3nf.customer;
INSERT INTO dealer_dv.hub_employee (employee_no, loaded_at, record_source)
SELECT employee_no, TIMESTAMPTZ '2026-03-05 10:00:00+00', 'DEALER_3NF' FROM dealer_3nf.employee;
INSERT INTO dealer_dv.hub_vehicle_model (model_code, loaded_at, record_source)
SELECT model_code, TIMESTAMPTZ '2026-03-05 10:00:00+00', 'DEALER_3NF' FROM dealer_3nf.vehicle_model;
INSERT INTO dealer_dv.hub_vehicle (vin, loaded_at, record_source)
SELECT vin, TIMESTAMPTZ '2026-03-05 10:00:00+00', 'DEALER_3NF' FROM dealer_3nf.vehicle;
INSERT INTO dealer_dv.hub_sale (contract_no, loaded_at, record_source)
SELECT contract_no, TIMESTAMPTZ '2026-03-05 10:00:00+00', 'DEALER_3NF' FROM dealer_3nf.sale;

INSERT INTO dealer_dv.link_vehicle_model (vehicle_hk, model_hk, loaded_at, record_source)
SELECT v.vehicle_hk, m.model_hk, v.loaded_at, v.record_source
FROM dealer_3nf.vehicle AS src
JOIN dealer_dv.hub_vehicle AS v USING (vin)
JOIN dealer_dv.hub_vehicle_model AS m USING (model_code);

INSERT INTO dealer_dv.link_sale (sale_hk, vehicle_hk, customer_hk, employee_hk, loaded_at, record_source)
SELECT s.sale_hk, v.vehicle_hk, c.customer_hk, e.employee_hk, s.loaded_at, s.record_source
FROM dealer_3nf.sale AS src
JOIN dealer_dv.hub_sale AS s USING (contract_no)
JOIN dealer_dv.hub_vehicle AS v USING (vin)
JOIN dealer_dv.hub_customer AS c USING (customer_no)
JOIN dealer_dv.hub_employee AS e USING (employee_no);

INSERT INTO dealer_dv.sat_customer (customer_hk, loaded_at, record_source, full_name, phone)
SELECT h.customer_hk, h.loaded_at, h.record_source, src.full_name, src.phone
FROM dealer_3nf.customer AS src JOIN dealer_dv.hub_customer AS h USING (customer_no);
INSERT INTO dealer_dv.sat_employee (employee_hk, loaded_at, record_source, full_name)
SELECT h.employee_hk, h.loaded_at, h.record_source, src.full_name
FROM dealer_3nf.employee AS src JOIN dealer_dv.hub_employee AS h USING (employee_no);
INSERT INTO dealer_dv.sat_vehicle_model (model_hk, loaded_at, record_source, make, model_name)
SELECT h.model_hk, h.loaded_at, h.record_source, src.make, src.model_name
FROM dealer_3nf.vehicle_model AS src JOIN dealer_dv.hub_vehicle_model AS h USING (model_code);
INSERT INTO dealer_dv.sat_vehicle (vehicle_hk, loaded_at, record_source, manufacture_year, color)
SELECT h.vehicle_hk, h.loaded_at, h.record_source, src.manufacture_year, src.color
FROM dealer_3nf.vehicle AS src JOIN dealer_dv.hub_vehicle AS h USING (vin);
INSERT INTO dealer_dv.sat_sale_terms (sale_lk, loaded_at, record_source, sold_on, amount_rub)
SELECT l.sale_lk, l.loaded_at, l.record_source, src.sold_on, src.amount_rub
FROM dealer_3nf.sale AS src
JOIN dealer_dv.hub_sale AS h USING (contract_no)
JOIN dealer_dv.link_sale AS l USING (sale_hk);

-- Уточнение номера телефона и суммы. 3NF обновляется, Data Vault добавляет версии.
UPDATE dealer_3nf.customer SET phone = '+70000000002' WHERE customer_no = 'C-001';
UPDATE dealer_3nf.sale SET amount_rub = 1480000 WHERE contract_no = 'S-001';

INSERT INTO dealer_dv.sat_customer (customer_hk, loaded_at, record_source, full_name, phone)
SELECT h.customer_hk, TIMESTAMPTZ '2026-03-06 10:00:00+00', 'DEALER_3NF', src.full_name, src.phone
FROM dealer_3nf.customer AS src JOIN dealer_dv.hub_customer AS h USING (customer_no)
WHERE src.customer_no = 'C-001';

INSERT INTO dealer_dv.sat_sale_terms (sale_lk, loaded_at, record_source, sold_on, amount_rub)
SELECT l.sale_lk, TIMESTAMPTZ '2026-03-06 10:00:00+00', 'DEALER_3NF', src.sold_on, src.amount_rub
FROM dealer_3nf.sale AS src
JOIN dealer_dv.hub_sale AS h USING (contract_no)
JOIN dealer_dv.link_sale AS l USING (sale_hk)
WHERE src.contract_no = 'S-001';

-- Текущее значение в 3NF и версии на момент каждой загрузки в Data Vault.
SELECT s.contract_no, s.vin, c.phone, s.sold_on, s.amount_rub
FROM dealer_3nf.sale AS s
JOIN dealer_3nf.customer AS c USING (customer_no)
WHERE s.contract_no = 'S-001';

SELECT h.contract_no, v.vin, contact.phone, t.sold_on, t.amount_rub, t.loaded_at
FROM dealer_dv.hub_sale AS h
JOIN dealer_dv.link_sale AS l USING (sale_hk)
JOIN dealer_dv.hub_vehicle AS v USING (vehicle_hk)
JOIN dealer_dv.sat_sale_terms AS t USING (sale_lk)
JOIN LATERAL (
    SELECT c.phone
    FROM dealer_dv.sat_customer AS c
    WHERE c.customer_hk = l.customer_hk AND c.loaded_at <= t.loaded_at
    ORDER BY c.loaded_at DESC
    LIMIT 1
) AS contact ON true
WHERE h.contract_no = 'S-001'
ORDER BY t.loaded_at;

ROLLBACK;
