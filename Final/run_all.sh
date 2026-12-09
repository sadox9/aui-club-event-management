#!/usr/bin/env bash
####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - setup for macOS / Linux           #
# Usage, in a terminal:   bash run_all.sh                                          #
#                                                                                  #
# It asks only for the PostgreSQL user name and password, then:                    #
#   1. finds psql and the PostgreSQL port (5432-5440)                              #
#   2. DROPS the database aui_db and creates it again (a clean start every time)   #
#   3. runs the schema, sample data, queries and normalization scripts             #
#   4. takes the screenshots (screenshot_queries.py)                               #
#   5. offers to start the Python search program                                   #
####################################################################################

# print an error with a suggested fix, then stop with an exit code
fail() { echo; echo "ERROR: $1"; [ -n "$2" ] && echo "  Fix: $2"; exit "${3:-1}"; }
# print an OK line
ok()   { echo "    OK  $1"; }

# ---------------------------------------------------------------------------------- 1. project folder
# The folder with the .sql files: next to this script, in a parent folder (or its "Final"
# subfolder), or anywhere in Desktop, Downloads, Documents, OneDrive or the home folder.
# a folder is the project folder if it has screenshot_queries.py and Aui_schema_pg.sql
is_project() { [ -f "$1/screenshot_queries.py" ] && [ -f "$1/Aui_schema_pg.sql" ]; }
PROJECT=""
# start from this script's folder, then from the current folder, and go up one folder at a time
for start in "$(cd "$(dirname "$0")" && pwd)" "$PWD"; do
  dir="$start"
  while [ -z "$PROJECT" ] && [ -n "$dir" ]; do
    if is_project "$dir"; then PROJECT="$dir"
    elif is_project "$dir/Final"; then PROJECT="$dir/Final"; fi
    [ "$dir" = "/" ] && break
    dir="$(dirname "$dir")"
  done
  [ -n "$PROJECT" ] && break
done
if [ -z "$PROJECT" ]; then
  echo "Looking for the project folder..."
  # search those folders (8 levels deep), skipping hidden and system folders
  found="$(find "$HOME"/Desktop "$HOME"/Downloads "$HOME"/Documents "$HOME"/OneDrive* "$HOME" -maxdepth 8 \
           \( -name Library -o -name AppData -o -name node_modules -o -name '.*' \) -prune \
           -o -name screenshot_queries.py -print 2>/dev/null | head -1)"
  [ -n "$found" ] && is_project "$(dirname "$found")" && PROJECT="$(dirname "$found")"
fi
[ -n "$PROJECT" ] || fail "could not find the project folder." "extract the whole Final folder and run run_all.sh from inside it."
cd "$PROJECT" || exit 1
ok "project folder: $PROJECT"

# ---------------------------------------------------------------------------------- 2. psql
# psql on the PATH, if there is one; otherwise the usual install folders
PSQL="$(command -v psql)"
for p in "/c/Program Files/PostgreSQL"/*/bin/psql.exe /Applications/Postgres.app/Contents/Versions/*/bin/psql \
         /opt/homebrew/opt/postgresql*/bin/psql /usr/local/opt/postgresql*/bin/psql /usr/lib/postgresql/*/bin/psql; do
  [ -z "$PSQL" ] || break
  [ -x "$p" ] && PSQL="$p"
done
[ -n "$PSQL" ] || fail "psql was not found." "install PostgreSQL (macOS: Postgres.app or 'brew install postgresql'; Linux: your package manager)."
export AUI_PSQL="$PSQL"                # screenshot_queries.py uses the same psql
ok "psql: $PSQL"

# ---------------------------------------------------------------------------------- 3. login
# PGUSER and PGPASSWORD are the standard PostgreSQL variables: psql and Python read them,
# so the login is asked only once
if [ -n "$PGUSER" ] && [ -n "${PGPASSWORD+set}" ]; then
  echo "    Using PGUSER / PGPASSWORD already set in this terminal (user $PGUSER)."
else
  read -r -p "    PostgreSQL user (press Enter for postgres): " PGUSER
  PGUSER="${PGUSER:-postgres}"
  # -s hides the password while it is typed
  read -r -s -p "    Password for $PGUSER (hidden while you type): " PGPASSWORD; echo
fi
# the server is on this computer; give up after 3 seconds; read and write UTF-8
export PGUSER PGPASSWORD PGHOST=localhost PGCONNECT_TIMEOUT=3 PGCLIENTENCODING=UTF8

# ---------------------------------------------------------------------------------- 4. port
# the first PostgreSQL on ports 5432-5440 that accepts this login
PGPORT=""; wrong_login=""
for port in 5432 5433 5434 5435 5436 5437 5438 5439 5440; do
  # try to log in on this port (-w: never ask for a password); success = this is our port
  answer="$("$PSQL" -w -p "$port" -d postgres -Atc "SELECT 1" 2>&1)" && { PGPORT="$port"; break; }
  # a server answered but refused the login
  case "$answer" in *"password authentication failed"*|*"does not exist"*|*"no password supplied"*) wrong_login=yes ;; esac
done
if [ -z "$PGPORT" ]; then
  [ -n "$wrong_login" ] && fail "wrong user name or password." "run it again with the password you chose when installing PostgreSQL." 1
  fail "no PostgreSQL server is running on ports 5432-5440." "start PostgreSQL (macOS: Postgres.app or 'brew services start postgresql'; Linux: 'sudo systemctl start postgresql')." 3
fi
export PGPORT
ok "PostgreSQL found on port $PGPORT, login accepted"

# ---------------------------------------------------------------------------------- 5. database and scripts
# connect to the default database 'postgres' to drop aui_db (WITH (FORCE) closes open connections)
# and create it again empty
"$PSQL" -w -d postgres -qc "DROP DATABASE IF EXISTS aui_db WITH (FORCE);" >/dev/null 2>&1
"$PSQL" -w -d postgres -qc "CREATE DATABASE aui_db;" >/dev/null 2>&1 \
  || fail "could not drop and create aui_db." "close pgAdmin, and check that $PGUSER may create databases."
ok "aui_db dropped and created again (clean start)"

mkdir -p logs
# run one SQL script; its full output goes to logs/<script>.log; ON_ERROR_STOP stops at the first error
run_sql() {   # run_sql <file> <description>
  log="logs/${1%.sql}.log"
  if "$PSQL" -w -d aui_db -v ON_ERROR_STOP=1 -a -f "$1" > "$log" 2>&1; then
    ok "$2  ($log)"
  else
    tail -n 8 "$log"
    fail "$1 did not run correctly." "read $log."
  fi
}
run_sql Aui_schema_pg.sql        "tables created"
run_sql Aui_sample_data_pg.sql   "sample data loaded"
run_sql Aui_queries_pg.sql       "41 queries run"
run_sql Aui_normalization_pg.sql "normalization 1NF-4NF run"

# ---------------------------------------------------------------------------------- 6. screenshots
# find Python 3: python3, python or py
PYTHON=""
for name in python3 python py; do
  if command -v "$name" >/dev/null && [ "$("$name" -c 'import sys; print(sys.version_info[0])' 2>/dev/null)" = "3" ]; then
    PYTHON="$name"; break
  fi
done
[ -n "$PYTHON" ] || fail "Python 3 was not found (the database is ready)." "install Python 3 from https://www.python.org/downloads/"
# are psycopg and Pillow 12+ installed? If not, install them from requirements.txt
if ! "$PYTHON" -c "import psycopg, PIL, sys; sys.exit(int(PIL.__version__.split('.')[0]) < 12)" 2>/dev/null; then
  echo "    Installing psycopg and Pillow (first time only)..."
  "$PYTHON" -m pip install --user -q -r requirements.txt || fail "could not install the Python packages." "run: $PYTHON -m pip install -r requirements.txt"
fi
echo
echo "==> Taking the screenshots (keep this window visible)"
# -u: print at once (no buffering), so the screen is up to date when the screenshot is taken
"$PYTHON" -u screenshot_queries.py || fail "some screenshots could not be taken (see above)."

# ---------------------------------------------------------------------------------- 7. search program
echo
# ask whether to start the search program
read -r -p "Start the Python search program now? (y = yes, Enter = quit): " answer
case "$answer" in y*|Y*) echo; exec "$PYTHON" -u aui_search.py ;; esac
echo
echo "Done. Database aui_db is ready on port $PGPORT. Start the search program any time with: $PYTHON aui_search.py"
