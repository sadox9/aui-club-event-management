####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - screenshots                       #
#                                                                                  #
# 1. For every query of Aui_queries_pg.sql: clears the terminal, runs the query    #
#    with psql (the real psql output appears on screen) and takes a screenshot.    #
# 2. For every option of the Python program aui_search.py: runs it with an example #
#    answer (the answers appear as if typed) and takes a screenshot.               #
#                                                                                  #
# Everything is saved in the project, in:                                          #
#     screenshots/<computer>_<date>_<time>/queries/Q00 ... Q41.png                 #
#     screenshots/<computer>_<date>_<time>/python_app/option1 ... option9.png      #
#                                                                                  #
# Keep the terminal window visible while it runs (about a minute and a half).      #
# Started by run_all.bat / run_all.sh, which pass the login in PGUSER, PGPASSWORD,  #
# PGPORT and the psql program in AUI_PSQL. It can also be run alone:               #
#     python screenshot_queries.py                                                 #
####################################################################################

import os, re, sys, glob, time, shutil, socket, getpass, platform, subprocess
from datetime import datetime
from PIL import Image, ImageGrab

DB_NAME = "aui_db"
QUERIES_FILE = "Aui_queries_pg.sql"
HERE = os.path.dirname(os.path.abspath(__file__))
WINDOWS = platform.system() == "Windows"

# ---------------------------------------------------------------- psql
def find_psql():
  if os.environ.get("AUI_PSQL") and os.path.exists(os.environ["AUI_PSQL"]):
    return os.environ["AUI_PSQL"]
  found = shutil.which("psql")
  if found:
    return found
  patterns = [r"C:\Program Files\PostgreSQL\*\bin\psql.exe", "/Applications/Postgres.app/Contents/Versions/*/bin/psql",
              "/opt/homebrew/opt/postgresql*/bin/psql", "/usr/local/opt/postgresql*/bin/psql", "/usr/lib/postgresql/*/bin/psql"]
  for pattern in patterns:
    matches = sorted(glob.glob(pattern))
    if matches:
      return matches[-1]
  return None

# ---------------------------------------------------------------- screenshots of the terminal window
if WINDOWS:
  import ctypes
  from ctypes import wintypes
  user32, gdi32, kernel32 = ctypes.windll.user32, ctypes.windll.gdi32, ctypes.windll.kernel32
  try:
    ctypes.windll.shcore.SetProcessDpiAwareness(2)        # real pixel sizes on scaled screens
  except Exception:
    pass

  def terminal_window():
    """The window of this terminal: the classic console window, or (Windows Terminal) the active window."""
    hwnd = kernel32.GetConsoleWindow()
    if hwnd and user32.IsWindowVisible(hwnd):
      return hwnd
    return user32.GetAncestor(user32.GetForegroundWindow(), 2)

  def window_rect(hwnd):
    rect = wintypes.RECT()
    try:                                                  # bounds without the invisible resize border
      ctypes.windll.dwmapi.DwmGetWindowAttribute(hwnd, 9, ctypes.byref(rect), ctypes.sizeof(rect))
    except Exception:
      user32.GetWindowRect(hwnd, ctypes.byref(rect))
    return rect.left, rect.top, rect.right, rect.bottom

  def print_window(hwnd):
    """Capture the window with PrintWindow (works even if another window covers it)."""
    rect = wintypes.RECT(); user32.GetWindowRect(hwnd, ctypes.byref(rect))
    w, h = rect.right - rect.left, rect.bottom - rect.top
    if w <= 0 or h <= 0:
      return None
    hdc = user32.GetWindowDC(hwnd); mdc = gdi32.CreateCompatibleDC(hdc)
    bmp = gdi32.CreateCompatibleBitmap(hdc, w, h); gdi32.SelectObject(mdc, bmp)
    ok = user32.PrintWindow(hwnd, mdc, 2)                 # PW_RENDERFULLCONTENT
    class BITMAPINFOHEADER(ctypes.Structure):
      _fields_ = [("biSize", wintypes.DWORD), ("biWidth", wintypes.LONG), ("biHeight", wintypes.LONG),
                  ("biPlanes", wintypes.WORD), ("biBitCount", wintypes.WORD), ("biCompression", wintypes.DWORD),
                  ("biSizeImage", wintypes.DWORD), ("biXPelsPerMeter", wintypes.LONG), ("biYPelsPerMeter", wintypes.LONG),
                  ("biClrUsed", wintypes.DWORD), ("biClrImportant", wintypes.DWORD)]
    bi = BITMAPINFOHEADER(ctypes.sizeof(BITMAPINFOHEADER), w, -h, 1, 32, 0, 0, 0, 0, 0, 0)
    buf = ctypes.create_string_buffer(w * h * 4)
    gdi32.GetDIBits(mdc, bmp, 0, h, buf, ctypes.byref(bi), 0)
    gdi32.DeleteObject(bmp); gdi32.DeleteDC(mdc); user32.ReleaseDC(hwnd, hdc)
    if not ok:
      return None
    img = Image.frombuffer("RGB", (w, h), buf, "raw", "BGRX", 0, 1)
    # crop the invisible border so the image matches what is seen on screen
    l, t, r, b = window_rect(hwnd)
    return img.crop((l - rect.left, t - rect.top, r - rect.left, b - rect.top))

  def capture(hwnd):
    img = print_window(hwnd)
    if img is None or img.convert("L").getextrema()[1] < 30:     # blank: fall back to the screen pixels
      user32.SetForegroundWindow(hwnd); time.sleep(0.2)
      img = ImageGrab.grab(bbox=window_rect(hwnd), all_screens=True)
    return img
else:
  def terminal_window():
    return None

  def capture(_):
    """macOS and Linux: a screenshot of the whole screen, with the terminal in front."""
    return ImageGrab.grab()

def clear_screen():
  os.system("cls" if WINDOWS else "clear")

# ---------------------------------------------------------------- read the queries
def read_queries(path):
  """Split the file into (title, sql). The title is the '-- Qn.' comment above each query."""
  queries, title, sql = [], "", []
  for line in open(path, encoding="utf-8"):
    stripped = line.strip()
    if stripped.startswith("--"):
      text = stripped.lstrip("-").strip()
      if re.match(r"Q\d+", text):
        title = text
      continue
    if stripped:
      sql.append(line.rstrip())
    if stripped.endswith(";"):
      if title:
        queries.append((title, "\n".join(sql)))
      sql = []
  return queries

# ---------------------------------------------------------------- Python program options
# (file name, what the option does, the answers typed into aui_search.py)
PYTHON_RUNS = [
  ("option1_find_student",        "Find a student",                    ["1", "aya"]),
  ("option2_registrations",       "A student's event registrations",   ["2", "youssef"]),
  ("option3_club_members",        "Members and officers of a club",    ["3", "debate"]),
  ("option4_club_events",         "Events organized by a club",        ["4", "music"]),
  ("option5_events_between",      "Events between two dates",          ["5", "2026-10-01", "2026-11-30"]),
  ("option6_event_registrations", "Who registered for an event",       ["6", "hack"]),
  ("option7_requests_by_status",  "Requests by status",                ["7", "pending"]),
  ("option8_free_venues",         "Free venues for a period",          ["8", "2026-12-05 15:00", "2026-12-05 16:00"]),
  ("option9_free_equipment",      "Free equipment for a period",       ["9", "2026-04-18 20:00", "2026-04-18 21:00"]),
]

# ---------------------------------------------------------------- main
def take(hwnd, path):
  time.sleep(0.6)
  try:
    capture(hwnd).save(path)
    return "saved"
  except Exception as e:
    return "no screenshot (" + str(e) + ")"

def main():
  psql = find_psql()
  if not psql:
    print("ERROR: psql was not found. Run run_all.bat / run_all.sh, which finds it for you.")
    sys.exit(1)
  if os.environ.get("PGPASSWORD") is None:
    os.environ["PGUSER"] = os.environ.get("PGUSER") or input("PostgreSQL user (Enter for postgres): ").strip() or "postgres"
    os.environ["PGPASSWORD"] = getpass.getpass("Password: ")
  os.environ.setdefault("PGHOST", "localhost")
  port = os.environ.get("PGPORT", "5432")

  computer = socket.gethostname()
  now = datetime.now()
  run = "%s_%s" % (re.sub(r"[^A-Za-z0-9_-]", "_", computer), now.strftime("%Y-%m-%d_%H%M"))
  folder = os.path.join(HERE, "screenshots", run)
  queries_dir, python_dir = os.path.join(folder, "queries"), os.path.join(folder, "python_app")
  os.makedirs(queries_dir, exist_ok=True); os.makedirs(python_dir, exist_ok=True)
  stamp = "%s@%s  %s  port %s" % (getpass.getuser(), computer, now.strftime("%Y-%m-%d %H:%M"), port)

  queries = read_queries(os.path.join(HERE, QUERIES_FILE))
  print("Taking %d query screenshots and %d screenshots of the Python program." % (len(queries) + 1, len(PYTHON_RUNS)))
  print("Keep this window visible; it takes about a minute and a half.")
  time.sleep(2)
  hwnd = terminal_window()

  # 1. the queries, run with psql
  base = [psql, "-X", "-w", "-d", DB_NAME, "-P", "pager=off"]
  counts = ("SELECT 'student' AS table_name, COUNT(*) AS rows FROM student UNION ALL SELECT 'club', COUNT(*) FROM club "
            "UNION ALL SELECT 'membership', COUNT(*) FROM membership UNION ALL SELECT 'officer', COUNT(*) FROM officer "
            "UNION ALL SELECT 'event', COUNT(*) FROM event UNION ALL SELECT 'event_club', COUNT(*) FROM event_club "
            "UNION ALL SELECT 'registration', COUNT(*) FROM registration UNION ALL SELECT 'administrator', COUNT(*) FROM administrator "
            "UNION ALL SELECT 'venue', COUNT(*) FROM venue UNION ALL SELECT 'equipment', COUNT(*) FROM equipment "
            "UNION ALL SELECT 'request', COUNT(*) FROM request;")
  jobs = [("Q00. Tables of " + DB_NAME + " and their number of rows", counts, "Q00_database.png")]
  jobs += [(t, q, "Q%02d.png" % int(re.match(r"Q(\d+)", t).group(1))) for t, q in queries]
  summary, failed = ["Queries (psql)  ->  queries/"], 0
  for title, sql, name in jobs:
    clear_screen()
    print("-- " + title + "        [" + stamp + "]", flush=True)
    code = subprocess.call(base + ["-e", "-c", sql])
    sys.stdout.flush()
    shot = take(hwnd, os.path.join(queries_dir, name))
    failed += code != 0
    summary.append("  %-6s %-30s %s  %s" % ("OK" if code == 0 else "ERROR", name, shot, title))

  # 2. every option of the Python program, with an example answer
  summary.append("")
  summary.append("Python program (aui_search.py)  ->  python_app/")
  program = os.path.join(HERE, "aui_search.py")
  for name, what, answers in PYTHON_RUNS:
    clear_screen()
    print("-- python aui_search.py : " + what + "        [" + stamp + "]", flush=True)
    result = subprocess.run([sys.executable, "-u", program], input="\n".join(answers + ["q"]) + "\n", text=True)
    sys.stdout.flush()
    shot = take(hwnd, os.path.join(python_dir, name + ".png"))
    failed += result.returncode != 0
    summary.append("  %-6s %-30s %s  %s" % ("OK" if result.returncode == 0 else "ERROR", name + ".png", shot, what))

  clear_screen()
  with open(os.path.join(folder, "summary.txt"), "w", encoding="utf-8") as f:
    f.write("Screenshots for %s\n%s\n\n%s\n" % (DB_NAME, stamp, "\n".join(summary)))
  print("\n".join(summary))
  total = sum(1 for line in summary if " saved " in line)
  print("\nSaved %d screenshots in the project folder:\n  %s" % (total, folder))
  if failed:
    print("%d step(s) failed; see summary.txt." % failed)
  sys.exit(1 if failed else 0)

if __name__ == "__main__":
  main()
