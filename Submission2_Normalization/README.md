# Submission 2: Normalization + Python search tool

CSC 3326 database project (PostgreSQL), second submission.

Files:
- `Normalization.md`: the UNF → 1NF → 2NF → 3NF → BCNF → 4NF write-up
- `Aui_normalization_pg.sql`: runs every normalization step in SQL with its checks. Each step's tables are prefixed `nf1_`, `nf2_`, `nf3_`, `bcnf_`, `nf4_`
- `aui_search.py`: Python program (psycopg 3) that asks the user what to look for and queries the project tables
- `requirements.txt`: Python dependency

## 1. Normalization script

```
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Submission2_Normalization/Aui_normalization_pg.sql
```

(Run from the project folder. See the main [README](../README.md) for the full step-by-step setup.)

It only creates and drops its own prefixed tables. The project tables (`student`, `club`, …) are not touched.

## 2. Search tool

First create the project tables (from the project folder):

```
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -f Aui_schema_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -f Aui_sample_data_pg.sql
```

When it starts, the program asks for your PostgreSQL user name (press Enter for `postgres`) and
password (hidden while you type; visible in Git Bash, which cannot hide it), then **finds the port
automatically** (5432-5440). The settings at the top of `aui_search.py`:

```python
PORTS_TO_TRY = list(range(5432, 5441))   # the port is found automatically (5432-5440)
DEFAULT_USER = "postgres"     # used when you just press Enter at the user prompt
DB_NAME     = "aui_db"        # database that has the project tables
DB_HOST     = "localhost"
```

If the login fails, it stops with an error code: 1 wrong user/password, 2 database missing,
3 no PostgreSQL on ports 5432-5440, 4 other.

```
pip install -r Submission2_Normalization/requirements.txt
python Submission2_Normalization/aui_search.py
```

Menu:

```
  1) Find a student (by name or email)
  2) A student's event registrations
  3) Members and officers of a club
  4) Events organized by a club
  5) Events between two dates
  6) Who registered for an event?
  7) Venue / equipment requests by status
  8) Which venues are free at a given time?
  9) How much equipment is free at a given time?
  q) Quit
```

All user input is passed with `%s` parameters, never pasted into the SQL. Options 8 and 9 apply BR-18
and BR-19: only **approved** requests that overlap the chosen time block a venue or use up equipment.
