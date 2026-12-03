@echo off
setlocal
cd /d "%~dp0"
title Program Basys-3 FPGA with Novelty RMC PUF
echo =================================================================
echo   Programming Digilent Basys-3 FPGA Board (XC7A35T)
echo   Novelty RMC PUF: 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, K=4 Rounds
echo =================================================================

:: 1. Configurable Vivado tool path
if defined XILINX_VIVADO (
    set "VIVADO_BAT=%XILINX_VIVADO%\bin\vivado.bat"
) else (
    set "VIVADO_BAT=C:\Xilinx\Vivado\2023.2\bin\vivado.bat"
)

if not exist "%VIVADO_BAT%" (
    echo [ERROR] Vivado executable not found at: %VIVADO_BAT%
    echo         Please set the XILINX_VIVADO environment variable to your Vivado install path.
    pause
    exit /b 1
)

:: 2. Preflight Check: Bitstream file availability
set "BIT_PATH=%~dp0bitstream\Basys3_Novelty_PUF.bit"
if not exist "%BIT_PATH%" (
    echo [ERROR] Bitstream file not found: %BIT_PATH%
    echo         Please run 'build_bitstream.bat' first to synthesize and generate bitstream.
    pause
    exit /b 1
)

echo [PREFLIGHT] Vivado Binary : %VIVADO_BAT%
echo [PREFLIGHT] Target Device : AMD Xilinx Artix-7 XC7A35T-1CPG236C (Basys-3)
echo [PREFLIGHT] Bitstream File: %BIT_PATH%
echo.

echo [INFO] Connecting to hardware server and scanning JTAG chain...
call "%VIVADO_BAT%" -mode batch -notrace -source scripts\program_board.tcl
set "PROG_ERR=%ERRORLEVEL%"

if %PROG_ERR% neq 0 (
    echo.
    echo =================================================================
    echo   [ERROR] FPGA Programming failed with error code %PROG_ERR%!
    echo   Checklist:
    echo     1. Is the micro-USB cable plugged into the PROG/UART port?
    echo     2. Is the Basys-3 power slide switch (SW16) turned ON (red LED lit)?
    echo     3. Is another application (e.g. Vivado GUI Hardware Manager) locking JTAG?
    echo =================================================================
    pause
    exit /b %PROG_ERR%
) else (
    echo.
    echo =================================================================
    echo   [SUCCESS] Basys-3 FPGA successfully configured with Novelty PUF!
    echo   Visual Check on Board:
    echo     - LD15 (leftmost) : Heartbeat LED blinking every 0.5s
    echo     - LD0  (rightmost): Response bit
    echo     - LD6..LD1        : State Sx (0 to 63)
    echo     - LD12..LD7       : State Sy (0 to 63)
    echo =================================================================
    echo.
    echo [INFO] Running Post-Programming Hardware Verification via UART...
    if defined PYTHON_EXE (
        set "PY_BIN=%PYTHON_EXE%"
    ) else if exist "C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe" (
        set "PY_BIN=C:\Xilinx\Vivado\2023.2\tps\win64\python-3.8.3\python.exe"
    ) else (
        set "PY_BIN=python"
    )
    "%PY_BIN%" "%~dp0python\verify_live_board_ping.py"
)

echo.
pause
