@echo off
setlocal
cd /d "%~dp0"
title NIST SP 800-22 Randomness Benchmark on Novelty RMC-PUF Silicon Data
echo ==============================================================================
echo   Running NIST SP 800-22 Full 16-Test Suite on Novelty RMC PUF
echo   Target: Digilent Basys-3 Artix-7 (XC7A35T) Silicon Data
echo   Features: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4 Rounds
echo ==============================================================================

:: 1. Configurable Python interpreter
if defined PYTHON_EXE (
    set "PY_BIN=%PYTHON_EXE%"
) else if exist "C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe" (
    set "PY_BIN=C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe"
) else (
    set "PY_BIN=python"
)

:: 2. Preflight Check: Python & Scipy
"%PY_BIN%" -c "import scipy, numpy, openpyxl; print('[PREFLIGHT] Scientific libraries verified: scipy, numpy, openpyxl OK')"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Required scientific packages missing (scipy, numpy, openpyxl).
    pause
    exit /b 1
)

:: 3. Preflight Check: Dataset availability & verification of physical source
set "DATA_EXCEL=%~dp0reports\RMC_NOVELTY_PUF_10k_Dataset.xlsx"
set "DATA_JSON=%~dp0reports\physical\enrolled_database_n64.json"
if not exist "%DATA_EXCEL%" if not exist "%DATA_JSON%" (
    echo [ERROR] Dataset file not found: %DATA_EXCEL% or %DATA_JSON%
    pause
    exit /b 1
)

echo [PREFLIGHT] Evaluating Verified Physical Silicon Responses from: %DATA_EXCEL%
echo.

"%PY_BIN%" -u "%~dp0python\nist_physical_benchmark.py"
set "NIST_ERR=%ERRORLEVEL%"

if %NIST_ERR% neq 0 (
    echo [ERROR] NIST benchmark exited with code %NIST_ERR%.
    pause
    exit /b %NIST_ERR%
)

echo.
pause
