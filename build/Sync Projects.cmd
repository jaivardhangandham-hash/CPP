@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0sync_projects.ps1"
echo.
pause
