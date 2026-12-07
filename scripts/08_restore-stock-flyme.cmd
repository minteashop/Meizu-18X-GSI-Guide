@echo off
title 08_restore-stock-flyme
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp008_restore-stock-flyme.ps1"
pause
