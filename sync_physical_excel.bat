@echo off
setlocal
cd /d "%~dp0"
title Synchronize Physical Excel Dataset (Novelty PUF N=64)
echo =================================================================
echo   Synchronizing Enrolled Basys-3 Silicon Measurements into Excel...
echo   Novelty RMC PUF: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4 Rounds
echo =================================================================

:: 1. Configurable Python interpreter
if defined PYTHON_EXE (
    set "PY_BIN=%PYTHON_EXE%"
) else if exist "C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe" (
    set "PY_BIN=C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe"
) else (
    set "PY_BIN=python"
)

:: 2. Preflight Check: Python and openpyxl
"%PY_BIN%" -c "import openpyxl, json; print('[PREFLIGHT] openpyxl and json libraries verified: OK')"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Required libraries missing.
    pause
    exit /b 1
)

:: 3. Preflight Check: Database availability
set "DB_PATH=%~dp0reports\physical\enrolled_database_n64.json"
if not exist "%DB_PATH%" (
    echo [ERROR] Enrolled database not found at: %DB_PATH%
    echo         Please enroll physical CRPs via 'run_interactive_puf.bat' first.
    pause
    exit /b 1
)

echo [PREFLIGHT] Input Database: %DB_PATH%
echo.

call "%PY_BIN%" -u "%~dp0python\sync_physical_excel.py" 64
set "SYNC_ERR=%ERRORLEVEL%"

if %SYNC_ERR% neq 0 (
    echo [ERROR] Excel synchronization exited with code %SYNC_ERR%.
    pause
    exit /b %SYNC_ERR%
)

echo.
pause
