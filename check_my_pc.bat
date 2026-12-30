@echo off
rem Double-click this file. It plays a short match, runs the tests and leaves a report in check_reports.
rem Your own campaign and settings are not touched.
setlocal
cd /d "%~dp0"
title Bogarath check
set "GODOT="
rem Godot can also be dragged onto this file.
if not "%~1"=="" set "GODOT=%~1"
if not defined GODOT if exist ".godot\editor\project_metadata.cfg" for /f "usebackq tokens=1,* delims==" %%a in (".godot\editor\project_metadata.cfg") do if "%%a"=="executable_path" set "GODOT=%%~b"
if not defined GODOT for %%g in (godot.exe) do set "GODOT=%%~$PATH:g"
if defined GODOT set "GODOT=%GODOT:/=\%"
if not exist "%GODOT%" (
	echo I can't find Godot. Open the project in Godot once, or drag Godot onto this file.
	pause
	exit /b 1
)
echo Close the Godot editor and the game first, or the numbers will be too low.
echo The check takes several minutes. Please leave the game window in front until the tests start.
pause
echo Preparing the project...
start "" /wait "%GODOT%" --headless --path "%CD%" --import
rem The check plays with your settings, but saves in a folder of its own.
set "DATA=%CD%\.godot\check_data"
set "OWN=Godot\app_userdata\Bogarath World Generator"
if not exist "%DATA%\%OWN%" mkdir "%DATA%\%OWN%"
if exist "%APPDATA%\%OWN%\settings.cfg" copy /y "%APPDATA%\%OWN%\settings.cfg" "%DATA%\%OWN%\" >nul
set "APPDATA=%DATA%"
echo Playing...
start "" /wait "%GODOT%" --path "%CD%" --log-file "%DATA%\check.log" -s res://tests/pc_check.gd
set "RESULT=%ERRORLEVEL%"
echo.
if "%RESULT%"=="0" (echo All good. The report is in check_reports.) else (echo Something is wrong. The report in check_reports says what.)
echo Tell Claude that you ran the check, and it will read the report.
pause
