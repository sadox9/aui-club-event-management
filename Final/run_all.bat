@echo off
rem AUI Club, Event & Facility Management System
rem Double-click: drops and recreates aui_db, runs all scripts, saves query screenshots.
cd /d "%~dp0"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_all.ps1" %*
echo.
pause
