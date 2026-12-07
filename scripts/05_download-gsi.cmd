@echo off
title 05_download-gsi
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp005_download-gsi.ps1"
pause
