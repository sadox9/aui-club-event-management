# AUI Club, Event & Facility Management System: Final Report

**CSC 3326 Database Systems, Fall 2026** · Supervised by Dr. Nasser Assem
**Team:** Rania Jahel, Ibrahim El Moutaouafiq, Saadeddine El Hajjaji, Hanae Dkhir

---

## 1. Introduction

The AUI Club, Event & Facility Management System is a database application for organizing student club life at Al Akhawayn University. Clubs at AUI recruit members, choose officers, organize events, register participants and book campus facilities. Today that information is spread over spreadsheets, group chats and paper forms kept by each club. Nobody has a single view of who belongs to which club, which events are coming, who attended, or whether a room is already reserved.

The project replaces those separate lists with one PostgreSQL database. Students, clubs, memberships, officer roles, events, registrations, attendance, venues, equipment and the administrative review of facility requests all live in connected tables. Because the data is connected, questions that used to need several people can now be answered with one query: which students belong to a club, which club organizes an event, who registered and attended, and whether a venue is free at a given time.

This report documents the whole process:
- gathering and specifying the requirements
- the conceptual model in Chen notation
- the logical model in Crow's Foot notation and the relational schema with its data dictionary
- normalization from unnormalized form up to 4NF
- the SQL implementation with sample data and queries
- the web interface built on top of the database

It also records why we made the design decisions we made, not only what we built.

This final version adds the following to the midterm design:
- the complete implementation of the normalized tables
- a normalization study, carried out in SQL and checked with lossless-join queries
- a set of 41 queries
- a Flask web interface with login, search views, student registration and request review
- a command-line search tool and a one-command setup script

## 2. Requirements Gathering and Analysis

### 2.1 Problem Statement

Running a student club involves several kinds of related information:
- student and club records
- memberships and officer roles
- event details and the clubs organizing them
- participant registrations and attendance
- the venues and equipment events need, and whether the university approved them

When each club keeps this information separately, the same student is typed many times with slightly different spellings. Nobody knows which venue is already booked, and an approval given by email can be lost.

Administrators who review facility requests face the same problem from the other side. They need the request, the event it belongs to, the organizing club, the requested time and the current bookings of the venue, all at once. Without a shared database they cannot check for double bookings, and they cannot tell whether enough equipment is left for an overlapping event.

The system must therefore centralize this information, link every record to the records it depends on, and enforce the rules that keep it consistent.

### 2.2 Stakeholder Analysis

| Stakeholder | Role in the system | Main needs |
|---|---|---|
| Students | Have a student record, join clubs, register for events | Find clubs and events; see their own memberships and registrations |
| Club officers | Members who hold a role (President, Treasurer, …) in a club | Create events, see members and registrations, request venues and equipment |
| Administrators | University staff who review facility requests | See pending requests with their time and resource; approve or reject without double booking |
| Club advisors / Student Activities office | Follow club activity across campus | Membership counts, event participation and attendance |
| Project team | Designs, builds and maintains the database | A clean, normalized schema that is easy to query and extend |

Students, officers and administrators are the three user groups identified in the proposal. Officers are not a separate kind of person: an officer is a student who holds a role in a club they are a member of. This observation shaped the OFFICER table (Section 4).

### 2.3 Functional Requirements

#### 2.3.1 Student Management

- Store each student with a unique identifier, a full name and a unique university e-mail address.
- Search students by name or e-mail address.
- Show a student's clubs, roles and event registrations.

#### 2.3.2 Club and Membership Management

- Store each club with a unique name.
- Record which students belong to which clubs, and the date each student joined.
- A student may belong to several clubs, and a club has several members. A student has at most one membership per club.

#### 2.3.3 Officer Roles

- Record officer roles (President, Vice President, Treasurer, Secretary, …) for members of a club.
- An officer must be a member of the club in which they hold the role.

#### 2.3.4 Event Management

- Store each event with a name and a date.
- Record the officer who created the event, and the club or clubs that organize it. Several clubs can co-organize one event.
- List events by name or by date range, with their number of registrations and attendance.

#### 2.3.5 Registration and Attendance

- Let students register for events, recording the registration date.
- Record afterwards whether each registered student attended (unknown until the event takes place).
- A student registers at most once for the same event.

#### 2.3.6 Venue and Equipment Requests

- Officers request either a venue or a quantity of one equipment type for an event, for a given start and end time.
- An administrator reviews each request once and approves or rejects it. The decision and its date are recorded.
- Show which venues are free and how much of each equipment type is left for a given period.

#### 2.3.7 Reporting and Application Access

- Provide reports such as members per club, attendance per event, pending requests and administrator workload.
- Provide a web admin panel, protected by a login, through which administrators and club officers search the data, register students and review requests without writing SQL.

### 2.4 Non-Functional Requirements

- **Data consistency:** each fact is stored once (normalized tables), and keys, foreign keys and CHECK constraints reject invalid data.
- **Reliability:** approving a request runs in a single transaction, so two approvals cannot allocate the same venue or equipment.
- **Security:** every page of the web interface requires a PostgreSQL login. The login is kept on the server, forms carry an anti-forgery token, and every value typed by a user is passed to PostgreSQL as a query parameter, never pasted into SQL text.
- **Usability:** searches are case-insensitive and match the start of a word. Errors are explained in plain language with a suggested fix.
- **Maintainability:** the schema follows the ERD one-to-one, scripts can be re-run safely, and the whole project is set up with one command.
- **Portability:** everything runs on PostgreSQL 16+ and Python 3.10+ on Windows, macOS or Linux, and the PostgreSQL port is detected automatically.

### 2.5 Business Rules and Constraints

The business rules were defined in the midterm report. The table summarizes each rule and how the implementation enforces it. "Constraint" means the database itself rejects violating data. "Application" means the web interface checks the rule in a transaction before writing. "Verified" means a query over the loaded data returned no violations.

| Rule | Description | Enforcement |
|---|---|---|
| BR-01 | Every student, club, officer assignment, event, venue, equipment type, request and administrator has a unique, non-null identifier | Constraint: PRIMARY KEY on every table |
| BR-02 | A club should have at least 10 members | Not enforced. The sample clubs have 0 to 5 members, and a minimum would need a check outside table constraints |
| BR-03 | A student has at most one membership per club | Constraint: composite PK (student_id, club_id) |
| BR-04 | Each officer assignment belongs to one student and one club and records the role | Constraint: NOT NULL columns in OFFICER |
| BR-05 | An officer must be a member of the club | Constraint: composite FK OFFICER(student_id, club_id) → MEMBERSHIP |
| BR-06 | Each event is organized by one or more clubs | Verified: 0 events without an organizing club |
| BR-07 | Each event is created by exactly one officer assignment | Constraint: created_by_officer_id NOT NULL, FK to OFFICER |
| BR-08 | The creating officer belongs to one of the organizing clubs | Verified: 0 violations |
| BR-09 / BR-10 | A student registers at most once per event; attendance is recorded on the registration | Constraint: composite PK (student_id, event_id); attended is a column of REGISTRATION |
| BR-11 | Each request belongs to exactly one event | Constraint: event_id NOT NULL, FK to EVENT |
| BR-12 | A request concerns a venue or an equipment type, never both | Constraint: CHECK (venue_id IS NULL OR equipment_id IS NULL). Type and resource match: verified, 0 violations |
| BR-13 | A request period starts before it ends | Constraint: CHECK (end_time > start_time) |
| BR-14 | An equipment quantity is a positive integer | Constraint: CHECK (quantity > 0) |
| BR-15 | A request has at most one review (administrator, decision and date together) | Application: a reviewed request cannot be reviewed again. Verified: 0 partial reviews |
| BR-16 | A decision is Approved or Rejected | Constraint: CHECK (decision IN ('APPROVED','REJECTED')) |
| BR-17 | A decision date does not precede the request date | Application: decision_date is set to the current date. Verified: 0 violations |
| BR-18 | Two approved bookings of the same venue must not overlap | Application: checked in the approval transaction. Verified: 0 overlaps |
| BR-19 | Approved overlapping equipment requests must not exceed the stock | Application: checked in the approval transaction. Verified: 0 over-allocations |
| BR-20 | Equipment requests include a borrowing period | Constraint: start_time and end_time NOT NULL for every request |
| BR-21 | Venue capacity is a positive integer | Constraint: CHECK (capacity > 0) |

## 3. Conceptual Design - Entity Relationship Diagram (Chen Notation)

### 3.1 Overview

The conceptual model describes the real-world things the system records and how they relate, without committing to tables or keys yet. We started from the nouns of the requirements: student, club, officer, event, venue, equipment, request and administrator. Then we identified the relationships between them: a student is a member of a club, registers for an event and serves as an officer; a club organizes events; an officer creates events; an event needs requests; a request reserves a venue or requests equipment; and an administrator reviews requests.

Relationships that carry their own data (the join date of a membership, the registration date and attendance of a registration, the decision of a review) were modeled with attributes on the relationship. That is how they appear in the Chen diagram.

### 3.2 Entities and Attributes

| Entity | Attributes (key underlined in the ERD) | Description |
|---|---|---|
| Student | student_id, student_name, email | A person who can join clubs and register for events |
| Club | club_id, club_name | A student club that organizes events |
| Officer | officer_id, officer_role | A role held by a student inside a club |
| Event | event_id, event_name, event_date | An activity organized by one or more clubs |
| Venue | venue_id, venue_name, capacity | A room or hall that can be reserved |
| Equipment | equipment_id, equipment_name, total_quantity | An equipment type the university lends |
| Request | request_id, request_type, request_date, start_time, end_time, quantity | A venue or equipment request made for an event |
| Administrator | admin_id, admin_name | A staff member who reviews requests |

### 3.3 Relationships

| Relationship | Entities | Cardinality | Participation | Attributes |
|---|---|---|---|---|
| member_of | Student – Club | M:N | partial for Student, total for Club | join_date |
| serves_as | Student – Officer | 1:N | partial for Student, total for Officer | |
| belongs_to | Club – Officer | 1:N | partial for Club, total for Officer | |
| organizes | Club – Event | M:N | partial for Club, total for Event | |
| creates | Officer – Event | 1:N | partial for Officer, total for Event | |
| registers | Student – Event | M:N | partial for both | registration_date, attended |
| needs | Event – Request | 1:N | partial for Event, total for Request | |
| reserves | Request – Venue | N:1 | partial (only venue requests) | |
| requests_equipment | Request – Equipment | N:1 | partial (only equipment requests) | |
| reviews | Administrator – Request | 1:N | partial for both | decision, decision_date |

The reserves and requests_equipment relationships are each optional for a request. Together, though, they are mandatory and exclusive: every request concerns exactly one venue or exactly one equipment type.

### 3.4 Chen Notation ERD

![Chen notation ERD of the club and event system](docs/chen_erd.png)

## 4. Logical Design - Crow's Foot Implementable Database Model

### 4.1 From Conceptual to Logical

The Chen model was mapped to relational tables with the standard rules:

1. **Entities:** each entity becomes a table, each attribute a column, and the identifier the primary key.
2. **1:N relationships:** each becomes a foreign key on the "many" side. For example, EVENT.created_by_officer_id points to OFFICER, and REQUEST.event_id points to EVENT.
3. **M:N relationships:** each becomes a bridge table whose primary key combines the two foreign keys. These are MEMBERSHIP, EVENT_CLUB and REGISTRATION.
4. **Relationship attributes:** these move into the table that holds the relationship. join_date goes into MEMBERSHIP; registration_date and attended into REGISTRATION; decision, decision_date and admin_id into REQUEST.

The review relationship was folded into REQUEST rather than given its own table, because each request has at most one review (an optional 1:1). The OFFICER table references MEMBERSHIP with a composite foreign key (student_id, club_id), so an officer assignment can only exist for an existing membership.

### 4.2 Relational Schema and Data Dictionary

The schema has 11 tables. PK = primary key, FK = foreign key, UK = unique key, NN = not null.

**STUDENT**: a person who can join clubs and register for events.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| student_id | INT | PK | NO | identity; unique student identifier |
| student_name | VARCHAR(50) | | NO | full name |
| email | VARCHAR(150) | UK | NO | university e-mail address, unique |

**CLUB**: a student club that organizes events.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| club_id | INT | PK | NO | identity |
| club_name | VARCHAR(50) | UK | NO | official club name, unique |

**MEMBERSHIP**: which student belongs to which club, and since when.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| student_id | INT | PK, FK | NO | → STUDENT, ON DELETE CASCADE |
| club_id | INT | PK, FK | NO | → CLUB, ON DELETE CASCADE |
| join_date | DATE | | NO | date the student joined |

**OFFICER**: a role held by a member inside a club.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| officer_id | INT | PK | NO | identity |
| student_id | INT | FK | NO | composite FK (student_id, club_id) → MEMBERSHIP, ON DELETE CASCADE |
| club_id | INT | FK | NO | part of the composite FK |
| officer_role | VARCHAR(50) | | NO | e.g. President, Treasurer |

**EVENT**: an activity created by an officer.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| event_id | INT | PK | NO | identity |
| event_name | VARCHAR(150) | | NO | event title |
| event_date | DATE | | NO | day of the event |
| created_by_officer_id | INT | FK | NO | → OFFICER (deletion restricted) |

**EVENT_CLUB**: which clubs organize which event.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| event_id | INT | PK, FK | NO | → EVENT, ON DELETE CASCADE |
| club_id | INT | PK, FK | NO | → CLUB, ON DELETE CASCADE |

**REGISTRATION**: which student registered for which event, and whether they attended.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| student_id | INT | PK, FK | NO | → STUDENT, ON DELETE CASCADE |
| event_id | INT | PK, FK | NO | → EVENT, ON DELETE CASCADE |
| registration_date | DATE | | NO | date of registration |
| attended | BOOLEAN | | YES | NULL until attendance is recorded |

**ADMINISTRATOR**: a staff member who reviews requests.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| admin_id | INT | PK | NO | identity |
| admin_name | VARCHAR(100) | | NO | full name |

**VENUE**: a room or hall that can be reserved.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| venue_id | INT | PK | NO | identity |
| venue_name | VARCHAR(100) | UK | NO | unique |
| capacity | INT | | NO | CHECK (capacity > 0) |

**EQUIPMENT**: an equipment type the university lends.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| equipment_id | INT | PK | NO | identity |
| equipment_name | VARCHAR(100) | UK | NO | unique |
| total_quantity | INT | | NO | CHECK (total_quantity >= 0); units owned |

**REQUEST**: a venue or equipment request for an event, with its review.

| Column | Type | Key | Null | Constraints / description |
|---|---|---|---|---|
| request_id | INT | PK | NO | identity |
| event_id | INT | FK | NO | → EVENT, ON DELETE CASCADE |
| request_type | VARCHAR(10) | | NO | CHECK IN ('VENUE','EQUIPMENT') |
| request_date | DATE | | NO | date submitted |
| venue_id | INT | FK | YES | → VENUE; venue requests only |
| equipment_id | INT | FK | YES | → EQUIPMENT; equipment requests only |
| start_time | TIMESTAMP | | NO | start of the period |
| end_time | TIMESTAMP | | NO | CHECK (end_time > start_time) |
| quantity | INT | | YES | CHECK (quantity > 0); equipment requests only |
| admin_id | INT | FK | YES | → ADMINISTRATOR, ON DELETE SET NULL; NULL while pending |
| decision | VARCHAR(10) | | YES | CHECK IN ('APPROVED','REJECTED'); NULL while pending |
| decision_date | DATE | | YES | date of the decision |

Table-level CHECK on REQUEST: `venue_id IS NULL OR equipment_id IS NULL` (never both).

### 4.3 Crow's Foot ERD

![Crow's Foot ERD of the club and event system](docs/crows_foot_erd.png)

### 4.4 Integrity Constraints and Deletion Policies

| # | Child column(s) | Parent | ON DELETE | Reason |
|---|---|---|---|---|
| 1 | MEMBERSHIP.student_id | STUDENT | CASCADE | a deleted student leaves all clubs |
| 2 | MEMBERSHIP.club_id | CLUB | CASCADE | a deleted club loses its memberships |
| 3 | OFFICER (student_id, club_id) | MEMBERSHIP | CASCADE | a role cannot outlive the membership it depends on |
| 4 | EVENT.created_by_officer_id | OFFICER | restricted | the creator is required; event history must not be lost silently |
| 5 | EVENT_CLUB.event_id / club_id | EVENT / CLUB | CASCADE | a link row means nothing without both sides |
| 6 | REGISTRATION.student_id / event_id | STUDENT / EVENT | CASCADE | registrations belong to the student and the event |
| 7 | REQUEST.event_id | EVENT | CASCADE | requests exist only for an event |
| 8 | REQUEST.venue_id / equipment_id | VENUE / EQUIPMENT | restricted | a resource with requests cannot be deleted |
| 9 | REQUEST.admin_id | ADMINISTRATOR | SET NULL | the column is optional; the decision stays when the reviewer leaves |

### 4.5 Design Decisions and Justifications

**Officer as its own table.** Officer roles could have been a column of MEMBERSHIP. A separate OFFICER table has two advantages. Members without a role don't carry an empty column. And an event can reference the exact officer assignment that created it (EVENT.created_by_officer_id), which records both who created the event and in which club role. The composite foreign key to MEMBERSHIP guarantees that only members can be officers (BR-05).

**One REQUEST table for venues and equipment.** Venue and equipment requests share most of their columns: the event, the request date, the period and the review. Two tables would have repeated all of them, and listing "all pending requests" would have needed a UNION. Instead, REQUEST has nullable venue_id and equipment_id columns, a request_type, and a CHECK that prevents both from being set.

**Review stored on the request.** A request is reviewed at most once, so admin_id, decision and decision_date are columns of REQUEST rather than a separate REVIEW table. A pending request simply has NULL in all three.

**EVENT_CLUB bridge table.** Some events are co-organized, such as the "Technology and Debate Panel" by the Computer Science and Debate clubs. A single club_id column on EVENT could not represent that, so organizers are a many-to-many relationship.

**Surrogate keys.** Integer identity keys keep foreign keys short and stable when names change. Natural candidate keys (email, club_name, venue_name, equipment_name) are still protected with UNIQUE constraints.

**Rules enforced in the application.** Venue double booking (BR-18) and equipment over-allocation (BR-19) depend on other rows of the same table, so a CHECK constraint cannot express them. The web interface checks them inside the approval transaction, after locking the request row (Section 6.4).

## 5. Normalization

The normalization was carried out in SQL in `Aui_normalization_pg.sql`. It starts from the information a club would keep by hand and ends with the 11 tables above. Each step has its own tables, named with the step as a prefix (`nf1_`, `nf2_`, `nf3_`, `bcnf_`, `nf4_`), so the steps can be compared side by side.

### 5.1 Unnormalized Form

Before the database, a club keeps one sheet per club (with a list of members) and one sheet per event (with lists of organizing clubs, registrations and requests). These lists are repeating groups:

```
CLUB_SHEET  (club_name, {student_id, student_name, email, join_date, officer_role})
EVENT_SHEET (event_id, event_name, event_date, creator_student_id, creator_name,
             creator_club, creator_role, {club_name},
             {student_id, student_name, registration_date, attended},
             {request_id, request_type, ..., venue_name, venue_capacity,
              equipment_name, equipment_stock, admin_name, decision, decision_date})
```

### 5.2 First Normal Form

Each repeating group became its own table, with a key made of the sheet's key plus the key of the repeated item: nf1_club_member (club_name, student_id), nf1_event_club (event_id, club_name), nf1_event_registration (event_id, student_id) and nf1_event_request (request_id).

These tables still have **partial dependencies**: student_id → student_name, email, and event_id → event_name, event_date. As a result, Amber Alaoui's name and e-mail are stored twice.

### 5.3 Second Normal Form

Attributes that depend on only part of a composite key were moved to tables keyed by that part: STUDENT, CLUB and EVENT were split out, leaving MEMBERSHIP, EVENT_CLUB and REGISTRATION with attributes that depend on the whole key. The request table already had a single-column key, so it was already in 2NF.

**Transitive dependencies** remain, for example:
- request_id → venue_name → venue_capacity
- request_id → equipment_name → equipment_stock
- event_id → (creator_student_id, creator_club) → creator_role

### 5.4 Third Normal Form

Each transitive dependency became its own table, referenced by a foreign key: VENUE, EQUIPMENT, ADMINISTRATOR and OFFICER. Integer keys replaced the names used as keys in 2NF. The result is exactly the 11-table schema of Section 4.

**Checks:**
- Amber is stored once instead of twice.
- A venue that has never been requested can now be stored.
- Joining the 3NF tables gives back exactly the original 1NF rows: `EXCEPT` returns 0 rows in both directions, so the decomposition is lossless.

### 5.5 Boyce-Codd Normal Form

A relation is in BCNF when every determinant is a candidate key. The 11 tables already satisfy this. For example, STUDENT has the determinants student_id and email, and both are candidate keys.

To demonstrate the BCNF step, we added a requirement with the same shape as the textbook's St_Maj_Adv example: each club has one reviewer per request type, and each administrator reviews only one request type. The table (club_id, request_type, admin_id) is in 3NF but not BCNF, because admin_id → request_type and admin_id is not a key. In SQL we showed that this table accepts an administrator with two request types. Decomposing it into ADMIN_SPECIALTY(admin_id, request_type) and CLUB_REVIEWER(club_id, admin_id) removes the anomaly, and the lossless-join check returns 0 rows.

### 5.6 Fourth Normal Form

A table holding two independent multi-valued facts about the same key, (event_id, club_id, tag), is in BCNF but not 4NF. In it, event_id ↠ club_id and event_id ↠ tag. Event 5, with 2 clubs and 3 tags, needs 6 rows, and adding one tag needs one row per club. Splitting it into EVENT_CLUB (which already exists) and EVENT_TAG removes the redundancy. Both checks (the club half equals EVENT_CLUB, and the join is lossless) return 0 rows.

| Step | Removes | Example from our data |
|---|---|---|
| 1NF | repeating groups | the club sheet's member list becomes one row per (club, student) |
| 2NF | partial dependencies | student_id → name, email moved to STUDENT |
| 3NF | transitive dependencies | venue_name → capacity moved to VENUE (likewise EQUIPMENT, ADMINISTRATOR, OFFICER) |
| BCNF | determinants that are not keys | admin_id → request_type split into ADMIN_SPECIALTY + CLUB_REVIEWER |
| 4NF | multivalued dependencies | event ↠ club and event ↠ tag split into EVENT_CLUB + EVENT_TAG |

## 6. Implementation

### 6.1 Database Creation

The database is called `aui_db`. It is created and filled by the following files:

| File | Purpose |
|---|---|
| `Aui_schema_pg.sql` | drops and creates the 11 tables with all keys and constraints, and inserts a small starter data set |
| `Aui_sample_data_pg.sql` | empties the tables and loads the full sample data |
| `Aui_queries_pg.sql` | the 41 project queries |
| `Submission2_Normalization/Aui_normalization_pg.sql` | the normalization study of Section 5 |
| `run_all.sh` | runs everything with one command (Section 7.7) |
| `run_all.ps1`, `run_all.bat` | the same for Windows, double-click `run_all.bat` (Section 7.7) |

```
psql -U postgres -c "CREATE DATABASE aui_db;"
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_schema_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_sample_data_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_queries_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Submission2_Normalization/Aui_normalization_pg.sql
```

All scripts can be re-run: the schema script drops the tables first, and the sample data script empties them before inserting.

### 6.2 Sample Data

The sample data was generated with AI from our schema (the prompt is recorded at the top of `Aui_sample_data_pg.sql`). We then checked it against every constraint and loaded it with psql.

| Table | Rows | Table | Rows |
|---|---|---|---|
| student | 30 | registration | 63 |
| club | 9 | administrator | 4 |
| membership | 35 | venue | 8 |
| officer | 15 | equipment | 8 |
| event | 15 | request | 27 |
| event_club | 18 | **total** | **232** |

The data covers the cases the queries need:
- a club with no members (Chess Club) and a student in no club
- co-organized events
- past events with attendance recorded, and upcoming events where it is still NULL
- approved, rejected and pending requests, including two venue requests for the same event, one approved and one rejected

### 6.3 Sample Queries and Reporting

The 41 queries in `Aui_queries_pg.sql` cover:
- inner, left, right, full outer, self and cross joins
- GROUP BY and HAVING, ORDER BY and LIMIT
- UNION, UNION ALL, INTERSECT and EXCEPT
- subqueries with IN, EXISTS, ALL and ANY
- common table expressions (WITH)
- relational division, written three different ways

A selection follows, with their results on the sample data.

**Members per club (LEFT JOIN, GROUP BY)**: clubs without members must still appear, so the join is a LEFT JOIN:

```
SELECT c.club_name, COUNT(m.student_id) AS number_of_members
FROM club c
LEFT JOIN membership m ON c.club_id = m.club_id
GROUP BY c.club_name;
```

Result: Computer Science, Entrepreneurship and Music have 5 members each; Debate, Drama, Environmental, Photography and Robotics have 4; Chess Club has 0.

**Attendance per event (conditional aggregation)**:

```
SELECT e.event_name, COUNT(*) AS registered,
       SUM(CASE WHEN r.attended THEN 1 ELSE 0 END) AS attended
FROM registration r
JOIN event e ON r.event_id = e.event_id
WHERE r.attended IS NOT NULL
GROUP BY e.event_name;
```

| Event | Registered | Attended |
|---|---|---|
| AUI Hackathon 2026 | 5 | 4 |
| Campus Clean-Up Day | 5 | 4 |
| Campus Photo Walk | 5 | 4 |
| Intro to Python Workshop | 6 | 5 |
| Robotics Workshop | 2 | 2 |
| Spring Concert | 6 | 5 |
| Startup Pitch Day | 6 | 5 |

**Students in both the CS and Debate clubs (INTERSECT)**:

```
SELECT s.student_name FROM student s
JOIN membership m ON s.student_id = m.student_id
JOIN club c ON m.club_id = c.club_id
WHERE c.club_name = 'Computer Science Club'
INTERSECT
SELECT s.student_name FROM student s
JOIN membership m ON s.student_id = m.student_id
JOIN club c ON m.club_id = c.club_id
WHERE c.club_name = 'Debate Club';
```

Result: Amber Alaoui.

**Events with more registrations than the average (HAVING with a subquery)**:

```
SELECT e.event_name, COUNT(r.student_id) AS registrations
FROM event e
LEFT JOIN registration r ON e.event_id = r.event_id
GROUP BY e.event_name
HAVING COUNT(r.student_id) > (SELECT AVG(cnt)
                              FROM (SELECT COUNT(r2.student_id) AS cnt
                                    FROM event e2
                                    LEFT JOIN registration r2 ON e2.event_id = r2.event_id
                                    GROUP BY e2.event_id) AS per_event);
```

Result (the average is 4.2): Intro to Python Workshop, Spring Concert and Startup Pitch Day (6 each), then AUI Hackathon 2026, Campus Clean-Up Day and Campus Photo Walk (5 each).

**Students registered for every Computer Science Club event (division)**:

```
SELECT s.student_name
FROM student s
WHERE NOT EXISTS (
    SELECT ec.event_id
    FROM event_club ec JOIN club c ON ec.club_id = c.club_id
    WHERE c.club_name = 'Computer Science Club'
      AND NOT EXISTS (SELECT 1 FROM registration r
                      WHERE r.student_id = s.student_id
                        AND r.event_id = ec.event_id));
```

Result: Amber Alaoui and Youssef Benani. The same answer is obtained with EXCEPT and with counting (queries 39 and 40).

**Largest club (WITH)**:

```
WITH club_size AS (
    SELECT c.club_name, COUNT(m.student_id) AS members
    FROM club c LEFT JOIN membership m ON c.club_id = m.club_id
    GROUP BY c.club_name)
SELECT club_name, members FROM club_size
WHERE members = (SELECT MAX(members) FROM club_size);
```

Result: Computer Science Club, Entrepreneurship Club and Music Club, with 5 members each.

Other queries include:
- the venue with the largest capacity using ALL (Sports Complex, 800)
- members who are not officers using EXCEPT (20)
- pairs of students in the same club using a self join (60 pairs)
- requests and venues with a full outer join (27 rows, of which 11 equipment requests have no venue)

### 6.4 Enforcing the Rules a Constraint Cannot Express

BR-18 (no overlapping approved venue bookings) and BR-19 (approved equipment must not exceed the stock) compare a request with other rows of the same table, so they cannot be written as CHECK constraints. The web interface enforces them when an administrator approves a request, inside one transaction:

1. **Lock the request** with `SELECT … FROM request WHERE request_id = %s FOR UPDATE`, so two administrators cannot review it at the same time, and check that it is still pending (BR-15).
2. **Venue requests:** look for another approved request for the same venue whose period overlaps (`start_time < new end` and `end_time > new start`). If one exists, roll back and report which event holds the venue.
3. **Equipment requests:** compute the stock minus the quantities of approved requests that overlap the period. If the requested quantity is larger, roll back and report how many units are free.
4. **Otherwise,** set decision, admin_id and decision_date (the current date, so BR-17 holds) and commit.

Approving a second booking of the Main Auditorium during the Inter-University Debate is refused with the message "the venue is already booked for Inter-University Debate at that time (BR-18)". Asking for 15 microphones while 8 of the 20 are already approved for the Spring Concert is refused with "only 12 unit(s) are free" (BR-19).

## 7. Application Interface

As required by the syllabus, the database is integrated with a web interface. The interface is an admin panel: it is used by the people who manage the system (university administrators and club officers), not by students as a public portal. This matches where the work of the system happens: administrators review facility requests, officers manage registrations and attendance, and both need searches over the whole database. A command-line search tool and a setup script complete the application.

### 7.1 Architecture and Database Access

The admin panel (`web_app/app.py`) is a Flask application that talks to PostgreSQL through psycopg 3, the same driver used in class. Each page opens a connection with the logged-in user's credentials, runs parameterized SQL (`cursor.execute(sql, params)` with `%s` placeholders) and renders the rows with an HTML template. There is no separate data layer: the SQL of each page is written directly in its Flask function, so it can be read next to the queries of Section 6.3. It is started with `python web_app/app.py` and opened at http://127.0.0.1:5000.

The pages are HTML templates styled with CSS. A small JavaScript file (`web_app/static/app.js`) runs in the browser and adds:
- sorting of any table by clicking a column header
- a filter box above long tables that hides the rows not matching what is typed
- a check that the end of a date or time range comes after its start, before the search is sent
- a confirmation before a request is approved or rejected

All data access and every business rule stay on the server in Python, so the pages still work if JavaScript is turned off.

| Page | What it shows / does |
|---|---|
| Log in | PostgreSQL user and password; the port is found automatically |
| Dashboard | counts of students, clubs, events, registrations and pending requests; upcoming events; members per club |
| Students | search by name or e-mail; each student's clubs, roles and registrations |
| Clubs | members, officers and events of each club |
| Events | search by name and date range with registrations and attendance; registering a student |
| Requests | requests by status; approving or rejecting with the BR-18 / BR-19 checks |
| Availability | free venues and remaining equipment for a chosen period |

### 7.2 Logging In and Finding the Database

The login page asks for a PostgreSQL user and password. The application tries ports 5432 to 5440 in order and uses the first PostgreSQL server that accepts the login and has the `aui_db` database. This handles computers where PostgreSQL is not on the default port, or where two PostgreSQL versions are installed with different passwords.

The credentials are kept on the server. The browser's session cookie only holds a random token, and logging out deletes the entry. If the login fails, the page says whether the password is wrong, the database is missing, or no PostgreSQL server is running.

![Login page](docs/web_login.png)

### 7.3 Dashboard and Search Views

The dashboard summarizes the database: 30 students, 9 clubs, 15 events, 63 registrations and the number of pending requests. It also lists upcoming events with their number of registrations, and shows members per club as a bar chart.

![Dashboard](docs/web_dashboard.png)

Searches use a PostgreSQL regular expression that matches the start of a word (`~*` with `\m`). So "aya" finds Aya Benjelloun but not Rayan Kettani, and "benj" finds her by last name. The typed text is escaped first, so characters such as `(`, `*` or `%` are searched literally and cannot change the query.

![Student search for "aya"](docs/web_students.png)

Each club page lists members with their roles (officers first) and the events the club organizes.

![Club page: Debate Club](docs/web_club.png)

### 7.4 Registering Students and Reviewing Requests

An event page shows the organizing clubs, the creating officer, the registered students with their attendance, and the event's venue and equipment requests. A student is registered by choosing them in a list that only contains students not yet registered. If the same student is submitted twice, the primary key rejects the second insert and the page explains that the student is already registered (BR-10).

![Event page with registration form](docs/web_event.png)

The requests page lists requests by status. For a pending request, the administrator chooses their name and clicks Approve or Reject. Approval runs the transaction of Section 6.4, so a clashing booking is refused with an explanation and nothing is changed.

![Requests page refusing an overlapping booking (BR-18)](docs/web_requests_br18.png)

### 7.5 Availability View

The availability page takes a start and an end date and time. It shows every venue as free or booked (with the event that holds it), and every equipment type with its stock and the units still available. Only approved requests count, following BR-18 and BR-19.

![Availability on 5 December 2026, 15:00-16:00](docs/web_availability.png)

### 7.6 Security and Error Handling

- **Login required:** every page except the login page redirects to the login when there is no valid session.
- **Anti-forgery token:** every form that changes data (registering, reviewing, logging out) carries a token, and requests without it are rejected.
- **No SQL injection:** all user input is passed as query parameters, so typing `' OR 1=1 --` in a search simply finds nothing.
- **No HTML injection:** templates escape every value, so typed HTML is displayed as text.
- **Clear errors:** wrong dates, reversed periods, unknown students, events or requests, and a database that stops during use all produce a message rather than an error page with a stack trace.

### 7.7 Command-Line Search Tool and Setup Script

`Submission2_Normalization/aui_search.py` is a menu-driven terminal program written in the style of the psycopg examples from class. It offers the same searches as the web interface: students, registrations, club members, club events, events between two dates, registrations of an event, requests by status, free venues and free equipment.

`run_all.sh` (macOS/Linux Terminal or Git Bash) and its Windows version `run_all.ps1` (started by double-clicking `run_all.bat`, using the PowerShell included in every Windows) set up and run the whole project with one command. They ask only for the PostgreSQL user and password, then:
1. finds the project files and `psql`
2. finds the port
3. creates `aui_db`
4. runs the four SQL scripts, saving their output in `logs/`
5. shows the row counts
6. starts the search tool without asking for the login again (the Windows version can start the web admin panel instead)

## 8. Testing

| Test | Result |
|---|---|
| Schema, sample data, queries and normalization scripts run with `ON_ERROR_STOP=1` on a new database | no errors; 232 rows loaded |
| Normalization: lossless-join checks (1NF↔3NF, BCNF, 4NF) | all return 0 rows |
| Business rules BR-06, BR-08, BR-12, BR-15, BR-17, BR-18, BR-19 checked by query on the data | 0 violations each |
| Web interface: automated audit of 66 checks (login and logout, every page, searches with special characters, HTML and SQL injection attempts, registration including duplicates, approve and reject, BR-18 and BR-19 refusals, unknown IDs, database stopped during use) | 66 of 66 passed |
| Web interface: real server process tested over HTTP (redirect to login, login, stylesheet) | correct |
| Command-line tool: 36 automated runs (input cut off at every prompt, repeated bad input, invalid menu choices, every option) plus login, port and lost-connection tests | all passed; no hang |
| `run_all.sh`: from the project folder, from another folder with psql not on the PATH, and with a wrong password | sets up the database and starts the tool; a wrong password stops before any SQL runs |
| `run_all.ps1` / `run_all.bat` in Windows PowerShell 5.1 and PowerShell 7: full setup, started from another folder, unknown user, search tool, web admin panel, port 5000 already in use | all correct; clear `ERROR` and `Fix` lines with exit codes |

Tests that change data (registrations and request reviews) were run on a separate test database with the same schema and sample data, so the project database keeps its original content.

## 9. Team and Task Distribution

| Member | Main contribution |
|---|---|
| Rania Jahel | Requirements, initial ERD, documentation |
| Ibrahim El Moutaouafiq | Project description |
| Saadeddine El Hajjaji | Detailed logical ERD, normalization, web interface and Python tools |
| Hanae Dkhir | Relational schema and data dictionary |

The screenshots of the implementation running on each member's laptop, required by the syllabus, are included in the appendix.

## 10. Conclusion

This report presented the complete design and implementation of the AUI Club, Event & Facility Management System. The work went from the problem analysis and requirements, through the conceptual model in Chen notation and the logical model in Crow's Foot notation, to an implemented PostgreSQL database with a web admin panel on top.

The 11 tables cover students, clubs, memberships, officer roles, events, organizing clubs, registrations and attendance, administrators, venues, equipment and facility requests. The normalization study shows step by step, and checks in SQL, that the design is in BCNF. The 4NF example shows why organizing clubs and other multi-valued facts of an event belong in separate tables.

Integrity is enforced in layers:
- primary keys, foreign keys and CHECK constraints reject invalid data in the database itself
- the web interface enforces the rules that compare rows with each other (no double booking of a venue, no more equipment than the stock) inside a locked transaction
- queries over the data confirm that every business rule holds, except the minimum club size of BR-02, which the sample data and schema do not enforce

The admin panel turns the queries into pages a club officer or administrator can use without SQL: searching students, clubs and events, registering students, reviewing requests and checking availability.

The most valuable part of the project was seeing how each design decision depended on the real-world rules. Examples include keeping officers as their own table, folding the review into the request, and modeling co-organized events. Natural next steps:
- enforce the minimum club size and the event organizer rules with triggers
- let officers submit new requests from the web interface
- add a student-facing portal next to the admin panel, with student accounts, so each student registers for events and only sees their own data

---

## Appendix: Screenshots from each member's laptop

Each team member adds here screenshots of the scripts and the web interface running on their own laptop, as required by the syllabus.
