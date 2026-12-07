@echo off
title 06_make-frp-patch
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp006_make-frp-patch.ps1"
pause
