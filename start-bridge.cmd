@echo off
cd /d "%~dp0"
where python >nul 2>nul || (echo Install Python 3.10+ first. & pause & exit /b 1)
python -m pip install -U cccc-sdk || (pause & exit /b 1)
echo Start CCCC separately before connecting.
set /p "ORIGIN=GitHub Pages origin e.g. https://yourname.github.io (blank for local): "
if defined ORIGIN (python bridge.py --origin "%ORIGIN%") else (python bridge.py)
pause
