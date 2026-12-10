####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - web interface (Flask + psycopg)   #
# Usage:  python web_app/app.py     then open http://127.0.0.1:5000                #
####################################################################################

import os, re, secrets, socket
from datetime import datetime

import psycopg
from psycopg.rows import dict_row
from flask import Flask, render_template, request, redirect, url_for, session, flash, abort

DB_NAME      = "aui_db"                    # database with the project tables
DB_HOST      = "localhost"
PORTS_TO_TRY = list(range(5432, 5441))     # the PostgreSQL port is found automatically

# templates/ and static/ are found next to this file, wherever it is started from
app = Flask(__name__, root_path=os.path.dirname(os.path.abspath(__file__)))
app.secret_key = secrets.token_hex(32)     # signs the session cookie (new on every start)

# Logins are kept on the server, never in the browser cookie:
# the cookie only holds a random token that points to an entry here.
LOGINS = {}                                # token -> {"user", "password", "port"}


# ----------------------------------------------------------------------------------
# database connection
# ----------------------------------------------------------------------------------

def port_is_open(port):
  try:
    s = socket.create_connection((DB_HOST, port), timeout=0.2)
    s.close()
    return True
  except OSError:
    return False


def try_login(user, password):
  """Find the first port where this login works and aui_db exists.
  Returns (port, None) on success or (None, error message)."""
  problems = []
  for port in PORTS_TO_TRY:
    if not port_is_open(port):
      continue
    try:
      with psycopg.connect(host=DB_HOST, port=port, dbname=DB_NAME, user=user,
                           password=password, connect_timeout=5):
        return port, None
    except psycopg.OperationalError as e:
      text = str(e).lower()
      if "password authentication failed" in text or ("role" in text and "does not exist" in text):
        problems.append("login")
      elif "database" in text and "does not exist" in text:
        problems.append("database")
      else:
        problems.append("other")
  if not problems:
    return None, "No PostgreSQL server is running on ports 5432-5440. Start the PostgreSQL service."
  if "database" in problems:
    return None, "The login works but the database '" + DB_NAME + "' does not exist. Run the SQL scripts first (README)."
  if "login" in problems:
    return None, "Wrong user name or password."
  return None, "Could not connect to PostgreSQL."


def get_conn():
  """Open a connection with the login of the current browser session."""
  login = LOGINS.get(session.get("token"))
  if login is None:
    abort(401)
  return psycopg.connect(host=DB_HOST, port=login["port"], dbname=DB_NAME,
                         user=login["user"], password=login["password"],
                         connect_timeout=5, autocommit=True)


def query(sql, params=()):
  """Run a SELECT and return a list of rows as dictionaries."""
  with get_conn() as conn, conn.cursor(row_factory=dict_row) as cur:
    cur.execute(sql, params)
    return cur.fetchall()


def word_regex(text):
  """Regex for PostgreSQL ~*: the text at the start of a word ("aya" does not match "Rayan")."""
  text = (text or "").strip()
  if text == "":
    return ""
  pattern = re.escape(text)
  if re.match(r"\w", text):
    pattern = r"\m" + pattern
  return pattern


def parse_datetime(value, with_time=True):
  formats = ["%Y-%m-%dT%H:%M", "%Y-%m-%d %H:%M", "%Y-%m-%d"] if with_time else ["%Y-%m-%d"]
  for fmt in formats:
    try:
      return datetime.strptime((value or "").strip(), fmt)
    except ValueError:
      pass
  return None


# ----------------------------------------------------------------------------------
# security: every page needs a login; every form carries a CSRF token
# ----------------------------------------------------------------------------------

@app.before_request
def require_login():
  if request.endpoint in ("login", "static"):
    return None
  if session.get("token") not in LOGINS:
    return redirect(url_for("login"))
  if request.method == "POST" and request.form.get("csrf") != session.get("csrf"):
    abort(400)
  return None


@app.context_processor
def template_globals():
  login = LOGINS.get(session.get("token"))
  return {"csrf": session.get("csrf", ""), "login": login, "db_name": DB_NAME}


@app.errorhandler(psycopg.OperationalError)
def database_down(e):
  flash("Lost connection to the database: " + str(e).strip().splitlines()[-1], "error")
  return render_template("error.html"), 503


# ----------------------------------------------------------------------------------
# login / logout
# ----------------------------------------------------------------------------------

@app.route("/login", methods=["GET", "POST"])
def login():
  if request.method == "POST":
    user = request.form.get("user", "").strip() or "postgres"
    password = request.form.get("password", "")
    port, error = try_login(user, password)
    if error:
      flash(error, "error")
      return render_template("login.html", user=user), 401
    token = secrets.token_hex(16)
    LOGINS[token] = {"user": user, "password": password, "port": port}
    session["token"] = token
    session["csrf"] = secrets.token_hex(16)
    flash("Connected to " + DB_NAME + " as " + user + " (PostgreSQL found on port " + str(port) + ").", "ok")
    return redirect(url_for("dashboard"))
  return render_template("login.html", user="postgres")


@app.route("/logout", methods=["POST"])
def logout():
  LOGINS.pop(session.pop("token", None), None)
  session.clear()
  flash("Logged out.", "ok")
  return redirect(url_for("login"))


# ----------------------------------------------------------------------------------
# dashboard
# ----------------------------------------------------------------------------------

@app.route("/")
def dashboard():
  counts = query("""
      SELECT (SELECT COUNT(*) FROM student)      AS students,
             (SELECT COUNT(*) FROM club)         AS clubs,
             (SELECT COUNT(*) FROM event)        AS events,
             (SELECT COUNT(*) FROM registration) AS registrations,
             (SELECT COUNT(*) FROM request WHERE decision IS NULL) AS pending;
      """)[0]
  upcoming = query("""
      SELECT e.event_id, e.event_name, e.event_date, COUNT(r.student_id) AS registered
        FROM event e
        LEFT JOIN registration r ON r.event_id = e.event_id
       WHERE e.event_date >= CURRENT_DATE
       GROUP BY e.event_id, e.event_name, e.event_date
       ORDER BY e.event_date
       LIMIT 6;
      """)
  clubs = query("""
      SELECT c.club_name, COUNT(m.student_id) AS members
        FROM club c
        LEFT JOIN membership m ON m.club_id = c.club_id
       GROUP BY c.club_id, c.club_name
       ORDER BY members DESC, c.club_name;
      """)
  return render_template("dashboard.html", counts=counts, upcoming=upcoming, clubs=clubs)


# ----------------------------------------------------------------------------------
# students
# ----------------------------------------------------------------------------------

@app.route("/students")
def students():
  q = request.args.get("q", "")
  rows = query("""
      SELECT s.student_id, s.student_name, s.email, c.club_name
        FROM student s
        LEFT JOIN membership m ON m.student_id = s.student_id
        LEFT JOIN club c       ON c.club_id = m.club_id
       WHERE s.student_name ~* %s OR s.email ~* %s
       ORDER BY s.student_name, c.club_name;
      """, (word_regex(q), word_regex(q)))
  # one line per student, with all their clubs
  people = {}
  for r in rows:
    p = people.setdefault(r["student_id"], {"id": r["student_id"], "name": r["student_name"],
                                            "email": r["email"], "clubs": []})
    if r["club_name"]:
      p["clubs"].append(r["club_name"])
  return render_template("students.html", q=q, people=list(people.values()))


@app.route("/students/<int:student_id>")
def student(student_id):
  info = query("SELECT student_id, student_name, email FROM student WHERE student_id = %s;", (student_id,))
  if not info:
    abort(404)
  clubs = query("""
      SELECT c.club_id, c.club_name, m.join_date, COALESCE(o.officer_role, 'Member') AS role
        FROM membership m
        JOIN club c         ON c.club_id = m.club_id
        LEFT JOIN officer o ON o.student_id = m.student_id AND o.club_id = m.club_id
       WHERE m.student_id = %s
       ORDER BY m.join_date;
      """, (student_id,))
  regs = query("""
      SELECT e.event_id, e.event_name, e.event_date, r.registration_date, r.attended
        FROM registration r
        JOIN event e ON e.event_id = r.event_id
       WHERE r.student_id = %s
       ORDER BY e.event_date;
      """, (student_id,))
  return render_template("student.html", s=info[0], clubs=clubs, regs=regs)


# ----------------------------------------------------------------------------------
# clubs
# ----------------------------------------------------------------------------------

@app.route("/clubs")
def clubs():
  rows = query("""
      SELECT c.club_id, c.club_name,
             (SELECT COUNT(*) FROM membership m WHERE m.club_id = c.club_id) AS members,
             (SELECT COUNT(*) FROM officer o    WHERE o.club_id = c.club_id) AS officers,
             (SELECT COUNT(*) FROM event_club ec WHERE ec.club_id = c.club_id) AS events
        FROM club c
       ORDER BY c.club_name;
      """)
  return render_template("clubs.html", rows=rows)


@app.route("/clubs/<int:club_id>")
def club(club_id):
  info = query("SELECT club_id, club_name FROM club WHERE club_id = %s;", (club_id,))
  if not info:
    abort(404)
  members = query("""
      SELECT s.student_id, s.student_name, m.join_date, COALESCE(o.officer_role, 'Member') AS role
        FROM membership m
        JOIN student s      ON s.student_id = m.student_id
        LEFT JOIN officer o ON o.student_id = m.student_id AND o.club_id = m.club_id
       WHERE m.club_id = %s
       ORDER BY (o.officer_role IS NULL), s.student_name;
      """, (club_id,))
  events = query("""
      SELECT e.event_id, e.event_name, e.event_date
        FROM event_club ec
        JOIN event e ON e.event_id = ec.event_id
       WHERE ec.club_id = %s
       ORDER BY e.event_date;
      """, (club_id,))
  return render_template("club.html", c=info[0], members=members, events=events)


# ----------------------------------------------------------------------------------
# events
# ----------------------------------------------------------------------------------

@app.route("/events")
def events():
  q = request.args.get("q", "")
  start = parse_datetime(request.args.get("from"), with_time=False)
  end = parse_datetime(request.args.get("to"), with_time=False)
  if request.args.get("from") and start is None or request.args.get("to") and end is None:
    flash("Dates must be in the format YYYY-MM-DD.", "error")
  rows = query("""
      SELECT e.event_id, e.event_name, e.event_date,
             COUNT(r.student_id) AS registered,
             SUM(CASE WHEN r.attended THEN 1 ELSE 0 END) AS attended
        FROM event e
        LEFT JOIN registration r ON r.event_id = e.event_id
       WHERE e.event_name ~* %s
         AND (%s::date IS NULL OR e.event_date >= %s::date)
         AND (%s::date IS NULL OR e.event_date <= %s::date)
       GROUP BY e.event_id, e.event_name, e.event_date
       ORDER BY e.event_date;
      """, (word_regex(q), start, start, end, end))
  return render_template("events.html", rows=rows, q=q,
                         start=request.args.get("from", ""), end=request.args.get("to", ""))


@app.route("/events/<int:event_id>", methods=["GET", "POST"])
def event(event_id):
  info = query("""
      SELECT e.event_id, e.event_name, e.event_date,
             s.student_name AS creator, o.officer_role AS creator_role
        FROM event e
        JOIN officer o ON o.officer_id = e.created_by_officer_id
        JOIN student s ON s.student_id = o.student_id
       WHERE e.event_id = %s;
      """, (event_id,))
  if not info:
    abort(404)

  if request.method == "POST":                     # register a student for this event
    student_id = request.form.get("student_id", "")
    if not student_id.isdigit():
      flash("Choose a student.", "error")
    else:
      try:
        with get_conn() as conn:
          conn.execute("""
              INSERT INTO registration (student_id, event_id, registration_date, attended)
              VALUES (%s, %s, CURRENT_DATE, NULL);
              """, (int(student_id), event_id))
        flash("Student registered.", "ok")
      except psycopg.errors.UniqueViolation:
        flash("This student is already registered for this event (BR-10).", "error")
      except psycopg.errors.ForeignKeyViolation:
        flash("That student does not exist.", "error")
    return redirect(url_for("event", event_id=event_id))

  organizers = query("""
      SELECT c.club_id, c.club_name FROM event_club ec JOIN club c ON c.club_id = ec.club_id
       WHERE ec.event_id = %s ORDER BY c.club_name;
      """, (event_id,))
  regs = query("""
      SELECT s.student_id, s.student_name, r.registration_date, r.attended
        FROM registration r JOIN student s ON s.student_id = r.student_id
       WHERE r.event_id = %s ORDER BY s.student_name;
      """, (event_id,))
  reqs = query("""
      SELECT r.request_id, r.request_type, COALESCE(v.venue_name, q.equipment_name) AS resource,
             r.quantity, r.start_time, r.end_time, COALESCE(r.decision, 'PENDING') AS status
        FROM request r
        LEFT JOIN venue v     ON v.venue_id = r.venue_id
        LEFT JOIN equipment q ON q.equipment_id = r.equipment_id
       WHERE r.event_id = %s ORDER BY r.start_time;
      """, (event_id,))
  not_registered = query("""
      SELECT student_id, student_name FROM student
       WHERE student_id NOT IN (SELECT student_id FROM registration WHERE event_id = %s)
       ORDER BY student_name;
      """, (event_id,))
  return render_template("event.html", e=info[0], organizers=organizers, regs=regs,
                         reqs=reqs, not_registered=not_registered)


# ----------------------------------------------------------------------------------
# requests: list and review (approve / reject)
# ----------------------------------------------------------------------------------

@app.route("/requests")
def requests_page():
  status = request.args.get("status", "PENDING").upper()
  if status not in ("PENDING", "APPROVED", "REJECTED", "ALL"):
    status = "PENDING"
  rows = query("""
      SELECT r.request_id, e.event_id, e.event_name, r.request_type, r.request_date,
             COALESCE(v.venue_name, q.equipment_name) AS resource, r.quantity,
             r.start_time, r.end_time, COALESCE(r.decision, 'PENDING') AS status,
             a.admin_name, r.decision_date
        FROM request r
        JOIN event e              ON e.event_id = r.event_id
        LEFT JOIN venue v         ON v.venue_id = r.venue_id
        LEFT JOIN equipment q     ON q.equipment_id = r.equipment_id
        LEFT JOIN administrator a ON a.admin_id = r.admin_id
       WHERE %s = 'ALL' OR COALESCE(r.decision, 'PENDING') = %s
       ORDER BY r.start_time;
      """, (status, status))
  admins = query("SELECT admin_id, admin_name FROM administrator ORDER BY admin_name;")
  return render_template("requests.html", rows=rows, status=status, admins=admins)


@app.route("/requests/<int:request_id>/review", methods=["POST"])
def review_request(request_id):
  decision = request.form.get("decision", "")
  admin_id = request.form.get("admin_id", "")
  if decision not in ("APPROVED", "REJECTED") or not admin_id.isdigit():
    flash("Choose an administrator and a decision.", "error")
    return redirect(url_for("requests_page"))

  with get_conn() as conn:
    conn.autocommit = False                         # one transaction: check, then update
    with conn.cursor() as cur:
      cur.execute("""
          SELECT request_type, venue_id, equipment_id, quantity, start_time, end_time, decision
            FROM request WHERE request_id = %s FOR UPDATE;
          """, (request_id,))
      row = cur.fetchone()
      if row is None:
        abort(404)
      rtype, venue_id, equipment_id, quantity, start, end, current = row
      if current is not None:
        flash("Request " + str(request_id) + " was already reviewed.", "error")
        return redirect(url_for("requests_page"))

      if decision == "APPROVED" and rtype == "VENUE":
        # BR-18: no two approved bookings of the same venue may overlap
        cur.execute("""
            SELECT e.event_name FROM request r JOIN event e ON e.event_id = r.event_id
             WHERE r.venue_id = %s AND r.decision = 'APPROVED' AND r.request_id <> %s
               AND r.start_time < %s AND r.end_time > %s;
            """, (venue_id, request_id, end, start))
        clash = cur.fetchone()
        if clash:
          conn.rollback()
          flash("Cannot approve: the venue is already booked for " + clash[0] + " at that time (BR-18).", "error")
          return redirect(url_for("requests_page"))

      if decision == "APPROVED" and rtype == "EQUIPMENT":
        # BR-19: approved overlapping requests must not use more than the stock
        cur.execute("""
            SELECT q.total_quantity - COALESCE(SUM(r.quantity), 0)
              FROM equipment q
              LEFT JOIN request r ON r.equipment_id = q.equipment_id AND r.decision = 'APPROVED'
                                 AND r.start_time < %s AND r.end_time > %s
             WHERE q.equipment_id = %s
             GROUP BY q.total_quantity;
            """, (end, start, equipment_id))
        available = cur.fetchone()[0]
        if quantity > available:
          conn.rollback()
          flash("Cannot approve: only " + str(available) + " unit(s) are free at that time, "
                + str(quantity) + " requested (BR-19).", "error")
          return redirect(url_for("requests_page"))

      cur.execute("""
          UPDATE request SET decision = %s, admin_id = %s, decision_date = CURRENT_DATE
           WHERE request_id = %s;
          """, (decision, int(admin_id), request_id))
    conn.commit()
  flash("Request " + str(request_id) + " " + decision.lower() + ".", "ok")
  return redirect(url_for("requests_page"))


# ----------------------------------------------------------------------------------
# availability of venues and equipment for a time period
# ----------------------------------------------------------------------------------

@app.route("/availability")
def availability():
  start = parse_datetime(request.args.get("start"))
  end = parse_datetime(request.args.get("end"))
  venues, equipment = None, None
  if request.args.get("start") or request.args.get("end"):
    if start is None or end is None:
      flash("Give a start and an end date and time.", "error")
    elif end <= start:
      flash("The end must be after the start.", "error")
    else:
      venues = query("""
          SELECT v.venue_name, v.capacity,
                 (SELECT e.event_name FROM request r JOIN event e ON e.event_id = r.event_id
                   WHERE r.venue_id = v.venue_id AND r.decision = 'APPROVED'
                     AND r.start_time < %s AND r.end_time > %s LIMIT 1) AS booked_for
            FROM venue v
           ORDER BY v.capacity DESC;
          """, (end, start))
      equipment = query("""
          SELECT q.equipment_name, q.total_quantity,
                 q.total_quantity - COALESCE(SUM(r.quantity), 0) AS available
            FROM equipment q
            LEFT JOIN request r ON r.equipment_id = q.equipment_id AND r.decision = 'APPROVED'
                               AND r.start_time < %s AND r.end_time > %s
           GROUP BY q.equipment_id, q.equipment_name, q.total_quantity
           ORDER BY q.equipment_name;
          """, (end, start))
  return render_template("availability.html", venues=venues, equipment=equipment,
                         start=request.args.get("start", ""), end=request.args.get("end", ""))


@app.errorhandler(404)
def not_found(e):
  flash("Page not found.", "error")
  return render_template("error.html"), 404


if __name__ == "__main__":
  port = int(os.environ.get("WEB_PORT", "5000"))
  print("Open http://127.0.0.1:" + str(port) + " in your browser (Ctrl+C to stop).")
  app.run(host="127.0.0.1", port=port, debug=False)
