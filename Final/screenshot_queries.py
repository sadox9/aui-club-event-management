####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - query screenshots                 #
#                                                                                  #
# Runs every query of Aui_queries_pg.sql on the database aui_db and saves one      #
# image per query (the SQL and its result, like psql shows it) in a new folder:    #
#     screenshots_<computer>_<date>_<time>/                                        #
# Each image is stamped with the computer name, the user and the time it was run.  #
#                                                                                  #
# Started by run_all.sh / run_all.bat, which pass the login in PGUSER, PGPASSWORD  #
# and PGPORT. It can also be run alone:  python screenshot_queries.py              #
####################################################################################

import os, re, sys, socket, getpass, platform
from datetime import datetime
import psycopg
from PIL import Image, ImageDraw, ImageFont

DB_NAME = "aui_db"
QUERIES_FILE = "Aui_queries_pg.sql"
MAX_ROWS = 40            # rows shown per image (the rest is counted)
MAX_CELL = 45            # characters shown per cell
WIDTH = 1700

HERE = os.path.dirname(os.path.abspath(__file__))

# ---------------------------------------------------------------- fonts (Windows, macOS, Linux)
def load_font(size, bold=False):
  names = (["consolab.ttf", "Menlo.ttc", "DejaVuSansMono-Bold.ttf", "LiberationMono-Bold.ttf"] if bold else
           ["consola.ttf", "Menlo.ttc", "DejaVuSansMono.ttf", "LiberationMono-Regular.ttf"])
  folders = [r"C:\Windows\Fonts", "/System/Library/Fonts", "/Library/Fonts",
             "/usr/share/fonts/truetype/dejavu", "/usr/share/fonts/TTF", "/usr/share/fonts/truetype/liberation",
             "/usr/share/fonts/dejavu-sans-mono-fonts", "/usr/share/fonts/liberation-mono"]
  for name in names:
    for folder in folders:
      path = os.path.join(folder, name)
      if os.path.exists(path):
        return ImageFont.truetype(path, size)
  try:
    return ImageFont.load_default(size)        # Pillow 10.1 and newer
  except TypeError:
    return ImageFont.load_default()

FONT = load_font(20)
BOLD = load_font(22, bold=True)
SMALL = load_font(17)
LINE = 27

BG, BAR, SQL_BG = (18, 19, 23), (36, 38, 46), (28, 30, 36)
WHITE, GREY, GREEN, YELLOW, RED = (235, 235, 235), (140, 145, 155), (110, 220, 120), (255, 214, 90), (255, 110, 110)

# ---------------------------------------------------------------- read the queries
def read_queries(path):
  """Split the file into (title, notes, sql). The title is the '-- Qn.' comment above each query."""
  queries, title, notes, sql = [], "", [], []
  for line in open(path, encoding="utf-8"):
    stripped = line.strip()
    if stripped.startswith("--"):
      text = stripped.lstrip("-").strip()
      if re.match(r"Q\d+", text):
        title, notes = text, []
      elif text and not sql and title:
        notes.append(text)
      continue
    if stripped:
      sql.append(line.rstrip())
    if stripped.endswith(";"):
      if title:
        queries.append((title, notes, "\n".join(sql)))
      sql, notes = [], []
  return queries

# ---------------------------------------------------------------- psql-style table
def as_table(columns, rows):
  def cell(v):
    s = "" if v is None else str(v)
    return s if len(s) <= MAX_CELL else s[:MAX_CELL - 1] + "…"
  shown = [[cell(v) for v in r] for r in rows[:MAX_ROWS]]
  widths = [max([len(c)] + [len(r[i]) for r in shown]) for i, c in enumerate(columns)]
  lines = [" " + " | ".join(c.center(widths[i]) for i, c in enumerate(columns)),
           "-" + "-+-".join("-" * w for w in widths) + "-"]
  for r in shown:
    lines.append(" " + " | ".join(r[i].ljust(widths[i]) for i in range(len(columns))))
  if len(rows) > MAX_ROWS:
    lines.append(" ... and %d more row(s)" % (len(rows) - MAX_ROWS))
  lines.append("(%d row%s)" % (len(rows), "" if len(rows) == 1 else "s"))
  return lines

def wrap(text, width):
  out = []
  for line in text.split("\n"):
    while len(line) > width:
      cut = line.rfind(" ", 0, width)
      cut = cut if cut > 20 else width
      out.append(line[:cut]); line = "    " + line[cut:].lstrip()
    out.append(line)
  return out

# ---------------------------------------------------------------- one image
def save_image(path, header, stamp, notes, sql, result_lines, error=None):
  chars = (WIDTH - 80) // 11
  sql_lines = wrap(sql, chars)
  note_lines = [l for n in notes for l in wrap(n, chars)]
  result_lines = [l for r in result_lines for l in wrap(r, chars)] if not error else wrap("ERROR: " + error, chars)
  height = 70 + 20 + len(note_lines) * LINE + 30 + len(sql_lines) * LINE + 30 + len(result_lines) * LINE + 50
  img = Image.new("RGB", (WIDTH, height), BG)
  d = ImageDraw.Draw(img)
  d.rectangle([0, 0, WIDTH, 60], fill=BAR)
  for i, c in enumerate([(255, 95, 86), (255, 189, 46), (39, 201, 63)]):
    d.ellipse([20 + i * 28, 22, 36 + i * 28, 38], fill=c)
  d.text((120, 18), header, font=BOLD, fill=WHITE)
  d.text((WIDTH - 20, 20), stamp, font=SMALL, fill=GREY, anchor="ra")
  y = 80
  for l in note_lines:
    d.text((40, y), "-- " + l, font=FONT, fill=GREY); y += LINE
  y += 10
  d.rectangle([24, y - 8, WIDTH - 24, y + len(sql_lines) * LINE + 8], fill=SQL_BG)
  for l in sql_lines:
    d.text((40, y), l, font=FONT, fill=YELLOW); y += LINE
  y += 30
  for l in result_lines:
    d.text((40, y), l, font=FONT, fill=RED if error else (GREEN if l.startswith("(") else WHITE)); y += LINE
  img.save(path)

# ---------------------------------------------------------------- main
def main():
  user = os.environ.get("PGUSER") or "postgres"
  password = os.environ.get("PGPASSWORD")
  if password is None:
    password = getpass.getpass("Password for PostgreSQL user " + user + ": ")
  port = os.environ.get("PGPORT") or "5432"
  host = os.environ.get("PGHOST") or "localhost"

  try:
    conn = psycopg.connect(host=host, port=port, dbname=DB_NAME, user=user, password=password,
                           autocommit=True, connect_timeout=5)
  except psycopg.OperationalError as e:
    print("ERROR: cannot connect to " + DB_NAME + " on port " + str(port) + ":", str(e).strip().splitlines()[-1])
    sys.exit(1)

  computer = socket.gethostname()
  now = datetime.now()
  folder = os.path.join(HERE, "screenshots_%s_%s" % (re.sub(r"[^A-Za-z0-9_-]", "_", computer), now.strftime("%Y-%m-%d_%H%M")))
  os.makedirs(folder, exist_ok=True)
  stamp = "%s@%s · %s · %s · port %s" % (getpass.getuser(), computer, platform.system(), now.strftime("%Y-%m-%d %H:%M"), port)

  queries = read_queries(os.path.join(HERE, QUERIES_FILE))
  summary = []
  with conn, conn.cursor() as cur:
    cur.execute("SELECT version();")
    version = cur.fetchone()[0].split(",")[0]
    counts = []
    for table in ["student", "club", "membership", "officer", "event", "event_club", "registration",
                  "administrator", "venue", "equipment", "request"]:
      cur.execute("SELECT COUNT(*) FROM " + table + ";")
      counts.append((table, cur.fetchone()[0]))
    save_image(os.path.join(folder, "Q00_database.png"), "Database " + DB_NAME + " - tables and row counts", stamp,
               [version], "SELECT COUNT(*) FROM <each table>;", as_table(["table", "rows"], counts))

    for n, (title, notes, sql) in enumerate(queries, 1):
      number = re.match(r"Q(\d+)", title).group(1)
      path = os.path.join(folder, "Q%02d.png" % int(number))
      try:
        cur.execute(sql)
        rows = cur.fetchall() if cur.description else []
        cols = [c.name for c in cur.description] if cur.description else []
        save_image(path, title, stamp, notes, sql, as_table(cols, rows))
        summary.append("OK     %-5s %4d row(s)  %s" % ("Q" + number, len(rows), title))
      except psycopg.Error as e:
        save_image(path, title, stamp, notes, sql, [], error=str(e).strip().splitlines()[0])
        summary.append("ERROR  %-5s %s" % ("Q" + number, str(e).strip().splitlines()[0]))
      print("  %s" % summary[-1])

  with open(os.path.join(folder, "summary.txt"), "w", encoding="utf-8") as f:
    f.write("Query screenshots for %s\n%s\n\n" % (DB_NAME, stamp))
    f.write("\n".join(summary) + "\n")
  errors = sum(1 for s in summary if s.startswith("ERROR"))
  print("\nSaved %d query images (+ Q00_database.png) in:\n  %s" % (len(queries), folder))
  if errors:
    print("%d query(s) failed; see summary.txt." % errors)
  sys.exit(1 if errors else 0)

if __name__ == "__main__":
  main()
