@echo off
rem AUI Club, Event & Facility Management System
rem Double-click this file to set up the database and run the project on Windows.
rem It starts run_all.ps1 with PowerShell, so the execution policy does not block it.
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_all.ps1" %*
echo.
pause
