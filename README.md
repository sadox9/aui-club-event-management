# AUI Club, Event & Facility Management System

CSC 3326 Database Systems project, Fall 2026, Al Akhawayn University (supervised by Dr. Nasser Assem).

A PostgreSQL database for AUI student clubs, their members and officers, the events they organize,
student registrations and attendance, and venue and equipment requests reviewed by administrators.
It also includes a step-by-step normalization (1NF → 4NF) and a Python search tool built with psycopg.

**Team:** Rania Jahel, Ibrahim El Moutaouafiq, Saadeddine El Hajjaji, Hanae Dkhir

**Presentation video:** [`AUI_Project_Video.mp4`](AUI_Project_Video.mp4) (about 4 minutes)

---

## Quick start: one command does everything

One script sets up and runs the whole project, and asks **only for your PostgreSQL user name and password**:

- **Windows:** double-click **`run_all.bat`** (it starts `run_all.ps1`; works with the PowerShell built into
  every Windows 10/11, no Git Bash needed). From a terminal: `powershell -ExecutionPolicy Bypass -File .
un_all.ps1`
- **macOS / Linux** (or Git Bash on Windows): `bash run_all.sh`

What it does, in order:
1. finds the project files (next to the script, or anywhere in your home folder)
2. finds `psql`, even if it is not on your PATH (e.g. `C:\Program Files\PostgreSQL\18\bin`)
3. asks for the PostgreSQL user (Enter for `postgres`) and password, **once**
4. finds the PostgreSQL port by itself (5432-5440)
5. creates the database `aui_db` if it does not exist
6. runs `Aui_schema_pg.sql`, `Aui_sample_data_pg.sql`, `Aui_queries_pg.sql` and the normalization script, saving their full output in a `logs/` folder
7. shows how many students, clubs, events, registrations and requests were loaded
8. installs `psycopg` if needed and starts the Python search tool **without asking for the login again**
   (the Windows version asks whether to start the search tool or the web admin panel)

If something goes wrong, it stops with `ERROR: …` and a `Fix:` line (e.g. wrong password, PostgreSQL not running).
The sections below explain how to do each step by hand.

---

## Web interface (admin panel)

The project's front end is an **admin panel** (`web_app/`, Flask + psycopg) for the people who run the
system: university administrators and club officers. It is not a public student portal; students do not
log in to it. After the database is loaded
(Quick start above, or steps 5 and 6 below):

```bash
pip install -r web_app/requirements.txt
python web_app/app.py
```

Then open **http://127.0.0.1:5000** in your browser and log in with your PostgreSQL user and password
(the port is found automatically). Pages:

| Page | What you can do |
|---|---|
| Dashboard | totals, upcoming events, members per club |
| Students | search by name or e-mail (start of a word: `aya` finds Aya, not Rayan); see a student's clubs and registrations |
| Clubs | members, officers and events of each club |
| Events | search by name and dates; register a student for an event |
| Requests | approve or reject pending venue/equipment requests (double bookings and too much equipment are refused, BR-18/BR-19) |
| Availability | free venues and remaining equipment for a chosen time |

Built with Python (Flask + psycopg) on the server, and HTML, CSS and JavaScript in the browser. `web_app/static/app.js`
adds table sorting (click a column header), a filter box on long tables, date-range checks and a confirmation
before approving or rejecting a request.

Press `Ctrl+C` in the terminal to stop the server.

---

## Contents

1. [What is in this repository](#1-what-is-in-this-repository)
2. [What you need to install](#2-what-you-need-to-install)
3. [Get the project](#3-get-the-project)
4. [Open a terminal in the project folder](#4-open-a-terminal-in-the-project-folder)
5. [Create the database](#5-create-the-database)
6. [Create the tables and load the data](#6-create-the-tables-and-load-the-data)
7. [Run the queries](#7-run-the-queries)
8. [Run the normalization script](#8-run-the-normalization-script)
9. [Run the Python search tool](#9-run-the-python-search-tool)
10. [Look at the data yourself in psql](#10-look-at-the-data-yourself-in-psql)
11. [Start over / reset](#11-start-over--reset)
12. [Troubleshooting](#12-troubleshooting)
13. [Quick reference (all commands)](#13-quick-reference-all-commands)

---

## 1. What is in this repository

| File / folder | What it is |
|---|---|
| `Aui_schema_pg.sql` | Creates the 11 tables (with all keys and constraints) and inserts a small starter data set |
| `Aui_sample_data_pg.sql` | Empties the tables and loads the full AI-generated sample data (30 students, 9 clubs, 15 events, 27 requests, 232 rows in total) |
| `Aui_queries_pg.sql` | The project's 41 SQL queries (joins, GROUP BY, set operations, subqueries, division, …) |
| `Submission2_Normalization/Aui_normalization_pg.sql` | Normalization done in SQL: 1NF → 2NF → 3NF → BCNF → 4NF, with checks |
| `Submission2_Normalization/Normalization.md` | Explanation of each normalization step |
| `Submission2_Normalization/aui_search.py` | Python program that asks what you want to look for and searches the database |
| `Submission2_Normalization/requirements.txt` | The Python package the search tool needs (`psycopg`) |
| `FINAL_REPORT.docx` | Final report (Word). `FINAL_REPORT.md` has the same content |
| `AUI_Project_Video.mp4` | Project presentation video (about 4 minutes), following the final report |
| `AUI_Club_Event_Poster.pptx` | Project poster (24 × 36 in). Preview: `docs/poster_preview.png` |
| `AUI_Club_Event_Facility_Management_Project_Description-1.pdf` | Midterm report (description, business rules, ERDs, data dictionary) |
| `web_app/` | Admin panel (Flask): log in, search, register students, review requests, check availability |
| `run_all.sh` | One command that sets up and runs everything; asks only for the PostgreSQL user and password |
| `run_all.ps1` / `run_all.bat` | Windows version of `run_all.sh` (double-click `run_all.bat`); can also start the admin panel |
| `docs/` | ERD images, screenshots and the logo used by the report and poster |

The 11 project tables are: `student`, `club`, `membership`, `officer`, `event`, `event_club`,
`registration`, `administrator`, `venue`, `equipment`, `request`.

---

## 2. What you need to install

| Software | Version we used | Needed for |
|---|---|---|
| PostgreSQL (includes `psql`) | 18 (16 or newer should work) | the database |
| Python | 3.12 (3.10 or newer should work) | the search tool only |
| Git | any | only if you clone the repository (you can also download a ZIP) |

### PostgreSQL

**Windows**
1. Download the installer from <https://www.postgresql.org/download/windows/> and run it.
2. Keep the default components (PostgreSQL Server, pgAdmin, Command Line Tools).
3. Choose a **password for the `postgres` user** and write it down. You will need it every time.
4. Keep the default port **5432**.
5. Add `psql` to your PATH so you can type `psql` in any terminal:
   - Start menu → "Edit the system environment variables" → *Environment Variables…*
   - Under *User variables*, select `Path` → *Edit* → *New* → `C:\Program Files\PostgreSQL\18\bin`
   - Click OK everywhere, then **close and reopen** your terminal.
   - (If you skip this, use the full path instead of `psql`:
     `"C:\Program Files\PostgreSQL\18\bin\psql.exe"`.)

**macOS**: install [Postgres.app](https://postgresapp.com/) or use Homebrew:
```bash
brew install postgresql@18
brew services start postgresql@18
```

**Linux (Ubuntu/Debian)**
```bash
sudo apt update
sudo apt install postgresql postgresql-client
sudo -u postgres psql -c "ALTER USER postgres PASSWORD 'choose_a_password';"
```

Check that it works (it should print a version number):
```bash
psql --version
```

### Python (only for the search tool)

Download it from <https://www.python.org/downloads/>. On Windows, tick **"Add python.exe to PATH"**
in the installer. Check:
```bash
python --version
```
(On macOS/Linux the command may be `python3`. Use `python3` and `pip3` everywhere below if so.)

---

## 3. Get the project

**Option A: clone with Git**
```bash
git clone https://github.com/sadox9/aui-club-event-management.git
cd aui-club-event-management
```

**Option B: download a ZIP**
On the GitHub page click **Code → Download ZIP**, extract it, and remember where the folder is.

---

## 4. Open a terminal in the project folder

Every command below must be run **from the project folder** (the one that contains `Aui_schema_pg.sql`).

- **Windows:** open the folder in File Explorer, click the address bar, type `powershell`, press Enter.
  (Or: open PowerShell and `cd "C:\path\to\aui-club-event-management"`.)
- **macOS/Linux:** open Terminal and `cd /path/to/aui-club-event-management`.

Check you are in the right place. You should see `Aui_schema_pg.sql` in the list:
```bash
ls
```

---

## 5. Create the database

We keep the project in its own database called **`aui_db`**. You only do this once.

```bash
psql -U postgres -c "CREATE DATABASE aui_db;"
```

- `-U postgres` connects as the `postgres` user. Use your own PostgreSQL user if you have one.
- psql asks for the password you chose during installation. **Nothing appears while you type it.** That is normal; type it and press Enter.
- Success looks like: `CREATE DATABASE`.
- If it says `database "aui_db" already exists`, that's fine. Continue.

> **Why a separate database?** If you run `psql` without `-d`, psql uses a database with the same
> name as your user (e.g. `postgres`). Using `-d aui_db` every time keeps all project tables
> in one place, and the Python tool knows where to find them.

---

## 6. Create the tables and load the data

Run these two commands **in this order**:

```bash
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_schema_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_sample_data_pg.sql
```

What the options mean:

| Option | Meaning |
|---|---|
| `-U postgres` | the PostgreSQL user to connect as |
| `-d aui_db` | the database to use |
| `-v ON_ERROR_STOP=1` | stop at the first error instead of continuing |
| `-a` | print every SQL statement as it runs (useful for screenshots) |
| `-f file.sql` | run the commands in that file |

What you should see:
- The first time you run `Aui_schema_pg.sql` there are `NOTICE: table "…" does not exist, skipping`
  messages. These are **normal**: the script first drops old tables if they exist.
- Then many `CREATE TABLE` and `INSERT 0 n` lines, and finally a few `setval` results.
- The last lines must **not** contain `ERROR`.

Check the data is there:
```bash
psql -U postgres -d aui_db -c "SELECT COUNT(*) FROM student;"
```
It should print `30`.

> Run `Aui_schema_pg.sql` alone and you get only the small starter data (8 students).
> `Aui_sample_data_pg.sql` replaces it with the full data set (30 students), so always run both.

---

## 7. Run the queries

```bash
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_queries_pg.sql
```

Each query is printed (because of `-a`), followed by its result table. Every query has a comment
(`-- Q1. …`, `-- Q2. …`) that says what question it answers.

The output is long. To save it to a file and read it in an editor:
```bash
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_queries_pg.sql > queries_output.txt
```

---

## 8. Run the normalization script

```bash
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Submission2_Normalization/Aui_normalization_pg.sql
```

- It creates its **own** tables, named after each step: `nf1_…`, `nf2_…`, `nf3_…`, `bcnf_…`, `nf4_…`.
  It does **not** change the 11 project tables, so you can run it before or after the other scripts.
- It can be re-run at any time: it drops its own tables first.
- What to look for in the output:
  - **C1:** Amber's data is stored 2 times in 1NF and once in 3NF.
  - **C2, B3, F2, F3:** these checks must show **`(0 rows)`**. That proves each decomposition is lossless.
  - **B2 and F1:** these show the anomalies of the bad designs. They run inside `BEGIN … ROLLBACK`,
    so nothing is kept.
  - **R3:** the final row count of every table.
- `Submission2_Normalization/Normalization.md` explains every step.

---

## 9. Run the Python search tool

### 9.1 Install the Python package (once)

From the project folder:
```bash
pip install -r Submission2_Normalization/requirements.txt
```
If `pip` is not found, use `python -m pip install -r Submission2_Normalization/requirements.txt`.

<details>
<summary>Optional: use a virtual environment (keeps the package out of your global Python)</summary>

Windows (PowerShell):
```powershell
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r Submission2_Normalization/requirements.txt
```
If PowerShell refuses to run the activation script, run this once:
`Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`

macOS/Linux:
```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r Submission2_Normalization/requirements.txt
```
Activate the environment again each time you open a new terminal.
</details>

### 9.2 Check the connection settings (usually nothing to change)

The program **asks for your PostgreSQL user name and password every time it starts** and **finds the
port by itself**, so you don't have to put anything in the file. Near the top of
`Submission2_Normalization/aui_search.py` there are only these settings:

```python
PORTS_TO_TRY = list(range(5432, 5441))   # the port is found automatically (5432-5440)
DEFAULT_USER = "postgres"     # used when you just press Enter at the user prompt
DB_NAME     = "aui_db"        # database that has the project tables (see README step 5)
DB_HOST     = "localhost"
```

- `DB_NAME` is `aui_db`, the database from step 5. Change it only if you loaded the tables into another database.
- **The port is detected automatically.** The program checks ports 5432 to 5440, in order, and uses the
  first PostgreSQL that accepts your login and has the `aui_db` database. This also works if you have two
  PostgreSQL versions installed (each has its own port and password). Only if your PostgreSQL uses a port
  outside 5432-5440 do you need to add it to `PORTS_TO_TRY`, e.g. `PORTS_TO_TRY = [6000]`.

### 9.3 Start it

```bash
python Submission2_Normalization/aui_search.py
```

It asks you to log in first, then finds the port:

```
Log in to PostgreSQL (database aui_db on localhost)
PostgreSQL user (press Enter for postgres):
Password for postgres (hidden while you type):
Looking for PostgreSQL on ports 5432-5440...
Connected to database aui_db (PostgreSQL found on port 5432).
```

- Press **Enter** to use the `postgres` user, or type another user name.
- Type the password you chose when installing PostgreSQL. **Nothing appears while you type**; that's normal.
- **Git Bash and some IDE "Run" windows** cannot hide the password. There the program says
  `(This terminal cannot hide the password, so it will be visible.)` and reads it normally. (Before this
  fix, the program waited forever at the password in those terminals, which looked like an infinite
  loop.) PowerShell, Command Prompt, Windows Terminal, the VS Code terminal and macOS/Linux terminals
  all hide it.
- If the login is wrong, the program stops with an error message (see below). Just run it again.

Then you see this menu:

```
What do you want to look for?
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
>
```

Type a number and press Enter, then answer the question it asks.

### If it cannot connect

If the connection fails, the program does not start. It prints what went wrong and how to fix it,
then exits with an error code:

```
ERROR 1: could not connect to the database.
  Reason: wrong user name or password (user 'postgres') on every PostgreSQL found.
  Fix:    run the program again and type the right user name and password.
          If you have more than one PostgreSQL installed, each one has its own password.
  Details: port 5432: password authentication failed for user "postgres"
```

| Exit code | Meaning | What to do |
|---|---|---|
| `0` | connected and quit normally | nothing |
| `1` | wrong user name or password on every PostgreSQL found | run the program again and type the right user name and password |
| `2` | the login works, but the database (`DB_NAME`) does not exist there | do steps 5 and 6, or set `DB_NAME` to the database you used |
| `3` | no PostgreSQL is running on ports 5432-5440 | start the PostgreSQL service (see Troubleshooting); if it uses another port, add it to `PORTS_TO_TRY` |
| `4` | any other connection error | read the `Details:` line |

To see the exit code after the program stops: PowerShell `echo $LASTEXITCODE`, macOS/Linux `echo $?`.

### 9.4 Things to try

| Option | Type this | You get |
|---|---|---|
| 1 | `amber` | Amber Alaoui and her clubs (CS Club, Debate Club) |
| 1 | `@aui.ma` | every student |
| 2 | `youssef` | Youssef Benani's 5 registrations, with attendance |
| 3 | `debate` | Debate Club members and roles (President, Vice President, Members) |
| 4 | `music` | Spring Concert, Jazz Evening, Open Mic Night |
| 5 | `2026-10-01` then `2026-11-30` | 4 events with their number of registrations |
| 6 | `hack` | the 5 students registered for AUI Hackathon 2026 |
| 7 | `pending` | 6 requests that no administrator has reviewed yet |
| 8 | `2026-12-05 15:00` then `2026-12-05 16:00` | free venues (Main Auditorium is booked then, so it is not listed) |
| 9 | `2026-04-18 20:00` then `2026-04-18 21:00` | equipment left (Microphone 12 of 20, Speaker System 2 of 6) |
| q | | quits |

Input rules:
- At a date question, **press Enter on an empty line to go back to the menu**.
- Name searches are **not case-sensitive** and match the **start of a word**: `aya` finds Aya Benjelloun
  (but not Rayan), `benj` finds her by last name, `deb` finds "Debate Club". Text in the middle of a word
  (`bate`) does not match. Searches that contain `@` or `.` (emails) match anywhere, e.g. `@aui.ma`.
  Pressing Enter on an empty search lists everything.
- Dates are `YYYY-MM-DD` (e.g. `2026-12-05`). Date and time is `YYYY-MM-DD HH:MM` (e.g. `2026-12-05 14:00`).
  If the format is wrong, the program asks again (or press Enter to go back).
- The end must be after the start.
- Options 8 and 9 count only **approved** requests. Pending and rejected ones don't reserve anything
  (business rules BR-18 and BR-19).
- Press `Ctrl+C` at any time to quit.

---

## 10. Look at the data yourself in psql

Open an interactive session:
```bash
psql -U postgres -d aui_db
```

Useful commands inside psql:

| Command | What it does |
|---|---|
| `\dt` | list the tables |
| `\d student` | show the columns and constraints of a table |
| `SELECT * FROM club;` | show a table (don't forget the `;`) |
| `\i Aui_queries_pg.sql` | run a script from inside psql |
| `\x` | toggle expanded display (handy for wide rows) |
| `\q` | quit |

---

## 11. Start over / reset

- **Reset the project data:** run step 6 again (both files). The schema script drops and recreates the tables.
- **Reset the normalization tables:** run step 8 again.
- **Delete everything:**
  ```bash
  psql -U postgres -c "DROP DATABASE aui_db;"
  ```
  Then start again from step 5.

---

## 12. Troubleshooting

| Problem | Fix |
|---|---|
| `psql: command not found` / `'psql' is not recognized` | psql is not on your PATH. Do step 2, point 5, then reopen the terminal, or use the full path `"C:\Program Files\PostgreSQL\18\bin\psql.exe"` |
| `password authentication failed for user "postgres"` | Wrong password. Use the one chosen during installation. On Linux, set it with the `ALTER USER` command from step 2 |
| `connection refused` / `could not connect to server` | The PostgreSQL service is not running. Windows: Start menu → *Services* → start `postgresql-x64-18`. macOS (Homebrew): `brew services start postgresql@18`. Linux: `sudo systemctl start postgresql` |
| `database "aui_db" does not exist` | Do step 5 first |
| `psql: error: …: No such file or directory` for a `.sql` file | You are not in the project folder. `cd` into it (step 4) |
| `NOTICE: table "…" does not exist, skipping` | Normal the first time; not an error |
| `WARNING: Console code page (437) differs from Windows code page (1252)` | Harmless on Windows. To silence it, run `chcp 1252` first |
| Search tool says `Table not found: relation "club" does not exist` | The tables are not in the database named by `DB_NAME` (default `aui_db`). Run steps 5 and 6, or set `DB_NAME` to the database you used |
| `ModuleNotFoundError: No module named 'psycopg'` | Run step 9.1. If you use a virtual environment, activate it first |
| Search tool stops with `ERROR 1 … wrong user name or password` | Run it again and type the right user and password (the password you chose when installing PostgreSQL) |
| PostgreSQL is on a different port (e.g. 5433) | Add `-p <port>` to every psql command. The search tool finds ports 5432-5440 by itself; for any other port add it to `PORTS_TO_TRY` |
| Search tool seems frozen after `Password for postgres` | You are using an old version in Git Bash or an IDE window: update the repo (`git pull`). The new version reads the password normally there |
| Search tool keeps asking for a date | Type it as `YYYY-MM-DD` (e.g. `2026-12-05`), or press Enter to go back to the menu |
| `python` opens the Microsoft Store (Windows) | Python is not installed or not on PATH. Reinstall it with "Add python.exe to PATH" ticked |

---

## 13. Quick reference (all commands)

```bash
# once
psql -U postgres -c "CREATE DATABASE aui_db;"
pip install -r Submission2_Normalization/requirements.txt

# database, data and queries
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_schema_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_sample_data_pg.sql
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Aui_queries_pg.sql

# normalization (1NF -> 4NF)
psql -U postgres -d aui_db -v ON_ERROR_STOP=1 -a -f Submission2_Normalization/Aui_normalization_pg.sql

# search tool (asks for your PostgreSQL user and password)
python Submission2_Normalization/aui_search.py
```

Everything above was tested on PostgreSQL 18 and Python 3.12 (Windows): all four SQL scripts run
without errors and can be re-run, and every search tool option was tried.
