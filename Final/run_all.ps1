####################################################################################
# CSC 3326                       Database Systems                        Fall 2026 #
#                                                                                  #
# AUI Club, Event & Facility Management System - Windows setup (run_all.bat)       #
# Works with Windows PowerShell 5.1 (built into Windows 10/11) and PowerShell 7.   #
#                                                                                  #
# Double-click run_all.bat, or:  powershell -ExecutionPolicy Bypass -File run_all.ps1
#                                                                                  #
# It asks only for the PostgreSQL user name and password, then:                    #
#   1. finds psql and the PostgreSQL port (5432-5440)                              #
#   2. DROPS the database aui_db and creates it again (a clean start every time)   #
#   3. runs the schema, sample data, queries and normalization scripts             #
#   4. saves an image of every query and its result in screenshots_<pc>_<date>/    #
#   5. offers to start the Python search program                                   #
####################################################################################
param(
    [ValidateSet("ask", "search", "none")]
    [string]$Then = "ask"
)
$ErrorActionPreference = "Continue"

$DB_NAME = "aui_db"
$PORTS   = 5432..5440
$SQL_SCRIPTS = @(
    @("Aui_schema_pg.sql",        "1_schema.log",        "tables created"),
    @("Aui_sample_data_pg.sql",   "2_sample_data.log",   "sample data loaded"),
    @("Aui_queries_pg.sql",       "3_queries.log",       "41 queries run"),
    @("Aui_normalization_pg.sql", "4_normalization.log", "normalization 1NF-4NF run")
)

function Write-Step($m) { Write-Host ""; Write-Host "==> $m" -ForegroundColor Cyan }
function Write-Ok($m)   { Write-Host "    OK  $m" -ForegroundColor Green }
function Stop-WithError($Message, $Fix, $Code = 1) {
    Write-Host ""; Write-Host "ERROR: $Message" -ForegroundColor Red
    if ($Fix) { Write-Host "  Fix: $Fix" }
    Write-Host ""; exit $Code
}

function Get-VersionKey($Name) {
    $n = 0.0
    if ([double]::TryParse($Name, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$n)) { return $n }
    return 0.0
}

function Find-Psql {
    $cmd = Get-Command psql.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    $found = @()
    foreach ($key in @("HKLM:\SOFTWARE\PostgreSQL\Installations\*", "HKLM:\SOFTWARE\WOW6432Node\PostgreSQL\Installations\*")) {
        Get-ItemProperty -Path $key -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_."Base Directory") {
                $exe = Join-Path $_."Base Directory" "bin\psql.exe"
                if (Test-Path -LiteralPath $exe) { $found += [pscustomobject]@{ Path = $exe; Key = (Get-VersionKey $_.Version) } }
            }
        }
    }
    foreach ($root in @("$env:ProgramFiles\PostgreSQL", "${env:ProgramFiles(x86)}\PostgreSQL", "C:\Program Files\PostgreSQL", "C:\PostgreSQL")) {
        if ($root -and (Test-Path -LiteralPath $root)) {
            Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                $exe = Join-Path $_.FullName "bin\psql.exe"
                if (Test-Path -LiteralPath $exe) { $found += [pscustomobject]@{ Path = $exe; Key = (Get-VersionKey $_.Name) } }
            }
        }
    }
    if ($found.Count -eq 0) { return $null }
    return ($found | Sort-Object Key -Descending | Select-Object -First 1).Path
}

function Test-PortOpen($Port) {
    $c = New-Object System.Net.Sockets.TcpClient
    try { $a = $c.BeginConnect("127.0.0.1", $Port, $null, $null); return ($a.AsyncWaitHandle.WaitOne(400) -and $c.Connected) }
    catch { return $false } finally { $c.Close() }
}

function Invoke-PsqlToLog($Arguments, $LogFile) {
    $out = "$LogFile.out"; $err = "$LogFile.err"
    $p = Start-Process -FilePath $script:PSQL -ArgumentList $Arguments -NoNewWindow -Wait -PassThru `
                       -RedirectStandardOutput $out -RedirectStandardError $err
    Get-Content -LiteralPath $out, $err -ErrorAction SilentlyContinue | Set-Content -LiteralPath $LogFile -Encoding UTF8
    Remove-Item -LiteralPath $out, $err -ErrorAction SilentlyContinue
    return $p.ExitCode
}

function Find-Python {
    foreach ($cand in @(@("py", "-3"), @("python"), @("python3"))) {
        $exe = Get-Command $cand[0] -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $exe) { continue }
        $extra = @($cand | Select-Object -Skip 1)
        & $exe.Source @extra -c "import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)" 2>$null | Out-Null
        if ($LASTEXITCODE -eq 0) { return , (@($exe.Source) + $extra) }
    }
    return $null
}

Write-Host "AUI Club, Event & Facility Management System - setup, run and screenshots" -ForegroundColor White

# ---------------------------------------------------------------------------------- project folder
# The folder with all these files. Looked for next to this script, in the current folder, in every
# parent folder (and its "Final" subfolder), then in Desktop, Downloads, Documents and OneDrive.
$NEEDED = @("Aui_schema_pg.sql", "Aui_sample_data_pg.sql", "Aui_queries_pg.sql", "Aui_normalization_pg.sql",
            "aui_search.py", "screenshot_queries.py", "requirements.txt")
function Test-ProjectFolder($Dir) {
    if (-not $Dir) { return $false }
    foreach ($f in $NEEDED) { if (-not (Test-Path -LiteralPath (Join-Path $Dir $f) -PathType Leaf)) { return $false } }
    return $true
}
function Find-Upwards($Start) {
    $d = Get-Item -LiteralPath $Start -ErrorAction SilentlyContinue
    while ($d) {
        if (Test-ProjectFolder $d.FullName) { return $d.FullName }
        $final = Join-Path $d.FullName "Final"
        if (Test-ProjectFolder $final) { return $final }
        $d = $d.Parent
    }
    return $null
}
$ScriptDir = $PSScriptRoot
if (-not $ScriptDir) { $ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path }
$Project = Find-Upwards $ScriptDir
if (-not $Project) { $Project = Find-Upwards (Get-Location).Path }
if (-not $Project) {
    Write-Host "Looking for the project folder (this can take a few seconds)..."
    $roots = @([Environment]::GetFolderPath("Desktop"), (Join-Path $HOME "Downloads"),
               [Environment]::GetFolderPath("MyDocuments"), $env:OneDrive, $HOME) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
    $skip = @("AppData", "node_modules", ".git", "Windows", "Program Files", "Program Files (x86)")
    $found = @(); $level = @($roots | ForEach-Object { Get-Item -LiteralPath $_ })
    for ($depth = 0; $depth -le 7 -and $level.Count -gt 0; $depth++) {
        $next = @()
        foreach ($dir in $level) {
            if (Test-ProjectFolder $dir.FullName) { $found += $dir }
            $next += @(Get-ChildItem -LiteralPath $dir.FullName -Directory -ErrorAction SilentlyContinue |
                       Where-Object { $skip -notcontains $_.Name -and -not $_.Name.StartsWith(".") -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) })
        }
        $level = $next
    }
    if ($found.Count -gt 0) {
        $Project = ($found | Sort-Object { (Get-Item -LiteralPath (Join-Path $_.FullName "screenshot_queries.py")).LastWriteTime } -Descending |
                    Select-Object -First 1).FullName
    }
}
if (-not $Project) {
    Stop-WithError "could not find the project folder (the .sql files, aui_search.py and screenshot_queries.py)." `
        "extract the whole Final folder (right-click the zip > Extract All...) and run run_all.bat from inside it."
}
Write-Ok "project folder: $Project"
Set-Location -LiteralPath $Project

# ---------------------------------------------------------------------------------- psql
Write-Step "Looking for psql (PostgreSQL)"
$PSQL = Find-Psql
if (-not $PSQL) { Stop-WithError "psql was not found." "install PostgreSQL from https://www.postgresql.org/download/windows/ (keep 'Command Line Tools')." }
Write-Ok "psql: $PSQL ($((& $PSQL --version 2>$null | Select-Object -First 1)))"
$env:AUI_PSQL = $PSQL                    # used by screenshot_queries.py

# ---------------------------------------------------------------------------------- login
Write-Step "Log in to PostgreSQL"
if ($env:PGUSER -and ($null -ne $env:PGPASSWORD)) {
    $PgUser = $env:PGUSER; $PgPassword = $env:PGPASSWORD
    Write-Host "    Using PGUSER / PGPASSWORD already set in this window (user $PgUser)."
} else {
    $PgUser = Read-Host "    PostgreSQL user (press Enter for postgres)"
    if ([string]::IsNullOrWhiteSpace($PgUser)) { $PgUser = "postgres" }
    $sec = Read-Host "    Password for $PgUser (hidden while you type)" -AsSecureString
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { $PgPassword = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}
$env:PGUSER = $PgUser.Trim(); $env:PGPASSWORD = $PgPassword
$env:PGHOST = "localhost"; $env:PGCONNECT_TIMEOUT = "3"; $env:PGCLIENTENCODING = "UTF8"

# ---------------------------------------------------------------------------------- port
Write-Step "Looking for PostgreSQL on ports 5432-5440"
$PgPort = $null; $LoginFailed = @()
foreach ($port in $PORTS) {
    if (-not (Test-PortOpen $port)) { continue }
    $out = (& $PSQL -w -p $port -d postgres -Atc "SELECT 1" 2>&1 | ForEach-Object { "$_" }) -join " "
    if ($LASTEXITCODE -eq 0) { $PgPort = $port; break }
    if ($out -match "password authentication failed|role .* does not exist|no password supplied") { $LoginFailed += $port }
}
if (-not $PgPort) {
    if ($LoginFailed.Count -gt 0) {
        Stop-WithError "wrong user name or password (PostgreSQL found on port: $($LoginFailed -join ', '))." "run it again with the password you chose when installing PostgreSQL." 1
    }
    Stop-WithError "no PostgreSQL server is running on ports 5432-5440." "start the PostgreSQL service (Start menu > Services > postgresql-x64-..., then Start)." 3
}
$env:PGPORT = "$PgPort"
Write-Ok "PostgreSQL found on port $PgPort, login accepted"

# ---------------------------------------------------------------------------------- drop and create
Write-Step "Dropping and creating the database $DB_NAME"
& $PSQL -w -d postgres -qc "DROP DATABASE IF EXISTS $DB_NAME WITH (FORCE);" 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-WithError "could not drop $DB_NAME." "close pgAdmin or any program connected to $DB_NAME, and check that $env:PGUSER may drop databases." }
& $PSQL -w -d postgres -qc "CREATE DATABASE $DB_NAME;" 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) { Stop-WithError "could not create $DB_NAME." "check that user $env:PGUSER may create databases." }
Write-Ok "$DB_NAME dropped and created again (clean start)"

# ---------------------------------------------------------------------------------- SQL scripts
Write-Step "Running the SQL scripts (full output in the logs folder)"
New-Item -ItemType Directory -Path "logs" -Force | Out-Null
foreach ($s in $SQL_SCRIPTS) {
    $log = Join-Path (Join-Path $Project "logs") $s[1]
    $code = Invoke-PsqlToLog @("-w", "-d", $DB_NAME, "-v", "ON_ERROR_STOP=1", "-a", "-f", "`"$($s[0])`"") $log
    if ($code -ne 0) {
        Write-Host "    FAILED  $($s[2]). Last lines of logs\$($s[1]):" -ForegroundColor Red
        Get-Content -LiteralPath $log -Tail 8 | ForEach-Object { Write-Host "        $_" }
        Stop-WithError "$($s[0]) did not run correctly." "read logs\$($s[1])."
    }
    Write-Ok "$($s[2])  (logs\$($s[1]))"
}

# ---------------------------------------------------------------------------------- Python
Write-Step "Taking a screenshot of every query and its result (keep this window visible)"
$Python = Find-Python
if (-not $Python) {
    Stop-WithError "Python 3 was not found, so the screenshots were not made (the database is ready)." "install Python from https://www.python.org/downloads/ (tick 'Add python.exe to PATH') and run this again."
}
$PyExtra = @($Python | Select-Object -Skip 1)
& $Python[0] @PyExtra -c "import psycopg, PIL" 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "    Installing psycopg and Pillow (first time only)..."
    & $Python[0] @PyExtra -m pip install --user -q -r requirements.txt
    if ($LASTEXITCODE -ne 0) { Stop-WithError "could not install the Python packages." "run: python -m pip install -r requirements.txt" }
}
& $Python[0] @PyExtra -u screenshot_queries.py
if ($LASTEXITCODE -ne 0) { Stop-WithError "some query images could not be made (see the messages above)." "" }

# ---------------------------------------------------------------------------------- search program
$Choice = $Then
if ($Choice -eq "ask") {
    Write-Host ""
    $a = Read-Host "Start the Python search program now? (y = yes, Enter = quit)"
    $Choice = if ($a.Trim().ToLower() -in @("y", "yes")) { "search" } else { "none" }
}
if ($Choice -eq "search") {
    Write-Host ""
    & $Python[0] @PyExtra -u aui_search.py
    exit $LASTEXITCODE
}
Write-Host ""
Write-Host "Done. Database $DB_NAME is ready on port $PgPort. Start the search program any time with: python aui_search.py"
exit 0
