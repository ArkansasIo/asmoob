-- =============================================================================
--  schema.sql — ObjASM-8 library database, designed with object-oriented ideas
--  Target: MySQL 8.0.16+ or MariaDB 10.5+          mysql -u root -p < schema.sql
--
--  OO concept            How it is expressed in the relational schema
--  --------------------  ---------------------------------------------------
--  class / instance      a table / a row
--  inheritance           class-table inheritance: an abstract base table plus
--                        one table per subclass sharing the same primary key
--  runtime type          discriminator column (person_type, item_type) that a
--                        composite foreign key + CHECK pins to one subclass
--  abstract class        base tables are only written by constructor procedures
--  static members        loan_policy: one row of class-level data per subclass
--  constructors          *_new() procedures insert base + subclass atomically
--  methods               stored procedures that take the object id ("this")
--  virtual methods       item_describe(): dispatches on the runtime type
--  polymorphism          v_items / v_people views give one interface to all
--  encapsulation         the 'altair' account works through procedures/views
--  destructor            item_delete() removes subclass row then base row
--  reflection            class_meta + v_class_hierarchy describe the classes
--  association           loan links Member and LibraryItem objects
-- =============================================================================
DROP DATABASE IF EXISTS objasm_library;
CREATE DATABASE objasm_library CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE objasm_library;

-- ------------------------------------------------------------ reflection ----
CREATE TABLE class_meta (
    class_name   VARCHAR(32)  PRIMARY KEY,
    parent_class VARCHAR(32)  NULL,
    is_abstract  BOOLEAN      NOT NULL DEFAULT FALSE,
    table_name   VARCHAR(64)  NOT NULL,
    discriminator VARCHAR(16) NULL,
    CONSTRAINT fk_class_parent FOREIGN KEY (parent_class) REFERENCES class_meta (class_name)
) ENGINE=InnoDB;

INSERT INTO class_meta VALUES
    ('Entity',      NULL,          TRUE,  '-',            NULL),
    ('Person',      'Entity',      TRUE,  'person',       NULL),
    ('Member',      'Person',      FALSE, 'member',       'MEMBER'),
    ('Staff',       'Person',      FALSE, 'staff',        'STAFF'),
    ('LibraryItem', 'Entity',      TRUE,  'library_item', NULL),
    ('Book',        'LibraryItem', FALSE, 'book',         'BOOK'),
    ('Dvd',         'LibraryItem', FALSE, 'dvd',          'DVD'),
    ('Magazine',    'LibraryItem', FALSE, 'magazine',     'MAGAZINE'),
    ('Loan',        'Entity',      FALSE, 'loan',         NULL);

-- ------------------------------------------- abstract class Person ----------
CREATE TABLE person (
    person_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    person_type ENUM('MEMBER','STAFF') NOT NULL,          -- runtime class
    first_name  VARCHAR(50)  NOT NULL,
    last_name   VARCHAR(50)  NOT NULL,
    email       VARCHAR(120) NOT NULL,
    created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE KEY uq_person_email (email),
    UNIQUE KEY uq_person_type (person_id, person_type)    -- target for subclass FKs
) ENGINE=InnoDB;

CREATE TABLE member (                                      -- Member extends Person
    person_id       INT UNSIGNED PRIMARY KEY,
    person_type     ENUM('MEMBER','STAFF') NOT NULL DEFAULT 'MEMBER',
    membership_tier ENUM('BASIC','PREMIUM') NOT NULL DEFAULT 'BASIC',
    max_loans       TINYINT UNSIGNED NOT NULL DEFAULT 3,
    CONSTRAINT chk_member_type CHECK (person_type = 'MEMBER'),
    CONSTRAINT fk_member_person FOREIGN KEY (person_id, person_type)
        REFERENCES person (person_id, person_type)
) ENGINE=InnoDB;

CREATE TABLE staff (                                       -- Staff extends Person
    person_id   INT UNSIGNED PRIMARY KEY,
    person_type ENUM('MEMBER','STAFF') NOT NULL DEFAULT 'STAFF',
    job_title   VARCHAR(60) NOT NULL,
    hired_on    DATE        NOT NULL,
    CONSTRAINT chk_staff_type CHECK (person_type = 'STAFF'),
    CONSTRAINT fk_staff_person FOREIGN KEY (person_id, person_type)
        REFERENCES person (person_id, person_type)
) ENGINE=InnoDB;

-- -------------------------------------- abstract class LibraryItem ----------
CREATE TABLE loan_policy (                    -- static members, one row per class
    item_type     ENUM('BOOK','DVD','MAGAZINE') PRIMARY KEY,
    loan_days     TINYINT UNSIGNED NOT NULL,
    daily_fine_cents SMALLINT UNSIGNED NOT NULL
) ENGINE=InnoDB;

INSERT INTO loan_policy VALUES ('BOOK', 21, 25), ('DVD', 7, 100), ('MAGAZINE', 7, 10);

CREATE TABLE library_item (
    item_id        INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    item_type      ENUM('BOOK','DVD','MAGAZINE') NOT NULL,   -- runtime class
    title          VARCHAR(120) NOT NULL,
    published_year SMALLINT UNSIGNED NULL,
    status         ENUM('AVAILABLE','ON_LOAN','LOST') NOT NULL DEFAULT 'AVAILABLE',
    UNIQUE KEY uq_item_type (item_id, item_type),
    CONSTRAINT fk_item_policy FOREIGN KEY (item_type) REFERENCES loan_policy (item_type)
) ENGINE=InnoDB;

CREATE TABLE book (                                        -- Book extends LibraryItem
    item_id   INT UNSIGNED PRIMARY KEY,
    item_type ENUM('BOOK','DVD','MAGAZINE') NOT NULL DEFAULT 'BOOK',
    isbn      CHAR(13)    NOT NULL,
    author    VARCHAR(80) NOT NULL,
    pages     SMALLINT UNSIGNED NOT NULL,
    UNIQUE KEY uq_book_isbn (isbn),
    CONSTRAINT chk_book_type CHECK (item_type = 'BOOK'),
    CONSTRAINT fk_book_item FOREIGN KEY (item_id, item_type)
        REFERENCES library_item (item_id, item_type)
) ENGINE=InnoDB;

CREATE TABLE dvd (                                         -- Dvd extends LibraryItem
    item_id     INT UNSIGNED PRIMARY KEY,
    item_type   ENUM('BOOK','DVD','MAGAZINE') NOT NULL DEFAULT 'DVD',
    director    VARCHAR(80) NOT NULL,
    runtime_min SMALLINT UNSIGNED NOT NULL,
    CONSTRAINT chk_dvd_type CHECK (item_type = 'DVD'),
    CONSTRAINT fk_dvd_item FOREIGN KEY (item_id, item_type)
        REFERENCES library_item (item_id, item_type)
) ENGINE=InnoDB;

CREATE TABLE magazine (                                    -- Magazine extends LibraryItem
    item_id   INT UNSIGNED PRIMARY KEY,
    item_type ENUM('BOOK','DVD','MAGAZINE') NOT NULL DEFAULT 'MAGAZINE',
    publisher VARCHAR(80) NOT NULL,
    issue_no  SMALLINT UNSIGNED NOT NULL,
    CONSTRAINT chk_magazine_type CHECK (item_type = 'MAGAZINE'),
    CONSTRAINT fk_magazine_item FOREIGN KEY (item_id, item_type)
        REFERENCES library_item (item_id, item_type)
) ENGINE=InnoDB;

-- ------------------------------------------------- association: Loan ------
CREATE TABLE loan (
    loan_id     INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    item_id     INT UNSIGNED NOT NULL,
    member_id   INT UNSIGNED NOT NULL,
    loaned_on   DATE NOT NULL,
    due_on      DATE NOT NULL,
    returned_on DATE NULL,
    CONSTRAINT chk_loan_dates CHECK (due_on >= loaned_on),
    CONSTRAINT fk_loan_item   FOREIGN KEY (item_id)   REFERENCES library_item (item_id),
    CONSTRAINT fk_loan_member FOREIGN KEY (member_id) REFERENCES member (person_id),
    KEY ix_loan_open (item_id, returned_on)
) ENGINE=InnoDB;

DELIMITER $$

-- -------------------------------------- invariants: runtime type is final --
CREATE TRIGGER trg_item_type_final BEFORE UPDATE ON library_item FOR EACH ROW
BEGIN
    IF NEW.item_type <> OLD.item_type THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'an object cannot change its class';
    END IF;
END$$

CREATE TRIGGER trg_person_type_final BEFORE UPDATE ON person FOR EACH ROW
BEGIN
    IF NEW.person_type <> OLD.person_type THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'an object cannot change its class';
    END IF;
END$$

-- ---------------------------------------------------- virtual methods ----
-- LibraryItem.describe(): each subclass supplies its own implementation
CREATE FUNCTION item_describe(p_item_id INT UNSIGNED) RETURNS VARCHAR(255)
    READS SQL DATA
BEGIN
    DECLARE v_type VARCHAR(16);
    DECLARE v_text VARCHAR(255);
    SELECT item_type INTO v_type FROM library_item WHERE item_id = p_item_id;
    CASE v_type
        WHEN 'BOOK' THEN
            SELECT CONCAT(i.title, ' by ', b.author, ' (', b.pages, ' pp)') INTO v_text
              FROM library_item i JOIN book b USING (item_id) WHERE i.item_id = p_item_id;
        WHEN 'DVD' THEN
            SELECT CONCAT(i.title, ', dir. ', d.director, ' (', d.runtime_min, ' min)') INTO v_text
              FROM library_item i JOIN dvd d USING (item_id) WHERE i.item_id = p_item_id;
        WHEN 'MAGAZINE' THEN
            SELECT CONCAT(i.title, ' #', m.issue_no, ', ', m.publisher) INTO v_text
              FROM library_item i JOIN magazine m USING (item_id) WHERE i.item_id = p_item_id;
        ELSE SET v_text = NULL;
    END CASE;
    RETURN v_text;
END$$

-- LibraryItem.loanDays(): reads the class's static member
CREATE FUNCTION item_loan_days(p_item_id INT UNSIGNED) RETURNS INT
    READS SQL DATA
BEGIN
    DECLARE v_days INT;
    SELECT p.loan_days INTO v_days
      FROM library_item i JOIN loan_policy p USING (item_type) WHERE i.item_id = p_item_id;
    RETURN v_days;
END$$

-- -------------------------------------------------------- constructors ----
CREATE PROCEDURE book_new(IN p_title VARCHAR(120), IN p_year SMALLINT, IN p_isbn CHAR(13),
                          IN p_author VARCHAR(80), IN p_pages SMALLINT, OUT p_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    INSERT INTO library_item (item_type, title, published_year) VALUES ('BOOK', p_title, p_year);
    SET p_id = LAST_INSERT_ID();
    INSERT INTO book (item_id, isbn, author, pages) VALUES (p_id, p_isbn, p_author, p_pages);
    COMMIT;
END$$

CREATE PROCEDURE dvd_new(IN p_title VARCHAR(120), IN p_year SMALLINT, IN p_director VARCHAR(80),
                         IN p_runtime SMALLINT, OUT p_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    INSERT INTO library_item (item_type, title, published_year) VALUES ('DVD', p_title, p_year);
    SET p_id = LAST_INSERT_ID();
    INSERT INTO dvd (item_id, director, runtime_min) VALUES (p_id, p_director, p_runtime);
    COMMIT;
END$$

CREATE PROCEDURE magazine_new(IN p_title VARCHAR(120), IN p_year SMALLINT,
                              IN p_publisher VARCHAR(80), IN p_issue SMALLINT, OUT p_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    INSERT INTO library_item (item_type, title, published_year) VALUES ('MAGAZINE', p_title, p_year);
    SET p_id = LAST_INSERT_ID();
    INSERT INTO magazine (item_id, publisher, issue_no) VALUES (p_id, p_publisher, p_issue);
    COMMIT;
END$$

CREATE PROCEDURE member_new(IN p_first VARCHAR(50), IN p_last VARCHAR(50), IN p_email VARCHAR(120),
                            IN p_tier VARCHAR(10), OUT p_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    INSERT INTO person (person_type, first_name, last_name, email) VALUES ('MEMBER', p_first, p_last, p_email);
    SET p_id = LAST_INSERT_ID();
    INSERT INTO member (person_id, membership_tier, max_loans)
        VALUES (p_id, p_tier, IF(p_tier = 'PREMIUM', 10, 3));
    COMMIT;
END$$

CREATE PROCEDURE staff_new(IN p_first VARCHAR(50), IN p_last VARCHAR(50), IN p_email VARCHAR(120),
                           IN p_title VARCHAR(60), OUT p_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    INSERT INTO person (person_type, first_name, last_name, email) VALUES ('STAFF', p_first, p_last, p_email);
    SET p_id = LAST_INSERT_ID();
    INSERT INTO staff (person_id, job_title, hired_on) VALUES (p_id, p_title, CURRENT_DATE);
    COMMIT;
END$$

-- ------------------------------------------------------------- methods ----
-- LibraryItem.checkout(member): returns the new loan as a one-row result
CREATE PROCEDURE item_checkout(IN p_item_id INT UNSIGNED, IN p_member_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE v_status VARCHAR(16);
    DECLARE v_open INT;
    DECLARE v_max INT;
    DECLARE v_due DATE;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    SELECT status INTO v_status FROM library_item WHERE item_id = p_item_id FOR UPDATE;
    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'no such item';
    ELSEIF v_status <> 'AVAILABLE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'item is not available';
    END IF;
    SELECT max_loans INTO v_max FROM member WHERE person_id = p_member_id;
    IF v_max IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'no such member';
    END IF;
    SELECT COUNT(*) INTO v_open FROM loan WHERE member_id = p_member_id AND returned_on IS NULL;
    IF v_open >= v_max THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'member has reached the loan limit';
    END IF;
    SET v_due = CURRENT_DATE + INTERVAL item_loan_days(p_item_id) DAY;
    INSERT INTO loan (item_id, member_id, loaned_on, due_on)
        VALUES (p_item_id, p_member_id, CURRENT_DATE, v_due);
    UPDATE library_item SET status = 'ON_LOAN' WHERE item_id = p_item_id;
    COMMIT;
    SELECT LAST_INSERT_ID() AS loan_id, v_due AS due_on;
END$$

-- LibraryItem.giveBack()
CREATE PROCEDURE item_return(IN p_item_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    UPDATE loan SET returned_on = CURRENT_DATE WHERE item_id = p_item_id AND returned_on IS NULL;
    IF ROW_COUNT() = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'item is not on loan';
    END IF;
    UPDATE library_item SET status = 'AVAILABLE' WHERE item_id = p_item_id;
    COMMIT;
END$$

-- ----------------------------------------------------------- destructor ----
CREATE PROCEDURE item_delete(IN p_item_id INT UNSIGNED)
    MODIFIES SQL DATA
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
    START TRANSACTION;
    DELETE FROM loan     WHERE item_id = p_item_id AND returned_on IS NOT NULL;
    DELETE FROM book     WHERE item_id = p_item_id;
    DELETE FROM dvd      WHERE item_id = p_item_id;
    DELETE FROM magazine WHERE item_id = p_item_id;
    DELETE FROM library_item WHERE item_id = p_item_id;
    COMMIT;
END$$

DELIMITER ;

-- ------------------------------------------------- polymorphic views -----
CREATE VIEW v_items AS
SELECT i.item_id,
       i.item_type,
       c.class_name,
       i.title,
       i.published_year,
       i.status,
       item_describe(i.item_id) AS description,
       p.loan_days
  FROM library_item i
  JOIN loan_policy p USING (item_type)
  JOIN class_meta  c ON c.discriminator = i.item_type;

CREATE VIEW v_people AS
SELECT p.person_id,
       c.class_name,
       CONCAT(p.first_name, ' ', p.last_name) AS display_name,
       p.email,
       COALESCE(m.membership_tier, s.job_title) AS role_detail
  FROM person p
  JOIN class_meta c ON c.discriminator = p.person_type
  LEFT JOIN member m ON m.person_id = p.person_id
  LEFT JOIN staff  s ON s.person_id = p.person_id;

CREATE VIEW v_active_loans AS
SELECT l.loan_id, l.item_id, v.class_name, v.title,
       CONCAT(p.first_name, ' ', p.last_name) AS member_name,
       l.loaned_on, l.due_on,
       GREATEST(DATEDIFF(CURRENT_DATE, l.due_on), 0) * lp.daily_fine_cents AS fine_cents
  FROM loan l
  JOIN v_items v      ON v.item_id = l.item_id
  JOIN loan_policy lp ON lp.item_type = v.item_type
  JOIN person p       ON p.person_id = l.member_id
 WHERE l.returned_on IS NULL;

CREATE VIEW v_class_hierarchy AS
SELECT c.class_name,
       COALESCE(c.parent_class, '-') AS extends_class,
       IF(c.is_abstract, 'abstract', 'concrete') AS kind,
       c.table_name
  FROM class_meta c;
