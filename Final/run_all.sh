#!/usr/bin/env bash
####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - setup for macOS / Linux           #
# (also works in Git Bash on Windows; on Windows the easiest is run_all.bat)       #
#                                                                                  #
# Usage, in a terminal opened in this folder:   bash run_all.sh                    #
#                                                                                  #
# It asks only for the PostgreSQL user name and password, then:                    #
#   1. finds psql and the PostgreSQL port (5432-5440)                              #
#   2. DROPS the database aui_db and creates it again (a clean start every time)   #
#   3. runs the schema, sample data, queries and normalization scripts             #
#   4. saves an image of every query and its result in screenshots_<pc>_<date>/    #
#   5. offers to start the Python search program                                   #
####################################################################################

DB_NAME="aui_db"
PORTS="5432 5433 5434 5435 5436 5437 5438 5439 5440"

step() { echo; echo "==> $*"; }
ok()   { echo "    OK  $*"; }
fail() { echo; echo "ERROR: $1"; [ -n "${2:-}" ] && echo "  Fix: $2"; echo; exit "${3:-1}"; }

echo "AUI Club, Event & Facility Management System - setup, run and screenshots"

# ---------------------------------------------------------------------------------- project folder
# The folder with all these files. Looked for next to this script, in the current folder, in every
# parent folder (and its "Final" subfolder), then in Desktop, Downloads, Documents, OneDrive and the home folder.
NEEDED="Aui_schema_pg.sql Aui_sample_data_pg.sql Aui_queries_pg.sql Aui_normalization_pg.sql aui_search.py screenshot_queries.py requirements.txt"
is_project() { for f in $NEEDED; do [ -f "$1/$f" ] || return 1; done; return 0; }
find_upwards() {
  d="$1"
  while [ -n "$d" ]; do
    is_project "$d" && { echo "$d"; return 0; }
    is_project "$d/Final" && { echo "$d/Final"; return 0; }
    [ "$d" = "/" ] && break
    d="$(dirname "$d")"
  done
  return 1
}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT="$(find_upwards "$SCRIPT_DIR" || find_upwards "$PWD")"
if [ -z "$PROJECT" ]; then
  echo "Looking for the project folder (this can take a few seconds)..."
  while IFS= read -r f; do
    candidate="$(dirname "$f")"
    if is_project "$candidate"; then PROJECT="$candidate"; break; fi
  done < <(find "$HOME"/Desktop "$HOME"/Downloads "$HOME"/Documents "$HOME"/OneDrive*/Desktop "$HOME"/OneDrive*/Documents \
             "$HOME"/OneDrive* "$HOME" -maxdepth 8 \
             \( -name AppData -o -name node_modules -o -name .git -o -name Library -o -name '.*' \) -prune \
             -o -name screenshot_queries.py -print 2>/dev/null)
fi
[ -n "$PROJECT" ] || fail "could not find the project folder (the .sql files, aui_search.py and screenshot_queries.py)." \
  "extract the whole Final folder and run run_all.sh from inside it."
cd "$PROJECT" || fail "cannot open $PROJECT"
ok "project folder: $PROJECT"

# ---------------------------------------------------------------------------------- psql
step "Looking for psql (PostgreSQL)"
PSQL="$(command -v psql 2>/dev/null)"
if [ -z "$PSQL" ]; then
  for p in "/c/Program Files/PostgreSQL"/*/bin/psql.exe \
           "/Applications/Postgres.app/Contents/Versions"/*/bin/psql \
           /opt/homebrew/opt/postgresql*/bin/psql /usr/local/opt/postgresql*/bin/psql \
           /opt/homebrew/bin/psql /usr/local/bin/psql /usr/lib/postgresql/*/bin/psql; do
    [ -x "$p" ] && PSQL="$p"
  done
fi
[ -n "$PSQL" ] || fail "psql was not found." "install PostgreSQL (macOS: Postgres.app or 'brew install postgresql'; Linux: your package manager)."
ok "psql: $PSQL ($("$PSQL" --version 2>/dev/null | head -1))"
export AUI_PSQL="$PSQL"                  # used by screenshot_queries.py

# ---------------------------------------------------------------------------------- login
step "Log in to PostgreSQL"
if [ -n "${PGUSER:-}" ] && [ -n "${PGPASSWORD+x}" ]; then
  echo "    Using PGUSER / PGPASSWORD already set in this terminal (user $PGUSER)."
else
  read -r -p "    PostgreSQL user (press Enter for postgres): " PGUSER
  [ -z "$PGUSER" ] && PGUSER="postgres"
  read -r -s -p "    Password for $PGUSER (hidden while you type): " PGPASSWORD
  echo
fi
export PGUSER PGPASSWORD
export PGHOST="localhost" PGCONNECT_TIMEOUT=3 PGCLIENTENCODING=UTF8

# ---------------------------------------------------------------------------------- port
step "Looking for PostgreSQL on ports 5432-5440"
PGPORT=""; login_failed=""
for p in $PORTS; do
  err="$("$PSQL" -w -p "$p" -d postgres -Atc "SELECT 1" 2>&1 >/dev/null)"
  if [ $? -eq 0 ]; then PGPORT="$p"; break; fi
  case "$err" in
    *"password authentication failed"*|*"role"*"does not exist"*|*"no password supplied"*) login_failed="$login_failed $p" ;;
  esac
done
if [ -z "$PGPORT" ]; then
  [ -n "$login_failed" ] && fail "wrong user name or password (PostgreSQL found on port:$login_failed)." \
    "run it again with the password you chose when installing PostgreSQL." 1
  fail "no PostgreSQL server is running on ports 5432-5440." \
    "start PostgreSQL (macOS: open Postgres.app or 'brew services start postgresql'; Linux: 'sudo systemctl start postgresql')." 3
fi
export PGPORT
ok "PostgreSQL found on port $PGPORT, login accepted"

# ---------------------------------------------------------------------------------- drop and create
step "Dropping and creating the database $DB_NAME"
"$PSQL" -w -d postgres -qc "DROP DATABASE IF EXISTS $DB_NAME WITH (FORCE);" >/dev/null 2>&1 \
  || fail "could not drop $DB_NAME." "close pgAdmin or any program connected to $DB_NAME, and check that $PGUSER may drop databases."
"$PSQL" -w -d postgres -qc "CREATE DATABASE $DB_NAME;" >/dev/null 2>&1 \
  || fail "could not create $DB_NAME." "check that user $PGUSER may create databases."
ok "$DB_NAME dropped and created again (clean start)"

# ---------------------------------------------------------------------------------- SQL scripts
step "Running the SQL scripts (full output in the logs folder)"
mkdir -p logs
run_sql() {   # run_sql <file> <log name> <description>
  if "$PSQL" -w -d "$DB_NAME" -v ON_ERROR_STOP=1 -a -f "$1" > "logs/$2" 2>&1; then
    ok "$3  (logs/$2)"
  else
    echo "    FAILED  $3. Last lines of logs/$2:"
    tail -n 8 "logs/$2" | sed 's/^/        /'
    fail "$1 did not run correctly." "read logs/$2."
  fi
}
run_sql Aui_schema_pg.sql        1_schema.log        "tables created"
run_sql Aui_sample_data_pg.sql   2_sample_data.log   "sample data loaded"
run_sql Aui_queries_pg.sql       3_queries.log       "41 queries run"
run_sql Aui_normalization_pg.sql 4_normalization.log "normalization 1NF-4NF run"

# ---------------------------------------------------------------------------------- Python
step "Taking a screenshot of every query and its result (keep this window visible)"
PYTHON=""
for c in python3 python py; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c "import sys; sys.exit(sys.version_info[0] != 3)" >/dev/null 2>&1; then
    PYTHON="$c"; break
  fi
done
[ -n "$PYTHON" ] || fail "Python 3 was not found, so the screenshots were not made (the database is ready)." \
  "install Python 3 from https://www.python.org/downloads/ and run this again."
if ! "$PYTHON" -c "import psycopg, PIL" >/dev/null 2>&1; then
  echo "    Installing psycopg and Pillow (first time only)..."
  "$PYTHON" -m pip install --user -q -r requirements.txt \
    || fail "could not install the Python packages." "run: $PYTHON -m pip install -r requirements.txt"
fi
"$PYTHON" -u screenshot_queries.py || fail "some query images could not be made (see the messages above)."

# ---------------------------------------------------------------------------------- search program
echo
read -r -p "Start the Python search program now? (y = yes, Enter = quit): " answer
case "$answer" in
  y|Y|yes|YES) echo; exec "$PYTHON" -u aui_search.py ;;
esac
echo
echo "Done. Database $DB_NAME is ready on port $PGPORT. Start the search program any time with: $PYTHON aui_search.py"
