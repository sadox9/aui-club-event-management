####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System                                     #
# Python program to search the project database with psycopg.                      #
# Usage: python aui_search.py                                                      #
####################################################################################

# psycopg: talks to PostgreSQL (the driver used in class)
# sys: exit codes and stdin      os: environment variables (PGUSER, PGPASSWORD, PGPORT)
# re: regular expressions        socket: checks if a port is open
import psycopg, sys, os, re, socket
# getpass: reads the password without showing it
from getpass import getpass
# datetime: turns the typed text '2026-12-05 14:00' into a date and time
from datetime import datetime

# settings
DB_NAME = "aui_db"
DB_HOST = "localhost"
DEFAULT_USER = "postgres"
PORTS = list(range(5432, 5441))        # PostgreSQL is looked for on ports 5432 to 5440


# ----------------------------------------------------------------------------------
# helpers
# ----------------------------------------------------------------------------------

def ask(prompt):
  """Read one answer. If the answers come from a script instead of the keyboard,
  also print the answer, so the screen looks like a typed session."""
  answer = input(prompt)
  if not sys.stdin.isatty():
    print(answer)
  return answer


def print_rows(cur, headers):
  """Print the rows of the last query as a table with the given column titles."""
  # fetchall() returns the rows of the last query as a list of tuples
  rows = cur.fetchall()
  if not rows:
    print("No results found!")
    return
  # turn every value into text (NULL becomes an empty cell)
  rows = [["" if v is None else str(v) for v in row] for row in rows]
  # each column is as wide as its longest value
  widths = [max([len(headers[i])] + [len(row[i]) for row in rows]) for i in range(len(headers))]
  # header line, a line of dashes, then one line per row (ljust pads with spaces)
  print(" | ".join(headers[i].ljust(widths[i]) for i in range(len(headers))))
  print("-+-".join("-" * w for w in widths))
  for row in rows:
    print(" | ".join(row[i].ljust(widths[i]) for i in range(len(row))))
  print(len(rows), "row(s)")


def word_regex(text):
  """Regular expression for PostgreSQL's ~* that finds the text at the START of a word.
  \\m means "start of a word": "aya" finds Aya but not Rayan.
  re.escape() makes characters such as . ( * % match literally."""
  text = text.strip()
  if text == "":
    return ""                                  # empty search = everything
  if text[0].isalnum() or text[0] == "_":
    return r"\m" + re.escape(text)
  return re.escape(text)                       # "@aui.ma" is matched anywhere


def ask_date(prompt, with_time):
  """Ask until a valid date (and time) is typed. Enter alone = back to the menu (None)."""
  # the formats accepted, for example 2026-12-05 14:00 or 2026-12-05
  formats = ["%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M:%S", "%Y-%m-%d"] if with_time else ["%Y-%m-%d"]
  while True:
    value = ask(prompt).strip()
    if value == "":
      return None
    for fmt in formats:
      try:
        # strptime raises ValueError if the text does not match the format
        return datetime.strptime(value, fmt)
      except ValueError:
        pass
    if with_time:
      print("Please use YYYY-MM-DD HH:MM, for example 2026-12-05 14:00 (or press Enter to go back).")
    else:
      print("Please use YYYY-MM-DD, for example 2026-12-05 (or press Enter to go back).")


def ask_period(with_time):
  """Ask for a start and an end; the end must come after the start."""
  if with_time:
    start = ask_date("Start (YYYY-MM-DD HH:MM): ", True)
    end = ask_date("End   (YYYY-MM-DD HH:MM): ", True) if start else None
  else:
    start = ask_date("From date (YYYY-MM-DD): ", False)
    end = ask_date("To date   (YYYY-MM-DD): ", False) if start else None
  if start is None or end is None:
    return None, None
  if end < start or (with_time and end == start):
    print("The end must be after the start.")
    return None, None
  return start, end


# ----------------------------------------------------------------------------------
# one function per menu option (what the user types is always passed with %s)
# ----------------------------------------------------------------------------------

def find_student(cur):
  text = word_regex(ask("Student name or email (start of a name is fine): "))
  cur.execute("""
      SELECT s.student_id, s.student_name, s.email, c.club_name
        FROM student s
        LEFT JOIN membership m ON m.student_id = s.student_id
        LEFT JOIN club c       ON c.club_id = m.club_id
       WHERE s.student_name ~* %s OR s.email ~* %s
       ORDER BY s.student_name, c.club_name;
      """, (text, text))
  print_rows(cur, ["ID", "Student", "Email", "Club"])


def student_registrations(cur):
  text = word_regex(ask("Student name: "))
  cur.execute("""
      SELECT s.student_name, e.event_name, e.event_date, r.registration_date,
             CASE WHEN r.attended IS NULL THEN 'not recorded'
                  WHEN r.attended THEN 'yes'
                  ELSE 'no' END
        FROM student s
        JOIN registration r ON r.student_id = s.student_id
        JOIN event e        ON e.event_id = r.event_id
       WHERE s.student_name ~* %s
       ORDER BY s.student_name, e.event_date;
      """, (text,))
  print_rows(cur, ["Student", "Event", "Event date", "Registered on", "Attended"])


def club_members(cur):
  text = word_regex(ask("Club name (start of a word is fine): "))
  cur.execute("""
      SELECT c.club_name, s.student_name, m.join_date,
             COALESCE(o.officer_role, 'Member')
        FROM club c
        JOIN membership m   ON m.club_id = c.club_id
        JOIN student s      ON s.student_id = m.student_id
        LEFT JOIN officer o ON o.student_id = m.student_id AND o.club_id = m.club_id
       WHERE c.club_name ~* %s
       ORDER BY c.club_name, s.student_name;
      """, (text,))
  print_rows(cur, ["Club", "Student", "Joined", "Role"])


def club_events(cur):
  text = word_regex(ask("Club name (start of a word is fine): "))
  cur.execute("""
      SELECT c.club_name, e.event_name, e.event_date
        FROM club c
        JOIN event_club ec ON ec.club_id = c.club_id
        JOIN event e       ON e.event_id = ec.event_id
       WHERE c.club_name ~* %s
       ORDER BY c.club_name, e.event_date;
      """, (text,))
  print_rows(cur, ["Club", "Event", "Date"])


def events_between(cur):
  start, end = ask_period(with_time=False)
  if start is None:
    return
  cur.execute("""
      SELECT e.event_name, e.event_date, COUNT(r.student_id)
        FROM event e
        LEFT JOIN registration r ON r.event_id = e.event_id
       WHERE e.event_date BETWEEN %s AND %s
       GROUP BY e.event_id, e.event_name, e.event_date
       ORDER BY e.event_date;
      """, (start, end))
  print_rows(cur, ["Event", "Date", "Registered"])


def event_registrations(cur):
  text = word_regex(ask("Event name (start of a word is fine): "))
  cur.execute("""
      SELECT e.event_name, s.student_name, r.registration_date,
             CASE WHEN r.attended IS NULL THEN 'not recorded'
                  WHEN r.attended THEN 'yes'
                  ELSE 'no' END
        FROM event e
        JOIN registration r ON r.event_id = e.event_id
        JOIN student s      ON s.student_id = r.student_id
       WHERE e.event_name ~* %s
       ORDER BY e.event_name, s.student_name;
      """, (text,))
  print_rows(cur, ["Event", "Student", "Registered on", "Attended"])


def requests_by_status(cur):
  # a pending request has decision NULL, so it is handled separately in the WHERE clause
  status = ask("Status (pending, approved or rejected): ").strip().upper()
  if status not in ("PENDING", "APPROVED", "REJECTED"):
    print("Please type pending, approved or rejected.")
    return
  cur.execute("""
      SELECT r.request_id, e.event_name, r.request_type,
             COALESCE(v.venue_name, q.equipment_name), r.quantity,
             r.start_time, a.admin_name
        FROM request r
        JOIN event e              ON e.event_id = r.event_id
        LEFT JOIN venue v         ON v.venue_id = r.venue_id
        LEFT JOIN equipment q     ON q.equipment_id = r.equipment_id
        LEFT JOIN administrator a ON a.admin_id = r.admin_id
       WHERE (r.decision IS NULL AND %s = 'PENDING') OR r.decision = %s
       ORDER BY r.start_time;
      """, (status, status))
  print_rows(cur, ["ID", "Event", "Type", "Resource", "Qty", "Starts", "Reviewed by"])


def free_venues(cur):
  start, end = ask_period(with_time=True)
  if start is None:
    return
  # a venue is free if no APPROVED request for it overlaps the period (BR-18)
  cur.execute("""
      SELECT v.venue_name, v.capacity
        FROM venue v
       WHERE NOT EXISTS (SELECT *
                           FROM request r
                          WHERE r.venue_id = v.venue_id
                            AND r.decision = 'APPROVED'
                            AND r.start_time < %s
                            AND r.end_time > %s)
       ORDER BY v.capacity DESC;
      """, (end, start))
  print_rows(cur, ["Free venue", "Capacity"])


def free_equipment(cur):
  start, end = ask_period(with_time=True)
  if start is None:
    return
  # units left = stock - units of APPROVED requests that overlap the period (BR-19)
  cur.execute("""
      SELECT q.equipment_name, q.total_quantity,
             q.total_quantity - COALESCE(SUM(r.quantity), 0)
        FROM equipment q
        LEFT JOIN request r ON r.equipment_id = q.equipment_id
                           AND r.decision = 'APPROVED'
                           AND r.start_time < %s
                           AND r.end_time > %s
       GROUP BY q.equipment_id, q.equipment_name, q.total_quantity
       ORDER BY q.equipment_name;
      """, (end, start))
  print_rows(cur, ["Equipment", "In stock", "Available"])


# the text of the menu, printed before every choice
MENU = """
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
  q) Quit"""

# the menu: the key typed -> the function that runs the search
OPTIONS = {"1": find_student, "2": student_registrations, "3": club_members,
           "4": club_events, "5": events_between, "6": event_registrations,
           "7": requests_by_status, "8": free_venues, "9": free_equipment}


# ----------------------------------------------------------------------------------
# connecting
# ----------------------------------------------------------------------------------
# Exit codes when the connection fails:
#   1 = wrong user name or password     2 = the database aui_db does not exist
#   3 = no PostgreSQL server is running  4 = anything else

def stop(code, reason, fix, details=""):
  """Print a clear error message and end the program with an exit code."""
  print()
  print("ERROR " + str(code) + ": could not connect to the database.")
  print("  Reason: " + reason)
  print("  Fix:    " + fix)
  if details:
    print("  Details: " + details)
  sys.exit(code)


def port_is_open(port):
  """True if a program (a PostgreSQL server) is listening on this port."""
  try:
    # try to open a network connection to the port; if nothing listens, OSError is raised
    socket.create_connection((DB_HOST, port), timeout=0.2).close()
    return True
  except OSError:
    return False


# 1. log in. The standard PostgreSQL variables PGUSER and PGPASSWORD are used if they are set.
print("Log in to PostgreSQL (database " + DB_NAME + " on " + DB_HOST + ")")
try:
  # the user name: from PGUSER if set, otherwise asked (Enter = postgres)
  user = os.environ.get("PGUSER", "").strip()
  if user == "":
    user = ask("PostgreSQL user (press Enter for " + DEFAULT_USER + "): ").strip() or DEFAULT_USER
  # the password: from PGPASSWORD if set, otherwise asked hidden with getpass
  password = os.environ.get("PGPASSWORD")
  if password is not None:
    print("Using the login set in PGUSER / PGPASSWORD (user " + user + ").")
  elif sys.stdin.isatty():
    password = getpass("Password for " + user + " (hidden while you type): ")
  else:
    # some terminals (Git Bash, IDE windows) cannot hide what is typed
    print("(This terminal cannot hide the password, so it will be visible.)")
    password = input("Password for " + user + ": ")
# Ctrl+C, or the input ended before the login was typed
except (KeyboardInterrupt, EOFError):
  print()
  print("Cancelled.")
  sys.exit(4)

# 2. find the port: the first PostgreSQL on ports 5432-5440 that accepts this login
if os.environ.get("PGPORT", "").isdigit():          # a port set in PGPORT is tried first
  known = int(os.environ["PGPORT"])
  PORTS = [known] + [p for p in PORTS if p != known]

print("Looking for PostgreSQL on ports 5432-5440...", flush=True)
conn = None
errors = []                                         # (port, error message) of each failed port
# try each port in turn and keep the first one where the login works
for port in PORTS:
  # skip ports where no PostgreSQL is running (much faster than a failed login)
  if not port_is_open(port):
    continue
  try:
    # autocommit: every query is final at once (we only read), so one failed query does not block the next
    conn = psycopg.connect(host=DB_HOST, port=port, dbname=DB_NAME, user=user, password=password,
                           autocommit=True, connect_timeout=5)
    break
  # keep the useful last line of the error, without the 'FATAL:' prefix
  except Exception as e:
    message = str(e).strip().splitlines()[-1] if str(e).strip() else "no details"
    errors.append((port, message.split("FATAL:")[-1].strip()))

# no port worked: explain why, with the right exit code
if conn is None:
  details = "; ".join("port " + str(p) + ": " + m for p, m in errors)
  everything = details.lower()
  if not errors:
    stop(3, "no PostgreSQL server is running on " + DB_HOST + " (ports 5432-5440).",
         "start the PostgreSQL service (Windows: Start menu > Services > postgresql-x64-...),\n"
         "          then run the program again.")
  elif "database" in everything and "does not exist" in everything:
    stop(2, "the login works but the database '" + DB_NAME + "' does not exist.",
         "create the database aui_db and run the SQL scripts (see the report, Section 6.1).", details)
  elif "password authentication failed" in everything or "role" in everything:
    stop(1, "wrong user name or password (user '" + user + "') on every PostgreSQL found.",
         "run the program again and type the right user name and password.\n"
         "          If you have more than one PostgreSQL installed, each one has its own password.",
         details)
  else:
    stop(4, "unexpected connection error.", "read the details below.", details)

print("Connected to database " + DB_NAME + " (PostgreSQL found on port " + str(port) + ").")


# ----------------------------------------------------------------------------------
# the menu
# ----------------------------------------------------------------------------------
# a cursor runs the queries and holds their results
cur = conn.cursor()
while True:
  # show the menu, read a choice, run the matching search, repeat until q
  print(MENU)
  try:
    choice = ask("> ").strip().lower()
    if choice == "q":
      break
    # call the function of the chosen option, giving it the cursor
    if choice in OPTIONS:
      OPTIONS[choice](cur)
    else:
      print("Please choose a number from the menu.")
  except (KeyboardInterrupt, EOFError):           # Ctrl+C, or the input ended
    print()
    break
  # the tables were never created
  except psycopg.errors.UndefinedTable as err:
    print("Table not found:", str(err).splitlines()[0])
    print("Run Aui_schema_pg.sql and Aui_sample_data_pg.sql in database '" + DB_NAME + "' first.")
  # PostgreSQL stopped while the program was running
  except (psycopg.OperationalError, psycopg.InterfaceError) as err:
    print("Lost connection to database:", str(err).strip().splitlines()[0])
    print("Start PostgreSQL again and rerun the program.")
    break
  # any other database error: show it and go back to the menu
  except Exception as err:
    print("SQL Error:", err)

# close the connection before leaving
conn.close()
print("Bye!")
