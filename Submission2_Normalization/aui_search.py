####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System                                     #
# Python code to search the project database with psycopg.                         #
# Usage: python aui_search.py                                                      #
####################################################################################

import psycopg, sys
from getpass import getpass
from datetime import datetime


# DATABASE CONNECTION
# The PostgreSQL user name and password are asked when the program starts.
DEFAULT_USER = "postgres"     # used when you just press Enter at the user prompt
DB_NAME     = "aui_db"        # database that has the project tables (see README step 5)
DB_HOST     = "localhost"
DB_PORT     = 5432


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


def like_pattern(text):
  """Search text for LIKE: % and _ typed by the user are matched literally."""
  text = text.strip().lower().replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
  return "%" + text + "%"


def ask_date(prompt, with_time=False):
  """Ask until the user types a valid date (and time). Returns a datetime."""
  formats = ["%Y-%m-%d %H:%M", "%Y-%m-%d %H:%M:%S", "%Y-%m-%d"] if with_time else ["%Y-%m-%d"]
  while True:
    value = input(prompt).strip()
    for fmt in formats:
      try:
        return datetime.strptime(value, fmt)
      except ValueError:
        pass
    if with_time:
      print("Please use YYYY-MM-DD HH:MM, for example 2026-12-05 14:00.")
    else:
      print("Please use YYYY-MM-DD, for example 2026-12-05.")


def ask_period(with_time):
  """Ask for a start and an end; the end must come after the start."""
  if with_time:
    start = ask_date("Start (YYYY-MM-DD HH:MM): ", True)
    end = ask_date("End   (YYYY-MM-DD HH:MM): ", True)
  else:
    start = ask_date("From date (YYYY-MM-DD): ")
    end = ask_date("To date   (YYYY-MM-DD): ")
  if end < start or (with_time and end == start):
    print("The end must be after the start.")
    return None, None
  return start, end


# ----------------------------------------------------------------------------------
# One function per menu option. The user's input is always passed with %s.
# ----------------------------------------------------------------------------------

def find_student(cur):
  text = like_pattern(input("Student name or email (part of it is fine): "))
  cur.execute("""
      SELECT s.student_id, s.student_name, s.email, c.club_name
        FROM student s
        LEFT JOIN membership m ON m.student_id = s.student_id
        LEFT JOIN club c       ON c.club_id = m.club_id
       WHERE LOWER(s.student_name) LIKE %s OR LOWER(s.email) LIKE %s
       ORDER BY s.student_name, c.club_name;
      """, (text, text))
  print_rows(cur, ["ID", "Student", "Email", "Club"])


def student_registrations(cur):
  text = like_pattern(input("Student name: "))
  cur.execute("""
      SELECT s.student_name, e.event_name, e.event_date, r.registration_date,
             CASE WHEN r.attended IS NULL THEN 'not recorded'
                  WHEN r.attended THEN 'yes'
                  ELSE 'no' END
        FROM student s
        JOIN registration r ON r.student_id = s.student_id
        JOIN event e        ON e.event_id = r.event_id
       WHERE LOWER(s.student_name) LIKE %s
       ORDER BY s.student_name, e.event_date;
      """, (text,))
  print_rows(cur, ["Student", "Event", "Event date", "Registered on", "Attended"])


def club_members(cur):
  text = like_pattern(input("Club name (part of it is fine): "))
  cur.execute("""
      SELECT c.club_name, s.student_name, m.join_date,
             COALESCE(o.officer_role, 'Member')
        FROM club c
        JOIN membership m   ON m.club_id = c.club_id
        JOIN student s      ON s.student_id = m.student_id
        LEFT JOIN officer o ON o.student_id = m.student_id AND o.club_id = m.club_id
       WHERE LOWER(c.club_name) LIKE %s
       ORDER BY c.club_name, s.student_name;
      """, (text,))
  print_rows(cur, ["Club", "Student", "Joined", "Role"])


def club_events(cur):
  text = like_pattern(input("Club name (part of it is fine): "))
  cur.execute("""
      SELECT c.club_name, e.event_name, e.event_date
        FROM club c
        JOIN event_club ec ON ec.club_id = c.club_id
        JOIN event e       ON e.event_id = ec.event_id
       WHERE LOWER(c.club_name) LIKE %s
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
  text = like_pattern(input("Event name (part of it is fine): "))
  cur.execute("""
      SELECT e.event_name, s.student_name, r.registration_date,
             CASE WHEN r.attended IS NULL THEN 'not recorded'
                  WHEN r.attended THEN 'yes'
                  ELSE 'no' END
        FROM event e
        JOIN registration r ON r.event_id = e.event_id
        JOIN student s      ON s.student_id = r.student_id
       WHERE LOWER(e.event_name) LIKE %s
       ORDER BY e.event_name, s.student_name;
      """, (text,))
  print_rows(cur, ["Event", "Student", "Registered on", "Attended"])


def requests_by_status(cur):
  status = input("Status (pending, approved or rejected): ").strip().upper()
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


print("Log in to PostgreSQL (database " + DB_NAME + " on " + DB_HOST + ":" + str(DB_PORT) + ")")
try:
  user = input("PostgreSQL user (press Enter for " + DEFAULT_USER + "): ").strip()
  if user == "":
    user = DEFAULT_USER
  password = getpass("Password for " + user + " (hidden while you type): ")
except (KeyboardInterrupt, EOFError):
  print()
  print("Cancelled.")
  sys.exit(EXIT_OTHER_ERROR)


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


try:
  # autocommit so one failed query doesn't break every query after it
  conn = psycopg.connect(host=DB_HOST,
        port=DB_PORT,
        dbname=DB_NAME,
        user=user,
        password=password,
        autocommit=True,
        connect_timeout=5)       # give up after 5 seconds instead of hanging
  print("Connected to database " + DB_NAME + ".")
except psycopg.OperationalError as e:
  message = short_details(str(e))
  text = str(e).lower()
  if "password authentication failed" in text or ("role" in text and "does not exist" in text):
    connection_failed(EXIT_LOGIN_FAILED,
        "wrong user name or password (user '" + user + "').",
        "run the program again and type the right user name and password.",
        message)
  elif "database" in text and "does not exist" in text:
    connection_failed(EXIT_NO_DATABASE,
        "the database '" + DB_NAME + "' does not exist.",
        "create it and load the data (README steps 5 and 6), or change DB_NAME.",
        message)
  elif ("connection refused" in text or "could not connect" in text or "timeout" in text
        or "could not translate host name" in text or "timed out" in text
        or "failed to resolve host" in text):
    connection_failed(EXIT_NO_SERVER,
        "no PostgreSQL server answered at " + DB_HOST + ":" + str(DB_PORT) + ".",
        "start the PostgreSQL service, or check DB_HOST / DB_PORT.",
        message)
  else:
    connection_failed(EXIT_OTHER_ERROR, "unexpected connection error.",
        "read the details below.", message)
except Exception as e:
  connection_failed(EXIT_OTHER_ERROR, "unexpected error.", "read the details below.", str(e))

cur = conn.cursor()

while True:
  print(MENU)
  try:
    choice = input("> ").strip().lower()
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
  except psycopg.OperationalError as err:
    print("Lost connection to database:", err)
    break
  except (KeyboardInterrupt, EOFError):
    print()
    break
  except Exception as err:
    print("SQL Error:", err)

conn.close()
print("Bye!")
