@echo off
setlocal
cd /d "%~dp0"
title Build Novelty RMC PUF Bitstream (Basys-3)
echo =================================================================
echo   Building Bitstream for Digilent Basys-3 (Artix-7 XC7A35T)
echo   Novelty RMC PUF: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4 Rounds
echo =================================================================

:: 1. Configurable Vivado installation path
if defined XILINX_VIVADO (
    set "VIVADO_BAT=%XILINX_VIVADO%\bin\vivado.bat"
) else (
    set "VIVADO_BAT=C:\Xilinx\Vivado\2023.2\bin\vivado.bat"
)

:: 2. Preflight Check: Tool availability
if not exist "%VIVADO_BAT%" (
    echo [ERROR] Vivado installation not found at: %VIVADO_BAT%
    echo         Please set the XILINX_VIVADO environment variable.
    pause
    exit /b 1
)

:: 3. Preflight Check: Constraint and Script Files
if not exist "%~dp0constraints\Basys3_Novelty_PUF.xdc" (
    echo [ERROR] Missing constraint file: constraints\Basys3_Novelty_PUF.xdc
    pause
    exit /b 1
)
if not exist "%~dp0scripts\run_impl.tcl" (
    echo [ERROR] Missing implementation script: scripts\run_impl.tcl
    pause
    exit /b 1
)

echo [PREFLIGHT] Vivado Binary : %VIVADO_BAT%
echo [PREFLIGHT] Target FPGA   : AMD Xilinx Artix-7 XC7A35T-1CPG236C (Basys-3)
echo.

echo [INFO] Running Vivado Synthesis, Implementation and Bitstream generation...
call "%VIVADO_BAT%" -mode batch -notrace -source scripts\run_impl.tcl
set "BUILD_ERR=%ERRORLEVEL%"

if %BUILD_ERR% neq 0 (
    echo.
    echo [ERROR] Implementation failed with code %BUILD_ERR%! Check vivado.log for details.
    pause
    exit /b %BUILD_ERR%
) else (
    echo.
    echo =================================================================
    echo   [SUCCESS] Bitstream generation complete!
    echo   Bitstream File: bitstream\Basys3_Novelty_PUF.bit
    echo   Build Summary : reports\build_summary.log
    echo =================================================================
)

echo.
pause
