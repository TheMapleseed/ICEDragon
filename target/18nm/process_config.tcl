# ICEDRAGON 18nm Process Configuration
# Copyright 2024 TheMapleseed Inc. All rights reserved.

# Process Node Specifications
set PROCESS_NODE "18nm"
set FEATURE_SIZE 18
set TRANSISTOR_DENSITY 50e6  ;# transistors per mm²

# Voltage Specifications
set VDD_MIN 0.8
set VDD_NOM 1.2
set VDD_MAX 1.8
set VSS 0.0

# Temperature Range
set TEMP_MIN -40
set TEMP_NOM 25
set TEMP_MAX 125

# Clock Frequency Targets
set TARGET_FREQ 3000  ;# MHz
set MAX_FREQ 4000     ;# MHz (overclocked)

# Power Specifications
set POWER_IDLE 2.0    ;# Watts
set POWER_ACTIVE 8.0  ;# Watts
set POWER_PEAK 15.0   ;# Watts

# Area Targets
set DIE_AREA_MAX 100  ;# mm²
set CORE_AREA_MAX 50  ;# mm²

# Foundry Options
set FOUNDRY_PRIMARY "TSMC"
set FOUNDRY_ALT1 "Samsung"
set FOUNDRY_ALT2 "GlobalFoundries"

# Design Rules
set MIN_PITCH 36      ;# nm (2x feature size)
set MIN_WIDTH 18      ;# nm
set MIN_SPACING 18    ;# nm
set VIA_SIZE 18       ;# nm

# Metal Layers
set METAL_LAYERS 9
set METAL1_PITCH 36
set METAL2_PITCH 36
set METAL3_PITCH 36
set METAL4_PITCH 36
set METAL5_PITCH 36
set METAL6_PITCH 36
set METAL7_PITCH 36
set METAL8_PITCH 36
set METAL9_PITCH 36

# Via Specifications
set VIA1_SIZE 18
set VIA2_SIZE 18
set VIA3_SIZE 18
set VIA4_SIZE 18
set VIA5_SIZE 18
set VIA6_SIZE 18
set VIA7_SIZE 18
set VIA8_SIZE 18

# Library Specifications
set STD_CELL_HEIGHT 0.72  ;# um
set STD_CELL_WIDTH 0.18   ;# um
set BUFFER_DRIVE 1.0      ;# x1 drive strength

# Timing Specifications
set SETUP_TIME 0.1        ;# ns
set HOLD_TIME 0.05        ;# ns
set CLOCK_SKEW 0.05       ;# ns
set JITTER 0.02           ;# ns

# Power Specifications
set LEAKAGE_POWER 0.1     ;# mW per mm²
set DYNAMIC_POWER 1.0     ;# mW per MHz per mm²

# Memory Specifications
set SRAM_DENSITY 0.5      ;# Mbits per mm²
set DRAM_DENSITY 2.0      ;# Mbits per mm²

# I/O Specifications
set IO_VOLTAGE 1.8
set IO_DRIVE 2.0          ;# mA
set IO_LEAKAGE 0.01       ;# uA

# Package Specifications
set PACKAGE_TYPE "BGA"
set PACKAGE_PINS 1000
set PACKAGE_SIZE 25       ;# mm x mm

# Thermal Specifications
set THERMAL_RESISTANCE 0.5 ;# °C/W
set MAX_TEMP 125          ;# °C
set THERMAL_SHUTDOWN 120  ;# °C

# Reliability Specifications
set MTBF 1000000          ;# hours
set AGING_FACTOR 1.0      ;# no aging
set ESD_PROTECTION 2000   ;# V

# Process Corners
set PROCESS_CORNERS {
    "TT"  ;# Typical-Typical
    "FF"  ;# Fast-Fast
    "SS"  ;# Slow-Slow
    "FS"  ;# Fast-Slow
    "SF"  ;# Slow-Fast
}

# Voltage Corners
set VOLTAGE_CORNERS {
    "1.2V"  ;# Nominal
    "1.0V"  ;# Low voltage
    "1.4V"  ;# High voltage
}

# Temperature Corners
set TEMPERATURE_CORNERS {
    "25C"   ;# Room temperature
    "0C"    ;# Cold
    "85C"   ;# Hot
    "125C"  ;# Maximum
}

# Design Rules Check (DRC)
set DRC_RULES {
    "min_width" 18
    "min_spacing" 18
    "min_area" 324
    "min_enclosure" 9
    "min_overlap" 9
}

# Layout vs. Schematic (LVS)
set LVS_RULES {
    "device_matching" "exact"
    "net_matching" "exact"
    "property_matching" "exact"
}

# Antenna Rules
set ANTENNA_RULES {
    "max_ratio" 400
    "max_area" 0.5
    "max_cumulative" 0.5
}

# Density Rules
set DENSITY_RULES {
    "min_density" 0.2
    "max_density" 0.8
    "target_density" 0.5
}

# Power Planning
set POWER_PLANNING {
    "power_ring_width" 10
    "power_strap_width" 5
    "power_strap_pitch" 100
    "power_mesh" "hierarchical"
}

# Clock Tree Synthesis
set CLOCK_TREE {
    "max_skew" 0.1
    "max_transition" 0.2
    "max_capacitance" 0.5
    "buffer_type" "CLKBUF"
}

# Place and Route
set PLACE_ROUTE {
    "congestion_iterations" 100
    "detailed_route_iterations" 50
    "timing_driven" true
    "power_driven" true
}

# Verification
set VERIFICATION {
    "functional_coverage" 95
    "timing_coverage" 100
    "power_coverage" 100
    "area_coverage" 100
}

# Manufacturing
set MANUFACTURING {
    "yield_target" 90
    "defect_density" 0.1
    "process_variation" 0.1
    "test_coverage" 95
}

# Cost Analysis
set COST_ANALYSIS {
    "wafer_cost" 3000
    "die_cost" 20
    "mask_cost" 2000000
    "test_cost" 5
}

# Performance Targets
set PERFORMANCE_TARGETS {
    "clock_frequency" 3000
    "power_efficiency" 3.0
    "area_efficiency" 2.0
    "yield_efficiency" 0.9
}

# Export configuration
puts "ICEDRAGON 18nm Process Configuration Loaded"
puts "Target Frequency: $TARGET_FREQ MHz"
puts "Target Power: $POWER_ACTIVE W"
puts "Target Area: $DIE_AREA_MAX mm²"
puts "Primary Foundry: $FOUNDRY_PRIMARY"
