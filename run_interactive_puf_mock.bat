@echo off
setlocal
cd /d "%~dp0"
title Basys-3 Novelty RMC-PUF Interactive Manager (SOFTWARE SIMULATION MOCK)
echo =================================================================
echo   [NOTICE: SOFTWARE MOCK EMULATION MODE ONLY]
echo   No Physical FPGA Hardware Required.
echo   Simulated PUF: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4
echo   DATA PROVENANCE: Strictly tagged as MODEL_SIMULATION (Zero Silicon Claims)
echo =================================================================

:: 1. Configurable Python interpreter
if defined PYTHON_EXE (
    set "PY_BIN=%PYTHON_EXE%"
) else if exist "C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe" (
    set "PY_BIN=C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe"
) else (
    set "PY_BIN=python"
)

call "%PY_BIN%" -u "%~dp0python\interactive_puf_manager.py" --mock --n_stages 64
pause
