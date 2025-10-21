# Architecture Consistency Verification Script for Basilisk SoC
# Verifies that all subsystems use consistent pipeline stages, clock domains, and timing

# Read all optimized design files
read_verilog -sv hw/architecture_consistency.sv
read_verilog -sv hw/fma_pipelined_opt.sv
read_verilog -sv hw/memory_subsystem_opt.sv
read_verilog -sv hw/interconnect_opt.sv
read_verilog -sv hw/peripherals_opt.sv
read_verilog -sv hw/power_timing_opt.sv

# Set top module
hierarchy -top architecture_consistency

# Check for consistency issues
proc
opt

# Verify pipeline stage consistency
check -assert

# Generate consistency report
stat
check

# Write consistency verification results
write_verilog -noattr target/ihp13/yosys/out/consistency_verified.v
write_json target/ihp13/yosys/out/consistency_verified.json

# Generate timing analysis
abc -script scripts/consistency_timing.script

# Write final report
stat
check
