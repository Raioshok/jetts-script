@echo off
rem Double-click to check which Atlas playbook fits this PC and optionally install it.
rem Arguments are passed through, for example:  Install-Atlas.cmd -PatchBuild
setlocal
set "SCRIPT=%~dp0Install-Atlas.ps1"
if not exist "%SCRIPT%" (
    echo Install-Atlas.ps1 was not found next to this file.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" %*
echo.
pause
