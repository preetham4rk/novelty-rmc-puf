@echo off
setlocal
cd /d "%~dp0"
title Comparative Benchmark: Baseline HST-RMC-PUF vs Novelty RMC-PUF
echo =================================================================
echo   Head-to-Head Comparative Statistical Benchmark
echo   Original HST-RMC-PUF (Huang et al. 2026) vs Proposed Novelty RMC-PUF
echo   Evaluates: Uniqueness, Uniformity, Reliability, SAC, and ML Attacks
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

:: 3. Preflight Check: Dependencies
"%PY_BIN%" -c "import numpy, matplotlib, openpyxl, sklearn; print('[PREFLIGHT] Dependencies verified: numpy, matplotlib, openpyxl, sklearn OK')"
if %ERRORLEVEL% neq 0 (
    echo [ERROR] Missing required Python packages.
    echo         Please install: pip install numpy matplotlib openpyxl scikit-learn
    pause
    exit /b 1
)

echo [INFO] Running Comparative Evaluation via %PY_BIN%...
echo.

"%PY_BIN%" -u "%~dp0python\compare_hst_vs_novelty.py"
set "BENCH_ERR=%ERRORLEVEL%"

if %BENCH_ERR% neq 0 (
    echo.
    echo [ERROR] Benchmark execution encountered an error (Code: %BENCH_ERR%).
    pause
    exit /b %BENCH_ERR%
) else (
    echo.
    echo =================================================================
    echo   [SUCCESS] Comparative Benchmark Complete!
    echo   Plots saved to:       reports\fig_hst_vs_novelty_comparison.png
    echo   Spreadsheet saved to: reports\HST_vs_Novelty_RMC_PUF_Comparison.xlsx
    echo =================================================================
)

echo.
pause
