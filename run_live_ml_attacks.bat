@echo off
setlocal
cd /d "%~dp0"
title Live Machine Learning Attack Evaluation on Novelty RMC PUF
echo =================================================================
echo   Benchmarking ML Modeling Attacks on Novelty RMC PUF...
echo   Features: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4 Rounds
echo   Target  : Digilent Basys-3 Artix-7 XC7A35T
echo =================================================================
echo.

if defined PYTHON_EXE (
    set "PY_BIN=%PYTHON_EXE%"
) else if exist "C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe" (
    set "PY_BIN=C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe"
) else (
    set "PY_BIN=python"
)

echo [LAUNCHING] Running 10-board ML attack evaluation (LR, ANN, DNN, CMA-ES)...
echo.

"%PY_BIN%" -u "%~dp0python\ml_attack_suite.py"

echo.
echo =================================================================
echo   Attack evaluation complete. Press any key to close this window.
echo =================================================================
pause
