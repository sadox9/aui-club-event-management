####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - Windows setup                     #
# Double-click run_all.bat or run_all.exe (they start this script).                #
#                                                                                  #
# It asks only for the PostgreSQL user name and password, then:                    #
#   1. finds psql and the PostgreSQL port (5432-5440)                              #
#   2. DROPS the database aui_db and creates it again (a clean start every time)   #
#   3. runs the schema, sample data, queries and normalization scripts             #
#   4. takes the screenshots (screenshot_queries.py)                               #
#   5. offers to start the Python search program                                   #
####################################################################################
param([string]$Then = "ask")      # -Then search | none : skip the last question
# keep going when a program writes a warning (we check the exit codes ourselves)
$ErrorActionPreference = "Continue"

# print an error with a suggested fix, then stop with an exit code
function Fail($Message, $Fix, $Code = 1) {
    Write-Host ""; Write-Host "ERROR: $Message" -ForegroundColor Red
    if ($Fix) { Write-Host "  Fix: $Fix" }
    exit $Code
}
# print a green OK line
function Ok($Message) { Write-Host "    OK  $Message" -ForegroundColor Green }

# ---------------------------------------------------------------------------------- 1. project folder
# The folder with the .sql files: next to this script, in a parent folder (or its "Final"
# subfolder), or anywhere in Desktop, Downloads, Documents or OneDrive.
# a folder is the project folder if it has screenshot_queries.py and Aui_schema_pg.sql
function Is-Project($Dir) { return $Dir -and (Test-Path (Join-Path $Dir "screenshot_queries.py")) -and (Test-Path (Join-Path $Dir "Aui_schema_pg.sql")) }
$Project = $null
# start from this script's folder, then from the current folder, and go up one folder at a time
foreach ($Start in @($PSScriptRoot, (Get-Location).Path)) {
    for ($Dir = $Start; $Dir -and -not $Project; $Dir = Split-Path $Dir -Parent) {
        if (Is-Project $Dir) { $Project = $Dir }
        elseif (Is-Project (Join-Path $Dir "Final")) { $Project = Join-Path $Dir "Final" }
    }
    if ($Project) { break }
}
if (-not $Project) {
    Write-Host "Looking for the project folder..."
    $Roots = @([Environment]::GetFolderPath("Desktop"), "$HOME\Downloads", [Environment]::GetFolderPath("MyDocuments"), $env:OneDrive) |
             Where-Object { $_ -and (Test-Path $_) }
    # search those folders (7 levels deep) and keep the newest copy
    $Found = $Roots | ForEach-Object { Get-ChildItem $_ -Recurse -Depth 7 -Filter screenshot_queries.py -ErrorAction SilentlyContinue } |
             Where-Object { Is-Project $_.DirectoryName } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($Found) { $Project = $Found.DirectoryName }
}
if (-not $Project) { Fail "could not find the project folder." "extract the whole Final folder (right-click the zip > Extract All) and run run_all.bat from inside it." }
Set-Location $Project
Ok "project folder: $Project"

# ---------------------------------------------------------------------------------- 2. psql
# psql on the PATH, if there is one
$PSQL = (Get-Command psql.exe -ErrorAction SilentlyContinue).Source
if (-not $PSQL) {
    # the newest PostgreSQL in Program Files, or wherever its installer recorded it
    $Bins = @(Get-ChildItem "C:\Program Files\PostgreSQL\*\bin\psql.exe" -ErrorAction SilentlyContinue)
    $Bins += @(Get-ItemProperty "HKLM:\SOFTWARE\PostgreSQL\Installations\*" -ErrorAction SilentlyContinue |
               ForEach-Object { Get-Item (Join-Path $_."Base Directory" "bin\psql.exe") -ErrorAction SilentlyContinue })
    # sort by version number (the folder name, e.g. 18) and keep the newest
    $PSQL = ($Bins | Sort-Object { [double]("0" + ($_.Directory.Parent.Name -replace '[^0-9.]', '')) } -Descending | Select-Object -First 1).FullName
}
if (-not $PSQL) { Fail "psql was not found." "install PostgreSQL from https://www.postgresql.org/download/windows/" }
$env:AUI_PSQL = $PSQL                  # screenshot_queries.py uses the same psql
Ok "psql: $PSQL"

# ---------------------------------------------------------------------------------- 3. login
# PGUSER and PGPASSWORD are the standard PostgreSQL variables: psql and Python read them,
# so the login is asked only once
if ($env:PGUSER -and $null -ne $env:PGPASSWORD) {
    Write-Host "    Using PGUSER / PGPASSWORD already set in this window (user $($env:PGUSER))."
} else {
    $env:PGUSER = Read-Host "    PostgreSQL user (press Enter for postgres)"
    if (-not $env:PGUSER) { $env:PGUSER = "postgres" }
    # -AsSecureString hides the password while it is typed
    $Secure = Read-Host "    Password for $($env:PGUSER) (hidden while you type)" -AsSecureString
    # turn the hidden password back into normal text for psql
    $env:PGPASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure))
}
# the server is on this computer; give up after 3 seconds; read and write UTF-8
$env:PGHOST = "localhost"; $env:PGCONNECT_TIMEOUT = "3"; $env:PGCLIENTENCODING = "UTF8"

# ---------------------------------------------------------------------------------- 4. port
# the first PostgreSQL on ports 5432-5440 that accepts this login
$FoundPort = $null; $WrongLogin = $false
foreach ($Port in 5432..5440) {
    # try to log in on this port (-w: never ask for a password, use PGPASSWORD)
    $Answer = (& $PSQL -w -p $Port -d postgres -Atc "SELECT 1" 2>&1 | ForEach-Object { "$_" }) -join " "
    # exit code 0 = the login worked: this is our port
    if ($LASTEXITCODE -eq 0) { $FoundPort = $Port; break }
    # a server answered but refused the login
    if ($Answer -match "password authentication failed|role .* does not exist|no password supplied") { $WrongLogin = $true }
}
if (-not $FoundPort) {
    if ($WrongLogin) { Fail "wrong user name or password." "run it again with the password you chose when installing PostgreSQL." 1 }
    Fail "no PostgreSQL server is running on ports 5432-5440." "start the PostgreSQL service (Start menu > Services > postgresql-x64-..., then Start)." 3
}
$env:PGPORT = "$FoundPort"
Ok "PostgreSQL found on port $FoundPort, login accepted"

# ---------------------------------------------------------------------------------- 5. database and scripts
# connect to the default database 'postgres' to drop aui_db (WITH (FORCE) closes open connections)
# and create it again empty
& $PSQL -w -d postgres -qc "DROP DATABASE IF EXISTS aui_db WITH (FORCE);" 2>&1 | Out-Null
& $PSQL -w -d postgres -qc "CREATE DATABASE aui_db;" 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { Fail "could not drop and create aui_db." "close pgAdmin, and check that $($env:PGUSER) may create databases." }
Ok "aui_db dropped and created again (clean start)"

New-Item -ItemType Directory logs -Force | Out-Null
# the 4 SQL scripts, in order, with the message shown when each one works
$Scripts = [ordered]@{ "Aui_schema_pg.sql" = "tables created"; "Aui_sample_data_pg.sql" = "sample data loaded"
                       "Aui_queries_pg.sql" = "41 queries run"; "Aui_normalization_pg.sql" = "normalization 1NF-4NF run" }
foreach ($File in $Scripts.Keys) {
    # each script's full output goes to logs\<script>.log
    $Log = "logs\" + $File.Replace(".sql", ".log")
    # psql's output goes to the log file, then its error messages are added at the end
    $Run = Start-Process $PSQL -ArgumentList "-w -d aui_db -v ON_ERROR_STOP=1 -a -f $File" -NoNewWindow -Wait -PassThru `
                         -RedirectStandardOutput $Log -RedirectStandardError "$Log.err"
    Get-Content "$Log.err" | Add-Content $Log; Remove-Item "$Log.err"
    # ON_ERROR_STOP makes psql stop at the first error with a non-zero exit code
    if ($Run.ExitCode -ne 0) {
        Get-Content $Log -Tail 8 | ForEach-Object { Write-Host "        $_" }
        Fail "$File did not run correctly." "read $Log."
    }
    Ok "$($Scripts[$File])  ($Log)"
}

# ---------------------------------------------------------------------------------- 6. screenshots
# find Python 3: py (the Windows launcher), python or python3
$Python = $null
foreach ($Name in @("py", "python", "python3")) {
    if ((Get-Command $Name -ErrorAction SilentlyContinue) -and (& $Name -c "import sys; print(sys.version_info[0])" 2>$null) -eq "3") { $Python = $Name; break }
}
if (-not $Python) { Fail "Python 3 was not found (the database is ready)." "install Python from https://www.python.org/downloads/ (tick 'Add python.exe to PATH')." }
# are psycopg and Pillow 12+ installed? If not, install them from requirements.txt
& $Python -c "import psycopg, PIL, sys; sys.exit(int(PIL.__version__.split('.')[0]) < 12)" 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Host "    Installing psycopg and Pillow (first time only)..."
    & $Python -m pip install --user -q -r requirements.txt
    if ($LASTEXITCODE -ne 0) { Fail "could not install the Python packages." "run: python -m pip install -r requirements.txt" }
}
Write-Host ""
Write-Host "==> Taking the screenshots (keep this window visible)" -ForegroundColor Cyan
# -u: print at once (no buffering), so the screen is up to date when the screenshot is taken
& $Python -u screenshot_queries.py
if ($LASTEXITCODE -ne 0) { Fail "some screenshots could not be taken (see above)." "" }

# ---------------------------------------------------------------------------------- 7. search program
# ask whether to start the search program (or use -Then search / none)
if ($Then -eq "ask") {
    Write-Host ""
    $Then = if ((Read-Host "Start the Python search program now? (y = yes, Enter = quit)") -match "^y") { "search" } else { "none" }
}
if ($Then -eq "search") { Write-Host ""; & $Python -u aui_search.py; exit $LASTEXITCODE }
Write-Host ""
Write-Host "Done. Database aui_db is ready on port $FoundPort. Start the search program any time with: python aui_search.py"
