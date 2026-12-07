@echo off
title Unlock bootloader via frp flag method
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp002_unlock-bl.ps1"
pause
