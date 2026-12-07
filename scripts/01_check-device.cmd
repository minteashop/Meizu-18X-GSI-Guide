@echo off
title Device health check
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp001_check-device.ps1"
pause
