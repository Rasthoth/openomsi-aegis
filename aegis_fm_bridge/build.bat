@echo off
setlocal
cd /d "%~dp0"
set "OUT=..\Plugins\aegis_fm.data\aegis_fm_bridge.exe"
set "NEW=build\aegis_fm_bridge.exe"
if not defined MSYS2_ROOT set "MSYS2_ROOT=%SystemDrive%\msys64"
where g++ >nul 2>nul || set "PATH=%MSYS2_ROOT%\ucrt64\bin;%PATH%"
where g++ >nul 2>nul || (echo [ERROR] g++ not found, MSYS2 UCRT64 is needed. & exit /b 1)
if not exist build mkdir build
if not exist "..\Plugins\aegis_fm.data" mkdir "..\Plugins\aegis_fm.data"
if exist "%NEW%" del /q "%NEW%"

echo [1/2] Compiling...
windres aegis_fm_bridge.rc build\version.o || (echo [ERROR] windres failed, target not touched. & exit /b 1)
g++ -std=c++20 -O2 -s -Wall -Wextra -mwindows -static-libgcc -static-libstdc++ aegis_fm_bridge.cpp build\version.o -o "%NEW%" ^
  -Wl,-Bstatic -lstdc++ -lwinpthread -Wl,-Bdynamic -lws2_32 -lwinmm -lole32 -luuid -lruntimeobject -lshell32 -lpsapi
if errorlevel 1 (echo [ERROR] Compile failed, target not touched. & exit /b 1)
if not exist "%NEW%" (echo [ERROR] No output, target not touched. & exit /b 1)

echo [2/2] Installing...
copy /b /y "%NEW%" "%OUT%" >nul || (echo [ERROR] Target is locked, close the game first. & exit /b 1)
echo [OK] %OUT%
exit /b 0
