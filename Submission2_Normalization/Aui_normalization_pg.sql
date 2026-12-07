-- AUI Club, Event & Facility Management System
-- Normalization: 1NF -> 2NF -> 3NF -> BCNF -> 4NF - PostgreSQL
--
-- Run with:  psql -v ON_ERROR_STOP=1 -a -f Aui_normalization_pg.sql -U <user>
--
-- Every step gets its own tables, named with the step as a prefix
-- (nf1_..., nf2_..., nf3_..., bcnf_..., nf4_...), so the steps can be compared.
-- The tables of the main project (student, club, event, ...) are not touched.
--
-- The data is the starter data of Aui_schema_pg.sql
-- (8 students, 4 clubs, 5 events, 6 requests).

DROP TABLE IF EXISTS
    nf4_event_tag, nf4_event_club_tag,
    bcnf_club_reviewer, bcnf_admin_specialty, bcnf_review_assignment,
    nf3_request, nf3_equipment, nf3_venue, nf3_administrator, nf3_registration,
    nf3_event_club, nf3_event, nf3_officer, nf3_membership, nf3_club, nf3_student,
    nf2_request, nf2_registration, nf2_event_club, nf2_event, nf2_membership,
    nf2_club, nf2_student,
    nf1_event_request, nf1_event_registration, nf1_event_club, nf1_club_member
CASCADE;


-- =====================================================================
-- UNNORMALIZED FORM (UNF)
-- =====================================================================
-- Before the database, a club keeps one sheet per club and one sheet per event.
-- Each sheet has repeating groups (many values for one club or one event):
--
--   CLUB_SHEET(club_name, {student_id, student_name, email, join_date, officer_role})
--   EVENT_SHEET(event_id, event_name, event_date, creator_student_id, creator_name,
--               creator_club, creator_role,
--               {club_name},
--               {student_id, student_name, registration_date, attended},
--               {request_id, request_type, request_date, venue_name, venue_capacity,
--                equipment_name, equipment_stock, quantity, start_time, end_time,
--                admin_name, decision, decision_date})
--
--   { } = repeating group. Example: the Debate Club sheet lists Amber, Omar and Lina.


-- =====================================================================
-- STEP 1: FIRST NORMAL FORM (1NF)
-- =====================================================================
-- Rule: one value per cell, no repeating groups, every table has a PK.
-- Each repeating group becomes its own table. Its PK is the PK of the sheet
-- plus the key of the repeated item.

CREATE TABLE nf1_club_member (
    club_name     VARCHAR(50),
    student_id    INT,
    student_name  VARCHAR(50)  NOT NULL,
    email         VARCHAR(150) NOT NULL,
    join_date     DATE         NOT NULL,
    officer_role  VARCHAR(50),
    PRIMARY KEY (club_name, student_id)
);

CREATE TABLE nf1_event_club (
    event_id            INT,
    club_name           VARCHAR(50),
    event_name          VARCHAR(150) NOT NULL,
    event_date          DATE         NOT NULL,
    creator_student_id  INT          NOT NULL,
    creator_name        VARCHAR(50)  NOT NULL,
    creator_club        VARCHAR(50)  NOT NULL,
    creator_role        VARCHAR(50)  NOT NULL,
    PRIMARY KEY (event_id, club_name)
);

CREATE TABLE nf1_event_registration (
    event_id           INT,
    student_id         INT,
    event_name         VARCHAR(150) NOT NULL,
    student_name       VARCHAR(50)  NOT NULL,
    registration_date  DATE         NOT NULL,
    attended           BOOLEAN,
    PRIMARY KEY (event_id, student_id)
);

CREATE TABLE nf1_event_request (
    request_id       INT PRIMARY KEY,
    event_id         INT          NOT NULL,
    event_name       VARCHAR(150) NOT NULL,
    request_type     VARCHAR(10)  NOT NULL,
    request_date     DATE         NOT NULL,
    venue_name       VARCHAR(100),
    venue_capacity   INT,
    equipment_name   VARCHAR(100),
    equipment_stock  INT,
    quantity         INT,
    start_time       TIMESTAMP    NOT NULL,
    end_time         TIMESTAMP    NOT NULL,
    admin_name       VARCHAR(100),
    decision         VARCHAR(10),
    decision_date    DATE
);

INSERT INTO nf1_club_member VALUES
('Computer Science Club', 1, 'Amber Alaoui',     'amber.alaoui@aui.ma',    '2025-09-15', 'President'),
('Computer Science Club', 2, 'Youssef Benani',   'youssef.benani@aui.ma',  '2025-09-20', 'Treasurer'),
('Computer Science Club', 3, 'Salma El Idrissi', 'salma.elidrissi@aui.ma', '2026-01-10', NULL),
('Debate Club',           1, 'Amber Alaoui',     'amber.alaoui@aui.ma',    '2025-10-01', NULL),
('Debate Club',           4, 'Omar Tazi',        'omar.tazi@aui.ma',       '2025-09-18', 'President'),
('Debate Club',           5, 'Lina Chraibi',     'lina.chraibi@aui.ma',    '2026-02-05', NULL),
('Robotics Club',         6, 'Hamza Berrada',    'hamza.berrada@aui.ma',   '2025-09-25', 'President'),
('Robotics Club',         2, 'Youssef Benani',   'youssef.benani@aui.ma',  '2026-01-20', NULL),
('Drama Club',            7, 'Nora Kabbaj',      'nora.kabbaj@aui.ma',     '2025-10-12', 'President'),
('Drama Club',            8, 'Ilyas Mansouri',   'ilyas.mansouri@aui.ma',  '2026-02-14', NULL),
('Drama Club',            3, 'Salma El Idrissi', 'salma.elidrissi@aui.ma', '2026-03-01', NULL);

INSERT INTO nf1_event_club VALUES
(1, 'Computer Science Club', 'AUI Hackathon 2026',          '2026-10-15', 1, 'Amber Alaoui',  'Computer Science Club', 'President'),
(2, 'Debate Club',           'Inter-University Debate',     '2026-12-05', 4, 'Omar Tazi',     'Debate Club',           'President'),
(3, 'Robotics Club',         'Robotics Workshop',           '2026-10-22', 6, 'Hamza Berrada', 'Robotics Club',         'President'),
(4, 'Drama Club',            'Theater Night',               '2026-12-12', 7, 'Nora Kabbaj',   'Drama Club',            'President'),
(5, 'Computer Science Club', 'Technology and Debate Panel', '2026-12-15', 1, 'Amber Alaoui',  'Computer Science Club', 'President'),
(5, 'Debate Club',           'Technology and Debate Panel', '2026-12-15', 1, 'Amber Alaoui',  'Computer Science Club', 'President');

INSERT INTO nf1_event_registration VALUES
(1, 1, 'AUI Hackathon 2026',          'Amber Alaoui',     '2026-10-01', TRUE),
(1, 2, 'AUI Hackathon 2026',          'Youssef Benani',   '2026-10-02', TRUE),
(1, 3, 'AUI Hackathon 2026',          'Salma El Idrissi', '2026-10-03', FALSE),
(2, 4, 'Inter-University Debate',     'Omar Tazi',        '2026-11-01', NULL),
(2, 5, 'Inter-University Debate',     'Lina Chraibi',     '2026-11-01', NULL),
(3, 6, 'Robotics Workshop',           'Hamza Berrada',    '2026-10-10', TRUE),
(3, 2, 'Robotics Workshop',           'Youssef Benani',   '2026-10-12', TRUE),
(4, 7, 'Theater Night',               'Nora Kabbaj',      '2026-11-01', NULL),
(4, 8, 'Theater Night',               'Ilyas Mansouri',   '2026-11-01', NULL),
(5, 1, 'Technology and Debate Panel', 'Amber Alaoui',     '2026-11-01', NULL),
(5, 4, 'Technology and Debate Panel', 'Omar Tazi',        '2026-11-01', NULL);

INSERT INTO nf1_event_request VALUES
(1, 1, 'AUI Hackathon 2026',      'VENUE',     '2026-10-01', 'Computer Lab 1',  40,   NULL,         NULL, NULL,
    '2026-10-15 09:00', '2026-10-15 18:00', 'Dr. Karim Naciri',        'APPROVED', '2026-10-03'),
(2, 1, 'AUI Hackathon 2026',      'EQUIPMENT', '2026-10-01', NULL,              NULL, 'Laptop',     15,   10,
    '2026-10-15 09:00', '2026-10-15 18:00', 'Dr. Karim Naciri',        'APPROVED', '2026-10-03'),
(3, 2, 'Inter-University Debate', 'VENUE',     '2026-11-10', 'Main Auditorium', 500,  NULL,         NULL, NULL,
    '2026-12-05 14:00', '2026-12-05 18:00', 'Ms. Fatima Zahra Amrani', 'APPROVED', '2026-11-12'),
(4, 2, 'Inter-University Debate', 'EQUIPMENT', '2026-11-10', NULL,              NULL, 'Microphone', 20,   4,
    '2026-12-05 14:00', '2026-12-05 18:00', 'Ms. Fatima Zahra Amrani', 'REJECTED', '2026-11-12'),
(5, 4, 'Theater Night',           'VENUE',     '2026-11-01', 'Outdoor Stage',   200,  NULL,         NULL, NULL,
    '2026-12-12 19:00', '2026-12-12 22:00', NULL,                      NULL,       NULL),
(6, 3, 'Robotics Workshop',       'EQUIPMENT', '2026-10-15', NULL,              NULL, 'Projector',  10,   2,
    '2026-10-22 10:00', '2026-10-22 12:00', 'Dr. Karim Naciri',        'APPROVED', '2026-10-20');

-- 1NF anomalies (partial dependencies on a composite PK):
--   nf1_club_member:        student_id -> student_name, email
--   nf1_event_club:         event_id   -> event_name, event_date, creator_...
--   nf1_event_registration: event_id -> event_name,  student_id -> student_name
-- e.g. Amber's email is stored twice; changing it in one row only makes the data inconsistent.


-- =====================================================================
-- STEP 2: SECOND NORMAL FORM (2NF)
-- =====================================================================
-- Rule: 1NF, and every non-key column depends on the WHOLE PK (no partial dependency).
-- A table with a single-column PK is automatically in 2NF, so nf1_event_request
-- is copied unchanged.

CREATE TABLE nf2_student (
    student_id    INT PRIMARY KEY,
    student_name  VARCHAR(50)  NOT NULL,
    email         VARCHAR(150) NOT NULL UNIQUE
);

CREATE TABLE nf2_club (
    club_name  VARCHAR(50) PRIMARY KEY
);

CREATE TABLE nf2_membership (
    student_id    INT         REFERENCES nf2_student(student_id),
    club_name     VARCHAR(50) REFERENCES nf2_club(club_name),
    join_date     DATE        NOT NULL,
    officer_role  VARCHAR(50),
    PRIMARY KEY (student_id, club_name)
);

CREATE TABLE nf2_event (
    event_id            INT PRIMARY KEY,
    event_name          VARCHAR(150) NOT NULL,
    event_date          DATE         NOT NULL,
    creator_student_id  INT          NOT NULL,
    creator_name        VARCHAR(50)  NOT NULL,
    creator_club        VARCHAR(50)  NOT NULL,
    creator_role        VARCHAR(50)  NOT NULL
);

CREATE TABLE nf2_event_club (
    event_id   INT         REFERENCES nf2_event(event_id),
    club_name  VARCHAR(50) REFERENCES nf2_club(club_name),
    PRIMARY KEY (event_id, club_name)
);

CREATE TABLE nf2_registration (
    student_id         INT REFERENCES nf2_student(student_id),
    event_id           INT REFERENCES nf2_event(event_id),
    registration_date  DATE NOT NULL,
    attended           BOOLEAN,
    PRIMARY KEY (student_id, event_id)
);

CREATE TABLE nf2_request (
    request_id       INT PRIMARY KEY,
    event_id         INT          NOT NULL REFERENCES nf2_event(event_id),
    event_name       VARCHAR(150) NOT NULL,
    request_type     VARCHAR(10)  NOT NULL,
    request_date     DATE         NOT NULL,
    venue_name       VARCHAR(100),
    venue_capacity   INT,
    equipment_name   VARCHAR(100),
    equipment_stock  INT,
    quantity         INT,
    start_time       TIMESTAMP    NOT NULL,
    end_time         TIMESTAMP    NOT NULL,
    admin_name       VARCHAR(100),
    decision         VARCHAR(10),
    decision_date    DATE
);

INSERT INTO nf2_student
SELECT DISTINCT student_id, student_name, email FROM nf1_club_member;

INSERT INTO nf2_club
SELECT DISTINCT club_name FROM nf1_club_member;

INSERT INTO nf2_membership
SELECT student_id, club_name, join_date, officer_role FROM nf1_club_member;

INSERT INTO nf2_event
SELECT DISTINCT event_id, event_name, event_date,
       creator_student_id, creator_name, creator_club, creator_role
FROM nf1_event_club;

INSERT INTO nf2_event_club
SELECT event_id, club_name FROM nf1_event_club;

INSERT INTO nf2_registration
SELECT student_id, event_id, registration_date, attended FROM nf1_event_registration;

INSERT INTO nf2_request
SELECT * FROM nf1_event_request;

-- 2NF anomalies (transitive dependencies: key -> non-key -> non-key):
--   nf2_event:   event_id -> creator_student_id -> creator_name
--                event_id -> (creator_student_id, creator_club) -> creator_role
--   nf2_request: request_id -> event_id       -> event_name
--                request_id -> venue_name     -> venue_capacity
--                request_id -> equipment_name -> equipment_stock
--                request_id -> admin_name     (an admin exists without any request)
-- e.g. a venue nobody requested yet cannot be stored (insertion anomaly).


-- =====================================================================
-- STEP 3: THIRD NORMAL FORM (3NF) - the design of Aui_schema_pg.sql
-- =====================================================================
-- Rule: 2NF, and no non-key column depends on another non-key column.
-- Each transitive dependency moves to its own table (OFFICER, VENUE, EQUIPMENT,
-- ADMINISTRATOR) and is replaced by a foreign key. Integer ids replace names as keys.

CREATE TABLE nf3_student (
    student_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    student_name  VARCHAR(50)  NOT NULL,
    email         VARCHAR(150) NOT NULL UNIQUE
);

CREATE TABLE nf3_club (
    club_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    club_name  VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE nf3_membership (
    student_id  INT  NOT NULL,
    club_id     INT  NOT NULL,
    join_date   DATE NOT NULL,
    PRIMARY KEY (student_id, club_id),
    FOREIGN KEY (student_id) REFERENCES nf3_student(student_id) ON DELETE CASCADE,
    FOREIGN KEY (club_id)    REFERENCES nf3_club(club_id)       ON DELETE CASCADE
);

CREATE TABLE nf3_officer (
    officer_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    student_id    INT         NOT NULL,
    club_id       INT         NOT NULL,
    officer_role  VARCHAR(50) NOT NULL,
    UNIQUE (student_id, club_id),
    FOREIGN KEY (student_id, club_id)
        REFERENCES nf3_membership(student_id, club_id) ON DELETE CASCADE
);

CREATE TABLE nf3_event (
    event_id               INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    event_name             VARCHAR(150) NOT NULL,
    event_date             DATE         NOT NULL,
    created_by_officer_id  INT          NOT NULL,
    FOREIGN KEY (created_by_officer_id) REFERENCES nf3_officer(officer_id)
);

CREATE TABLE nf3_event_club (
    event_id  INT NOT NULL,
    club_id   INT NOT NULL,
    PRIMARY KEY (event_id, club_id),
    FOREIGN KEY (event_id) REFERENCES nf3_event(event_id) ON DELETE CASCADE,
    FOREIGN KEY (club_id)  REFERENCES nf3_club(club_id)   ON DELETE CASCADE
);

CREATE TABLE nf3_registration (
    student_id         INT  NOT NULL,
    event_id           INT  NOT NULL,
    registration_date  DATE NOT NULL,
    attended           BOOLEAN,
    PRIMARY KEY (student_id, event_id),
    FOREIGN KEY (student_id) REFERENCES nf3_student(student_id) ON DELETE CASCADE,
    FOREIGN KEY (event_id)   REFERENCES nf3_event(event_id)     ON DELETE CASCADE
);

CREATE TABLE nf3_administrator (
    admin_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    admin_name  VARCHAR(100) NOT NULL
);

CREATE TABLE nf3_venue (
    venue_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    venue_name  VARCHAR(100) NOT NULL UNIQUE,
    capacity    INT NOT NULL CHECK (capacity > 0)
);

CREATE TABLE nf3_equipment (
    equipment_id    INT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    equipment_name  VARCHAR(100) NOT NULL UNIQUE,
    total_quantity  INT NOT NULL CHECK (total_quantity >= 0)
);

CREATE TABLE nf3_request (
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
    FOREIGN KEY (event_id)     REFERENCES nf3_event(event_id)         ON DELETE CASCADE,
    FOREIGN KEY (venue_id)     REFERENCES nf3_venue(venue_id),
    FOREIGN KEY (equipment_id) REFERENCES nf3_equipment(equipment_id),
    FOREIGN KEY (admin_id)     REFERENCES nf3_administrator(admin_id) ON DELETE SET NULL
);

-- fill the 3NF tables from the 2NF tables

INSERT INTO nf3_student (student_id, student_name, email)
SELECT student_id, student_name, email FROM nf2_student ORDER BY student_id;

-- clubs get an id (club_name was the key in 2NF):
-- 1 Computer Science Club, 2 Debate Club, 3 Drama Club, 4 Robotics Club
INSERT INTO nf3_club (club_name)
SELECT club_name FROM nf2_club ORDER BY club_name;

INSERT INTO nf3_membership (student_id, club_id, join_date)
SELECT m.student_id, c.club_id, m.join_date
FROM nf2_membership m JOIN nf3_club c ON c.club_name = m.club_name;

-- an officer is a member who has a role
INSERT INTO nf3_officer (student_id, club_id, officer_role)
SELECT m.student_id, c.club_id, m.officer_role
FROM nf2_membership m JOIN nf3_club c ON c.club_name = m.club_name
WHERE m.officer_role IS NOT NULL
ORDER BY c.club_id, m.student_id;

-- the creator (student + club) is replaced by the officer that represents them
INSERT INTO nf3_event (event_id, event_name, event_date, created_by_officer_id)
SELECT e.event_id, e.event_name, e.event_date, o.officer_id
FROM nf2_event e
JOIN nf3_club c    ON c.club_name = e.creator_club
JOIN nf3_officer o ON o.student_id = e.creator_student_id AND o.club_id = c.club_id
ORDER BY e.event_id;

INSERT INTO nf3_event_club (event_id, club_id)
SELECT ec.event_id, c.club_id
FROM nf2_event_club ec JOIN nf3_club c ON c.club_name = ec.club_name;

INSERT INTO nf3_registration (student_id, event_id, registration_date, attended)
SELECT student_id, event_id, registration_date, attended FROM nf2_registration;

-- 1 Dr. Karim Naciri, 2 Ms. Fatima Zahra Amrani
INSERT INTO nf3_administrator (admin_name)
SELECT admin_name FROM nf2_request
WHERE admin_name IS NOT NULL
GROUP BY admin_name
ORDER BY MIN(request_id);

INSERT INTO nf3_venue (venue_name, capacity)
SELECT venue_name, MIN(venue_capacity) FROM nf2_request
WHERE venue_name IS NOT NULL
GROUP BY venue_name
ORDER BY MIN(request_id);

INSERT INTO nf3_equipment (equipment_name, total_quantity)
SELECT equipment_name, MIN(equipment_stock) FROM nf2_request
WHERE equipment_name IS NOT NULL
GROUP BY equipment_name
ORDER BY MIN(request_id);

INSERT INTO nf3_request (request_id, event_id, request_type, request_date, venue_id, equipment_id,
                         start_time, end_time, quantity, admin_id, decision, decision_date)
SELECT r.request_id, r.event_id, r.request_type, r.request_date, v.venue_id, q.equipment_id,
       r.start_time, r.end_time, r.quantity, a.admin_id, r.decision, r.decision_date
FROM nf2_request r
LEFT JOIN nf3_venue v         ON v.venue_name = r.venue_name
LEFT JOIN nf3_equipment q     ON q.equipment_name = r.equipment_name
LEFT JOIN nf3_administrator a ON a.admin_name = r.admin_name
ORDER BY r.request_id;

-- move the id counters past the ids inserted above
SELECT setval(pg_get_serial_sequence('nf3_student', 'student_id'), (SELECT MAX(student_id) FROM nf3_student));
SELECT setval(pg_get_serial_sequence('nf3_event',   'event_id'),   (SELECT MAX(event_id)   FROM nf3_event));
SELECT setval(pg_get_serial_sequence('nf3_request', 'request_id'), (SELECT MAX(request_id) FROM nf3_request));

-- 3NF checks

-- C1. Amber's name and email: stored 2 times in 1NF, 1 time in 3NF
SELECT 'nf1_club_member' AS stored_in, COUNT(*) AS copies FROM nf1_club_member WHERE student_id = 1
UNION ALL
SELECT 'nf3_student', COUNT(*) FROM nf3_student WHERE student_id = 1;

-- C2. Lossless join: joining the 3NF tables gives back exactly the 1NF request rows.
--     Both queries must return 0 rows.
SELECT * FROM nf1_event_request
EXCEPT
SELECT r.request_id, r.event_id, e.event_name, r.request_type, r.request_date,
       v.venue_name, v.capacity, q.equipment_name, q.total_quantity,
       r.quantity, r.start_time, r.end_time, a.admin_name, r.decision, r.decision_date
FROM nf3_request r
JOIN nf3_event e              ON e.event_id = r.event_id
LEFT JOIN nf3_venue v         ON v.venue_id = r.venue_id
LEFT JOIN nf3_equipment q     ON q.equipment_id = r.equipment_id
LEFT JOIN nf3_administrator a ON a.admin_id = r.admin_id;

SELECT r.request_id, r.event_id, e.event_name, r.request_type, r.request_date,
       v.venue_name, v.capacity, q.equipment_name, q.total_quantity,
       r.quantity, r.start_time, r.end_time, a.admin_name, r.decision, r.decision_date
FROM nf3_request r
JOIN nf3_event e              ON e.event_id = r.event_id
LEFT JOIN nf3_venue v         ON v.venue_id = r.venue_id
LEFT JOIN nf3_equipment q     ON q.equipment_id = r.equipment_id
LEFT JOIN nf3_administrator a ON a.admin_id = r.admin_id
EXCEPT
SELECT * FROM nf1_event_request;

-- C3. Insertion anomaly fixed: a venue that was never requested can now be stored
INSERT INTO nf3_venue (venue_name, capacity) VALUES ('Conference Room A', 60);

-- The 11 tables are also in BCNF: in every table, every determinant is a
-- candidate key (see Normalization.md).


-- =====================================================================
-- STEP 4: BOYCE-CODD NORMAL FORM (BCNF)
-- =====================================================================
-- Rule: every determinant is a candidate key.
-- The 11 tables above already satisfy it, so we show BCNF on a new requirement:
--   * each club has ONE assigned reviewer for VENUE requests and ONE for EQUIPMENT requests
--   * each administrator reviews only ONE request type
-- (same shape as the textbook example St_Maj_Adv(Student_id, Major, Advisor))
--
-- First design: bcnf_review_assignment(club_id, request_type, admin_id)
--   FD1: club_id, request_type -> admin_id
--   FD2: admin_id -> request_type
-- Candidate keys: (club_id, request_type) and (club_id, admin_id).
-- 3NF holds (request_type is part of a candidate key), but BCNF fails because
-- admin_id is a determinant and not a candidate key.

INSERT INTO nf3_administrator (admin_name) VALUES
('Mr. Driss Lahlou'),    -- admin 3
('Dr. Samira Bennis');   -- admin 4

CREATE TABLE bcnf_review_assignment (
    club_id       INT         NOT NULL REFERENCES nf3_club(club_id),
    request_type  VARCHAR(10) NOT NULL CHECK (request_type IN ('VENUE', 'EQUIPMENT')),
    admin_id      INT         NOT NULL REFERENCES nf3_administrator(admin_id),
    PRIMARY KEY (club_id, request_type),
    UNIQUE (club_id, admin_id)
);

-- clubs: 1 CS, 2 Debate, 3 Drama, 4 Robotics
-- admins: 1 Karim, 2 Fatima, 3 Driss, 4 Samira  (the Drama Club has no equipment reviewer yet)
INSERT INTO bcnf_review_assignment VALUES
(1, 'VENUE',     1),
(1, 'EQUIPMENT', 2),
(2, 'VENUE',     1),
(2, 'EQUIPMENT', 4),
(4, 'VENUE',     3),
(4, 'EQUIPMENT', 2),
(3, 'VENUE',     3);

-- B1. Redundancy: each admin's request type is stored once per club
SELECT a.admin_name, r.request_type, COUNT(*) AS times_stored
FROM bcnf_review_assignment r
JOIN nf3_administrator a ON a.admin_id = r.admin_id
GROUP BY a.admin_name, r.request_type
ORDER BY a.admin_name;

-- B2. Update anomaly: the table accepts a row that breaks FD2.
--     Karim (a VENUE reviewer) becomes the Drama Club's EQUIPMENT reviewer,
--     so he now has two request types. (undone with ROLLBACK)
BEGIN;
INSERT INTO bcnf_review_assignment VALUES (3, 'EQUIPMENT', 1);

SELECT a.admin_name, r.request_type
FROM bcnf_review_assignment r
JOIN nf3_administrator a ON a.admin_id = r.admin_id
WHERE a.admin_name = 'Dr. Karim Naciri'
GROUP BY a.admin_name, r.request_type;
ROLLBACK;

-- Other anomalies:
--   insert: a new admin's request type cannot be stored until a club is assigned to them
--   delete: removing Driss from both clubs also loses the fact that he reviews venues

-- BCNF decomposition (like St_Adv and Adv_Maj in the textbook):
--   bcnf_admin_specialty(admin_id, request_type)   <- FD2
--   bcnf_club_reviewer(club_id, admin_id)

CREATE TABLE bcnf_admin_specialty (
    admin_id      INT PRIMARY KEY REFERENCES nf3_administrator(admin_id) ON DELETE CASCADE,
    request_type  VARCHAR(10) NOT NULL CHECK (request_type IN ('VENUE', 'EQUIPMENT'))
);

CREATE TABLE bcnf_club_reviewer (
    club_id   INT NOT NULL REFERENCES nf3_club(club_id) ON DELETE CASCADE,
    admin_id  INT NOT NULL REFERENCES bcnf_admin_specialty(admin_id) ON DELETE CASCADE,
    PRIMARY KEY (club_id, admin_id)
);

INSERT INTO bcnf_admin_specialty
SELECT DISTINCT admin_id, request_type FROM bcnf_review_assignment;

INSERT INTO bcnf_club_reviewer
SELECT club_id, admin_id FROM bcnf_review_assignment;

-- B3. Lossless join: both queries must return 0 rows
SELECT club_id, request_type, admin_id FROM bcnf_review_assignment
EXCEPT
SELECT cr.club_id, s.request_type, cr.admin_id
FROM bcnf_club_reviewer cr JOIN bcnf_admin_specialty s ON s.admin_id = cr.admin_id;

SELECT cr.club_id, s.request_type, cr.admin_id
FROM bcnf_club_reviewer cr JOIN bcnf_admin_specialty s ON s.admin_id = cr.admin_id
EXCEPT
SELECT club_id, request_type, admin_id FROM bcnf_review_assignment;

-- B4. Anomalies fixed:
--   * each admin's request type is stored once (admin_id is the PK), so the
--     B2 mistake (Karim with two request types) cannot be stored any more
--   * a new admin's request type can be stored before any club is assigned:
INSERT INTO nf3_administrator (admin_name) VALUES ('Ms. Leila Bennani');   -- admin 5
INSERT INTO bcnf_admin_specialty VALUES (5, 'EQUIPMENT');

-- Note: after the split, FD1 (club_id, request_type -> admin_id) is no longer
-- inside one table, so no key enforces it. This is the usual price of BCNF;
-- the application has to check it when a reviewer is assigned.

-- the first design is only kept for the comparison above
DROP TABLE bcnf_review_assignment;


-- =====================================================================
-- STEP 5: FOURTH NORMAL FORM (4NF)
-- =====================================================================
-- Rule: BCNF, and no table holds two independent multivalued facts
-- (no non-trivial multivalued dependency).
-- New requirement: events get topic tags (Technology, Debate, ...).
--
-- First design: nf4_event_club_tag(event_id, club_id, tag), PK = all three columns.
-- There are no functional dependencies, so it IS in BCNF. But the clubs and
-- the tags of an event do not depend on each other:
--   event_id ->> club_id   and   event_id ->> tag   (multivalued dependencies)
-- so every club of an event must be stored with every tag of that event.

CREATE TABLE nf4_event_club_tag (
    event_id  INT         NOT NULL REFERENCES nf3_event(event_id),
    club_id   INT         NOT NULL REFERENCES nf3_club(club_id),
    tag       VARCHAR(30) NOT NULL,
    PRIMARY KEY (event_id, club_id, tag)
);

-- events: 1 Hackathon, 2 Debate, 3 Robotics Workshop, 4 Theater Night, 5 Tech and Debate Panel
-- clubs:  1 CS, 2 Debate, 3 Drama, 4 Robotics
INSERT INTO nf4_event_club_tag VALUES
(1, 1, 'Technology'),  (1, 1, 'Competition'),
(2, 2, 'Debate'),      (2, 2, 'Competition'),
(3, 4, 'Technology'),  (3, 4, 'Workshop'),
(4, 3, 'Arts'),        (4, 3, 'Performance'),
-- event 5 has 2 clubs and 3 tags, so 2 x 3 = 6 rows
(5, 1, 'Technology'),  (5, 1, 'Debate'),  (5, 1, 'Panel'),
(5, 2, 'Technology'),  (5, 2, 'Debate'),  (5, 2, 'Panel');

-- F1. Insertion anomaly: to add ONE tag ('Ethics') to event 5 we need one row
--     PER club. Adding it for the CS club only makes the data say the panel is
--     about Ethics for one club and not the other. (undone with ROLLBACK)
BEGIN;
INSERT INTO nf4_event_club_tag VALUES (5, 1, 'Ethics');

SELECT c.club_name, t.tag
FROM nf4_event_club_tag t JOIN nf3_club c ON c.club_id = t.club_id
WHERE t.event_id = 5
ORDER BY t.tag, c.club_name;
ROLLBACK;

-- 4NF decomposition: one table per independent fact
--   event_id ->> club_id : this is nf3_event_club, which already exists
--   event_id ->> tag     : new table nf4_event_tag

CREATE TABLE nf4_event_tag (
    event_id  INT         NOT NULL REFERENCES nf3_event(event_id) ON DELETE CASCADE,
    tag       VARCHAR(30) NOT NULL,
    PRIMARY KEY (event_id, tag)
);

INSERT INTO nf4_event_tag
SELECT DISTINCT event_id, tag FROM nf4_event_club_tag;

-- F2. The club part is exactly the existing nf3_event_club table (both return 0 rows)
SELECT DISTINCT event_id, club_id FROM nf4_event_club_tag
EXCEPT
SELECT event_id, club_id FROM nf3_event_club;

SELECT event_id, club_id FROM nf3_event_club
EXCEPT
SELECT DISTINCT event_id, club_id FROM nf4_event_club_tag;

-- F3. Lossless join: nf3_event_club joined with nf4_event_tag gives back the
--     first design (both return 0 rows)
SELECT event_id, club_id, tag FROM nf4_event_club_tag
EXCEPT
SELECT ec.event_id, ec.club_id, t.tag
FROM nf3_event_club ec JOIN nf4_event_tag t ON t.event_id = ec.event_id;

SELECT ec.event_id, ec.club_id, t.tag
FROM nf3_event_club ec JOIN nf4_event_tag t ON t.event_id = ec.event_id
EXCEPT
SELECT event_id, club_id, tag FROM nf4_event_club_tag;

-- F4. Anomaly fixed: adding a tag is now ONE row, whatever the number of clubs
INSERT INTO nf4_event_tag VALUES (5, 'Ethics');

-- the first design is only kept for the comparison above
DROP TABLE nf4_event_club_tag;


-- =====================================================================
-- FINAL DESIGN
-- =====================================================================
-- The 11 nf3_ tables + bcnf_admin_specialty, bcnf_club_reviewer, nf4_event_tag.
-- Every table is in 4NF (so also in BCNF, 3NF, 2NF and 1NF).

-- R1. Which administrator reviews which club's requests
SELECT c.club_name, s.request_type, a.admin_name
FROM bcnf_club_reviewer cr
JOIN bcnf_admin_specialty s ON s.admin_id = cr.admin_id
JOIN nf3_club c             ON c.club_id = cr.club_id
JOIN nf3_administrator a    ON a.admin_id = cr.admin_id
ORDER BY c.club_name, s.request_type;

-- R2. Tags of each event
SELECT e.event_name, t.tag
FROM nf3_event e
JOIN nf4_event_tag t ON t.event_id = e.event_id
ORDER BY e.event_date, t.tag;

-- R3. Number of rows in each final table
SELECT 'nf3_student' AS table_name, COUNT(*) AS row_count FROM nf3_student
UNION ALL SELECT 'nf3_club',             COUNT(*) FROM nf3_club
UNION ALL SELECT 'nf3_membership',       COUNT(*) FROM nf3_membership
UNION ALL SELECT 'nf3_officer',          COUNT(*) FROM nf3_officer
UNION ALL SELECT 'nf3_event',            COUNT(*) FROM nf3_event
UNION ALL SELECT 'nf3_event_club',       COUNT(*) FROM nf3_event_club
UNION ALL SELECT 'nf3_registration',     COUNT(*) FROM nf3_registration
UNION ALL SELECT 'nf3_administrator',    COUNT(*) FROM nf3_administrator
UNION ALL SELECT 'nf3_venue',            COUNT(*) FROM nf3_venue
UNION ALL SELECT 'nf3_equipment',        COUNT(*) FROM nf3_equipment
UNION ALL SELECT 'nf3_request',          COUNT(*) FROM nf3_request
UNION ALL SELECT 'bcnf_admin_specialty', COUNT(*) FROM bcnf_admin_specialty
UNION ALL SELECT 'bcnf_club_reviewer',   COUNT(*) FROM bcnf_club_reviewer
UNION ALL SELECT 'nf4_event_tag',        COUNT(*) FROM nf4_event_tag;
