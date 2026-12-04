# Normalization: UNF → 1NF → 2NF → 3NF

This section shows how the 11-table design in `Aui_schema_pg.sql` comes out of the raw
information a club would keep by hand. Each step is run for real in
`Aui_normalization_pg.sql`, and each step has its own schema (`unf`, `nf1`, `nf2`, `nf3`) so
the steps can be compared side by side in psql.

The data is the starter dataset from `Aui_schema_pg.sql`: 8 students, 4 clubs, 5 events and 6 requests.

---

## Step 0: Unnormalized form (UNF)

Clubs track things in two spreadsheets:

**CLUB_ROSTER** (club_name, *members*)

| club_name | members |
|---|---|
| Computer Science Club | `1\|Amber Alaoui\|amber.alaoui@aui.ma\|2025-09-15\|President; 2\|Youssef Benani\|…\|Treasurer; 3\|Salma El Idrissi\|…\|` |
| Debate Club | `1\|Amber Alaoui\|amber.alaoui@aui.ma\|2025-10-01\|; 4\|Omar Tazi\|…\|President; …` |
| … | … |

**EVENT_SHEET** (event_id, event_name, event_date, creator_student_id, creator_name,
creator_club, creator_role, *organizing_clubs*, *registrations*, *requests*)

| event_id | event_name | … | organizing_clubs | registrations | requests |
|---|---|---|---|---|---|
| 5 | Technology and Debate Panel | … | `Computer Science Club, Debate Club` | `1\|Amber Alaoui\|2026-11-01\|; 4\|Omar Tazi\|…` | – |
| 1 | AUI Hackathon 2026 | … | `Computer Science Club` | `1\|Amber…\|yes; 2\|Youssef…\|yes; 3\|Salma…\|no` | `1\|VENUE\|…\|Computer Lab 1\|40\|…; 2\|EQUIPMENT\|…\|Laptop\|15\|10\|…` |

Problems with UNF:

| Problem | Example |
|---|---|
| Non-atomic cells / repeating groups | `members`, `organizing_clubs`, `registrations`, `requests` hold lists |
| Update anomaly | Amber's name and email are typed in several cells, so changing her email means editing all of them |
| Insertion anomaly | A venue (e.g. *Conference Room A*) cannot be recorded until some event requests it |
| Deletion anomaly | Deleting request 6 also deletes the only record that the university owns 10 projectors |

---

## Step 1: First normal form (1NF)

**Rule:** every cell is atomic, there are no repeating groups, and every table has a primary key.

Each repeating group is split into one row per item (`string_to_table` + `split_part` in SQL).
The parent's columns are copied onto every row.

| 1NF table | Primary key | Other columns |
|---|---|---|
| CLUB_MEMBER | (club_name, student_id) | student_name, email, join_date, officer_role |
| EVENT_CLUB | (event_id, club_name) | event_name, event_date, creator_student_id, creator_name, creator_club, creator_role |
| EVENT_REGISTRATION | (event_id, student_id) | event_name, student_name, registration_date, attended |
| EVENT_REQUEST | request_id | event_id, event_name, request_type, request_date, venue_name, venue_capacity, equipment_name, equipment_stock, quantity, start_time, end_time, admin_name, decision, decision_date |

**What's still wrong: partial dependencies** (a non-key column depends on only part of a composite key):

- CLUB_MEMBER: `student_id → student_name, email`
- EVENT_CLUB: `event_id → event_name, event_date, creator_*`
- EVENT_REGISTRATION: `event_id → event_name`, `student_id → student_name`

---

## Step 2: Second normal form (2NF)

**Rule:** 1NF, and every non-key column depends on the *whole* primary key.

Columns that depend on part of a key move to a table keyed by that part:

| 2NF table | Primary key | Comes from |
|---|---|---|
| STUDENT | student_id | `student_id → student_name, email` taken out of CLUB_MEMBER / EVENT_REGISTRATION |
| CLUB | club_name | the club part of CLUB_MEMBER / EVENT_CLUB |
| MEMBERSHIP | (student_id, club_name) | join_date, officer_role (depend on the whole pair) |
| EVENT | event_id | `event_id → event_name, event_date, creator_*` taken out of EVENT_CLUB / EVENT_REGISTRATION |
| EVENT_CLUB | (event_id, club_name) | no non-key columns left |
| REGISTRATION | (student_id, event_id) | registration_date, attended (depend on the whole pair) |
| REQUEST | request_id | single-column key, so it was already 2NF and is copied unchanged |

**What's still wrong: transitive dependencies** (key → non-key → non-key):

- EVENT: `event_id → creator_student_id → creator_name`
- EVENT: `event_id → (creator_student_id, creator_club) → creator_role`
- REQUEST: `request_id → event_id → event_name`
- REQUEST: `request_id → venue_name → venue_capacity`
- REQUEST: `request_id → equipment_name → equipment_stock`
- REQUEST: `request_id → admin_name` (an administrator exists on their own, even before reviewing anything)

---

## Step 3: Third normal form (3NF), the final design

**Rule:** 2NF, and no non-key column depends on another non-key column.

Each transitive dependency becomes its own table, referenced by a foreign key. Surrogate
integer keys replace the names that served as keys in 2NF.

| Transitive dependency | Fix in 3NF |
|---|---|
| `creator_student_id → creator_name` | drop `creator_name`, since it is already in STUDENT |
| `(student, club) → creator_role` | new table **OFFICER**(officer_id, student_id, club_id, officer_role); EVENT keeps only `created_by_officer_id`. `officer_role` also leaves MEMBERSHIP so the role is stored once |
| `event_id → event_name` (in REQUEST) | drop `event_name` from REQUEST |
| `venue_name → capacity` | new table **VENUE**(venue_id, venue_name, capacity); REQUEST keeps `venue_id` |
| `equipment_name → stock` | new table **EQUIPMENT**(equipment_id, equipment_name, total_quantity); REQUEST keeps `equipment_id` |
| `admin_name` | new table **ADMINISTRATOR**(admin_id, admin_name); REQUEST keeps `admin_id` |
| `club_name` used as key | **CLUB** gets `club_id`; club_name stays UNIQUE |

Final 3NF schema (the same as `Aui_schema_pg.sql`):

```
STUDENT(student_id PK, student_name, email UK)
CLUB(club_id PK, club_name UK)
MEMBERSHIP(student_id FK, club_id FK, join_date)                 PK(student_id, club_id)
OFFICER(officer_id PK, (student_id, club_id) FK→MEMBERSHIP, officer_role)
EVENT(event_id PK, event_name, event_date, created_by_officer_id FK→OFFICER)
EVENT_CLUB(event_id FK, club_id FK)                              PK(event_id, club_id)
REGISTRATION(student_id FK, event_id FK, registration_date, attended)  PK(student_id, event_id)
ADMINISTRATOR(admin_id PK, admin_name)
VENUE(venue_id PK, venue_name UK, capacity)
EQUIPMENT(equipment_id PK, equipment_name UK, total_quantity)
REQUEST(request_id PK, event_id FK, request_type, request_date, venue_id FK, equipment_id FK,
        start_time, end_time, quantity, admin_id FK, decision, decision_date)
```

Every determinant in every table is a candidate key, so the design is also in **BCNF**.

---

## Checks done in the SQL script

| Check | Result |
|---|---|
| C1. How many times Amber's name/email is stored | 2 in 1NF, 1 in 3NF |
| C2. Creator role in 2NF matches the OFFICER row in 3NF | 0 mismatches |
| C3. **Lossless join**: rebuild the 1NF request rows by joining the 3NF tables, then `EXCEPT` both ways | 0 rows, so no information was lost |
| C4. Insertion anomaly fixed | `INSERT INTO nf3.venue … 'Conference Room A'` works with no request |
| C5. Row counts of the 3NF tables | 8 students, 4 clubs, 11 memberships, 5 officers, 5 events, 6 event_club, 11 registrations, 2 admins, 4 venues, 3 equipment, 6 requests |
