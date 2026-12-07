@echo off
title Flash GSI (fastboot / fastbootd)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp003_flash-gsi.ps1"
pause
