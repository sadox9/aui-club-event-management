# Normalization: UNF → 1NF → 2NF → 3NF → BCNF → 4NF

This file shows how the 11-table design in `Aui_schema_pg.sql` comes out of the information a club
keeps by hand, and then checks the two higher normal forms. Every step runs in
`Aui_normalization_pg.sql`. Each step's tables are named with the step as a prefix (`nf1_…`,
`nf2_…`, `nf3_…`, `bcnf_…`, `nf4_…`), so the steps can be compared in psql.

The data is the starter data of `Aui_schema_pg.sql`: 8 students, 4 clubs, 5 events and 6 requests.
The method follows the textbook (Watt & Eng, *Database Design*, Ch. 11–12).

---

## Unnormalized form (UNF)

Before the database, a club keeps one sheet per club and one per event. `{ }` marks a repeating group:

```
CLUB_SHEET (club_name, {student_id, student_name, email, join_date, officer_role})

EVENT_SHEET (event_id, event_name, event_date, creator_student_id, creator_name,
             creator_club, creator_role,
             {club_name},
             {student_id, student_name, registration_date, attended},
             {request_id, request_type, request_date, venue_name, venue_capacity,
              equipment_name, equipment_stock, quantity, start_time, end_time,
              admin_name, decision, decision_date})
```

---

## Step 1: 1NF (remove repeating groups)

> Only single values are permitted at the intersection of each row and column.

Each repeating group becomes its own table. The PK is the sheet's PK plus the key of the repeated item.

| 1NF table | Primary key | Other columns |
|---|---|---|
| nf1_club_member | (club_name, student_id) | student_name, email, join_date, officer_role |
| nf1_event_club | (event_id, club_name) | event_name, event_date, creator_student_id, creator_name, creator_club, creator_role |
| nf1_event_registration | (event_id, student_id) | event_name, student_name, registration_date, attended |
| nf1_event_request | request_id | event_id, event_name, request_type, …, admin_name, decision, decision_date |

**1NF anomalies (partial dependencies):** `student_id → student_name, email`,
`event_id → event_name, event_date, creator_…`. Amber's email is stored twice, so changing it in only one row makes the data inconsistent.

---

## Step 2: 2NF (remove partial dependencies)

> Every non-key attribute must depend on the whole PK. A table with a single-column PK is automatically in 2NF.

| 2NF table | Primary key | Why |
|---|---|---|
| nf2_student | student_id | `student_id → student_name, email` taken out |
| nf2_club | club_name | the club part of the keys |
| nf2_membership | (student_id, club_name) | join_date and officer_role depend on the whole pair |
| nf2_event | event_id | `event_id → event_name, event_date, creator_…` taken out |
| nf2_event_club | (event_id, club_name) | no non-key column |
| nf2_registration | (student_id, event_id) | registration_date and attended depend on the whole pair |
| nf2_request | request_id | single-column PK, so already in 2NF |

**2NF anomalies (transitive dependencies):**

- `event_id → creator_student_id → creator_name`
- `event_id → (creator_student_id, creator_club) → creator_role`
- `request_id → venue_name → venue_capacity`
- `request_id → equipment_name → equipment_stock`
- `request_id → event_id → event_name`
- `admin_name`: an administrator exists without any request

Example: a venue nobody requested yet cannot be stored.

---

## Step 3: 3NF (remove transitive dependencies)

> A non-key attribute may not depend on another non-key attribute.

| Transitive dependency | 3NF fix |
|---|---|
| `creator_student_id → creator_name` | drop creator_name (it is in STUDENT) |
| `(student, club) → creator_role` | new table **OFFICER**; EVENT keeps `created_by_officer_id`, and officer_role leaves MEMBERSHIP |
| `venue_name → capacity` | new table **VENUE**; REQUEST keeps `venue_id` |
| `equipment_name → stock` | new table **EQUIPMENT**; REQUEST keeps `equipment_id` |
| `admin_name` | new table **ADMINISTRATOR**; REQUEST keeps `admin_id` |
| `event_id → event_name` (in REQUEST) | drop event_name from REQUEST |

The result is exactly the 11 tables of `Aui_schema_pg.sql`:

```
STUDENT(student_id, student_name, email)            CLUB(club_id, club_name)
MEMBERSHIP(student_id, club_id, join_date)          OFFICER(officer_id, student_id, club_id, officer_role)
EVENT(event_id, event_name, event_date, created_by_officer_id)
EVENT_CLUB(event_id, club_id)                       REGISTRATION(student_id, event_id, registration_date, attended)
ADMINISTRATOR(admin_id, admin_name)                 VENUE(venue_id, venue_name, capacity)
EQUIPMENT(equipment_id, equipment_name, total_quantity)
REQUEST(request_id, event_id, request_type, request_date, venue_id, equipment_id,
        start_time, end_time, quantity, admin_id, decision, decision_date)
```

**Checks in SQL:**
- Amber is stored 2 times in 1NF and once in 3NF.
- Joining the 3NF tables gives back the exact 1NF request rows: `EXCEPT` in both directions returns 0 rows, so the join is lossless.
- A venue with no request can now be inserted.

---

## Step 4: BCNF

> A relation is in BCNF if, and only if, every determinant is a candidate key.

**The 11 tables are already in BCNF:**

| Table | Determinants | Candidate keys |
|---|---|---|
| STUDENT | student_id, email | student_id, email |
| CLUB | club_id, club_name | club_id, club_name |
| OFFICER | officer_id, (student_id, club_id) | officer_id, (student_id, club_id) |
| VENUE / EQUIPMENT | id, name | id, name |
| MEMBERSHIP, REGISTRATION, EVENT_CLUB | the composite PK | the composite PK |
| EVENT, ADMINISTRATOR, REQUEST | the PK | the PK |

To show the BCNF step, the script adds a requirement with the same shape as the textbook's
`St_Maj_Adv(Student_id, Major, Advisor)` example:

- Each club has one assigned reviewer for VENUE requests and one for EQUIPMENT requests.
- Each administrator reviews only one request type.

`bcnf_review_assignment(club_id, request_type, admin_id)`
- FD1: `club_id, request_type → admin_id`
- FD2: `admin_id → request_type`
- Candidate keys: (club_id, request_type) and (club_id, admin_id)
- It is in 3NF because request_type is part of a key. It is **not** in BCNF, because admin_id is a determinant but not a candidate key.

| Anomaly | In the script |
|---|---|
| Update | The table accepts Karim as both a VENUE and an EQUIPMENT reviewer (shown, then `ROLLBACK`) |
| Insert | A new admin's request type cannot be stored until a club is assigned to them |
| Delete | Un-assigning Driss from both clubs loses the fact that he reviews venues |

**Decomposition** (like the textbook's St_Adv + Adv_Maj):
`bcnf_admin_specialty(admin_id, request_type)` + `bcnf_club_reviewer(club_id, admin_id)`.
The lossless-join check returns 0 rows, and a new admin's request type can now be stored on its own.
The trade-off is that FD1 is no longer inside a single table, so the application has to check it.

---

## Step 5: 4NF

> BCNF, and no table holds two independent multivalued facts.

*Note: the textbook only covers up to BCNF. We added 4NF as an extra.*

New requirement: events get topic tags. The first design is
`nf4_event_club_tag(event_id, club_id, tag)`, with all three columns as the key. It has no FDs, so it is in BCNF.
But the clubs and the tags of an event are independent: `event_id ↠ club_id` and `event_id ↠ tag`.
Event 5 has 2 clubs × 3 tags, so it needs 6 rows, and adding one tag needs one row per club.
The script shows this with `ROLLBACK`.

**Decomposition:** `nf3_event_club(event_id, club_id)`, which already exists, + `nf4_event_tag(event_id, tag)`.
Both checks return 0 rows: the club half equals `nf3_event_club`, and the join is lossless.
Adding a tag is now one row.

**Final design:** the 11 `nf3_` tables + `bcnf_admin_specialty`, `bcnf_club_reviewer` and `nf4_event_tag`.
All are in 4NF.
