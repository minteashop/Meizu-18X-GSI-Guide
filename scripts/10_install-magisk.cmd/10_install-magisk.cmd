@echo off
title Install Magisk (root) - fastbootd route
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp010_install-magisk.ps1" %*
pause
