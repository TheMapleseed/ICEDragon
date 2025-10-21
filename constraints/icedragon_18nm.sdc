# ICEDRAGON 18nm Design Constraints
# Copyright 2024 TheMapleseed Inc. All rights reserved.

# Create clocks for 18nm (3.0+ GHz)
create_clock -name clk -period 0.33 -waveform {0 0.165} [get_ports clk_i]
create_clock -name pcie_clk -period 0.4 -waveform {0 0.2} [get_ports pcie_refclk_p]
create_clock -name cxl_clk -period 0.4 -waveform {0 0.2} [get_ports cxl_refclk_p]
create_clock -name ddr_clk -period 0.3 -waveform {0 0.15} [get_ports ddr5_ck_t]

# Clock groups
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks pcie_clk]
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks cxl_clk]
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks ddr_clk]

# Clock uncertainty for 18nm
set_clock_uncertainty -setup 0.05 [get_clocks clk]
set_clock_uncertainty -hold 0.02 [get_clocks clk]
set_clock_uncertainty -setup 0.04 [get_clocks pcie_clk]
set_clock_uncertainty -hold 0.02 [get_clocks pcie_clk]
set_clock_uncertainty -setup 0.04 [get_clocks cxl_clk]
set_clock_uncertainty -hold 0.02 [get_clocks cxl_clk]
set_clock_uncertainty -setup 0.03 [get_clocks ddr_clk]
set_clock_uncertainty -hold 0.01 [get_clocks ddr_clk]

# Clock latency for 18nm
set_clock_latency -source 0.1 [get_clocks clk]
set_clock_latency -source 0.1 [get_clocks pcie_clk]
set_clock_latency -source 0.1 [get_clocks cxl_clk]
set_clock_latency -source 0.1 [get_clocks ddr_clk]

# Clock transition for 18nm
set_clock_transition 0.1 [get_clocks clk]
set_clock_transition 0.1 [get_clocks pcie_clk]
set_clock_transition 0.1 [get_clocks cxl_clk]
set_clock_transition 0.1 [get_clocks ddr_clk]

# Input delays for 18nm
set_input_delay -clock clk -max 0.2 [get_ports rst_ni]
set_input_delay -clock clk -max 0.2 [get_ports test_mode_i]
set_input_delay -clock clk -max 0.2 [get_ports boot_mode_0_i]
set_input_delay -clock clk -max 0.2 [get_ports boot_mode_1_i]
set_input_delay -clock clk -max 0.2 [get_ports rtc_i]

# JTAG input delays
set_input_delay -clock clk -max 0.2 [get_ports jtag_tck_i]
set_input_delay -clock clk -max 0.2 [get_ports jtag_trst_ni]
set_input_delay -clock clk -max 0.2 [get_ports jtag_tms_i]
set_input_delay -clock clk -max 0.2 [get_ports jtag_tdi_i]

# SPI input delays
set_input_delay -clock clk -max 0.2 [get_ports spih_sd_i]

# Serial link input delays
set_input_delay -clock clk -max 0.2 [get_ports slink_rcv_clk_i]
set_input_delay -clock clk -max 0.2 [get_ports slink_i]

# DDR5 input delays
set_input_delay -clock ddr_clk -max 0.1 [get_ports ddr5_dq]
set_input_delay -clock ddr_clk -max 0.1 [get_ports ddr5_dqs_t]
set_input_delay -clock ddr_clk -max 0.1 [get_ports ddr5_dqs_c]
set_input_delay -clock ddr_clk -max 0.1 [get_ports ddr5_dm_dbi_n]

# CXL input delays
set_input_delay -clock cxl_clk -max 0.1 [get_ports cxl_rx_p]
set_input_delay -clock cxl_clk -max 0.1 [get_ports cxl_rx_n]

# PCIe input delays
set_input_delay -clock pcie_clk -max 0.1 [get_ports pcie_rx_p]
set_input_delay -clock pcie_clk -max 0.1 [get_ports pcie_rx_n]

# Output delays for 18nm
set_output_delay -clock clk -max 0.2 [get_ports jtag_tdo_o]
set_output_delay -clock clk -max 0.2 [get_ports jtag_tdo_oe_o]

# SPI output delays
set_output_delay -clock clk -max 0.2 [get_ports spih_sck_o]
set_output_delay -clock clk -max 0.2 [get_ports spih_sck_en_o]
set_output_delay -clock clk -max 0.2 [get_ports spih_csb_o]
set_output_delay -clock clk -max 0.2 [get_ports spih_csb_en_o]
set_output_delay -clock clk -max 0.2 [get_ports spih_sd_o]
set_output_delay -clock clk -max 0.2 [get_ports spih_sd_en_o]

# Serial link output delays
set_output_delay -clock clk -max 0.2 [get_ports slink_rcv_clk_o]
set_output_delay -clock clk -max 0.2 [get_ports slink_o]

# VGA output delays
set_output_delay -clock clk -max 0.2 [get_ports vga_hsync_o]
set_output_delay -clock clk -max 0.2 [get_ports vga_vsync_o]
set_output_delay -clock clk -max 0.2 [get_ports vga_red_o]
set_output_delay -clock clk -max 0.2 [get_ports vga_green_o]
set_output_delay -clock clk -max 0.2 [get_ports vga_blue_o]

# DDR5 output delays
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_ck_t]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_ck_c]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_cs_n]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_act_n]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_addr]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_bg]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_ba]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_cke]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_odt]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_reset_n]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_par]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_dq]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_dqs_t]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_dqs_c]
set_output_delay -clock ddr_clk -max 0.1 [get_ports ddr5_dm_dbi_n]

# CXL output delays
set_output_delay -clock cxl_clk -max 0.1 [get_ports cxl_tx_p]
set_output_delay -clock cxl_clk -max 0.1 [get_ports cxl_tx_n]

# PCIe output delays
set_output_delay -clock pcie_clk -max 0.1 [get_ports pcie_tx_p]
set_output_delay -clock pcie_clk -max 0.1 [get_ports pcie_tx_n]

# Driving cells for 18nm
set_driving_cell -lib_cell CLKBUF -pin Y [get_ports clk_i]
set_driving_cell -lib_cell CLKBUF -pin Y [get_ports pcie_refclk_p]
set_driving_cell -lib_cell CLKBUF -pin Y [get_ports cxl_refclk_p]

# Load cells for 18nm
set_load 0.1 [get_ports jtag_tdo_o]
set_load 0.1 [get_ports jtag_tdo_oe_o]
set_load 0.1 [get_ports spih_sck_o]
set_load 0.1 [get_ports spih_sck_en_o]
set_load 0.1 [get_ports spih_csb_o]
set_load 0.1 [get_ports spih_csb_en_o]
set_load 0.1 [get_ports spih_sd_o]
set_load 0.1 [get_ports spih_sd_en_o]
set_load 0.1 [get_ports slink_rcv_clk_o]
set_load 0.1 [get_ports slink_o]
set_load 0.1 [get_ports vga_hsync_o]
set_load 0.1 [get_ports vga_vsync_o]
set_load 0.1 [get_ports vga_red_o]
set_load 0.1 [get_ports vga_green_o]
set_load 0.1 [get_ports vga_blue_o]

# DDR5 load cells
set_load 0.05 [get_ports ddr5_ck_t]
set_load 0.05 [get_ports ddr5_ck_c]
set_load 0.05 [get_ports ddr5_cs_n]
set_load 0.05 [get_ports ddr5_act_n]
set_load 0.05 [get_ports ddr5_addr]
set_load 0.05 [get_ports ddr5_bg]
set_load 0.05 [get_ports ddr5_ba]
set_load 0.05 [get_ports ddr5_cke]
set_load 0.05 [get_ports ddr5_odt]
set_load 0.05 [get_ports ddr5_reset_n]
set_load 0.05 [get_ports ddr5_par]
set_load 0.05 [get_ports ddr5_dq]
set_load 0.05 [get_ports ddr5_dqs_t]
set_load 0.05 [get_ports ddr5_dqs_c]
set_load 0.05 [get_ports ddr5_dm_dbi_n]

# CXL load cells
set_load 0.05 [get_ports cxl_tx_p]
set_load 0.05 [get_ports cxl_tx_n]

# PCIe load cells
set_load 0.05 [get_ports pcie_tx_p]
set_load 0.05 [get_ports pcie_tx_n]

# False paths for 18nm
set_false_path -from [get_ports rst_ni] -to [all_registers]
set_false_path -from [get_ports test_mode_i] -to [all_registers]

# Multicycle paths for 18nm
set_multicycle_path -setup 2 -from [get_clocks clk] -to [get_clocks pcie_clk]
set_multicycle_path -hold 1 -from [get_clocks clk] -to [get_clocks pcie_clk]
set_multicycle_path -setup 2 -from [get_clocks clk] -to [get_clocks cxl_clk]
set_multicycle_path -hold 1 -from [get_clocks clk] -to [get_clocks cxl_clk]
set_multicycle_path -setup 2 -from [get_clocks clk] -to [get_clocks ddr_clk]
set_multicycle_path -hold 1 -from [get_clocks clk] -to [get_clocks ddr_clk]

# Case analysis for 18nm
set_case_analysis 0 [get_ports test_mode_i]
set_case_analysis 0 [get_ports rst_ni]

# Power constraints for 18nm
set_max_dynamic_power 8.0
set_max_leakage_power 2.0

# Area constraints for 18nm
set_max_area 100

# Timing constraints for 18nm
set_max_transition 0.2 [all_inputs]
set_max_transition 0.2 [all_outputs]
set_max_capacitance 0.5 [all_inputs]
set_max_capacitance 0.5 [all_outputs]

# Clock gating for 18nm
set_clock_gating_style -positive_edge_logic {integrated} -negative_edge_logic {integrated}

# Power gating for 18nm
set_power_gating_style -power_gating_style {integrated} -power_gating_control {integrated}

# Voltage island constraints for 18nm
set_voltage_island -name core -voltage 1.2
set_voltage_island -name io -voltage 1.8
set_voltage_island -name ddr -voltage 1.1
set_voltage_island -name pcie -voltage 0.9
set_voltage_island -name cxl -voltage 0.9

# Temperature constraints for 18nm
set_operating_conditions -library typical -temperature 25 -voltage 1.2

# Process corner constraints for 18nm
set_operating_conditions -library typical -temperature 25 -voltage 1.2
set_operating_conditions -library fast -temperature 0 -voltage 1.4
set_operating_conditions -library slow -temperature 85 -voltage 1.0

# Wire load model for 18nm
set_wire_load_model -name "18nm_wire_load" -library typical

# Wire load selection for 18nm
set_wire_load_selection -name "18nm_wire_load" -library typical

# Design rules for 18nm
set_max_fanout 50 [all_inputs]
set_max_fanout 50 [all_outputs]

# Clock domain crossing constraints for 18nm
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks pcie_clk]
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks cxl_clk]
set_clock_groups -asynchronous -group [get_clocks clk] -group [get_clocks ddr_clk]

# Reset constraints for 18nm
set_reset_path -from [get_ports rst_ni] -to [all_registers]

# Scan constraints for 18nm
set_scan_configuration -chain_count 4 -chain_length 1000

# Boundary scan constraints for 18nm
set_boundary_scan_configuration -chain_count 1 -chain_length 100

# Test constraints for 18nm
set_test_hold 0.1 [all_registers]
set_test_setup 0.1 [all_registers]

puts "ICEDRAGON 18nm Design Constraints Loaded"
puts "Target Frequency: 3000 MHz"
puts "Process Node: 18nm"
puts "Voltage: 1.2V nominal"
puts "Temperature: 25°C nominal"
