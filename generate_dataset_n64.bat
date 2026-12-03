@echo off
setlocal
cd /d "%~dp0"
title Generate Novelty RMC-PUF Dataset (N=64 Master)
echo =================================================================
echo   Generating 10k CRP Dataset for Novelty RMC PUF (N = 64)...
echo   Features: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4 Rounds
echo =================================================================

:: 1. Configurable Python interpreter
if defined PYTHON_EXE (
    set "PY_BIN=%PYTHON_EXE%"
) else if exist "C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe" (
    set "PY_BIN=C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe"
) else (
    set "PY_BIN=python"
)

:: 2. Preflight Check: Python executable
"%PY_BIN%" --version >nul 2>&1
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Python interpreter not found or invalid: %PY_BIN%
    pause
    exit /b 1
)

:: 3. Preflight Check: Dependencies (numpy, openpyxl)
"%PY_BIN%" -c "import numpy, openpyxl; print('[PREFLIGHT] Dependencies verified: numpy, openpyxl OK')"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Missing required Python packages (numpy, openpyxl).
    echo         Please install them via: pip install numpy openpyxl
    pause
    exit /b 1
)

echo [INFO] Generating dataset with %PY_BIN%...
call "%PY_BIN%" -u "%~dp0python\generate_crp_dataset.py" --n_stages 64 --k_rounds 4
set "GEN_ERR=%ERRORLEVEL%"

if %GEN_ERR% neq 0 (
    echo [ERROR] Dataset generation failed with code %GEN_ERR%!
    pause
    exit /b %GEN_ERR%
)

echo.
echo =================================================================
echo   [SUCCESS] 10k CRP Dataset successfully generated in reports/!
echo =================================================================
pause
