@echo off
title Install Google Camera (GCam)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp009_install-gcam.ps1"
pause
