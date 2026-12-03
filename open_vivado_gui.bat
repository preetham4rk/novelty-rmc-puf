@echo off
setlocal
cd /d "%~dp0"
title Open Basys-3 Novelty RMC-PUF Project in Vivado GUI
echo =================================================================
echo   Opening Novelty RMC PUF Project in Vivado GUI...
echo   Target Device: Digilent Basys-3 (Artix-7 XC7A35T-1CPG236C)
echo   Novelties: 2-D Torus Grid (64x64), Multi-Bit Jumps, K=4 Rounds
echo =================================================================

if defined XILINX_VIVADO (
    set "VIVADO_BAT=%XILINX_VIVADO%\bin\vivado.bat"
) else (
    set "VIVADO_BAT=C:\Xilinx\Vivado\2023.2\bin\vivado.bat"
)

if not exist "%VIVADO_BAT%" (
    echo [ERROR] Vivado not found at: %VIVADO_BAT%
    pause
    exit /b 1
)

set "XPR_FILE=%~dp0vivado_project\Basys3_Novelty_PUF.xpr"
if not exist "%XPR_FILE%" (
    echo [INFO] Project .xpr not found, opening Vivado with Tcl script to generate project...
    start "" "%VIVADO_BAT%" -source scripts\create_vivado_project.tcl
) else (
    start "" "%VIVADO_BAT%" "%XPR_FILE%"
)
