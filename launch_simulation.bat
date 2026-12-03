@echo off
setlocal
cd /d "%~dp0"
title Basys-3 Novelty RMC-PUF Simulation (xsim)
echo =================================================================
echo   Running Novelty RMC PUF Simulation in Vivado xsim...
echo   Features: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4 Rounds
echo =================================================================

:: 1. Configurable Vivado tool path
if defined XILINX_VIVADO (
    set "VIVADO_BIN=%XILINX_VIVADO%\bin"
) else (
    set "VIVADO_BIN=C:\Xilinx\Vivado\2023.2\bin"
)

set "XVLOG_BAT=%VIVADO_BIN%\xvlog.bat"
set "XELAB_BAT=%VIVADO_BIN%\xelab.bat"
set "XSIM_BAT=%VIVADO_BIN%\xsim.bat"

:: 2. Preflight Check: Tool availability
if not exist "%XVLOG_BAT%" (
    echo [ERROR] xvlog compiler not found at: %XVLOG_BAT%
    pause
    exit /b 1
)
if not exist "%XELAB_BAT%" (
    echo [ERROR] xelab elaborator not found at: %XELAB_BAT%
    pause
    exit /b 1
)
if not exist "%XSIM_BAT%" (
    echo [ERROR] xsim simulator not found at: %XSIM_BAT%
    pause
    exit /b 1
)

:: 3. Preflight Check: RTL Source Files
set "SRC_FILES=rtl\puf_switch_stage.v rtl\apuf_stage_slice.v rtl\apuf_core.v rtl\rmc_counter_2d.v rtl\rmc_shift_buffer_2d.v rtl\rmc_puf_top.v sim\tb_rmc_puf.v"
for %%F in (%SRC_FILES%) do (
    if not exist "%~dp0%%F" (
        echo [ERROR] Required source file missing: %%F
        pause
        exit /b 1
    )
)

echo [STAGE 1/3] Compiling Verilog sources with xvlog...
call "%XVLOG_BAT%" -d SIM_DELAYS %SRC_FILES%
set "VLOG_ERR=%ERRORLEVEL%"
if %VLOG_ERR% neq 0 (
    echo [ERROR] xvlog compilation failed with code %VLOG_ERR%!
    pause
    exit /b %VLOG_ERR%
)

echo [STAGE 2/3] Elaborating simulation snapshot with xelab...
call "%XELAB_BAT%" -top tb_rmc_puf -snapshot tb_novelty_puf_snap
set "ELAB_ERR=%ERRORLEVEL%"
if %ELAB_ERR% neq 0 (
    echo [ERROR] xelab elaboration failed with code %ELAB_ERR%!
    pause
    exit /b %ELAB_ERR%
)

echo [STAGE 3/3] Executing simulation with xsim...
call "%XSIM_BAT%" tb_novelty_puf_snap -R
set "SIM_ERR=%ERRORLEVEL%"
if %SIM_ERR% neq 0 (
    echo [ERROR] xsim simulation failed with code %SIM_ERR%!
    pause
    exit /b %SIM_ERR%
)

echo.
echo =================================================================
echo   [SUCCESS] Full Vivado simulation completed with 0 errors!
echo =================================================================
pause
