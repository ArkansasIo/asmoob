-- seed.sql — sample objects, created through the constructor procedures
USE objasm_library;

CALL book_new('Computer Lib / Dream Machines', 1974, '9780893470029', 'Ted Nelson', 192, @b1);
CALL book_new('The Mythical Man-Month', 1975, '9780201006506', 'Fred Brooks', 195, @b2);
CALL book_new('8080A/8085 Assembly Language Programming', 1978, '9780931988105', 'Lance Leventhal', 495, @b3);
CALL dvd_new('Hackers', 1995, 'Iain Softley', 105, @d1);
CALL dvd_new('Pirates of Silicon Valley', 1999, 'Martyn Burke', 95, @d2);
CALL magazine_new('Popular Electronics', 1975, 'Ziff-Davis', 1, @m1);
CALL magazine_new('BYTE', 1975, 'Green Publishing', 1, @m2);

CALL member_new('Ada', 'Lovelace', 'ada@example.org', 'PREMIUM', @p1);
CALL member_new('Ed', 'Roberts', 'ed@example.org', 'BASIC', @p2);
CALL staff_new('Grace', 'Hopper', 'grace@example.org', 'Head Librarian', @s1);

CALL item_checkout(@d1, @p2);
