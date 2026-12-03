# ============================================================================
# File: scripts/program_board.tcl
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Automated Vivado batch script to program the Digilent Basys-3
#              board with the CANONICAL Novelty PUF bitstream.
#              Enforces single canonical bitstream, checks build summary,
#              and reports comprehensive connection status.
# ============================================================================

set canonical_bit [file normalize "./bitstream/Basys3_Novelty_PUF.bit"]
set summary_log   [file normalize "./reports/build_summary.log"]

if {![file exists $canonical_bit]} {
    puts "\n\[ERROR\] Canonical bitstream not found: $canonical_bit"
    puts "        Please compile the current design first using 'build_bitstream.bat'."
    puts "        Stale bitstream fallback has been strictly disabled for safety.\n"
    exit 1
}

# Inspect canonical bitstream properties
set bit_mtime [file mtime $canonical_bit]
set bit_size  [file size $canonical_bit]
set bit_time_str [clock format $bit_mtime -format {%Y-%m-%d %H:%M:%S}]

puts "================================================================="
puts "  PROGRAMMING DIGILENT BASYS-3 FPGA (XC7A35T)"
puts "  Canonical Bitstream : $canonical_bit"
puts "  Bitstream File Size : $bit_size bytes"
puts "  Last Build Timestamp: $bit_time_str"
if {[file exists $summary_log]} {
    puts "  Build Summary Found : $summary_log"
}
puts "================================================================="

open_hw_manager

# Robust connection to hardware server
if {[catch {connect_hw_server -allow_non_jtag} conn_err]} {
    puts "\n\[ERROR\] Failed to connect to hw_server: $conn_err"
    puts "  Please check that Vivado hw_server is available and no other process blocks it.\n"
    close_hw_manager
    exit 1
}

set hw_targets [get_hw_targets]
if {[llength $hw_targets] == 0} {
    puts "\n\[ERROR\] No hardware target found on hw_server."
    puts "  Checklist:"
    puts "  1. Micro-USB cable firmly connected to Basys-3 PROG/UART port."
    puts "  2. Power switch SW16 turned ON (red POWER LED lit)."
    puts "  3. Digilent Adept / FTDI USB JTAG drivers installed.\n"
    disconnect_hw_server
    close_hw_manager
    exit 1
}

if {[catch {open_hw_target} open_err]} {
    puts "\n\[ERROR\] Could not open hardware target: $open_err"
    disconnect_hw_server
    close_hw_manager
    exit 1
}

set dev [lindex [get_hw_devices xc7a35t*] 0]
if {$dev == ""} {
    puts "\n\[ERROR\] Basys-3 (Artix-7 XC7A35T) device not detected in JTAG chain."
    close_hw_target
    disconnect_hw_server
    close_hw_manager
    exit 1
}

current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev

set_property PROGRAM.FILE $canonical_bit $dev
puts "--> Programming Artix-7 device $dev with canonical bitstream..."
if {[catch {program_hw_devices $dev} prog_err]} {
    puts "\n\[ERROR\] Device programming failed: $prog_err"
    close_hw_target
    disconnect_hw_server
    close_hw_manager
    exit 1
}

refresh_hw_device $dev

puts "\n\[SUCCESS\] Digilent Basys-3 FPGA successfully configured with canonical Novelty RMC-PUF!"
close_hw_target
disconnect_hw_server
close_hw_manager
