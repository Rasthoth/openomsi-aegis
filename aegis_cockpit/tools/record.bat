@echo off
rem record.bat demo [style]                      demo without the game
rem record.bat play [style] [file]               replay a recording (no file = newest one)
rem record.bat drive [style] "map" "trip"        virtual drive on a real map, names like the folder and the trip
rem record.bat detour [style] "map" "trip"       same drive but takes a wrong road after a while, the route is redrawn
rem record.bat check [file]                      compare a recording with the old hud
rem style: kubbe or yarim_ay (default kubbe). Esc closes the window, Ctrl+Alt+F10 changes the style
rem set AEGIS_LANG=de (en, tr, pl ...) picks the language
setlocal
set "D=%~dp0..\..\Plugins\aegis_cockpit.data"
set "W=%~dp0..\build"
set "C=%~1"
set "ST=kubbe"
if not defined AEGIS_LANG set "AEGIS_LANG=en"
if /i "%~2"=="kubbe" shift /2
if /i "%~2"=="yarim_ay" (set "ST=yarim_ay" & shift /2)
if not exist "%W%" mkdir "%W%"
if /i "%C%"=="drive" (set "X=--from 60" & goto drive)
if /i "%C%"=="detour" (set "X=--from 2100 --wrong 20" & goto drive)
if /i "%C%"=="demo" (start "" "%D%\aegis_cockpit.exe" "%W%" --lang %AEGIS_LANG% --style %ST% --demo --diag & exit /b 0)
set "F=%~2"
if "%F%"=="" for /f "delims=" %%i in ('dir /b /o-n "%D%\record_*.jsonl" 2^>nul') do if not defined F set "F=%D%\%%i"
if "%F%"=="" (echo No recording. Start one in the game with Ctrl+Shift+F10. & exit /b 1)
echo Recording: %F%
if /i "%C%"=="play" (start "" "%D%\aegis_cockpit.exe" "%W%" --lang %AEGIS_LANG% --style %ST% --replay "%F%" --diag & exit /b 0)
start "" /wait "%D%\aegis_cockpit.exe" "%W%" --verify "%F%"
type "%W%\verify.txt"
exit /b 0
:drive
if "%~3"=="" (echo Please give a map folder and a trip name. & exit /b 1)
start "" "%D%\aegis_cockpit.exe" "%W%" --lang %AEGIS_LANG% --style %ST% --ride "%~2" --trip "%~3" %X% --diag
exit /b 0
