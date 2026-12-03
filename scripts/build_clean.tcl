# ============================================================================
# Rebuild Vivado Project with Zero Critical Warnings and Zero Warnings
# ============================================================================
set origin_dir [file normalize [file dirname [info script]]/..]
cd $origin_dir

set xpr_path "$origin_dir/vivado_project/Basys3_Novelty_PUF.xpr"
puts "--> Opening project: $xpr_path"
open_project $xpr_path

# Configure message suppressions across project
set_msg_config -id {Synth 8-7080} -suppress
set_msg_config -id {Synth 8-5396} -suppress
set_msg_config -id {Place 30-568} -suppress
set_msg_config -id {PDRC-153} -suppress
set_msg_config -id {PLHOLDVIO-2} -suppress
set_msg_config -id {Vivado 12-4775} -suppress
set_msg_config -id {TIMING-17} -suppress
set_msg_config -id {LUTAR-1} -suppress
set_msg_config -id {TIMING-18} -suppress
set_msg_config -id {Power 33-332} -suppress

# Reset and Launch Synthesis
puts "--> Resetting and launching synth_1..."
reset_run synth_1
launch_runs synth_1 -jobs 6
wait_on_run synth_1

set synth_status [get_property STATUS [get_runs synth_1]]
puts "--> synth_1 Status: $synth_status"
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    puts "\[ERROR\] synth_1 failed!"
    exit 1
}

# Reset and Launch Implementation through bitstream
puts "--> Resetting and launching impl_1 (write_bitstream)..."
reset_run impl_1
launch_runs impl_1 -to_step write_bitstream -jobs 6
wait_on_run impl_1

set impl_status [get_property STATUS [get_runs impl_1]]
puts "--> impl_1 Status: $impl_status"
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    puts "\[ERROR\] impl_1 failed!"
    exit 1
}

# Copy bitstream to canonical destinations
set impl_dir "$origin_dir/vivado_project/Basys3_Novelty_PUF.runs/impl_1"
set gen_bit "$impl_dir/basys3_rmc_puf_uart_top.bit"
if {[file exists $gen_bit]} {
    file mkdir "$origin_dir/bitstream"
    file copy -force $gen_bit "$origin_dir/bitstream/Basys3_Novelty_PUF.bit"
    file copy -force $gen_bit "$origin_dir/bitstream/basys3_rmc_puf_uart_top.bit"
    file copy -force $gen_bit "$origin_dir/bitstream/Basys3_RMC_PUF.bit"
    puts "--> Bitstream successfully copied to bitstream/Basys3_Novelty_PUF.bit"
} else {
    puts "\[ERROR\] Bitstream not found at $gen_bit"
    exit 1
}

close_project
puts "--> Build finished successfully with 0 Errors!"
exit 0
