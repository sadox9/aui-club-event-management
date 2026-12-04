-- AUI Club, Event & Facility Management System
-- Submission 2: normalization UNF -> 1NF -> 2NF -> 3NF - PostgreSQL
--
-- We start from two "spreadsheets" the clubs could have kept by hand
-- (a club roster and an event sheet), then normalize them step by step.
-- Each step lives in its own schema so the steps can be compared:
--   unf  - the raw sheets (repeating groups, lists inside one cell)
--   nf1  - First Normal Form  (atomic values, no repeating groups, a PK)
--   nf2  - Second Normal Form (no partial dependencies on a composite key)
--   nf3  - Third Normal Form  (no transitive dependencies) = final design
--
-- Run with:  psql -v ON_ERROR_STOP=1 -a -f Aui_normalization_pg.sql -U <user>
-- (it does not touch the tables in the public schema)

DROP SCHEMA IF EXISTS unf, nf1, nf2, nf3 CASCADE;
CREATE SCHEMA unf;
CREATE SCHEMA nf1;
CREATE SCHEMA nf2;
CREATE SCHEMA nf3;


-- =====================================================================
-- STEP 0: UNNORMALIZED FORM (UNF)
-- =====================================================================
-- club_roster: one row per club, all members crammed in one cell
--   members = 'student_id|student_name|email|join_date|officer_role; ...'
--   (officer_role is empty when the member is not an officer)
--
-- event_sheet: one row per event, with three repeating groups
--   organizing_clubs = 'club, club, ...'
--   registrations    = 'student_id|student_name|registration_date|attended; ...'
--                      (attended = yes / no / empty if not recorded yet)
--   requests         = 'request_id|type|request_date|venue|capacity|equipment|stock|
--                       quantity|start|end|admin|decision|decision_date; ...'

CREATE TABLE unf.club_roster (
    club_name  TEXT,
    members    TEXT
);

CREATE TABLE unf.event_sheet (
    event_id             INT,
    event_name           TEXT,
    event_date           DATE,
    creator_student_id   INT,
    creator_name         TEXT,
    creator_club         TEXT,
    creator_role         TEXT,
    organizing_clubs     TEXT,
    registrations        TEXT,
    requests             TEXT
);

INSERT INTO unf.club_roster (club_name, members) VALUES
('Computer Science Club',
 '1|Amber Alaoui|amber.alaoui@aui.ma|2025-09-15|President;
  2|Youssef Benani|youssef.benani@aui.ma|2025-09-20|Treasurer;
  3|Salma El Idrissi|salma.elidrissi@aui.ma|2026-01-10|'),
('Debate Club',
 '1|Amber Alaoui|amber.alaoui@aui.ma|2025-10-01|;
  4|Omar Tazi|omar.tazi@aui.ma|2025-09-18|President;
  5|Lina Chraibi|lina.chraibi@aui.ma|2026-02-05|'),
('Robotics Club',
 '6|Hamza Berrada|hamza.berrada@aui.ma|2025-09-25|President;
  2|Youssef Benani|youssef.benani@aui.ma|2026-01-20|'),
('Drama Club',
 '7|Nora Kabbaj|nora.kabbaj@aui.ma|2025-10-12|President;
  8|Ilyas Mansouri|ilyas.mansouri@aui.ma|2026-02-14|;
  3|Salma El Idrissi|salma.elidrissi@aui.ma|2026-03-01|');

INSERT INTO unf.event_sheet VALUES
(1, 'AUI Hackathon 2026', '2026-10-15', 1, 'Amber Alaoui', 'Computer Science Club', 'President',
 'Computer Science Club',
 '1|Amber Alaoui|2026-10-01|yes; 2|Youssef Benani|2026-10-02|yes; 3|Salma El Idrissi|2026-10-03|no',
 '1|VENUE|2026-10-01|Computer Lab 1|40||||2026-10-15 09:00|2026-10-15 18:00|Dr. Karim Naciri|APPROVED|2026-10-03;
  2|EQUIPMENT|2026-10-01|||Laptop|15|10|2026-10-15 09:00|2026-10-15 18:00|Dr. Karim Naciri|APPROVED|2026-10-03'),
(2, 'Inter-University Debate', '2026-12-05', 4, 'Omar Tazi', 'Debate Club', 'President',
 'Debate Club',
 '4|Omar Tazi|2026-11-01|; 5|Lina Chraibi|2026-11-01|',
 '3|VENUE|2026-11-10|Main Auditorium|500||||2026-12-05 14:00|2026-12-05 18:00|Ms. Fatima Zahra Amrani|APPROVED|2026-11-12;
  4|EQUIPMENT|2026-11-10|||Microphone|20|4|2026-12-05 14:00|2026-12-05 18:00|Ms. Fatima Zahra Amrani|REJECTED|2026-11-12'),
(3, 'Robotics Workshop', '2026-10-22', 6, 'Hamza Berrada', 'Robotics Club', 'President',
 'Robotics Club',
 '6|Hamza Berrada|2026-10-10|yes; 2|Youssef Benani|2026-10-12|yes',
 '6|EQUIPMENT|2026-10-15|||Projector|10|2|2026-10-22 10:00|2026-10-22 12:00|Dr. Karim Naciri|APPROVED|2026-10-20'),
(4, 'Theater Night', '2026-12-12', 7, 'Nora Kabbaj', 'Drama Club', 'President',
 'Drama Club',
 '7|Nora Kabbaj|2026-11-01|; 8|Ilyas Mansouri|2026-11-01|',
 '5|VENUE|2026-11-01|Outdoor Stage|200||||2026-12-12 19:00|2026-12-12 22:00|||'),
(5, 'Technology and Debate Panel', '2026-12-15', 1, 'Amber Alaoui', 'Computer Science Club', 'President',
 'Computer Science Club, Debate Club',
 '1|Amber Alaoui|2026-11-01|; 4|Omar Tazi|2026-11-01|',
 NULL);

-- Problems with UNF:
--  * cells hold lists, so "who is in the Debate Club?" needs string parsing
--  * Amber's name/email is typed in several places (update anomaly)
--  * a venue that was never requested cannot be stored anywhere (insertion anomaly)
--  * deleting request 6 would also forget that a Projector stock is 10 (deletion anomaly)


-- =====================================================================
-- STEP 1: FIRST NORMAL FORM (1NF)
-- =====================================================================
-- Rule: every cell holds one atomic value, no repeating groups, every table has a PK.
-- Each repeating group is split into rows. The parent's columns are copied onto
-- every row, which is why 1NF still has a lot of repeated data.

-- (list items are separated by ';' or ',' and may be surrounded by spaces or
--  newlines, which btrim removes)

CREATE TABLE nf1.club_member (
    club_name     TEXT,
    student_id    INT,
    student_name  TEXT NOT NULL,
    email         TEXT NOT NULL,
    join_date     DATE NOT NULL,
    officer_role  TEXT,
    PRIMARY KEY (club_name, student_id)
);

CREATE TABLE nf1.event_club (
    event_id            INT,
    club_name           TEXT,
    event_name          TEXT NOT NULL,
    event_date          DATE NOT NULL,
    creator_student_id  INT  NOT NULL,
    creator_name        TEXT NOT NULL,
    creator_club        TEXT NOT NULL,
    creator_role        TEXT NOT NULL,
    PRIMARY KEY (event_id, club_name)
);

CREATE TABLE nf1.event_registration (
    event_id           INT,
    student_id         INT,
    event_name         TEXT NOT NULL,
    student_name       TEXT NOT NULL,
    registration_date  DATE NOT NULL,
    attended           BOOLEAN,
    PRIMARY KEY (event_id, student_id)
);

CREATE TABLE nf1.event_request (
    request_id       INT PRIMARY KEY,
    event_id         INT  NOT NULL,
    event_name       TEXT NOT NULL,
    request_type     TEXT NOT NULL,
    request_date     DATE NOT NULL,
    venue_name       TEXT,
    venue_capacity   INT,
    equipment_name   TEXT,
    equipment_stock  INT,
    quantity         INT,
    start_time       TIMESTAMP NOT NULL,
    end_time         TIMESTAMP NOT NULL,
    admin_name       TEXT,
    decision         TEXT,
    decision_date    DATE
);

-- split the members cell into one row per member
INSERT INTO nf1.club_member
SELECT r.club_name,
       split_part(m.item, '|', 1)::INT,
       split_part(m.item, '|', 2),
       split_part(m.item, '|', 3),
       split_part(m.item, '|', 4)::DATE,
       NULLIF(split_part(m.item, '|', 5), '')
FROM unf.club_roster r
CROSS JOIN LATERAL (
    SELECT btrim(x, E' \t\r\n') AS item FROM string_to_table(r.members, ';') AS x
) m;

-- split the organizing_clubs cell into one row per club
INSERT INTO nf1.event_club
SELECT e.event_id, btrim(c.x, E' \t\r\n'), e.event_name, e.event_date,
       e.creator_student_id, e.creator_name, e.creator_club, e.creator_role
FROM unf.event_sheet e
CROSS JOIN LATERAL string_to_table(e.organizing_clubs, ',') AS c(x);

-- split the registrations cell into one row per registration
INSERT INTO nf1.event_registration
SELECT e.event_id,
       split_part(g.item, '|', 1)::INT,
       e.event_name,
       split_part(g.item, '|', 2),
       split_part(g.item, '|', 3)::DATE,
       CASE split_part(g.item, '|', 4) WHEN 'yes' THEN TRUE WHEN 'no' THEN FALSE END
FROM unf.event_sheet e
CROSS JOIN LATERAL (
    SELECT btrim(x, E' \t\r\n') AS item FROM string_to_table(e.registrations, ';') AS x
) g;

-- split the requests cell into one row per request
INSERT INTO nf1.event_request
SELECT split_part(q.item, '|', 1)::INT,
       e.event_id,
       e.event_name,
       split_part(q.item, '|', 2),
       split_part(q.item, '|', 3)::DATE,
       NULLIF(split_part(q.item, '|', 4), ''),
       NULLIF(split_part(q.item, '|', 5), '')::INT,
       NULLIF(split_part(q.item, '|', 6), ''),
       NULLIF(split_part(q.item, '|', 7), '')::INT,
       NULLIF(split_part(q.item, '|', 8), '')::INT,
       split_part(q.item, '|', 9)::TIMESTAMP,
       split_part(q.item, '|', 10)::TIMESTAMP,
       NULLIF(split_part(q.item, '|', 11), ''),
       NULLIF(split_part(q.item, '|', 12), ''),
       NULLIF(split_part(q.item, '|', 13), '')::DATE
FROM unf.event_sheet e
CROSS JOIN LATERAL (
    SELECT btrim(x, E' \t\r\n') AS item FROM string_to_table(e.requests, ';') AS x
) q;

-- Still a problem in 1NF: partial dependencies on composite keys, e.g.
--   club_member:         student_id -> student_name, email   (only part of the key)
--   event_club:          event_id   -> event_name, event_date, creator_...
--   event_registration:  event_id -> event_name ; student_id -> student_name


-- =====================================================================
-- STEP 2: SECOND NORMAL FORM (2NF)
-- =====================================================================
-- Rule: 1NF + every non-key column depends on the WHOLE primary key.
-- Columns that depend on only part of a composite key move to their own table.
-- event_request has a single-column key, so it is already in 2NF and is copied as is.

CREATE TABLE nf2.student (
    student_id    INT PRIMARY KEY,
    student_name  TEXT NOT NULL,
    email         TEXT NOT NULL UNIQUE
);

CREATE TABLE nf2.club (
    club_name  TEXT PRIMARY KEY
);

CREATE TABLE nf2.membership (
    student_id    INT  REFERENCES nf2.student,
    club_name     TEXT REFERENCES nf2.club,
    join_date     DATE NOT NULL,
    officer_role  TEXT,
    PRIMARY KEY (student_id, club_name)
);

CREATE TABLE nf2.event (
    event_id            INT PRIMARY KEY,
    event_name          TEXT NOT NULL,
    event_date          DATE NOT NULL,
    creator_student_id  INT  NOT NULL,
    creator_name        TEXT NOT NULL,
    creator_club        TEXT NOT NULL,
    creator_role        TEXT NOT NULL
);

CREATE TABLE nf2.event_club (
    event_id   INT  REFERENCES nf2.event,
    club_name  TEXT REFERENCES nf2.club,
    PRIMARY KEY (event_id, club_name)
);

CREATE TABLE nf2.registration (
    student_id         INT REFERENCES nf2.student,
    event_id           INT REFERENCES nf2.event,
    registration_date  DATE NOT NULL,
    attended           BOOLEAN,
    PRIMARY KEY (student_id, event_id)
);

CREATE TABLE nf2.request (LIKE nf1.event_request INCLUDING ALL);

INSERT INTO nf2.student
SELECT DISTINCT student_id, student_name, email FROM nf1.club_member;

INSERT INTO nf2.club
SELECT DISTINCT club_name FROM nf1.club_member;

INSERT INTO nf2.membership
SELECT student_id, club_name, join_date, officer_role FROM nf1.club_member;

INSERT INTO nf2.event
SELECT DISTINCT event_id, event_name, event_date,
       creator_student_id, creator_name, creator_club, creator_role
FROM nf1.event_club;

INSERT INTO nf2.event_club
SELECT event_id, club_name FROM nf1.event_club;

INSERT INTO nf2.registration
SELECT student_id, event_id, registration_date, attended FROM nf1.event_registration;

INSERT INTO nf2.request
SELECT * FROM nf1.event_request;

-- Still a problem in 2NF: transitive dependencies (key -> non-key -> non-key), e.g.
--   event:   event_id -> creator_student_id -> creator_name
--            event_id -> (creator_student_id, creator_club) -> creator_role
--   request: request_id -> event_id       -> event_name
--            request_id -> venue_name     -> venue_capacity
--            request_id -> equipment_name -> equipment_stock
--            request_id -> admin_name     (an administrator is its own thing)


-- =====================================================================
-- STEP 3: THIRD NORMAL FORM (3NF)  -  final design (same as Aui_schema_pg.sql)
-- =====================================================================
-- Rule: 2NF + no non-key column depends on another non-key column.
-- Every transitive dependency gets its own table (OFFICER, VENUE, EQUIPMENT,
-- ADMINISTRATOR) and is referenced by a foreign key. Surrogate integer keys
-- replace the names that were used as keys in 2NF.

SET search_path TO nf3;

CREATE TABLE student (
    student_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    student_name  VARCHAR(50)  NOT NULL,
    email         VARCHAR(150) NOT NULL UNIQUE
);

CREATE TABLE club (
    club_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    club_name  VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE membership (
    student_id  INT  NOT NULL,
    club_id     INT  NOT NULL,
    join_date   DATE NOT NULL,
    PRIMARY KEY (student_id, club_id),
    FOREIGN KEY (student_id) REFERENCES student(student_id) ON DELETE CASCADE,
    FOREIGN KEY (club_id)    REFERENCES club(club_id)       ON DELETE CASCADE
);

CREATE TABLE officer (
    officer_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    student_id    INT         NOT NULL,
    club_id       INT         NOT NULL,
    officer_role  VARCHAR(50) NOT NULL,
    UNIQUE (student_id, club_id),
    FOREIGN KEY (student_id, club_id)
        REFERENCES membership(student_id, club_id) ON DELETE CASCADE
);

CREATE TABLE event (
    event_id               INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    event_name             VARCHAR(150) NOT NULL,
    event_date             DATE         NOT NULL,
    created_by_officer_id  INT          NOT NULL,
    FOREIGN KEY (created_by_officer_id) REFERENCES officer(officer_id)
);

CREATE TABLE event_club (
    event_id  INT NOT NULL,
    club_id   INT NOT NULL,
    PRIMARY KEY (event_id, club_id),
    FOREIGN KEY (event_id) REFERENCES event(event_id) ON DELETE CASCADE,
    FOREIGN KEY (club_id)  REFERENCES club(club_id)   ON DELETE CASCADE
);

CREATE TABLE registration (
    student_id         INT  NOT NULL,
    event_id           INT  NOT NULL,
    registration_date  DATE NOT NULL,
    attended           BOOLEAN,
    PRIMARY KEY (student_id, event_id),
    FOREIGN KEY (student_id) REFERENCES student(student_id) ON DELETE CASCADE,
    FOREIGN KEY (event_id)   REFERENCES event(event_id)     ON DELETE CASCADE
);

CREATE TABLE administrator (
    admin_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    admin_name  VARCHAR(100) NOT NULL
);

CREATE TABLE venue (
    venue_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    venue_name  VARCHAR(100) NOT NULL UNIQUE,
    capacity    INT NOT NULL CHECK (capacity > 0)
);

CREATE TABLE equipment (
    equipment_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    equipment_name  VARCHAR(100) NOT NULL UNIQUE,
    total_quantity  INT NOT NULL CHECK (total_quantity >= 0)
);

CREATE TABLE request (
    request_id     INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    event_id       INT         NOT NULL,
    request_type   VARCHAR(10) NOT NULL CHECK (request_type IN ('VENUE', 'EQUIPMENT')),
    request_date   DATE        NOT NULL,
    venue_id       INT,
    equipment_id   INT,
    start_time     TIMESTAMP   NOT NULL,
    end_time       TIMESTAMP   NOT NULL,
    quantity       INT CHECK (quantity > 0),
    admin_id       INT,
    decision       VARCHAR(10) CHECK (decision IN ('APPROVED', 'REJECTED')),
    decision_date  DATE,
    CHECK (end_time > start_time),
    CHECK (venue_id IS NULL OR equipment_id IS NULL),
    FOREIGN KEY (event_id)     REFERENCES event(event_id)         ON DELETE CASCADE,
    FOREIGN KEY (venue_id)     REFERENCES venue(venue_id),
    FOREIGN KEY (equipment_id) REFERENCES equipment(equipment_id),
    FOREIGN KEY (admin_id)     REFERENCES administrator(admin_id) ON DELETE SET NULL
);

-- fill the 3NF tables from the 2NF tables

INSERT INTO student (student_id, student_name, email)
SELECT student_id, student_name, email FROM nf2.student ORDER BY student_id;

-- clubs get a surrogate id (the name was the key in 2NF)
INSERT INTO club (club_name)
SELECT club_name FROM nf2.club ORDER BY club_name;

INSERT INTO membership (student_id, club_id, join_date)
SELECT m.student_id, c.club_id, m.join_date
FROM nf2.membership m JOIN club c ON c.club_name = m.club_name;

-- an officer is a member that has a role
INSERT INTO officer (student_id, club_id, officer_role)
SELECT m.student_id, c.club_id, m.officer_role
FROM nf2.membership m JOIN club c ON c.club_name = m.club_name
WHERE m.officer_role IS NOT NULL
ORDER BY c.club_id, m.student_id;

-- the creator (student + club) is replaced by the officer that represents them
INSERT INTO event (event_id, event_name, event_date, created_by_officer_id)
SELECT e.event_id, e.event_name, e.event_date, o.officer_id
FROM nf2.event e
JOIN club c    ON c.club_name = e.creator_club
JOIN officer o ON o.student_id = e.creator_student_id AND o.club_id = c.club_id
ORDER BY e.event_id;

INSERT INTO event_club (event_id, club_id)
SELECT ec.event_id, c.club_id
FROM nf2.event_club ec JOIN club c ON c.club_name = ec.club_name;

INSERT INTO registration (student_id, event_id, registration_date, attended)
SELECT student_id, event_id, registration_date, attended FROM nf2.registration;

INSERT INTO administrator (admin_name)
SELECT admin_name FROM nf2.request
WHERE admin_name IS NOT NULL
GROUP BY admin_name ORDER BY MIN(request_id);

INSERT INTO venue (venue_name, capacity)
SELECT venue_name, MIN(venue_capacity) FROM nf2.request
WHERE venue_name IS NOT NULL
GROUP BY venue_name ORDER BY MIN(request_id);

INSERT INTO equipment (equipment_name, total_quantity)
SELECT equipment_name, MIN(equipment_stock) FROM nf2.request
WHERE equipment_name IS NOT NULL
GROUP BY equipment_name ORDER BY MIN(request_id);

INSERT INTO request (request_id, event_id, request_type, request_date, venue_id, equipment_id,
                     start_time, end_time, quantity, admin_id, decision, decision_date)
SELECT r.request_id, r.event_id, r.request_type, r.request_date, v.venue_id, q.equipment_id,
       r.start_time, r.end_time, r.quantity, a.admin_id, r.decision, r.decision_date
FROM nf2.request r
LEFT JOIN venue v         ON v.venue_name = r.venue_name
LEFT JOIN equipment q     ON q.equipment_name = r.equipment_name
LEFT JOIN administrator a ON a.admin_name = r.admin_name
ORDER BY r.request_id;

-- move each id counter past the ids inserted above
SELECT setval(pg_get_serial_sequence('nf3.student','student_id'), (SELECT MAX(student_id) FROM student));
SELECT setval(pg_get_serial_sequence('nf3.event','event_id'),     (SELECT MAX(event_id)   FROM event));
SELECT setval(pg_get_serial_sequence('nf3.request','request_id'), (SELECT MAX(request_id) FROM request));

-- (the 3NF design is also BCNF: in every table every determinant is a candidate key)


-- =====================================================================
-- CHECKS
-- =====================================================================

-- C1. Before vs after: the same fact (a student's name/email) is stored
--     this many times in each form
SELECT 'nf1.club_member' AS where_stored, COUNT(*) AS copies_of_amber
FROM nf1.club_member WHERE student_id = 1
UNION ALL
SELECT 'nf3.student', COUNT(*) FROM nf3.student WHERE student_id = 1;

-- C2. The creator role in 2NF agrees with the OFFICER table in 3NF
--     (expect 0 rows)
SELECT e.event_id
FROM nf2.event e
JOIN nf3.event  e3 ON e3.event_id = e.event_id
JOIN nf3.officer o ON o.officer_id = e3.created_by_officer_id
WHERE o.officer_role <> e.creator_role;

-- C3. Lossless join: rebuilding the 1NF request rows from the 3NF tables gives
--     back exactly the original rows (expect 0 rows in both directions)
CREATE VIEW nf3.request_rebuilt AS
SELECT r.request_id, r.event_id, e.event_name, r.request_type, r.request_date,
       v.venue_name::TEXT, v.capacity AS venue_capacity,
       q.equipment_name::TEXT, q.total_quantity AS equipment_stock,
       r.quantity, r.start_time, r.end_time, a.admin_name::TEXT,
       r.decision::TEXT, r.decision_date
FROM nf3.request r
JOIN nf3.event e               ON e.event_id = r.event_id
LEFT JOIN nf3.venue v          ON v.venue_id = r.venue_id
LEFT JOIN nf3.equipment q      ON q.equipment_id = r.equipment_id
LEFT JOIN nf3.administrator a  ON a.admin_id = r.admin_id;

(SELECT * FROM nf1.event_request EXCEPT SELECT * FROM nf3.request_rebuilt)
UNION ALL
(SELECT * FROM nf3.request_rebuilt EXCEPT SELECT * FROM nf1.event_request);

-- C4. Insertion anomaly fixed: a venue nobody requested yet can now be stored
INSERT INTO nf3.venue (venue_name, capacity) VALUES ('Conference Room A', 60);

-- C5. Row counts per table in the final 3NF schema
SELECT 'student' AS table_name, COUNT(*) FROM nf3.student UNION ALL
SELECT 'club',          COUNT(*) FROM nf3.club          UNION ALL
SELECT 'membership',    COUNT(*) FROM nf3.membership    UNION ALL
SELECT 'officer',       COUNT(*) FROM nf3.officer       UNION ALL
SELECT 'event',         COUNT(*) FROM nf3.event         UNION ALL
SELECT 'event_club',    COUNT(*) FROM nf3.event_club    UNION ALL
SELECT 'registration',  COUNT(*) FROM nf3.registration  UNION ALL
SELECT 'administrator', COUNT(*) FROM nf3.administrator UNION ALL
SELECT 'venue',         COUNT(*) FROM nf3.venue         UNION ALL
SELECT 'equipment',     COUNT(*) FROM nf3.equipment     UNION ALL
SELECT 'request',       COUNT(*) FROM nf3.request;

RESET search_path;
