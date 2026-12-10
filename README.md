# AUI Club, Event & Facility Management System

CSC 3326 Database Systems project, Fall 2026, Al Akhawayn University (supervised by Dr. Nasser Assem).

A PostgreSQL database for AUI student clubs, their members and officers, the events they organize,
student registrations and attendance, and venue and equipment requests reviewed by administrators,
with a normalization study (1NF → 4NF), a Python front end built with psycopg and a web admin panel (Flask).

**Team:** Rania Jahel, Ibrahim El Moutaouafiq, Saadeddine El Hajjaji, Hanae Dkhir

---

## The final submission: the `Final` folder

| File | What it is |
|---|---|
| `Aui_schema_pg.sql` | creates the 11 tables with their keys and constraints |
| `Aui_sample_data_pg.sql` | loads the sample data (232 rows) |
| `Aui_queries_pg.sql` | the 41 queries, each with a short explanation |
| `Aui_normalization_pg.sql` | the normalization study, 1NF → 4NF, with lossless-join checks |
| `aui_search.py` | the Python front end: 9 searches over the database |
| `web_app/` | the web admin panel (Flask + psycopg): searches, registrations and request review |
| `requirements.txt` | the Python packages (psycopg, Flask) |
| `FINAL_REPORT.docx` | the final report |

The diagrams (Chen and Crow's Foot ERDs) and the screenshots are in `Final/docs/`.

## How to run it

You need PostgreSQL (16 or newer) and Python 3. In a terminal opened in the `Final` folder:

```
psql -U postgres -c "CREATE DATABASE aui_db;"
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -f Aui_schema_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -f Aui_sample_data_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -f Aui_queries_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -f Aui_normalization_pg.sql

python -m pip install -r requirements.txt
python aui_search.py          # the Python front end
python web_app/app.py         # the web admin panel, then open http://127.0.0.1:5000
```

On Windows, if `psql` is not found, use its full path, for example
`"C:\Program Files\PostgreSQL\18\bin\psql.exe"`.

`aui_search.py` asks for the PostgreSQL user (Enter = `postgres`) and password, finds the PostgreSQL
port by itself (5432 to 5440), and shows a menu of 9 searches. If it cannot connect, it explains why
and stops with an exit code: 1 = wrong user or password, 2 = the database `aui_db` does not exist,
3 = no PostgreSQL server is running, 4 = anything else.

The web admin panel asks for the same login in the browser. Administrators approve or reject venue and
equipment requests there: a double booking (BR-18) or more equipment than the stock (BR-19) is refused.

## Other folders

`archive/` keeps the earlier work: the midterm project description (`archive/midterm/`), the second
submission on normalization (`archive/submission2_normalization/`), the first presentation video
(`archive/presentation/`) and the source text of the final report (`archive/FINAL_REPORT.md`).
