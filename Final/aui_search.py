####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System                                     #
# Python code to search the project database with psycopg.                         #
# Usage: python aui_search.py                                                      #
####################################################################################

import psycopg, sys, socket, re, os
from getpass import getpass
from datetime import datetime


# DATABASE CONNECTION
# The user name and password are asked when the program starts.
PORTS_TO_TRY = list(range(5432, 5441))   # the port is found automatically (5432-5440)
DEFAULT_USER = "postgres"     # used when you just press Enter at the user prompt
DB_NAME     = "aui_db"        # database that has the project tables (see README step 5)
DB_HOST     = "localhost"


def print_rows(cur, headers):
  """Print the rows of the last query as a table, with the given column titles."""
  rows = cur.fetchall()
  if not rows:
    print("No results found!")
    return

  # width of each column = longest value in that column
  widths = []
  for i in range(len(headers)):
    width = len(headers[i])
    for row in rows:
      value = "" if row[i] is None else str(row[i])
      width = max(width, len(value))
    widths.append(width)

  print(" | ".join(headers[i].ljust(widths[i]) for i in range(len(headers))))
  print("-+-".join("-" * w for w in widths))
  for row in rows:
    values = ["" if v is None else str(v) for v in row]
    print(" | ".join(values[i].ljust(widths[i]) for i in range(len(values))))
  print(len(rows), "row(s)")


def ask(prompt):
  """input(), but when the answers come from a file or another program instead of the
  keyboard, the answer is printed after the prompt, so the screen reads like a typed session."""
  answer = input(prompt)
  if not sys.stdin.isatty():
    print(answer)
  return answer


def word_regex(text):
  """Build a regular expression for PostgreSQL's ~* (case-insensitive regex match)
  that finds the text at the START of a word:
    "aya"  -> \\maya  : matches "Aya Benjelloun" but not "Rayan" (r-aya-n)
    "benj" -> \\mbenj : matches the last name "Benjelloun"
  \\m means "start of a word" in PostgreSQL. re.escape() makes characters such as
  . ( * % typed by the user match literally."""
  text = text.strip()
  if text == "":
    return ""                                     # empty search = everything
  pattern = re.escape(text)
  if re.match(r"\w", text):                       # only words can have a word start;
    pattern = r"\m" + pattern                     # "@aui.ma" is matched anywhere
  return pattern


def ask_date(prompt, with_time=False):
  """Ask until the user types a valid date (and time). Returns a datetime,
  or None if the user presses Enter to go back to the menu."""
  formats = ["%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M:%S", "%Y-%m-%d"] if with_time else ["%Y-%m-%d"]
  while True:
    value = ask(prompt).strip()
    if value == "":
      return None                                 # empty input = back to the menu
    for fmt in formats:
      try:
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
    if start is None:
      return None, None
    end = ask_date("End   (YYYY-MM-DD HH:MM): ", True)
  else:
    start = ask_date("From date (YYYY-MM-DD): ")
    if start is None:
      return None, None
    end = ask_date("To date   (YYYY-MM-DD): ")
  if end is None:
    return None, None
  if end < start or (with_time and end == start):
    print("The end must be after the start.")
    return None, None
  return start, end


# ----------------------------------------------------------------------------------
# One function per menu option. The user's input is always passed with %s.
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

OPTIONS = {"1": find_student, "2": student_registrations, "3": club_members,
           "4": club_events, "5": events_between, "6": event_registrations,
           "7": requests_by_status, "8": free_venues, "9": free_equipment}


# ----------------------------------------------------------------------------------
# main program
# ----------------------------------------------------------------------------------


# Exit codes used when the connection fails (0 means the program ended normally)
EXIT_LOGIN_FAILED   = 1   # wrong user name or password
EXIT_NO_DATABASE    = 2   # the database DB_NAME does not exist
EXIT_NO_SERVER      = 3   # PostgreSQL is not running, or wrong host / port
EXIT_OTHER_ERROR    = 4   # anything else


def connection_failed(code, reason, hint, details):
  """Print a clear error message and stop the program with an error code."""
  print()
  print("ERROR " + str(code) + ": could not connect to the database.")
  print("  Reason: " + reason)
  print("  Fix:    " + hint)
  print("  Details: " + details)
  sys.exit(code)


def short_details(error_text):
  """Keep only the useful part of a psycopg connection error message."""
  text = error_text.strip().splitlines()[-1] if error_text.strip() else "no details"
  if "FATAL:" in text:
    return text.split("FATAL:")[-1].strip()       # e.g. password authentication failed ...
  if "': " in text:
    return text.split("': ")[-1].strip()          # e.g. connection timeout expired
  return text


def ask_password(prompt):
  """Read the password hidden when possible.
  getpass() waits forever (looks like the program froze) in terminals that are
  not a real console, such as Git Bash or some IDE run windows. There the
  password is read with input() instead, so it is visible."""
  if sys.stdin.isatty():
    return getpass(prompt)
  print("(This terminal cannot hide the password, so it will be visible.)")
  return input(prompt.replace(" (hidden while you type)", ""))


def port_is_open(p):
  """True if something is listening on port p of DB_HOST (checked in 0.2 seconds)."""
  try:
    s = socket.create_connection((DB_HOST, p), timeout=0.2)
    s.close()
    return True
  except OSError:
    return False                                  # nothing listening on this port


# 1. log in
# If run_all.sh already asked for the login, it passes it in the standard PostgreSQL
# variables PGUSER / PGPASSWORD / PGPORT, so the user is not asked a second time.
print("Log in to PostgreSQL (database " + DB_NAME + " on " + DB_HOST + ")")
try:
  user = os.environ.get("PGUSER", "").strip()
  if user == "":
    user = ask("PostgreSQL user (press Enter for " + DEFAULT_USER + "): ").strip()
  if user == "":
    user = DEFAULT_USER
  password = os.environ.get("PGPASSWORD")
  if password is None:
    password = ask_password("Password for " + user + " (hidden while you type): ")
  else:
    print("Using the login given by run_all.sh (user " + user + ").")
except (KeyboardInterrupt, EOFError):
  print()
  print("Cancelled.")
  sys.exit(EXIT_OTHER_ERROR)

if os.environ.get("PGPORT", "").isdigit():       # a known port is tried first
  known = int(os.environ["PGPORT"])
  PORTS_TO_TRY = [known] + [p for p in PORTS_TO_TRY if p != known]

# 2. find the port automatically: look for PostgreSQL servers, then use the first
#    one that accepts this login and has the project database
print("Looking for PostgreSQL on ports " + str(min(PORTS_TO_TRY)) + "-" + str(max(PORTS_TO_TRY)) + "...",
      flush=True)
conn = None
problems = []                                     # (port, kind, details) for each failed port
for port in PORTS_TO_TRY:                         # stop at the first port that works
  if not port_is_open(port):
    continue
  try:
    # autocommit so one failed query doesn't break every query after it
    conn = psycopg.connect(host=DB_HOST,
          port=port,
          dbname=DB_NAME,
          user=user,
          password=password,
          autocommit=True,
          connect_timeout=5)                      # give up after 5 seconds instead of hanging
    break
  except psycopg.OperationalError as e:
    text = str(e).lower()
    if "password authentication failed" in text or ("role" in text and "does not exist" in text):
      kind = "login"
    elif "database" in text and "does not exist" in text:
      kind = "no database"
    else:
      kind = "other"
    problems.append((port, kind, short_details(str(e))))
  except Exception as e:
    problems.append((port, "other", str(e)))

if conn is None and not problems:
  connection_failed(EXIT_NO_SERVER,
      "no PostgreSQL server is running on " + DB_HOST + " (ports " + str(min(PORTS_TO_TRY))
      + "-" + str(max(PORTS_TO_TRY)) + ").",
      "start the PostgreSQL service (Windows: Start menu > Services > postgresql-x64-...),\n"
      "          then run the program again.",
      "nothing is listening on those ports")

if conn is None:
  # explain what happened on every port that was tried
  details = "; ".join("port " + str(p) + ": " + d for (p, k, d) in problems)
  kinds = [k for (p, k, d) in problems]
  if "no database" in kinds:
    ports = ", ".join(str(p) for (p, k, d) in problems if k == "no database")
    connection_failed(EXIT_NO_DATABASE,
        "the login works on port " + ports + " but the database '" + DB_NAME + "' does not exist there.",
        "create it and load the data (README steps 5 and 6), or change DB_NAME.",
        details)
  elif "login" in kinds:
    connection_failed(EXIT_LOGIN_FAILED,
        "wrong user name or password (user '" + user + "') on every PostgreSQL found.",
        "run the program again and type the right user name and password.\n"
        "          If you have more than one PostgreSQL installed, each one has its own password.",
        details)
  else:
    connection_failed(EXIT_OTHER_ERROR, "unexpected connection error.",
        "read the details below.", details)

print("Connected to database " + DB_NAME + " (PostgreSQL found on port " + str(port) + ").")

cur = conn.cursor()

while True:
  print(MENU)
  try:
    choice = ask("> ").strip().lower()
  except (KeyboardInterrupt, EOFError):
    print()
    break

  if choice == "q":
    break
  if choice not in OPTIONS:
    print("Please choose a number from the menu.")
    continue

  try:
    OPTIONS[choice](cur)
  except psycopg.errors.UndefinedTable as err:
    print("Table not found:", str(err).splitlines()[0])
    print("Run Aui_schema_pg.sql and Aui_sample_data_pg.sql in database '" + DB_NAME + "' first,")
    print("or set DB_NAME at the top of this file to the database that has the tables.")
  except (psycopg.OperationalError, psycopg.InterfaceError) as err:
    # the server stopped or the connection was closed: every query would fail now
    print("Lost connection to database:", str(err).strip().splitlines()[0])
    print("Start PostgreSQL again and rerun the program.")
    break
  except (KeyboardInterrupt, EOFError):
    print()
    break
  except Exception as err:
    print("SQL Error:", err)

conn.close()
print("Bye!")
