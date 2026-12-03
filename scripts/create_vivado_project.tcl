# ============================================================================
# File: scripts/create_vivado_project.tcl
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Generates the full, persistent Vivado Project (.xpr) for Basys-3.
# ============================================================================

set proj_name "Basys3_Novelty_PUF"
set proj_dir  [file normalize "./vivado_project"]
set part      "xc7a35tcpg236-1"

puts "================================================================="
puts "  CREATING VIVADO PROJECT: $proj_name"
puts "  Directory: $proj_dir"
puts "  Part:      $part (Digilent Basys-3 Artix-7)"
puts "================================================================="

# Create directory and project
file mkdir $proj_dir
create_project $proj_name $proj_dir -part $part -force

# 1. Add Design RTL Sources
puts "--> Adding RTL source files..."
add_files -norecurse [glob ./rtl/*.v]
set_property top basys3_rmc_puf_uart_top [current_fileset]
update_compile_order -fileset sources_1

# 2. Add Physical Constraints
puts "--> Adding XDC constraint files..."
add_files -fileset constrs_1 -norecurse ./constraints/Basys3_Novelty_PUF.xdc

# 3. Add Simulation Testbench
puts "--> Adding Simulation testbench..."
add_files -fileset sim_1 -norecurse ./sim/tb_rmc_puf.v
set_property top tb_rmc_puf [get_filesets sim_1]
set_property -name {xsim.simulate.runtime} -value {15000ns} -objects [get_filesets sim_1]
set_property -name {xsim.compile.xvlog.more_options} -value {-d SIM_DELAYS} -objects [get_filesets sim_1]
update_compile_order -fileset sim_1

# 4. Configure Synthesis & Implementation Settings for PUF
set_property verilog_define {SYNTHESIS_XILINX} [get_filesets sources_1]
set_property strategy "Vivado Synthesis Defaults" [get_runs synth_1]
set_property strategy "Vivado Implementation Defaults" [get_runs impl_1]

# Save and close project
close_project

puts "================================================================="
puts "  PROJECT CREATED SUCCESSFULLY!"
puts "  Project File: $proj_dir/$proj_name.xpr"
puts "================================================================="
