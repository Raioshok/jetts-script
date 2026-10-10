@echo off
rem Double-click to open Jetts as Administrator.
setlocal
set "SCRIPT=%~dp0Jetts.ps1"
if not exist "%SCRIPT%" (
    echo Jetts.ps1 was not found next to this file.
    pause
    exit /b 1
)
net session >nul 2>&1
if not errorlevel 1 goto run
powershell.exe -NoProfile -Command "try { Start-Process -FilePath powershell.exe -Verb RunAs -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',('\"' + $env:SCRIPT + '\"') -ErrorAction Stop } catch { exit 1 }"
if not errorlevel 1 exit /b 0
echo Administrator access was declined. Starting without it; system-wide actions will be unavailable.
:run
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
