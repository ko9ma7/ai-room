@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0github-bootstrap.ps1"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" echo [ERROR] Bootstrap failed. Review the message above.
pause
exit /b %RC%
