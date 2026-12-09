####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - screenshots                       #
#                                                                                  #
# 1. For every query of Aui_queries_pg.sql: clear the terminal, run the query with  #
#    psql (the real psql output appears on screen) and take a screenshot.           #
# 2. For every option of aui_search.py: run it with an example answer and take a   #
#    screenshot.                                                                   #
#                                                                                  #
# Saved in: screenshots/<computer>_<date>_<time>/queries/     Q00 ... Q41.png      #
#           screenshots/<computer>_<date>_<time>/python_app/  option1 ... option9  #
#                                                                                  #
# Started by run_all.bat / run_all.sh (they pass the login in PGUSER, PGPASSWORD,  #
# PGPORT and psql in AUI_PSQL). Keep the terminal window visible while it runs.    #
####################################################################################

# os: files and folders      re: find 'Q12.' in the titles      sys: exit code
# time: short pauses          shutil: find psql                   socket: computer name
# getpass: user name          platform: Windows or not            subprocess: run psql and the Python program
import os, re, sys, time, shutil, socket, getpass, platform, subprocess
# datetime: the date and time in the folder name and on each screenshot
from datetime import datetime
# Pillow's ImageGrab takes the screenshots
from PIL import ImageGrab

# the folder of this file (the project folder)
HERE = os.path.dirname(os.path.abspath(__file__))
WINDOWS = platform.system() == "Windows"
# the 11 tables, counted in the first screenshot (Q00)
TABLES = ["student", "club", "membership", "officer", "event", "event_club", "registration",
          "administrator", "venue", "equipment", "request"]

# the options of aui_search.py: (file name, what it does, the answers typed)
PYTHON_RUNS = [
  ("option1_find_student",        "Find a student",                  ["1", "aya"]),
  ("option2_registrations",       "A student's event registrations", ["2", "youssef"]),
  ("option3_club_members",        "Members and officers of a club",  ["3", "debate"]),
  ("option4_club_events",         "Events organized by a club",      ["4", "music"]),
  ("option5_events_between",      "Events between two dates",        ["5", "2026-10-01", "2026-11-30"]),
  ("option6_event_registrations", "Who registered for an event",     ["6", "hack"]),
  ("option7_requests_by_status",  "Requests by status",              ["7", "pending"]),
  ("option8_free_venues",         "Free venues for a period",        ["8", "2026-12-05 15:00", "2026-12-05 16:00"]),
  ("option9_free_equipment",      "Free equipment for a period",     ["9", "2026-04-18 20:00", "2026-04-18 21:00"]),
]


def terminal_window():
  """Windows: the handle of this terminal window, so only that window is captured."""
  if not WINDOWS:
    return None                                   # macOS / Linux: the whole screen
  import ctypes
  # ctypes calls Windows directly: GetConsoleWindow gives the window this program runs in
  console = ctypes.windll.kernel32.GetConsoleWindow()
  if console and ctypes.windll.user32.IsWindowVisible(console):
    return console                                # classic console window
  return ctypes.windll.user32.GetForegroundWindow()   # Windows Terminal


def read_queries(path):
  """List of (title, sql): the title is the '-- Qn.' comment above each query."""
  # read the file line by line: comment lines give the title, the other lines build the SQL
  # until a line ends with ';'
  queries, title, sql = [], "", []
  for line in open(path, encoding="utf-8"):
    text = line.strip()
    if text.startswith("--"):
      if re.match(r"Q\d+", text.lstrip("- ")):
        title = text.lstrip("- ")
      continue
    if text:
      sql.append(line.rstrip())
    if text.endswith(";"):
      if title:
        queries.append((title, "\n".join(sql)))
      sql = []
  return queries


def main():
  # the psql program: given by run_all, or found on the PATH
  psql = os.environ.get("AUI_PSQL") or shutil.which("psql")
  if not psql:
    print("ERROR: psql was not found. Run run_all.bat / run_all.sh, which finds it for you.")
    sys.exit(1)
  if os.environ.get("PGPASSWORD") is None:        # started alone, not by run_all
    os.environ["PGUSER"] = input("PostgreSQL user (Enter for postgres): ").strip() or "postgres"
    os.environ["PGPASSWORD"] = getpass.getpass("Password: ")
  # the port found by run_all (shown on every screenshot)
  port = os.environ.get("PGPORT", "5432")

  # the new folder: screenshots/<computer>_<date>_<time>/queries and /python_app
  now = datetime.now()
  computer = socket.gethostname()
  folder = os.path.join(HERE, "screenshots", re.sub(r"\W", "_", computer) + now.strftime("_%Y-%m-%d_%H%M"))
  os.makedirs(os.path.join(folder, "queries"), exist_ok=True)
  os.makedirs(os.path.join(folder, "python_app"), exist_ok=True)
  # the line printed at the top of every screenshot: who, which computer, when
  stamp = getpass.getuser() + "@" + computer + "  " + now.strftime("%Y-%m-%d %H:%M") + "  port " + port

  print("Taking screenshots of 42 queries and of the 9 options of the Python program.")
  print("Keep this window visible; it takes about a minute and a half.")
  time.sleep(2)
  # the window to capture (None on macOS / Linux: the whole screen)
  window = terminal_window()
  # one line per screenshot, saved in summary.txt at the end
  summary = []

  def run_and_screenshot(title, command, path, answers=None):
    """Clear the terminal, run the command (its output appears on screen), take a screenshot."""
    # 1. clear the terminal and print the title and the stamp
    os.system("cls" if WINDOWS else "clear")
    print("-- " + title + "        [" + stamp + "]", flush=True)
    # 2. run the command; its output appears in this terminal (answers = what is typed into it)
    result = subprocess.run(command, input=answers, text=True)
    # 3. take the screenshot
    shot = "no screenshot"
    for attempt in range(3):                      # a grab can fail for a moment (screen locked or asleep)
      time.sleep(0.6)                             # let the window finish drawing
      try:
        (ImageGrab.grab(window=window) if window else ImageGrab.grab()).save(path)
        shot = ""
        break
      except OSError:
        pass
    # 4. note the result in the summary
    ok = "OK" if result.returncode == 0 else "ERROR"
    summary.append("  %-6s %-30s %s %s" % (ok, os.path.basename(path), title, "(" + shot + ")" if shot else ""))

  # 1. the queries, run with psql (-e prints the query before its result)
  summary.append("Queries (psql)  ->  queries/")
  counts = "\nUNION ALL ".join("SELECT '%s' AS table_name, COUNT(*) AS rows FROM %s" % (t, t) for t in TABLES) + ";"
  # Q00 counts the rows of every table, then each query of Aui_queries_pg.sql
  jobs = [("Q00. Tables of aui_db and their number of rows", counts, "Q00_database.png")]
  for title, sql in read_queries(os.path.join(HERE, "Aui_queries_pg.sql")):
    jobs.append((title, sql, "Q%02d.png" % int(re.match(r"Q(\d+)", title).group(1))))
  for title, sql, name in jobs:
    # psql options: -X no settings file, -w never ask a password, -d the database,
    # pager=off print everything at once, -e print the query, -c run this SQL
    run_and_screenshot(title, [psql, "-X", "-w", "-d", "aui_db", "-P", "pager=off", "-e", "-c", sql],
                       os.path.join(folder, "queries", name))

  # 2. every option of the Python program, with an example answer
  summary.append("")
  summary.append("Python program (aui_search.py)  ->  python_app/")
  for name, what, answers in PYTHON_RUNS:
    # run aui_search.py with the example answers, followed by q to quit
    run_and_screenshot("python aui_search.py : " + what, [sys.executable, "-u", os.path.join(HERE, "aui_search.py")],
                       os.path.join(folder, "python_app", name + ".png"), "\n".join(answers + ["q"]) + "\n")

  os.system("cls" if WINDOWS else "clear")
  # save the summary next to the screenshots and print it
  with open(os.path.join(folder, "summary.txt"), "w", encoding="utf-8") as f:
    f.write("Screenshots for aui_db\n" + stamp + "\n\n" + "\n".join(summary) + "\n")
  print("\n".join(summary))
  failed = sum(line.strip().startswith("ERROR") for line in summary)
  print("\nSaved %d screenshots in the project folder:\n  %s" % (len(jobs) + len(PYTHON_RUNS), folder))
  if failed:
    print("%d step(s) failed; see summary.txt." % failed)
  sys.exit(1 if failed else 0)


if __name__ == "__main__":
  main()
