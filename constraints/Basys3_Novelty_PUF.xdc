## ============================================================================
## File: constraints/Basys3_RMC_PUF.xdc
## Project: RMC PUF Implementation on Digilent Basys-3 (Artix-7 XC7A35T-1CPG236C)
## Description: Complete Pin and Physical Synthesis Constraints for RMC PUF.
## ============================================================================

## ----------------------------------------------------------------------------
## Clock signal (100 MHz oscillator onboard Basys-3)
## ----------------------------------------------------------------------------
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

## ----------------------------------------------------------------------------
## Pushbutton (btnC as active-high Reset)
## ----------------------------------------------------------------------------
set_property PACKAGE_PIN U18 [get_ports btnC]
set_property IOSTANDARD LVCMOS33 [get_ports btnC]

## ----------------------------------------------------------------------------
## USB-UART Interface (FTDI bridge on Basys-3)
## ----------------------------------------------------------------------------
set_property PACKAGE_PIN B18 [get_ports RsRx]
set_property IOSTANDARD LVCMOS33 [get_ports RsRx]
set_property PACKAGE_PIN A18 [get_ports RsTx]
set_property IOSTANDARD LVCMOS33 [get_ports RsTx]

## ----------------------------------------------------------------------------
## LEDs (16 onboard LEDs)
## ----------------------------------------------------------------------------
set_property PACKAGE_PIN U16 [get_ports {led[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[0]}]
set_property PACKAGE_PIN E19 [get_ports {led[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[1]}]
set_property PACKAGE_PIN U19 [get_ports {led[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[2]}]
set_property PACKAGE_PIN V19 [get_ports {led[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[3]}]
set_property PACKAGE_PIN W18 [get_ports {led[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[4]}]
set_property PACKAGE_PIN U15 [get_ports {led[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[5]}]
set_property PACKAGE_PIN U14 [get_ports {led[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[6]}]
set_property PACKAGE_PIN V14 [get_ports {led[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[7]}]
set_property PACKAGE_PIN V13 [get_ports {led[8]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[8]}]
set_property PACKAGE_PIN V3 [get_ports {led[9]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[9]}]
set_property PACKAGE_PIN W3 [get_ports {led[10]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[10]}]
set_property PACKAGE_PIN U3 [get_ports {led[11]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[11]}]
set_property PACKAGE_PIN P3 [get_ports {led[12]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[12]}]
set_property PACKAGE_PIN N3 [get_ports {led[13]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[13]}]
set_property PACKAGE_PIN P1 [get_ports {led[14]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[14]}]
set_property PACKAGE_PIN L1 [get_ports {led[15]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[15]}]

## ----------------------------------------------------------------------------
## Switches (16 onboard slide switches)
## ----------------------------------------------------------------------------
set_property PACKAGE_PIN V17 [get_ports {sw[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[0]}]
set_property PACKAGE_PIN V16 [get_ports {sw[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[1]}]
set_property PACKAGE_PIN W16 [get_ports {sw[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[2]}]
set_property PACKAGE_PIN W17 [get_ports {sw[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[3]}]
set_property PACKAGE_PIN W15 [get_ports {sw[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[4]}]
set_property PACKAGE_PIN V15 [get_ports {sw[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[5]}]
set_property PACKAGE_PIN W14 [get_ports {sw[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[6]}]
set_property PACKAGE_PIN W13 [get_ports {sw[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[7]}]
set_property PACKAGE_PIN V2 [get_ports {sw[8]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[8]}]
set_property PACKAGE_PIN T3 [get_ports {sw[9]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[9]}]
set_property PACKAGE_PIN T2 [get_ports {sw[10]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[10]}]
set_property PACKAGE_PIN R3 [get_ports {sw[11]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[11]}]
set_property PACKAGE_PIN W2 [get_ports {sw[12]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[12]}]
set_property PACKAGE_PIN U1 [get_ports {sw[13]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[13]}]
set_property PACKAGE_PIN T1 [get_ports {sw[14]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[14]}]
set_property PACKAGE_PIN R2 [get_ports {sw[15]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sw[15]}]

## ----------------------------------------------------------------------------
## Physical PUF Constraints: Preservation, Routing & Floorplanning
## ----------------------------------------------------------------------------
## Place stages symmetrically in a contiguous Slice column to prevent routing skews
## (Keeps relative stage spacing tight across the XC7A35T floorplan)
set_property -quiet LOCK_PINS {I0:A6 I1:A5 I2:A4} [get_cells -quiet -hierarchical -filter {NAME =~ *lut_mux0*}]
set_property -quiet LOCK_PINS {I0:A6 I1:A5 I2:A4} [get_cells -quiet -hierarchical -filter {NAME =~ *lut_mux1*}]

## Approach B Floorplanning: Tightly pack APUF delay chain into a vertical slice column
create_pblock pblock_apuf_core
add_cells_to_pblock [get_pblocks pblock_apuf_core] [get_cells -quiet -hierarchical -filter {NAME =~ *u_apuf_core*}]
resize_pblock [get_pblocks pblock_apuf_core] -add {SLICE_X36Y0:SLICE_X41Y49}

## False paths for asynchronous board I/O peripherals
set_false_path -from [get_ports {btnC RsRx sw[*]}]
set_false_path -to [get_ports {RsTx led[*]}]

## DRC & Methodology Waivers for Physical Arbiter PUF Architecture
create_waiver -type METHODOLOGY -id {TIMING-17} -description "Arbiter PUF delay line clocks"
create_waiver -type METHODOLOGY -id {LUTAR-1} -description "Reset logic alert"
create_waiver -type METHODOLOGY -id {TIMING-18} -description "Asynchronous board I/O peripherals"
create_waiver -type DRC -id {PDRC-153} -description "Gated clock on PUF delay line"
create_waiver -type DRC -id {PLHOLDVIO-2} -description "Hold check on PUF delay line"

## Configuration properties for Basys-3 Quad SPI Flash
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]
