@echo off
title 07_backup-userdata
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp007_backup-userdata.ps1"
pause
