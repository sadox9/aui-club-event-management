#!/usr/bin/env bash
####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - run everything with one login     #
#                                                                                  #
# Usage (Windows: run it in Git Bash; macOS / Linux: run it in Terminal):          #
#     bash run_all.sh                                                              #
#                                                                                  #
# It only asks for the PostgreSQL user name and password, then:                    #
#   1. finds the project files on this computer                                    #
#   2. finds psql (the PostgreSQL command line program)                            #
#   3. finds the PostgreSQL port by itself (5432-5440)                             #
#   4. creates the database aui_db if it does not exist                            #
#   5. runs the schema, sample data, queries and normalization scripts             #
#   6. checks the data, then starts the Python search tool                         #
####################################################################################

DB_NAME="aui_db"
PORTS="5432 5433 5434 5435 5436 5437 5438 5439 5440"
REQUIRED_FILES="Aui_schema_pg.sql Aui_sample_data_pg.sql Aui_queries_pg.sql
Submission2_Normalization/Aui_normalization_pg.sql Submission2_Normalization/aui_search.py
Submission2_Normalization/requirements.txt"

step() { echo; echo "==> $*"; }
ok()   { echo "    OK  $*"; }
fail() { echo; echo "ERROR: $1"; [ -n "${2:-}" ] && echo "  Fix: $2"; echo; exit "${3:-1}"; }

echo "AUI Club, Event & Facility Management System - setup and run"

# ----------------------------------------------------------------------------------
# 1. find the project folder (the folder that has all the project files)
# ----------------------------------------------------------------------------------
step "Looking for the project files"

has_all_files() {
  for f in $REQUIRED_FILES; do
    [ -f "$1/$f" ] || return 1
  done
  return 0
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT=""
for candidate in "$SCRIPT_DIR" "$PWD"; do
  if has_all_files "$candidate"; then PROJECT="$candidate"; break; fi
done

if [ -z "$PROJECT" ]; then
  echo "    Not next to this script; searching your home folder (this can take a minute)..."
  while IFS= read -r schema; do
    candidate="$(dirname "$schema")"
    if has_all_files "$candidate"; then PROJECT="$candidate"; break; fi
  done < <(find "$HOME" -maxdepth 8 \( -name AppData -o -name node_modules -o -name .git \
             -o -name Library -o -name '.*' \) -prune -o -name Aui_schema_pg.sql -print 2>/dev/null)
fi

[ -n "$PROJECT" ] || fail "could not find the project files (Aui_schema_pg.sql and the others)." \
  "unzip the project, put run_all.sh in the same folder as Aui_schema_pg.sql, and run it again."
ok "project folder: $PROJECT"
cd "$PROJECT" || fail "cannot open $PROJECT"

# ----------------------------------------------------------------------------------
# 2. find psql
# ----------------------------------------------------------------------------------
step "Looking for psql (PostgreSQL)"

PSQL="$(command -v psql 2>/dev/null)"
if [ -z "$PSQL" ]; then
  # usual install folders: Windows (Git Bash), macOS (Postgres.app, Homebrew), Linux
  for p in "/c/Program Files/PostgreSQL"/*/bin/psql.exe \
           "/Applications/Postgres.app/Contents/Versions"/*/bin/psql \
           /opt/homebrew/opt/postgresql*/bin/psql /usr/local/opt/postgresql*/bin/psql \
           /usr/lib/postgresql/*/bin/psql; do
    [ -x "$p" ] && PSQL="$p"        # the last match is the newest version
  done
fi
[ -n "$PSQL" ] || fail "psql was not found." \
  "install PostgreSQL (README section 2), or add its bin folder to your PATH."
ok "psql: $PSQL ($("$PSQL" --version 2>/dev/null | head -1))"

# ----------------------------------------------------------------------------------
# 3. the only questions: user name and password
# ----------------------------------------------------------------------------------
step "Log in to PostgreSQL"

read -r -p "    PostgreSQL user (press Enter for postgres): " PGUSER
[ -z "$PGUSER" ] && PGUSER="postgres"
read -r -s -p "    Password for $PGUSER (hidden while you type): " PGPASSWORD
echo
export PGUSER PGPASSWORD
export PGHOST="localhost" PGCONNECT_TIMEOUT=3

# ----------------------------------------------------------------------------------
# 4. find the port: the first PostgreSQL that accepts this login
# ----------------------------------------------------------------------------------
step "Looking for PostgreSQL on ports 5432-5440"

PGPORT=""
login_failed=""
for p in $PORTS; do
  err="$("$PSQL" -w -p "$p" -d postgres -Atc "SELECT 1" 2>&1 >/dev/null)"
  if [ $? -eq 0 ]; then
    PGPORT="$p"
    break
  fi
  case "$err" in
    *"password authentication failed"*|*"role"*"does not exist"*) login_failed="$login_failed $p" ;;
  esac
done

if [ -z "$PGPORT" ]; then
  if [ -n "$login_failed" ]; then
    fail "wrong user name or password (PostgreSQL found on port:$login_failed)." \
      "run the script again and type the password you chose when installing PostgreSQL." 1
  fi
  fail "no PostgreSQL server is running on ports 5432-5440." \
    "start the PostgreSQL service (Windows: Start menu > Services > postgresql-x64-...)." 3
fi
export PGPORT
ok "PostgreSQL found on port $PGPORT, login accepted"

# ----------------------------------------------------------------------------------
# 5. create the database if needed, then run the SQL scripts
# ----------------------------------------------------------------------------------
step "Database $DB_NAME"

exists="$("$PSQL" -w -d postgres -Atc "SELECT 1 FROM pg_database WHERE datname = '$DB_NAME'")"
if [ "$exists" = "1" ]; then
  ok "already exists (its tables are recreated by the schema script)"
else
  "$PSQL" -w -d postgres -qc "CREATE DATABASE $DB_NAME;" \
    || fail "could not create the database $DB_NAME." "check that user $PGUSER may create databases."
  ok "created"
fi

step "Running the SQL scripts (full output saved in the logs folder)"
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

run_sql Aui_schema_pg.sql                                   1_schema.log         "tables created"
run_sql Aui_sample_data_pg.sql                              2_sample_data.log    "sample data loaded"
run_sql Aui_queries_pg.sql                                  3_queries.log        "41 queries run"
run_sql Submission2_Normalization/Aui_normalization_pg.sql  4_normalization.log  "normalization 1NF-4NF run"

# ----------------------------------------------------------------------------------
# 6. check the data
# ----------------------------------------------------------------------------------
step "Checking the data"
"$PSQL" -w -d "$DB_NAME" -At -F ' ' -c "
  SELECT 'students:', COUNT(*) FROM student UNION ALL
  SELECT 'clubs:', COUNT(*) FROM club UNION ALL
  SELECT 'events:', COUNT(*) FROM event UNION ALL
  SELECT 'registrations:', COUNT(*) FROM registration UNION ALL
  SELECT 'requests:', COUNT(*) FROM request;" | sed 's/^/    /'

# ----------------------------------------------------------------------------------
# 7. start the Python search tool (installs psycopg the first time)
# ----------------------------------------------------------------------------------
step "Starting the Python search tool"

PYTHON=""
for c in python3 python py; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c "import sys; sys.exit(sys.version_info[0] != 3)" >/dev/null 2>&1; then
    PYTHON="$c"; break
  fi
done
if [ -z "$PYTHON" ]; then
  echo "    Python 3 was not found, so the search tool was not started."
  echo "    The database is ready. Install Python (README section 2), then run:"
  echo "        python Submission2_Normalization/aui_search.py"
  exit 0
fi

if ! "$PYTHON" -c "import psycopg" >/dev/null 2>&1; then
  echo "    Installing psycopg (first time only)..."
  "$PYTHON" -m pip install --user -q -r Submission2_Normalization/requirements.txt \
    || fail "could not install psycopg." "run: $PYTHON -m pip install -r Submission2_Normalization/requirements.txt"
fi
ok "using $PYTHON; the login above is passed on, so it is not asked again"
echo

# -u: no output buffering, so prompts show up straight away in Git Bash
exec "$PYTHON" -u Submission2_Normalization/aui_search.py
