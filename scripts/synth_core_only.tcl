# ============================================================================
# File: scripts/synth_core_only.tcl
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Synthesizes standalone rmc_puf_core_only without UART or I/O
#              to benchmark exact logic slice LUTs.
# ============================================================================

set_param general.maxThreads 4

read_verilog ./rtl/puf_switch_stage.v
read_verilog ./rtl/apuf_stage_slice.v
read_verilog ./rtl/apuf_core.v
read_verilog ./rtl/rmc_counter_2d.v
read_verilog ./rtl/rmc_shift_buffer_2d.v
read_verilog ./rtl/rmc_puf_top.v
read_verilog ./rtl/rmc_puf_core_only.v

synth_design -top rmc_puf_core_only -part xc7a35tcpg236-1 -verilog_define SYNTHESIS_XILINX -flatten_hierarchy rebuilt

file mkdir ./reports
report_utilization -file ./reports/utilization_core_only.rpt
report_timing_summary -file ./reports/timing_core_only.rpt
