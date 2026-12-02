-- ============================================================================
-- ЛАБОРАТОРНА РОБОТА №5
-- Тема: Збережені програми в MySQL (тригери, процедури, функції, курсори)
-- ============================================================================

USE `mydb`;

-- ============================================================================
-- ЗАВДАННЯ 1: Додаткова таблиця зв'язку 1:M без фізичного Foreign Key.
-- Цілісність забезпечується тригерами.
-- ============================================================================

-- 1. Створюємо таблицю car_reviews (без FOREIGN KEY CONSTRAINT)
CREATE TABLE IF NOT EXISTS `car_reviews` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `rating` INT NOT NULL,
    `comment` VARCHAR(255) NULL,
    `cars_id` INT NOT NULL,
    `created_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb3;

-- 2. Тригер на INSERT в car_reviews: перевіряє, чи існує автомобіль
DROP TRIGGER IF EXISTS `trg_car_reviews_before_insert`;
DELIMITER $$
CREATE TRIGGER `trg_car_reviews_before_insert`
BEFORE INSERT ON `car_reviews`
FOR EACH ROW
BEGIN
    DECLARE v_parent INT DEFAULT NULL;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_parent = NULL;
    SELECT id INTO v_parent FROM cars WHERE id = NEW.cars_id FOR SHARE;
    IF v_parent IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Integrity violation: car with specified cars_id does not exist!';
    END IF;
END$$
DELIMITER ;

-- 3. Тригер на UPDATE в car_reviews: перевіряє новий cars_id
DROP TRIGGER IF EXISTS `trg_car_reviews_before_update`;
DELIMITER $$
CREATE TRIGGER `trg_car_reviews_before_update`
BEFORE UPDATE ON `car_reviews`
FOR EACH ROW
BEGIN
    DECLARE v_parent INT DEFAULT NULL;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_parent = NULL;
    SELECT id INTO v_parent FROM cars WHERE id = NEW.cars_id FOR SHARE;
    IF v_parent IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Integrity violation: car with specified cars_id does not exist!';
    END IF;
END$$
DELIMITER ;

-- 4. Тригер на DELETE в cars: забороняє видалення автомобіля, якщо у нього є відгуки
DROP TRIGGER IF EXISTS `trg_cars_before_delete_check_reviews`;
DELIMITER $$
CREATE TRIGGER `trg_cars_before_delete_check_reviews`
BEFORE DELETE ON `cars`
FOR EACH ROW
BEGIN
    DECLARE v_review INT DEFAULT NULL;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_review = NULL;
    SELECT id INTO v_review FROM car_reviews WHERE cars_id = OLD.id LIMIT 1 FOR UPDATE;
    IF v_review IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Integrity violation: Cannot delete car because it has reviews in car_reviews!';
    END IF;
END$$
DELIMITER ;


-- ============================================================================
-- ЗАВДАННЯ 2: Збережені процедури
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 2.a) Параметризована вставка нових значень у довільну таблицю (car_brands)
-- ----------------------------------------------------------------------------
-- Protect the referenced parent key on UPDATE as well as DELETE.
DROP TRIGGER IF EXISTS trg_cars_before_update_check_reviews;
DELIMITER $$
CREATE TRIGGER trg_cars_before_update_check_reviews
BEFORE UPDATE ON cars
FOR EACH ROW
BEGIN
    DECLARE v_review INT DEFAULT NULL;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_review = NULL;
    IF NEW.id <> OLD.id THEN
        SELECT id INTO v_review FROM car_reviews WHERE cars_id = OLD.id LIMIT 1 FOR UPDATE;
        IF v_review IS NOT NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot change car ID while reviews exist';
        END IF;
    END IF;
END$$
DELIMITER ;

DROP PROCEDURE IF EXISTS `sp_insert_car_brand`;
DELIMITER $$
CREATE PROCEDURE `sp_insert_car_brand`(
    IN p_brand_name VARCHAR(45)
)
BEGIN
    IF p_brand_name IS NULL OR TRIM(p_brand_name) = '' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'brand_name cannot be empty';
    END IF;

    INSERT INTO `car_brands` (`brand_name`) VALUES (TRIM(p_brand_name));
    SELECT LAST_INSERT_ID() AS `id`, TRIM(p_brand_name) AS `brand_name`;
END$$
DELIMITER ;


-- ----------------------------------------------------------------------------
-- 2.b) Реалізація зв’язку М:М між rentals та services за реально-існуючими
--      значеннями (знаходить послугу за її назвою p_service_name)
-- ----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS `sp_add_rental_service_by_name`;
DELIMITER $$
CREATE PROCEDURE `sp_add_rental_service_by_name`(
    IN p_user_email VARCHAR(100),
    IN p_license_plate VARCHAR(20),
    IN p_start_date DATE,
    IN p_service_name VARCHAR(100),
    IN p_quantity INT
)
BEGIN
    DECLARE v_rental_id INT;
    DECLARE v_service_id INT;
    DECLARE v_matches INT;
    DECLARE v_unit_price DECIMAL(10, 2);
    IF p_quantity IS NULL OR p_quantity <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'quantity must be positive';
    END IF;
    SELECT COUNT(*), MIN(r.id) INTO v_matches, v_rental_id
    FROM rentals r
    JOIN users u ON u.id = r.users_id
    JOIN cars c ON c.id = r.cars_id
    WHERE u.email = TRIM(p_user_email)
      AND c.license_plate = TRIM(p_license_plate)
      AND r.start_date = p_start_date;
    IF v_matches <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Rental not found or lookup is ambiguous';
    END IF;
    SELECT COUNT(*), MIN(id), MIN(price) INTO v_matches, v_service_id, v_unit_price
    FROM services WHERE services_name = TRIM(p_service_name);
    IF v_matches <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Service not found or name is ambiguous';
    END IF;
    INSERT INTO rental_services (rentals_id, services_id, quantity, fixed_price)
    VALUES (v_rental_id, v_service_id, p_quantity, v_unit_price * p_quantity);
    SELECT v_rental_id AS rentals_id, v_service_id AS services_id,
           p_service_name AS service_name, p_quantity AS quantity,
           v_unit_price * p_quantity AS fixed_price;
END$$
DELIMITER ;


-- ----------------------------------------------------------------------------
-- 2.c) Пакет/процедура, яка вставляє 10 стрічок у довільну таблицю
--      у форматі <Noname+№> (Noname1, Noname2, ...)
-- ----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS `sp_insert_10_noname_brands`;
DELIMITER $$
CREATE PROCEDURE `sp_insert_10_noname_brands`()
BEGIN
    DECLARE i INT DEFAULT 1;
    DECLARE v_next_num INT;

    SELECT IFNULL(MAX(`id`), 0) + 1 INTO v_next_num FROM `car_brands`;

    WHILE i <= 10 DO
        INSERT INTO `car_brands` (`brand_name`)
        VALUES (CONCAT('Noname', v_next_num));

        SET v_next_num = v_next_num + 1;
        SET i = i + 1;
    END WHILE;

    SELECT * FROM `car_brands` ORDER BY `id` DESC LIMIT 10;
END$$
DELIMITER ;


-- ----------------------------------------------------------------------------
-- 2.d) Користувацька функція (Avg) + Процедура, яка викликає її у SELECT
-- ----------------------------------------------------------------------------

-- Функція: рахує середню вартість оренди автомобілів
DROP FUNCTION IF EXISTS `fn_get_avg_daily_price`;
DELIMITER $$
CREATE FUNCTION `fn_get_avg_daily_price`()
RETURNS DECIMAL(10, 2)
NOT DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_avg DECIMAL(10, 2);
    SELECT AVG(`daily_price`) INTO v_avg FROM `car_categories`;
    RETURN IFNULL(v_avg, 0);
END$$
DELIMITER ;

-- Процедура: повертає категорії з ціною вище або рівною середній, викликаючи функцію
DROP PROCEDURE IF EXISTS `sp_get_categories_above_avg`;
DELIMITER $$
CREATE PROCEDURE `sp_get_categories_above_avg`()
BEGIN
    SELECT 
        `id`,
        `category_name`,
        `daily_price`,
        fn_get_avg_daily_price() AS `overall_avg_price`,
        (`daily_price` - fn_get_avg_daily_price()) AS `diff_from_avg`
    FROM `car_categories`
    WHERE `daily_price` >= fn_get_avg_daily_price()
    ORDER BY `daily_price` DESC;
END$$
DELIMITER ;


-- ----------------------------------------------------------------------------
-- 2.e) Процедура з курсором:
-- Динамічно створює 2 таблиці з іменами + штамп часу, і за допомогою КУРСОРА
-- випадковим чином пострічково копіює дані з car_brands в одну або іншу таблицю.
-- ----------------------------------------------------------------------------
DROP PROCEDURE IF EXISTS `sp_split_brands_cursor`;
DELIMITER $$
CREATE PROCEDURE `sp_split_brands_cursor`()
BEGIN
    DECLARE done INT DEFAULT FALSE;
    DECLARE v_id INT;
    DECLARE v_name VARCHAR(45);
    DECLARE v_timestamp VARCHAR(43);
    DECLARE v_table1 VARCHAR(64);
    DECLARE v_table2 VARCHAR(64);

    -- Оголошення курсору для читання всіх брендів
    DECLARE brand_cursor CURSOR FOR 
        SELECT `id`, `brand_name` FROM `car_brands`;
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET done = TRUE;

    -- Штамп часу з мікросекундами + UUID_SHORT для повторних викликів
    SET v_timestamp = CONCAT(DATE_FORMAT(NOW(6), '%Y%m%d_%H%i%s_%f'), '_', UUID_SHORT());
    SET v_table1 = CONCAT('car_brands_part1_', v_timestamp);
    SET v_table2 = CONCAT('car_brands_part2_', v_timestamp);

    -- Динамічне створення таблиці 1
    SET @sql1 = CONCAT('CREATE TABLE `', v_table1, '` LIKE `car_brands`');
    PREPARE stmt1 FROM @sql1;
    EXECUTE stmt1;
    DEALLOCATE PREPARE stmt1;

    -- Динамічне створення таблиці 2
    SET @sql2 = CONCAT('CREATE TABLE `', v_table2, '` LIKE `car_brands`');
    PREPARE stmt2 FROM @sql2;
    EXECUTE stmt2;
    DEALLOCATE PREPARE stmt2;

    -- Відкриваємо курсор та по черзі копіюємо рядки
    OPEN brand_cursor;

    read_loop: LOOP
        FETCH brand_cursor INTO v_id, v_name;
        IF done THEN
            LEAVE read_loop;
        END IF;

        -- Якщо RAND() < 0.5 — вставляємо в першу таблицю, інакше в другу
        IF RAND() < 0.5 THEN
            SET @insert_sql = CONCAT('INSERT INTO `', v_table1, '` (`id`, `brand_name`) VALUES (?, ?)');
        ELSE
            SET @insert_sql = CONCAT('INSERT INTO `', v_table2, '` (`id`, `brand_name`) VALUES (?, ?)');
        END IF;

        SET @brand_id = v_id;
        SET @brand_name = v_name;
        PREPARE insert_stmt FROM @insert_sql;
        EXECUTE insert_stmt USING @brand_id, @brand_name;
        DEALLOCATE PREPARE insert_stmt;
    END LOOP;

    CLOSE brand_cursor;

    -- Повертаємо назви створених таблиць
    SELECT v_table1 AS `table_1_created`, v_table2 AS `table_2_created`, 'Data successfully copied via cursor' AS `status`;
END$$
DELIMITER ;


-- ============================================================================
-- ЗАВДАННЯ 3: 3 тригери, які найлегше пояснити
-- ============================================================================

-- ----------------------------------------------------------------------------
-- ТРИГЕР 1: Заборонити видалення стрічок з таблиці payments
-- Чому легко пояснити: Фінансову історію оплат заборонено видаляти з міркувань аудиту.
-- ----------------------------------------------------------------------------
DROP TRIGGER IF EXISTS `trg_prevent_payment_delete`;
DELIMITER $$
CREATE TRIGGER `trg_prevent_payment_delete`
BEFORE DELETE ON `payments`
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000'
    SET MESSAGE_TEXT = 'Deletion forbidden: payment records cannot be deleted from database!';
END$$
DELIMITER ;


-- ----------------------------------------------------------------------------
-- ТРИГЕР 2: Значення певного стовпця не може закінчуватися двома нулями
-- Таблиця: car_categories, стовпець: daily_price
-- Чому легко пояснити: Маркетингове правило — ціна не може бути 100, 200, 300
-- ----------------------------------------------------------------------------
DROP TRIGGER IF EXISTS `trg_car_category_no_double_zero_insert`;
DELIMITER $$
CREATE TRIGGER `trg_car_category_no_double_zero_insert`
BEFORE INSERT ON `car_categories`
FOR EACH ROW
BEGIN
    IF NEW.daily_price % 100 = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Business rule violation: daily_price cannot end with 00 (e.g. 100 is invalid; use 99, 150)';
    END IF;
END$$
DELIMITER ;

DROP TRIGGER IF EXISTS `trg_car_category_no_double_zero_update`;
DELIMITER $$
CREATE TRIGGER `trg_car_category_no_double_zero_update`
BEFORE UPDATE ON `car_categories`
FOR EACH ROW
BEGIN
    IF NEW.daily_price % 100 = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Business rule violation: daily_price cannot end with 00 (e.g. 100 is invalid; use 99, 150)';
    END IF;
END$$
DELIMITER ;


-- ----------------------------------------------------------------------------
-- ТРИГЕР 3: Створити таблицю-журнал і вести логи зі штампом часу при видаленні
-- Таблиця: users -> журнал: users_delete_audit
-- Чому легко пояснити: Після видалення користувача в журнал автоматично
-- записується хто був видалений, коли (NOW()) та текстовий опис.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `users_delete_audit` (
    `id` INT NOT NULL AUTO_INCREMENT,
    `deleted_user_id` INT NOT NULL,
    `user_email` VARCHAR(100) NOT NULL,
    `deleted_at` DATETIME DEFAULT CURRENT_TIMESTAMP,
    `details` VARCHAR(255) NULL,
    PRIMARY KEY (`id`)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb3;

DROP TRIGGER IF EXISTS `trg_users_delete_audit`;
DELIMITER $$
CREATE TRIGGER `trg_users_delete_audit`
AFTER DELETE ON `users`
FOR EACH ROW
BEGIN
    INSERT INTO `users_delete_audit` (`deleted_user_id`, `user_email`, `deleted_at`, `details`)
    VALUES (
        OLD.id, 
        OLD.email, 
        NOW(), 
        CONCAT('User ', OLD.first_name, ' ', OLD.last_name, ' was deleted')
    );
END$$
DELIMITER ;
