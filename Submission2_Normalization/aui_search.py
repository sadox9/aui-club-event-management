"""
AUI Club, Event & Facility Management System
Interactive search tool (Python + psycopg 3)

Asks the user what to look for, runs a parameterized query on the 3NF tables
and prints the result as a table.

Usage:
    pip install -r requirements.txt
    python aui_search.py                         # tables in the public schema
    python aui_search.py --schema nf3            # tables built by Aui_normalization_pg.sql
    python aui_search.py -U postgres -d mydb -H localhost -p 5432

Connection settings, first match wins:
  1. command-line options (-U, -d, -H, -p)
  2. the PGHOST / PGPORT / PGUSER / PGDATABASE / PGPASSWORD environment variables
  3. the DB_... placeholders just below (replace them with your own values)
If the user or password is still the placeholder, the script asks for it.
"""

import argparse
import getpass
import os
import re
import sys
from datetime import datetime

import psycopg


# ---------------------------------------------------------------------------
# DATABASE CONNECTION - replace these placeholders with your own PostgreSQL login
# ---------------------------------------------------------------------------
DB_USER     = "your_postgres_username"
DB_PASSWORD = "your_postgres_password"
DB_NAME     = "postgres"      # database that holds the project tables
DB_HOST     = "localhost"
DB_PORT     = "5432"

PLACEHOLDERS = ("your_postgres_username", "your_postgres_password")


# ---------------------------------------------------------------------------
# small helpers
# ---------------------------------------------------------------------------

def print_table(cur):
    """Print the rows of the last query as a text table."""
    rows = cur.fetchall()
    if not rows:
        print("\n  (no results)\n")
        return
    headers = [col.name for col in cur.description]
    text_rows = [["" if v is None else str(v) for v in row] for row in rows]
    widths = [max(len(h), *(len(r[i]) for r in text_rows)) for i, h in enumerate(headers)]

    line = "+-" + "-+-".join("-" * w for w in widths) + "-+"
    print()
    print(line)
    print("| " + " | ".join(h.ljust(w) for h, w in zip(headers, widths)) + " |")
    print(line)
    for r in text_rows:
        print("| " + " | ".join(v.ljust(w) for v, w in zip(r, widths)) + " |")
    print(line)
    print(f"  {len(rows)} row(s)\n")


def ask(prompt, allow_empty=False):
    while True:
        value = input(prompt).strip()
        if value or allow_empty:
            return value
        print("  Please type something.")


def ask_choice(prompt, choices):
    """choices is a dict like {'1': 'APPROVED', ...}"""
    while True:
        value = input(prompt).strip()
        if value in choices:
            return choices[value]
        print(f"  Please choose one of: {', '.join(choices)}")


def ask_datetime(prompt):
    while True:
        value = ask(prompt)
        for fmt in ("%Y-%m-%d %H:%M", "%Y-%m-%d"):
            try:
                return datetime.strptime(value, fmt)
            except ValueError:
                pass
        print("  Use the format YYYY-MM-DD HH:MM (for example 2026-12-05 14:00).")


# ---------------------------------------------------------------------------
# searches - every user value is passed as a %s parameter, never pasted in the SQL
# ---------------------------------------------------------------------------

def search_students(conn):
    text = ask("Student name or email (part of it is fine): ")
    with conn.cursor() as cur:
        cur.execute("""
            SELECT s.student_id, s.student_name, s.email,
                   COALESCE(string_agg(c.club_name, ', ' ORDER BY c.club_name), '-') AS clubs
            FROM student s
            LEFT JOIN membership m ON m.student_id = s.student_id
            LEFT JOIN club c       ON c.club_id = m.club_id
            WHERE s.student_name ILIKE %s OR s.email ILIKE %s
            GROUP BY s.student_id, s.student_name, s.email
            ORDER BY s.student_name
        """, (f"%{text}%", f"%{text}%"))
        print_table(cur)


def student_activity(conn):
    text = ask("Student name: ")
    with conn.cursor() as cur:
        print("\nClubs and roles:")
        cur.execute("""
            SELECT s.student_name, c.club_name, m.join_date,
                   COALESCE(o.officer_role, 'Member') AS role
            FROM student s
            JOIN membership m   ON m.student_id = s.student_id
            JOIN club c         ON c.club_id = m.club_id
            LEFT JOIN officer o ON o.student_id = m.student_id AND o.club_id = m.club_id
            WHERE s.student_name ILIKE %s
            ORDER BY s.student_name, m.join_date
        """, (f"%{text}%",))
        print_table(cur)

        print("Event registrations:")
        cur.execute("""
            SELECT s.student_name, e.event_name, e.event_date, r.registration_date,
                   CASE WHEN r.attended IS NULL THEN 'not recorded'
                        WHEN r.attended THEN 'yes' ELSE 'no' END AS attended
            FROM student s
            JOIN registration r ON r.student_id = s.student_id
            JOIN event e        ON e.event_id = r.event_id
            WHERE s.student_name ILIKE %s
            ORDER BY s.student_name, e.event_date
        """, (f"%{text}%",))
        print_table(cur)


def club_details(conn):
    text = ask("Club name (part of it is fine): ")
    with conn.cursor() as cur:
        print("\nMembers:")
        cur.execute("""
            SELECT c.club_name, s.student_name, m.join_date,
                   COALESCE(o.officer_role, 'Member') AS role
            FROM club c
            JOIN membership m   ON m.club_id = c.club_id
            JOIN student s      ON s.student_id = m.student_id
            LEFT JOIN officer o ON o.student_id = m.student_id AND o.club_id = m.club_id
            WHERE c.club_name ILIKE %s
            ORDER BY c.club_name, (o.officer_role IS NULL), s.student_name
        """, (f"%{text}%",))
        print_table(cur)

        print("Events organized:")
        cur.execute("""
            SELECT c.club_name, e.event_name, e.event_date
            FROM club c
            JOIN event_club ec ON ec.club_id = c.club_id
            JOIN event e       ON e.event_id = ec.event_id
            WHERE c.club_name ILIKE %s
            ORDER BY c.club_name, e.event_date
        """, (f"%{text}%",))
        print_table(cur)


def search_events(conn):
    print("  1) by name\n  2) by date range\n  3) upcoming events (from today)")
    mode = ask_choice("Choose: ", {"1": "name", "2": "range", "3": "upcoming"})

    if mode == "name":
        where, params = "e.event_name ILIKE %s", (f"%{ask('Event name: ')}%",)
    elif mode == "range":
        start = ask_datetime("From date (YYYY-MM-DD): ").date()
        end = ask_datetime("To date   (YYYY-MM-DD): ").date()
        where, params = "e.event_date BETWEEN %s AND %s", (start, end)
    else:
        where, params = "e.event_date >= CURRENT_DATE", ()

    with conn.cursor() as cur:
        cur.execute(f"""
            SELECT e.event_id, e.event_name, e.event_date,
                   (SELECT string_agg(c.club_name, ', ' ORDER BY c.club_name)
                      FROM event_club ec JOIN club c ON c.club_id = ec.club_id
                     WHERE ec.event_id = e.event_id)               AS organized_by,
                   s.student_name || ' (' || o.officer_role || ')'  AS created_by,
                   (SELECT COUNT(*) FROM registration r
                     WHERE r.event_id = e.event_id)                 AS registered,
                   (SELECT COUNT(*) FROM registration r
                     WHERE r.event_id = e.event_id AND r.attended)  AS attended
            FROM event e
            JOIN officer o ON o.officer_id = e.created_by_officer_id
            JOIN student s ON s.student_id = o.student_id
            WHERE {where}
            ORDER BY e.event_date
        """, params)
        print_table(cur)


def event_registrations(conn):
    text = ask("Event name (part of it is fine): ")
    with conn.cursor() as cur:
        cur.execute("""
            SELECT e.event_name, s.student_name, s.email, r.registration_date,
                   CASE WHEN r.attended IS NULL THEN 'not recorded'
                        WHEN r.attended THEN 'yes' ELSE 'no' END AS attended
            FROM event e
            JOIN registration r ON r.event_id = e.event_id
            JOIN student s      ON s.student_id = r.student_id
            WHERE e.event_name ILIKE %s
            ORDER BY e.event_name, s.student_name
        """, (f"%{text}%",))
        print_table(cur)


def search_requests(conn):
    status = ask_choice("Status - 1) pending  2) approved  3) rejected  4) all: ",
                        {"1": "PENDING", "2": "APPROVED", "3": "REJECTED", "4": "ALL"})
    rtype = ask_choice("Type   - 1) venue  2) equipment  3) both: ",
                       {"1": "VENUE", "2": "EQUIPMENT", "3": "ALL"})
    with conn.cursor() as cur:
        cur.execute("""
            SELECT r.request_id, e.event_name, r.request_type,
                   COALESCE(v.venue_name, q.equipment_name) AS resource,
                   r.quantity, r.start_time, r.end_time,
                   COALESCE(r.decision, 'PENDING') AS status,
                   a.admin_name AS reviewed_by
            FROM request r
            JOIN event e               ON e.event_id = r.event_id
            LEFT JOIN venue v          ON v.venue_id = r.venue_id
            LEFT JOIN equipment q      ON q.equipment_id = r.equipment_id
            LEFT JOIN administrator a  ON a.admin_id = r.admin_id
            WHERE (%(status)s = 'ALL' OR COALESCE(r.decision, 'PENDING') = %(status)s)
              AND (%(rtype)s  = 'ALL' OR r.request_type = %(rtype)s)
            ORDER BY r.start_time
        """, {"status": status, "rtype": rtype})
        print_table(cur)


def venue_availability(conn):
    start = ask_datetime("Start (YYYY-MM-DD HH:MM): ")
    end = ask_datetime("End   (YYYY-MM-DD HH:MM): ")
    if end <= start:
        print("  The end must be after the start.\n")
        return
    min_cap = ask("Minimum capacity (press Enter for any): ", allow_empty=True)
    min_cap = int(min_cap) if min_cap.isdigit() else 0

    # a venue is free if no APPROVED request for it overlaps the period (BR-18)
    with conn.cursor() as cur:
        cur.execute("""
            SELECT v.venue_name, v.capacity,
                   CASE WHEN b.request_id IS NULL THEN 'free'
                        ELSE 'booked for ' || e.event_name END AS status
            FROM venue v
            LEFT JOIN request b ON b.venue_id = v.venue_id
                               AND b.decision = 'APPROVED'
                               AND b.start_time < %s AND b.end_time > %s
            LEFT JOIN event e   ON e.event_id = b.event_id
            WHERE v.capacity >= %s
            ORDER BY (b.request_id IS NOT NULL), v.capacity DESC
        """, (end, start, min_cap))
        print_table(cur)


def equipment_availability(conn):
    start = ask_datetime("Start (YYYY-MM-DD HH:MM): ")
    end = ask_datetime("End   (YYYY-MM-DD HH:MM): ")
    if end <= start:
        print("  The end must be after the start.\n")
        return

    # units left = stock - units in APPROVED requests overlapping the period (BR-19)
    with conn.cursor() as cur:
        cur.execute("""
            SELECT q.equipment_name, q.total_quantity AS in_stock,
                   COALESCE(SUM(r.quantity), 0)                    AS already_approved,
                   q.total_quantity - COALESCE(SUM(r.quantity), 0) AS available
            FROM equipment q
            LEFT JOIN request r ON r.equipment_id = q.equipment_id
                               AND r.decision = 'APPROVED'
                               AND r.start_time < %s AND r.end_time > %s
            GROUP BY q.equipment_id, q.equipment_name, q.total_quantity
            ORDER BY q.equipment_name
        """, (end, start))
        print_table(cur)


def admin_workload(conn):
    with conn.cursor() as cur:
        cur.execute("""
            SELECT a.admin_name,
                   COUNT(r.request_id)                                AS reviewed,
                   COUNT(*) FILTER (WHERE r.decision = 'APPROVED')    AS approved,
                   COUNT(*) FILTER (WHERE r.decision = 'REJECTED')    AS rejected
            FROM administrator a
            LEFT JOIN request r ON r.admin_id = a.admin_id
            GROUP BY a.admin_id, a.admin_name
            ORDER BY reviewed DESC, a.admin_name
        """)
        print_table(cur)


MENU = [
    ("Find a student (by name or email)",          search_students),
    ("Show a student's clubs and registrations",   student_activity),
    ("Show a club's members, officers and events", club_details),
    ("Find events (by name, date range, upcoming)", search_events),
    ("Who registered for an event?",               event_registrations),
    ("Venue / equipment requests by status",       search_requests),
    ("Which venues are free at a given time?",     venue_availability),
    ("How much equipment is free at a given time?", equipment_availability),
    ("How many requests did each admin review?",   admin_workload),
]


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

def connect(args):
    user = args.user or os.environ.get("PGUSER") or DB_USER
    if user in PLACEHOLDERS:
        user = ask("PostgreSQL user: ")

    password = os.environ.get("PGPASSWORD") or DB_PASSWORD
    if password in PLACEHOLDERS:
        password = getpass.getpass(f"Password for {user}: ")

    params = {
        "host": args.host or os.environ.get("PGHOST") or DB_HOST,
        "port": args.port or os.environ.get("PGPORT") or DB_PORT,
        "dbname": args.dbname or os.environ.get("PGDATABASE") or DB_NAME,
        "user": user,
        "password": password,
    }

    if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", args.schema):
        sys.exit(f"Invalid schema name: {args.schema}")
    params["options"] = f"-c search_path={args.schema}"

    conn = psycopg.connect(**params)
    conn.read_only = True     # this tool only reads, it never changes the data
    conn.autocommit = True
    return conn


def main():
    parser = argparse.ArgumentParser(description="Search the AUI club/event database.")
    parser.add_argument("-H", "--host")
    parser.add_argument("-p", "--port")
    parser.add_argument("-U", "--user")
    parser.add_argument("-d", "--dbname")
    parser.add_argument("-s", "--schema", default="public",
                        help="schema with the tables (public, or nf3 after running "
                             "Aui_normalization_pg.sql)")
    args = parser.parse_args()

    try:
        conn = connect(args)
    except psycopg.OperationalError as e:
        sys.exit(f"Could not connect: {e}")

    print(f"\nConnected to {conn.info.dbname} (schema {args.schema}).")
    with conn:
        while True:
            print("What do you want to look for?")
            for i, (label, _) in enumerate(MENU, start=1):
                print(f"  {i}) {label}")
            print("  0) Quit")
            choice = input("> ").strip()

            if choice == "0" or choice.lower() in ("q", "quit", "exit"):
                break
            if not choice.isdigit() or not 1 <= int(choice) <= len(MENU):
                print("  Please type a number from the menu.\n")
                continue
            try:
                MENU[int(choice) - 1][1](conn)
            except psycopg.Error as e:
                print(f"  Database error: {e}\n")
    print("Bye.")


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, EOFError):
        print("\nBye.")
