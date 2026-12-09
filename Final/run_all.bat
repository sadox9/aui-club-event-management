@echo off
rem AUI Club, Event & Facility Management System
rem Double-click: drops and recreates aui_db, runs all scripts, saves query screenshots.
rem If run_all.ps1 is not next to this file, the project folder is looked for automatically.
cd /d "%~dp0"
if exist "%~dp0run_all.ps1" (
  powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_all.ps1" %*
) else (
  echo run_all.ps1 is not next to this file; looking for the project folder...
  powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "$roots = @([Environment]::GetFolderPath('Desktop'), (Join-Path $HOME 'Downloads'), [Environment]::GetFolderPath('MyDocuments'), $env:OneDrive, $HOME) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }; $f = $roots | ForEach-Object { Get-ChildItem -LiteralPath $_ -Recurse -Depth 7 -Filter screenshot_queries.py -ErrorAction SilentlyContinue } | Where-Object { Test-Path -LiteralPath (Join-Path $_.DirectoryName 'run_all.ps1') } | Sort-Object LastWriteTime -Descending | Select-Object -First 1; if ($f) { Write-Host ('Project folder: ' + $f.DirectoryName); & powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $f.DirectoryName 'run_all.ps1') } else { Write-Host 'ERROR: could not find the project folder. Extract the whole Final folder and run run_all.bat from inside it.' -ForegroundColor Red }"
)
echo.
pause
