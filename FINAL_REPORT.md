# AUI Club, Event & Facility Management System: Final Report

**CSC 3326 Database Systems, Fall 2026** · Supervised by Dr. Nasser Assem
**Team:** Rania Jahel, Ibrahim El Moutaouafiq, Saadeddine El Hajjaji, Hanae Dkhir

---

## 1. Project description

The system brings AUI student clubs, their members and officers, the events they organize, student
registrations and attendance, and venue and equipment requests into one PostgreSQL database.
Administrators approve or reject those requests.

| User | What they do |
|---|---|
| Students | Join clubs, register for events; their attendance is recorded |
| Club officers | Create events, request venues and equipment |
| Administrators | Review requests and approve or reject them |

Out of scope: budgets and payments, a full web or mobile application, and university-wide facility management.

## 2. Business rules (summary)

The full list (BR-01 to BR-21) is in the midterm report. The rules the database enforces directly:

| Rule | How it is enforced |
|---|---|
| BR-03 one membership per student and club | composite PK (student_id, club_id) |
| BR-05 an officer must be a member of the club | composite FK officer → membership |
| BR-07 each event has exactly one creating officer | `created_by_officer_id NOT NULL` FK |
| BR-10 one registration per student and event | composite PK (student_id, event_id) |
| BR-12 a request is for a venue OR equipment | `CHECK (venue_id IS NULL OR equipment_id IS NULL)` |
| BR-13 valid period | `CHECK (end_time > start_time)` |
| BR-14 positive quantity | `CHECK (quantity > 0)` |
| BR-16 decision values | `CHECK (decision IN ('APPROVED','REJECTED'))` |
| BR-18 / BR-19 no double booking, enough stock | checked by queries (search tool options 8 and 9) |

## 3. Design

### 3.1 Conceptual design (Chen ERD)
![Chen ERD](docs/chen_erd.png)

### 3.2 Logical design (Crow's Foot ERD)
![Crow's Foot ERD](docs/crows_foot_erd.png)

Mapping rules:
- Each entity becomes a table.
- Each 1:N relationship becomes an FK on the "many" side.
- Each M:N relationship becomes a bridge table: MEMBERSHIP, EVENT_CLUB, REGISTRATION.
- The review (decision, decision_date, admin_id) is stored on REQUEST, because each request has at most one review.

### 3.3 Relational schema (11 tables)

```
STUDENT(student_id PK, student_name, email UK)
CLUB(club_id PK, club_name UK)
MEMBERSHIP(student_id FK, club_id FK, join_date)                    PK(student_id, club_id)
OFFICER(officer_id PK, (student_id, club_id) FK→MEMBERSHIP, officer_role)
EVENT(event_id PK, event_name, event_date, created_by_officer_id FK→OFFICER)
EVENT_CLUB(event_id FK, club_id FK)                                 PK(event_id, club_id)
REGISTRATION(student_id FK, event_id FK, registration_date, attended)  PK(student_id, event_id)
ADMINISTRATOR(admin_id PK, admin_name)
VENUE(venue_id PK, venue_name UK, capacity)
EQUIPMENT(equipment_id PK, equipment_name UK, total_quantity)
REQUEST(request_id PK, event_id FK, request_type, request_date, venue_id FK, equipment_id FK,
        start_time, end_time, quantity, admin_id FK, decision, decision_date)
```

The data dictionary (types, nullability, constraints) is in the midterm report (section 3.2) and in `Aui_schema_pg.sql`.

## 4. Normalization

Details are in [`Submission2_Normalization/Normalization.md`](Submission2_Normalization/Normalization.md),
and every step is run in [`Aui_normalization_pg.sql`](Submission2_Normalization/Aui_normalization_pg.sql).

| Step | Removes | Result for our data |
|---|---|---|
| 1NF | repeating groups | the club and event sheets become 4 tables with one value per cell |
| 2NF | partial dependencies | STUDENT, CLUB and EVENT are split out of the bridge tables |
| 3NF | transitive dependencies | OFFICER, VENUE, EQUIPMENT and ADMINISTRATOR become their own tables, giving the 11 tables above |
| BCNF | determinants that are not keys | the 11 tables already satisfy it; shown on an added reviewer-assignment requirement |
| 4NF | multivalued dependencies | shown on added event tags: EVENT_CLUB + EVENT_TAG |

Each decomposition was checked in SQL with `EXCEPT` in both directions. Every check returned 0 rows,
so every join is lossless.

## 5. Implementation

| File | Purpose |
|---|---|
| `Aui_schema_pg.sql` | creates the 11 tables with all constraints, plus starter data |
| `Aui_sample_data_pg.sql` | full AI-generated sample data (empties the tables first) |
| `Aui_queries_pg.sql` | 41 queries |
| `Submission2_Normalization/Aui_normalization_pg.sql` | the normalization steps and their checks |
| `Submission2_Normalization/aui_search.py` | Python front-end |
| `run_all.sh` | one command (Git Bash / macOS / Linux) that finds the project files, `psql` and the port, creates `aui_db`, runs all the SQL scripts and starts the search tool; asks only for the PostgreSQL user and password |

```
psql -v ON_ERROR_STOP=1 -a -f Aui_schema_pg.sql -U <user>
psql -v ON_ERROR_STOP=1 -a -f Aui_sample_data_pg.sql -U <user>
psql -v ON_ERROR_STOP=1 -a -f Aui_queries_pg.sql -U <user>
psql -v ON_ERROR_STOP=1 -a -f Submission2_Normalization/Aui_normalization_pg.sql -U <user>
python Submission2_Normalization/aui_search.py
```

Or everything at once: `bash run_all.sh`.

### 5.1 Sample data (AI-generated)

The sample data was generated with an AI prompt (recorded at the top of `Aui_sample_data_pg.sql`),
then checked against the constraints and loaded with psql.

| Table | Rows | Table | Rows |
|---|---|---|---|
| student | 30 | registration | 63 |
| club | 9 | administrator | 4 |
| membership | 35 | venue | 8 |
| officer | 15 | equipment | 8 |
| event | 15 | request | 27 |
| event_club | 18 | **total** | **232** |

### 5.2 Queries

The 41 queries cover joins (inner, left, right, full outer, self, cross), GROUP BY / HAVING,
ORDER BY / LIMIT, set operations (UNION, UNION ALL, INTERSECT, EXCEPT), subqueries (IN, EXISTS,
ALL, ANY), WITH, and relational division three ways. Examples on the sample data:

| Operation | Question | Result |
|---|---|---|
| LEFT JOIN | Members per club, empty clubs included | Chess Club: 0 |
| INTERSECT | Students in both CS and Debate | Amber Alaoui |
| EXCEPT | Members who are not officers | 20 |
| NOT EXISTS (division) | Students registered for every CS event | Amber Alaoui, Youssef Benani |
| ALL | Venue with the biggest capacity | Sports Complex (800) |
| WITH / MAX | Clubs with the most members | CS, Entrepreneurship, Music (5 each) |

## 6. Front-end: Python search tool (psycopg)

`aui_search.py` follows the structure used in class: connect with `psycopg.connect(...)`, run
queries through a cursor with `%s` parameters, and loop on user input. Its menu has 9 options:

1. Find a student (name or email)
2. A student's registrations
3. Club members and roles
4. A club's events
5. Events between two dates
6. Who registered for an event
7. Requests by status
8. Free venues at a given time (BR-18)
9. Free equipment at a given time (BR-19)

**Connecting.** No login is stored in the file:

- **Login:** the program asks for the PostgreSQL user name (Enter for `postgres`) and the password. The password is hidden in a normal console. Terminals that can't hide it, such as Git Bash, show a notice and read it normally instead of waiting forever.
- **Port:** found automatically. The program checks ports 5432 to 5440 in order and uses the first PostgreSQL that accepts the login and has the `aui_db` database. This handles machines where PostgreSQL is on another port, or where two PostgreSQL versions are installed.
- **Failed connection:** the program stops with a clear message (reason, fix, details for each port tried) and an exit code: 1 wrong user or password, 2 database missing, 3 no PostgreSQL running, 4 other.

**Input handling.**

- **Dates:** a date that isn't `YYYY-MM-DD` is asked again, and Enter on an empty line goes back to the menu.
- **Time periods:** an end before the start is refused.
- **Searches:** names are matched at the start of a word with a PostgreSQL regular expression (`~*` with `\m`). So `aya` finds Aya Benjelloun but not Rayan, and `benj` finds her by last name. The typed text is escaped with `re.escape`, so characters like `(`, `*` or `%` are matched literally.
- **Lost connection:** if the connection drops during use, the program stops with "Lost connection" instead of failing on every option.

| | |
|---|---|
| ![Club members](docs/search_club_members.png) | ![Free equipment](docs/search_free_equipment.png) |

## 7. Testing

| Test | Result |
|---|---|
| Schema, sample data and queries run with `ON_ERROR_STOP=1` | no errors |
| Normalization script: lossless-join checks (1NF↔3NF, BCNF, 4NF) | all return 0 rows |
| Normalization script: final row counts match the starter data | 8 students, 4 clubs, 11 memberships, 5 events, 6 requests |
| Search tool: all 9 options on the sample data | correct results |
| Search tool: bad input (invalid date, unknown option or status, `%` in a search) | message, then asks again; program keeps running |
| Search tool: word-start matching (`aya`, `benj`, `ray`, `AYA`, `@aui.ma`, and `(`, `[a-z]`, `a+b` typed as text) | `aya` returns only Aya Benjelloun (not Rayan); special characters cause no errors |
| Search tool hang audit: input cut off at every prompt, 10 bad dates in a row, 15 invalid menu choices (36 automated runs, 30 s limit each) | 36 of 36 passed: no hang, no infinite loop |
| Search tool login: wrong password, unknown user, missing database, no server | exit codes 1, 1, 2, 3 with a clear message |
| Search tool port detection: PostgreSQL on 5432; a second PostgreSQL (other password) checked first; PostgreSQL only on a non-standard port | always connects to the server that has `aui_db` |
| Search tool: database server stopped during use | prints "Lost connection" and ends (no repeated errors) |
| Search tool: start-up time | under 1 second |
| `run_all.sh`: from the project folder; from another folder with `psql` not on the PATH; wrong password | finds the files, `psql` and the port (skipped 5432/5433, used 5439), loads 30 students, starts the search tool; wrong password stops with an error before any SQL runs |

## 8. Screenshots

The syllabus asks for screenshots of the code running on each team member's laptop. Each member
adds theirs here: psql running the scripts, and the search tool.

## 9. Poster

`AUI_Club_Event_Poster.pptx` (24 × 36 in) summarizes the project for the presentation.

![Poster preview](docs/poster_preview.png)

## 10. Use of AI

As the syllabus requires, AI tools were used and checked by the team:

- **Sample data:** generated with an AI prompt, then checked against the constraints.
- **Code and documents:** an AI assistant (Claude) helped write the normalization script, the Python search tool, this report and the poster. The team reviewed and ran all of it.

## 11. Conclusion

Clubs, events, registrations and facility requests are stored in one normalized (BCNF),
constraint-checked database. The Python tool lets students, officers and administrators find what
they need without writing SQL.

---

## Appendix: course-scope review

The submission was checked against the course material: syllabus, textbook Ch. 11–16, class SQL
files and the class psycopg examples. Anything that wasn't covered was rewritten with methods we studied.

| Before | After |
|---|---|
| Separate PostgreSQL schemas for each step | Prefixed tables (`nf1_…`, `nf3_…`) |
| Parsing list cells with `string_to_table`, `split_part`, `LATERAL`, `btrim`, `NULLIF`, `::` casts | UNF shown on paper (like the textbook); 1NF data entered with `INSERT … VALUES` |
| `CREATE VIEW`, `DO` blocks, a PL/pgSQL trigger function | Plain queries; the BCNF trade-off is explained in a comment |
| `string_agg`, `FILTER`, `ILIKE` in the Python queries | Plain joins, `SUM(CASE …)`, `LOWER(...) LIKE` |
| Python: `argparse`, `re`, read-only sessions, generic table printer using cursor metadata | Class style: constants for the login, `input()` loop, `%s` parameters, `try/except psycopg` |

**Kept:** transactions (`BEGIN … ROLLBACK`, from the transaction-management topic) and identity
columns with `setval`, both already in the submitted schema. 4NF is also kept, but the textbook
stops at BCNF, so it is marked as an extra.
