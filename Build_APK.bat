@echo off
cd /d "%~dp0"
py make_apk.py %*
pause
