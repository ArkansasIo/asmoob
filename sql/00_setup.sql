-- 00_setup.sql — database and the account the Altair's link uses
-- Run as an administrator:  mysql -u root -p < sql/00_setup.sql
CREATE DATABASE IF NOT EXISTS objasm_library
  CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE USER IF NOT EXISTS 'altair'@'localhost' IDENTIFIED BY 'altair8800';
CREATE USER IF NOT EXISTS 'altair'@'%'         IDENTIFIED BY 'altair8800';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON objasm_library.* TO 'altair'@'localhost';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON objasm_library.* TO 'altair'@'%';
FLUSH PRIVILEGES;
