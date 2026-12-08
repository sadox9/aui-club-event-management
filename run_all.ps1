####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - run everything with one login     #
# Windows version of run_all.sh (Windows PowerShell 5.1 and PowerShell 7+)         #
#                                                                                  #
# Easiest: double-click run_all.bat (it starts this script for you).               #
# Or, in a terminal opened in the project folder:                                  #
#     powershell -ExecutionPolicy Bypass -File .\run_all.ps1                       #
#                                                                                  #
# It only asks for the PostgreSQL user name and password, then:                    #
#   1. finds the project files on this computer                                    #
#   2. finds psql (the PostgreSQL command line program)                            #
#   3. finds the PostgreSQL port by itself (5432-5440)                             #
#   4. creates the database aui_db if it does not exist                            #
#   5. runs the schema, sample data, queries and normalization scripts             #
#   6. checks the data, then starts the search tool or the web admin panel         #
#                                                                                  #
# Optional: -Then search | web | none   (skip the last question)                   #
# If PGUSER and PGPASSWORD are already set in the environment they are used.       #
####################################################################################
param(
    [ValidateSet("ask", "search", "web", "none")]
    [string]$Then = "ask"
)

# Native programs (psql, python) report problems through exit codes; do not let
# PowerShell turn their warnings into crashes.
$ErrorActionPreference = "Continue"
Set-StrictMode -Off

$DB_NAME  = "aui_db"
$PORTS    = 5432..5440
$WEB_PORT = 5000
$REQUIRED_FILES = @(
    "Aui_schema_pg.sql",
    "Aui_sample_data_pg.sql",
    "Aui_queries_pg.sql",
    "Submission2_Normalization\Aui_normalization_pg.sql",
    "Submission2_Normalization\aui_search.py",
    "Submission2_Normalization\requirements.txt"
)

function Write-Step($Message) { Write-Host ""; Write-Host "==> $Message" -ForegroundColor Cyan }
function Write-Ok($Message)   { Write-Host "    OK  $Message" -ForegroundColor Green }

function Stop-WithError($Message, $Fix, $Code = 1) {
    Write-Host ""
    Write-Host "ERROR: $Message" -ForegroundColor Red
    if ($Fix) { Write-Host "  Fix: $Fix" }
    Write-Host ""
    exit $Code
}

function Test-ProjectFolder($Folder) {
    if (-not $Folder) { return $false }
    foreach ($File in $REQUIRED_FILES) {
        if (-not (Test-Path -LiteralPath (Join-Path $Folder $File) -PathType Leaf)) { return $false }
    }
    return $true
}

# Sort key for PostgreSQL folder names such as "9.6", "16" or "18".
function Get-VersionKey($Name) {
    $Number = 0.0
    if ([double]::TryParse($Name, [Globalization.NumberStyles]::Float,
                           [Globalization.CultureInfo]::InvariantCulture, [ref]$Number)) { return $Number }
    return 0.0
}

function Find-Psql {
    $Command = Get-Command psql.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($Command) { return $Command.Source }

    $Candidates = @()
    # 1. installations recorded by the PostgreSQL (EDB) installer, on any drive
    foreach ($Key in @("HKLM:\SOFTWARE\PostgreSQL\Installations\*",
                       "HKLM:\SOFTWARE\WOW6432Node\PostgreSQL\Installations\*")) {
        Get-ItemProperty -Path $Key -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_."Base Directory") {
                $Exe = Join-Path $_."Base Directory" "bin\psql.exe"
                if (Test-Path -LiteralPath $Exe) {
                    $Candidates += [pscustomobject]@{ Path = $Exe; Key = (Get-VersionKey $_.Version) }
                }
            }
        }
    }
    # 2. the usual install folders
    foreach ($Root in @("$env:ProgramFiles\PostgreSQL", "${env:ProgramFiles(x86)}\PostgreSQL",
                        "C:\Program Files\PostgreSQL", "C:\PostgreSQL")) {
        if ($Root -and (Test-Path -LiteralPath $Root)) {
            Get-ChildItem -LiteralPath $Root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                $Exe = Join-Path $_.FullName "bin\psql.exe"
                if (Test-Path -LiteralPath $Exe) {
                    $Candidates += [pscustomobject]@{ Path = $Exe; Key = (Get-VersionKey $_.Name) }
                }
            }
        }
    }
    if ($Candidates.Count -eq 0) { return $null }
    return ($Candidates | Sort-Object Key -Descending | Select-Object -First 1).Path   # newest version
}

function Test-PortOpen($Port) {
    $Client = New-Object System.Net.Sockets.TcpClient
    try {
        $Async = $Client.BeginConnect("127.0.0.1", $Port, $null, $null)
        if ($Async.AsyncWaitHandle.WaitOne(400) -and $Client.Connected) { return $true }
        return $false
    } catch { return $false } finally { $Client.Close() }
}

# Runs psql, returns its exit code; stdout and stderr both go to the log file.
function Invoke-PsqlToLog($Arguments, $LogFile) {
    $Out = "$LogFile.out"; $Err = "$LogFile.err"
    $Process = Start-Process -FilePath $script:PSQL -ArgumentList $Arguments -NoNewWindow -Wait -PassThru `
                             -RedirectStandardOutput $Out -RedirectStandardError $Err
    Get-Content -LiteralPath $Out, $Err -ErrorAction SilentlyContinue | Set-Content -LiteralPath $LogFile -Encoding UTF8
    Remove-Item -LiteralPath $Out, $Err -ErrorAction SilentlyContinue
    return $Process.ExitCode
}

# Finds Python 3 and returns the command as an array (for example: py -3).
function Find-Python {
    foreach ($Candidate in @(@("py", "-3"), @("python"), @("python3"))) {
        $Exe = Get-Command $Candidate[0] -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $Exe) { continue }
        $Extra = @($Candidate | Select-Object -Skip 1)
        & $Exe.Source @Extra -c "import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)" 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { return , (@($Exe.Source) + $Extra) }
    }
    return $null
}

function Install-Requirements($Python, $RequirementsFile, $Module, $Label) {
    $Extra = @($Python | Select-Object -Skip 1)
    & $Python[0] @Extra -c "import $Module" 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { return }
    Write-Host "    Installing $Label (first time only)..."
    & $Python[0] @Extra -m pip install --user -q -r $RequirementsFile
    if ($LASTEXITCODE -ne 0) {
        Stop-WithError "could not install $Label." "run: python -m pip install -r $RequirementsFile"
    }
}

Write-Host "AUI Club, Event & Facility Management System - setup and run" -ForegroundColor White

# ----------------------------------------------------------------------------------
# 1. find the project folder (the folder that has all the project files)
# ----------------------------------------------------------------------------------
Write-Step "Looking for the project files"

$ScriptDir = $PSScriptRoot
if (-not $ScriptDir) { $ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path }
$Project = $null
foreach ($Candidate in @($ScriptDir, (Get-Location).Path)) {
    if (Test-ProjectFolder $Candidate) { $Project = $Candidate; break }
}

if (-not $Project) {
    Write-Host "    Not next to this script; searching your user folder (this can take a minute)..."
    $Skip = @("AppData", "node_modules", ".git", "Windows", "Program Files")
    $Level = @(Get-Item -LiteralPath $HOME)
    for ($Depth = 0; $Depth -lt 8 -and -not $Project -and $Level.Count -gt 0; $Depth++) {
        $Next = @()
        foreach ($Dir in $Level) {
            if (Test-Path -LiteralPath (Join-Path $Dir.FullName "Aui_schema_pg.sql") -PathType Leaf) {
                if (Test-ProjectFolder $Dir.FullName) { $Project = $Dir.FullName; break }
            }
            $Next += @(Get-ChildItem -LiteralPath $Dir.FullName -Directory -ErrorAction SilentlyContinue |
                       Where-Object { $Skip -notcontains $_.Name -and -not $_.Name.StartsWith(".") })
        }
        $Level = $Next
    }
}

if (-not $Project) {
    Stop-WithError "could not find the project files (Aui_schema_pg.sql and the others)." `
        "unzip the project, put run_all.ps1 in the same folder as Aui_schema_pg.sql, and run it again."
}
Write-Ok "project folder: $Project"
Set-Location -LiteralPath $Project

# ----------------------------------------------------------------------------------
# 2. find psql
# ----------------------------------------------------------------------------------
Write-Step "Looking for psql (PostgreSQL)"

$PSQL = Find-Psql
if (-not $PSQL) {
    Stop-WithError "psql was not found." `
        "install PostgreSQL from https://www.postgresql.org/download/windows/ (keep 'Command Line Tools' ticked)."
}
$PsqlVersion = (& $PSQL --version 2>$null | Select-Object -First 1)
Write-Ok "psql: $PSQL ($PsqlVersion)"

# ----------------------------------------------------------------------------------
# 3. the only questions: user name and password
# ----------------------------------------------------------------------------------
Write-Step "Log in to PostgreSQL"

if ($env:PGUSER -and ($null -ne $env:PGPASSWORD)) {
    $PgUser = $env:PGUSER
    $PgPassword = $env:PGPASSWORD
    Write-Host "    Using PGUSER / PGPASSWORD already set in this window (user $PgUser)."
} else {
    $PgUser = Read-Host "    PostgreSQL user (press Enter for postgres)"
    if ([string]::IsNullOrWhiteSpace($PgUser)) { $PgUser = "postgres" }
    $Secure = Read-Host "    Password for $PgUser (hidden while you type)" -AsSecureString
    $Bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try { $PgPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($Bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($Bstr) }
}
$env:PGUSER = $PgUser.Trim()
$env:PGPASSWORD = $PgPassword
$env:PGHOST = "localhost"
$env:PGCONNECT_TIMEOUT = "3"
$env:PGCLIENTENCODING = "UTF8"

# ----------------------------------------------------------------------------------
# 4. find the port: the first PostgreSQL that accepts this login
# ----------------------------------------------------------------------------------
Write-Step "Looking for PostgreSQL on ports 5432-5440"

$PgPort = $null
$LoginFailed = @()
foreach ($Port in $PORTS) {
    if (-not (Test-PortOpen $Port)) { continue }
    # join the raw lines ("$_"), so long error messages are not wrapped at the window width
    $Output = (& $PSQL -w -p $Port -d postgres -Atc "SELECT 1" 2>&1 | ForEach-Object { "$_" }) -join " "
    if ($LASTEXITCODE -eq 0) { $PgPort = $Port; break }
    if ($Output -match "password authentication failed|role .* does not exist|no password supplied") {
        $LoginFailed += $Port
    }
}

if (-not $PgPort) {
    if ($LoginFailed.Count -gt 0) {
        Stop-WithError "wrong user name or password (PostgreSQL found on port: $($LoginFailed -join ', '))." `
            "run the script again and type the password you chose when installing PostgreSQL." 1
    }
    Stop-WithError "no PostgreSQL server is running on ports 5432-5440." `
        "start the PostgreSQL service (Start menu > Services > postgresql-x64-..., then Start)." 3
}
$env:PGPORT = "$PgPort"
Write-Ok "PostgreSQL found on port $PgPort, login accepted"

# ----------------------------------------------------------------------------------
# 5. create the database if needed, then run the SQL scripts
# ----------------------------------------------------------------------------------
Write-Step "Database $DB_NAME"

$Exists = (& $PSQL -w -d postgres -Atc "SELECT 1 FROM pg_database WHERE datname = '$DB_NAME'" 2>$null | Out-String).Trim()
if ($Exists -eq "1") {
    Write-Ok "already exists (its tables are recreated by the schema script)"
} else {
    & $PSQL -w -d postgres -qc "CREATE DATABASE $DB_NAME;" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Stop-WithError "could not create the database $DB_NAME." "check that user $env:PGUSER may create databases."
    }
    Write-Ok "created"
}

Write-Step "Running the SQL scripts (full output saved in the logs folder)"
New-Item -ItemType Directory -Path "logs" -Force | Out-Null

function Invoke-SqlScript($File, $LogName, $Description) {
    $Log = Join-Path (Join-Path $Project "logs") $LogName
    $Code = Invoke-PsqlToLog @("-w", "-d", $DB_NAME, "-v", "ON_ERROR_STOP=1", "-a", "-f", "`"$File`"") $Log
    if ($Code -eq 0) {
        Write-Ok "$Description  (logs\$LogName)"
    } else {
        Write-Host "    FAILED  $Description. Last lines of logs\$($LogName):" -ForegroundColor Red
        Get-Content -LiteralPath $Log -Tail 8 | ForEach-Object { Write-Host "        $_" }
        Stop-WithError "$File did not run correctly." "read logs\$LogName."
    }
}

Invoke-SqlScript "Aui_schema_pg.sql"                                  "1_schema.log"        "tables created"
Invoke-SqlScript "Aui_sample_data_pg.sql"                             "2_sample_data.log"   "sample data loaded"
Invoke-SqlScript "Aui_queries_pg.sql"                                 "3_queries.log"       "41 queries run"
Invoke-SqlScript "Submission2_Normalization\Aui_normalization_pg.sql" "4_normalization.log" "normalization 1NF-4NF run"

# ----------------------------------------------------------------------------------
# 6. check the data
# ----------------------------------------------------------------------------------
Write-Step "Checking the data"
$Check = "SELECT 'students:', COUNT(*) FROM student UNION ALL " +
         "SELECT 'clubs:', COUNT(*) FROM club UNION ALL " +
         "SELECT 'events:', COUNT(*) FROM event UNION ALL " +
         "SELECT 'registrations:', COUNT(*) FROM registration UNION ALL " +
         "SELECT 'requests:', COUNT(*) FROM request;"
& $PSQL -w -d $DB_NAME -At -F " " -c $Check 2>$null | ForEach-Object { Write-Host "    $_" }

# ----------------------------------------------------------------------------------
# 7. start the search tool or the web admin panel
# ----------------------------------------------------------------------------------
Write-Step "What next?"

$Python = Find-Python
if (-not $Python) {
    Write-Host "    Python 3 was not found, so nothing else can be started."
    Write-Host "    The database is ready. Install Python from https://www.python.org/downloads/"
    Write-Host "    (tick 'Add python.exe to PATH'), then run this script again."
    exit 0
}
$PyExtra = @($Python | Select-Object -Skip 1)

$Choice = $Then
if ($Choice -eq "ask") {
    Write-Host "    1  Terminal search tool"
    Write-Host "    2  Web admin panel (opens in your browser)"
    Write-Host "    Enter  Quit (the database stays ready)"
    $Answer = Read-Host "    Your choice"
    switch ($Answer.Trim()) { "1" { $Choice = "search" } "2" { $Choice = "web" } default { $Choice = "none" } }
}

if ($Choice -eq "search") {
    Install-Requirements $Python "Submission2_Normalization\requirements.txt" "psycopg" "psycopg"
    Write-Ok "starting the search tool; the login above is passed on, so it is not asked again"
    Write-Host ""
    & $Python[0] @PyExtra -u "Submission2_Normalization\aui_search.py"
    exit $LASTEXITCODE
}

if ($Choice -eq "web") {
    if (-not (Test-Path -LiteralPath "web_app\app.py")) { Stop-WithError "web_app\app.py is missing." "unzip the whole project again." }
    Install-Requirements $Python "web_app\requirements.txt" "flask" "Flask and psycopg"
    Install-Requirements $Python "web_app\requirements.txt" "psycopg" "Flask and psycopg"
    if (Test-PortOpen $WEB_PORT) {
        Stop-WithError "port $WEB_PORT is already in use (is the admin panel already running?)." `
            "open http://127.0.0.1:$WEB_PORT in your browser, or close the other program."
    }
    $Url = "http://127.0.0.1:$WEB_PORT"
    $Server = Start-Process -FilePath $Python[0] -ArgumentList (@($PyExtra) + @("-u", "web_app\app.py")) `
                            -NoNewWindow -PassThru
    for ($i = 0; $i -lt 40 -and -not (Test-PortOpen $WEB_PORT); $i++) {
        if ($Server.HasExited) { Stop-WithError "the admin panel stopped while starting (see the messages above)." "" }
        Start-Sleep -Milliseconds 250
    }
    Write-Ok "admin panel running at $Url (log in with the same PostgreSQL user and password)"
    Write-Host "    Press Ctrl+C or close this window to stop it."
    Start-Process $Url
    try { $Server.WaitForExit() } finally { if (-not $Server.HasExited) { Stop-Process -Id $Server.Id -Force } }
    exit 0
}

Write-Host "    Done. The database $DB_NAME is ready on port $PgPort."
exit 0
