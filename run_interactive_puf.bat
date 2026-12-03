@echo off
setlocal
cd /d "%~dp0"
title Basys-3 Novelty RMC-PUF Interactive Manager (N=64 Physical Silicon)
echo =================================================================
echo   Basys-3 FPGA Novelty RMC-PUF Live Enrollment and Authentication
echo   Features: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4 Rounds
echo   Target  : PHYSICAL BASYS-3 SILICON (Artix-7 XC7A35T)
echo   Category: STRICTLY N=64 MASTER CONFIGURATION
echo =================================================================

:: 1. Configurable Python interpreter
if defined PYTHON_EXE (
    set "PY_BIN=%PYTHON_EXE%"
) else if exist "C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe" (
    set "PY_BIN=C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe"
) else (
    set "PY_BIN=python"
)

:: 2. Preflight Check: Dependencies
"%PY_BIN%" -c "import serial, numpy, openpyxl; print('[PREFLIGHT] Hardware UART and Excel libraries verified: OK')" 2>nul
if %ERRORLEVEL% neq 0 (
    echo [WARN] Checking pyserial: Note that pyserial is required for live UART communication.
)

echo [INFO] Launching Interactive PUF Manager (Physical Hardware Mode)...
call "%PY_BIN%" -u "%~dp0python\interactive_puf_manager.py" --n_stages 64
set "MGR_ERR=%ERRORLEVEL%"

if %MGR_ERR% neq 0 (
    echo [ERROR] Interactive manager exited with code %MGR_ERR%.
)
pause
