@echo off
title Install / repair fastboot USB driver
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp004_install-fastboot-driver.ps1"
pause
