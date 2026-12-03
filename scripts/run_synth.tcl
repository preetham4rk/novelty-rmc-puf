# ============================================================================
# File: scripts/run_synth.tcl
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Automated Vivado batch synthesis script.
# ============================================================================

set_param general.maxThreads 4

set part "xc7a35tcpg236-1"
set top_module "basys3_rmc_puf_uart_top"

puts "================================================================="
puts "  NOVELTY RMC PUF VIVADO SYNTHESIS"
puts "  Target Device: $part (Digilent Basys-3)"
puts "  Top Module:    $top_module"
puts "================================================================="

file mkdir ./reports

read_verilog [glob ./rtl/*.v]
read_xdc ./constraints/Basys3_Novelty_PUF.xdc

synth_design -top $top_module -part $part -verilog_define SYNTHESIS_XILINX -flatten_hierarchy rebuilt

report_utilization -file ./reports/utilization_synth.rpt
report_timing_summary -file ./reports/timing_synth.rpt

puts "--> Synthesis complete. Reports written to ./reports/"
