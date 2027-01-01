@echo off
REM game jolt doesnt have launch options, so im shipping this file too inside its releases

cd /d "%~dp0"
start "" "CodenameEngine.exe" -no-update-check %*