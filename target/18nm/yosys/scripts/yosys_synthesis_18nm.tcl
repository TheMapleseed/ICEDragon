# ICEDRAGON 18nm Yosys Synthesis Script
# Copyright 2024 TheMapleseed Inc. All rights reserved.

# Load 18nm process configuration
source ../../process_config.tcl

# Set synthesis parameters for 18nm
set SYNTH_SPEED 2
set SYNTH_AGGRESSIVE 1
set SYNTH_OPTIMIZE 1

# Target frequency for 18nm (3.0+ GHz)
set TARGET_FREQ 3000

# Load design
read_verilog -sv ../../../hw/quad_core_riscv_soc.sv
read_verilog -sv ../../../hw/riscv_core_64bit.sv
read_verilog -sv ../../../hw/mesi_cache_coherency.sv
read_verilog -sv ../../../hw/l2_cache_shared.sv
read_verilog -sv ../../../hw/l3_cache_shared.sv
read_verilog -sv ../../../hw/multi_core_interconnect.sv
read_verilog -sv ../../../hw/pcie5_controller_64lane.sv
read_verilog -sv ../../../hw/cxl3_controller.sv
read_verilog -sv ../../../hw/ddr5_controller.sv
read_verilog -sv ../../../hw/enhanced_axi_interconnect.sv
read_verilog -sv ../../../hw/branch_predictor.sv
read_verilog -sv ../../../hw/ooo_execution_engine.sv
read_verilog -sv ../../../hw/advanced_dvfs_controller.sv
read_verilog -sv ../../../hw/enhanced_memory_hierarchy.sv
read_verilog -sv ../../../hw/fused_muladd.sv

# Elaborate top module
hierarchy -top iguana_soc

# 18nm-specific synthesis optimizations
yosys opt_expr -fast -aggressive
yosys opt_clean -fast -aggressive
yosys check
yosys opt -nodffe -nosdff -fast -aggressive

# FSM optimization for 18nm
yosys fsm -fm_set_fsm_file ${report_dir}/icedragon_18nm_fsm_map.log

# Full optimization with 18nm constraints
yosys opt -full -fast -aggressive
yosys tee -q -o "${report_dir}/icedragon_18nm_initial_opt.rpt" stat

# Advanced optimizations for 18nm
yosys wreduce -fast -aggressive
yosys pmux2shiftx
yosys peepopt -fast -aggressive
yosys opt_clean -fast -aggressive
yosys share -fast -aggressive
yosys opt -fast -aggressive

# Booth multiplier optimization for 18nm
yosys booth -fast -aggressive

# Memory optimization for 18nm
yosys memory -fast -aggressive
yosys opt -fast -full -aggressive

# Additional 18nm optimizations
yosys opt_muxtree -fast
yosys opt_reduce -fast
yosys opt_merge -fast
yosys opt_dff -fast
yosys opt_clean -fast -aggressive

# Technology mapping for 18nm
yosys techmap -map +/techmap.v
yosys opt -fast -aggressive

# ABC optimization for 18nm
yosys abc -D 1 -constr ../../../constraints/icedragon_18nm.sdc

# Final optimization
yosys opt -fast -aggressive
yosys clean

# Generate reports
yosys tee -q -o "${report_dir}/icedragon_18nm_final.rpt" stat
yosys tee -q -o "${report_dir}/icedragon_18nm_area.rpt" stat -top iguana_soc

# Write netlist
write_verilog -noattr -noexpr -nohex -nodec ${report_dir}/icedragon_18nm_netlist.v
write_json ${report_dir}/icedragon_18nm_netlist.json

# Generate timing report
yosys tee -q -o "${report_dir}/icedragon_18nm_timing.rpt" stat -timing

# Generate power report
yosys tee -q -o "${report_dir}/icedragon_18nm_power.rpt" stat -power

# Generate area report
yosys tee -q -o "${report_dir}/icedragon_18nm_area_detailed.rpt" stat -area

puts "ICEDRAGON 18nm Synthesis Complete"
puts "Target Frequency: $TARGET_FREQ MHz"
puts "Process Node: $PROCESS_NODE"
puts "Reports generated in: $report_dir"
