@echo off
title Install toolchain (platform-tools / QPST / 9008 driver / fastboot driver)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp000_install-toolchain.ps1"
pause
