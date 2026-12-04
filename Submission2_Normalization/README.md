# Submission 2: Normalization + Python search tool

CSC 3326 database project (PostgreSQL), second submission.

Files:
- `Normalization.md`: the UNF → 1NF → 2NF → 3NF write-up (functional dependencies, anomalies, final schema)
- `Aui_normalization_pg.sql`: does the normalization in SQL, one schema per step (`unf`, `nf1`, `nf2`, `nf3`), then runs the checks (including a lossless-join test)
- `aui_search.py`: interactive Python program (psycopg 3) that asks the user what to look for and queries the database
- `requirements.txt`: Python dependency

## 1. Run the normalization script

Run it from this folder. It only creates the `unf`, `nf1`, `nf2` and `nf3` schemas and does not touch `public`:

```
psql -v ON_ERROR_STOP=1 -a -f Aui_normalization_pg.sql -U <user>
```

## 2. Run the search tool

```
pip install -r requirements.txt

# search the main project tables (public schema, from ../Aui_schema_pg.sql + ../Aui_sample_data_pg.sql)
python aui_search.py -U <user>

# or search the tables built by the normalization script
python aui_search.py -U <user> --schema nf3
```

**Set your login:** open `aui_search.py` and replace the placeholders near the top:

```python
DB_USER     = "your_postgres_username"
DB_PASSWORD = "your_postgres_password"
DB_NAME     = "postgres"      # database that holds the project tables
DB_HOST     = "localhost"
DB_PORT     = "5432"
```

If you leave the placeholders as they are, the program asks for the user and password when it starts.
Command-line options (`-H host`, `-p port`, `-U user`, `-d database`, `-s schema`) and the
`PGHOST` / `PGPORT` / `PGUSER` / `PGDATABASE` / `PGPASSWORD` environment variables take
priority over the values in the file.

Menu:

```
What do you want to look for?
  1) Find a student (by name or email)
  2) Show a student's clubs and registrations
  3) Show a club's members, officers and events
  4) Find events (by name, date range, upcoming)
  5) Who registered for an event?
  6) Venue / equipment requests by status
  7) Which venues are free at a given time?
  8) How much equipment is free at a given time?
  9) How many requests did each admin review?
  0) Quit
```

Notes:
- All user input is passed as query parameters (`%s`), never pasted into the SQL, so SQL injection is not possible.
- The connection is opened read-only, so the tool cannot change any data.
- Options 7 and 8 apply business rules BR-18 and BR-19: only **approved** requests that overlap the chosen time block a venue or use up equipment stock.
