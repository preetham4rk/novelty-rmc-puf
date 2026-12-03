# ============================================================================
# File: scripts/run_sim.tcl
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Automated Vivado batch simulation script using xsim.
# ============================================================================

set part "xc7a35tcpg236-1"
create_project -in_memory -part $part

read_verilog [glob ./rtl/*.v]
read_verilog ./sim/tb_rmc_puf.v

set_property top tb_rmc_puf [get_filesets sim_1]

launch_simulation -mode behavioral
run 15000ns
