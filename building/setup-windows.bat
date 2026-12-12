@echo off

where haxe >nul 2>nul
if errorlevel 1 (
	echo Haxe ^[at least at^] version 4.3.7 is needed to setup and build this project.
	echo Please install it now ^(https://haxe.org/download/version/4.3.7/^) and run this setup again.
	pause
	exit /b 1
)

cd /d "%~dp0.."
haxe -cp commandline -D analyzer-optimize --run Main setup %*
pause