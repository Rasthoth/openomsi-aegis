@echo off
chcp 65001 >nul
title AEGIS dispatch (LAN)
cd /d "%~dp0"

rem find python 3
set "PY=python"
set "VER=import sys; sys.exit(sys.version_info < (3, 9))"
%PY% -c "%VER%" >nul 2>&1 || set "PY=py -3"
%PY% -c "%VER%" >nul 2>&1
if errorlevel 1 (
    echo [ERROR] Python 3.9 or newer was not found. Get it from https://www.python.org and tick "Add to PATH".
    pause
    exit /b 1
)

rem first start: get the packages for the speech
%PY% -c "import numpy, sounddevice, miniaudio, edge_tts" >nul 2>&1
if errorlevel 1 (
    echo Installing the packages from requirements.txt ...
    %PY% -m pip install -r requirements.txt
    if errorlevel 1 echo [NOTE] Install failed.
)

%PY% -u server.py --lan
if errorlevel 1 (
    echo.
    echo [NOTE] The server stopped with an error.
    pause
)
