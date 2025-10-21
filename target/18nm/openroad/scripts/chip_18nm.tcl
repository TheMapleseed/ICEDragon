# ICEDRAGON 18nm OpenROAD Place & Route Script
# Copyright 2024 TheMapleseed Inc. All rights reserved.

# Load 18nm process configuration
source ../../process_config.tcl

# Set design parameters
set DESIGN_NAME "icedragon_18nm"
set TOP_MODULE "iguana_soc"

# Load design
read_verilog ${report_dir}/icedragon_18nm_netlist.v
link_design $TOP_MODULE

# Load 18nm technology files
read_liberty -lib ../../../lib/18nm/typical.lib
read_lef ../../../tech/18nm/tech.lef
read_lef ../../../lib/18nm/cells.lef

# Set design constraints for 18nm
read_sdc ../../../constraints/icedragon_18nm.sdc

# Initialize floorplan for 18nm
initialize_floorplan -die_area "0 0 10000 10000" -core_area "1000 1000 9000 9000"

# Place I/O pins for 18nm
place_pins -random

# Global placement for 18nm
global_placement -density 0.6 -overflow 0.1

# Detailed placement for 18nm
detailed_placement -density 0.6

# Clock tree synthesis for 18nm
clock_tree_synthesis -root_buf CLKBUF -buf_list CLKBUF -wire_unit 20

# Global routing for 18nm
global_route -guide_file ${report_dir}/icedragon_18nm_route.guide \
    -congestion_report_file ${report_dir}/icedragon_18nm_congestion.rpt \
    -congestion_iterations 100 \
    -allow_congestion \
    -timing_driven

# Detailed routing for 18nm
detailed_route -output_drc ${report_dir}/icedragon_18nm_route_drc.rpt \
    -bottom_routing_layer Metal1 \
    -top_routing_layer Metal9 \
    -droute_end_iter 50 \
    -drc_report_iter_step 5 \
    -clean_patches \
    -save_guide_updates \
    -verbose 1 \
    -timing_driven

# Fill insertion for 18nm
filler_placement -filler_cells "FILL FILL2 FILL4 FILL8"

# Antenna repair for 18nm
repair_antennas -iterations 3

# Final optimization for 18nm
optimize_mirroring
check_placement -verbose

# Generate reports
report_design_area
report_tns
report_wns
report_power
report_design_area

# Write final outputs
write_def ${report_dir}/icedragon_18nm.def
write_verilog ${report_dir}/icedragon_18nm_final.v
write_sdf ${report_dir}/icedragon_18nm.sdf
write_spef ${report_dir}/icedragon_18nm.spef

# Generate timing report
report_timing -max_paths 100 -path_type full_clock -format full_clock > ${report_dir}/icedragon_18nm_timing.rpt

# Generate power report
report_power -verbose > ${report_dir}/icedragon_18nm_power.rpt

# Generate area report
report_design_area -verbose > ${report_dir}/icedragon_18nm_area.rpt

# Generate DRC report
report_drc -verbose > ${report_dir}/icedragon_18nm_drc.rpt

puts "ICEDRAGON 18nm Place & Route Complete"
puts "Target Frequency: $TARGET_FREQ MHz"
puts "Process Node: $PROCESS_NODE"
puts "Reports generated in: $report_dir"
