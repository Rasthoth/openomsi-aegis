@echo off
rem build aegis cockpit: compile to a temp file -> selftest -> copy to Plugins
setlocal
cd /d "%~dp0"
set "OUT=..\Plugins\aegis_cockpit.data"
set "NAME=aegis_cockpit.exe"
set "TMPX=build\aegis_cockpit_new.exe"

rem set MSYS2_ROOT if msys2 is not in C:\msys64
if not defined MSYS2_ROOT set "MSYS2_ROOT=%SystemDrive%\msys64"
where g++ >nul 2>nul || set "PATH=%MSYS2_ROOT%\ucrt64\bin;%PATH%"
where g++ >nul 2>nul || (echo [ERROR] g++ not found, MSYS2 UCRT64 is needed. & exit /b 1)
rem 1) compile
if not exist build mkdir build
if exist "%TMPX%" del /q "%TMPX%"

echo [1/3] Compiling...
windres src\aegis_cockpit.rc build\version.o || (echo [ERROR] windres failed, target not touched. & exit /b 1)
g++ -std=c++20 -O2 -Wall -Wextra -municode -mwindows -static -s ^
  src\main.cpp src\lang.cpp src\window.cpp src\renderer.cpp src\gfx.cpp src\model.cpp src\choreo.cpp src\style_kubbe.cpp src\style_yarim_ay.cpp src\text.cpp src\ibis_view.cpp src\demo.cpp src\adas_glow.cpp src\alert_view.cpp src\sign_view.cpp src\navi_colors.cpp src\navi.cpp src\navi_cizgi.cpp src\navi_pist.cpp src\radio_band.cpp ^
  src\net.cpp src\audio_watch.cpp src\telemetry.cpp src\capture.cpp src\nav_map_view.cpp src\profile.cpp src\plugin_keys.cpp src\update.cpp src\adas_brain.cpp ^
  src\map\omsi_files.cpp src\map\map_data.cpp src\map\route.cpp src\map\map_service.cpp src\map\navigator.cpp src\map\reroute.cpp src\map\obstacles.cpp build\version.o ^
  -o "%TMPX%" -ld3d11 -ldxgi -ld2d1 -ldwrite -ldcomp -lws2_32 -lwinhttp -lshell32 -lole32 -luuid -ldxguid
rem 2) selftest, the installed exe is only replaced if this passes
if errorlevel 1 (echo [ERROR] Compile failed, target not touched. & exit /b 1)
if not exist "%TMPX%" (echo [ERROR] No output, target not touched. & exit /b 1)

echo [2/3] Selftest...
rem 3) copy next to the target, compare, then swap
start "" /wait "%TMPX%" build --selftest
if errorlevel 1 (echo [ERROR] Selftest failed, target not touched. See build\overlay.log & exit /b 1)

echo [3/3] Installing...
if not exist "%OUT%" mkdir "%OUT%"
copy /b /y "%TMPX%" "%OUT%\%NAME%.new" >nul || (echo [ERROR] Cannot copy. & exit /b 1)
fc /b "%TMPX%" "%OUT%\%NAME%.new" >nul || (del /q "%OUT%\%NAME%.new" & echo [ERROR] Copy is broken. & exit /b 1)
move /y "%OUT%\%NAME%.new" "%OUT%\%NAME%" >nul 2>nul || (del /q "%OUT%\%NAME%.new" & echo [ERROR] Target is locked, close the game first. & exit /b 1)
echo [OK] %OUT%\%NAME%
exit /b 0
