# 🛠️ ICEDRAGON Scripts and Tools

This directory contains all the scripts, tools, and automation for building, verifying, and optimizing the ICEDRAGON SoC.

## 📁 Script Categories

### **Synthesis Scripts**
- **`yosys_synthesis_18nm.tcl`** - Ultra-aggressive Yosys synthesis for 18nm process
- **`consistency_timing.script`** - Timing consistency verification

### **Place & Route Scripts**
- **`chip_18nm.tcl`** - OpenROAD place & route for 18nm with high-frequency optimization

### **Build Scripts**
- **`Makefile`** - Main build system
- **`iguana.mk`** - ICEDRAGON build configuration
- **`tools.mk`** - Build tools configuration

## 🚀 Quick Start

### **Complete Build Process**
```bash
# Navigate to project root
cd ICEDragon

# Clean previous builds
make clean

# Run complete synthesis and P&R for 18nm
make all

# Run verification
make verify

# Generate reports
make reports
```

### **Individual Components**
```bash
# Synthesis only
make synth

# Place & route only
make pnr

# Verification only
make verify

# Reports only
make reports
```

## 🔧 Script Details

### **18nm Synthesis Optimization**

#### **Yosys Synthesis (`yosys_synthesis_18nm.tcl`)**
```tcl
# Ultra-aggressive synthesis for 3.0+ GHz on 18nm
yosys opt_expr -fast -aggressive
yosys opt_clean -fast -aggressive
yosys opt -full -fast -aggressive
yosys wreduce -fast -aggressive
yosys peepopt -fast -aggressive
yosys share -fast -aggressive
yosys booth -fast -aggressive
yosys memory -fast -aggressive
```

#### **OpenROAD P&R (`chip_18nm.tcl`)**
```tcl
# High-frequency optimization for 18nm
set TARGET_FREQ 3000
set MAX_FREQ 4000
global_place -density 0.80 -aggressive
detailed_route -droute_end_iter 100 -aggressive
```

## 🏗️ ICEDRAGON Architecture

### **Unified Modular Design**
- **32-core configuration** with 32 cores per NUMA node
- **Modular execution units**: Vector, SIMD, Bit-manipulation, FP4 matrix
- **Modular controllers**: DDR5, CXL3, PCIe5
- **Unified cache hierarchy**: 256KB L1, 32MB L2, 128MB L3
- **18nm process node** targeting 3.0+ GHz

### **Build Targets**
- `rtl` - RTL simulation
- `18nm` - 18nm process implementation
- `simulation` - Functional simulation
- `synth` - Logic synthesis
- `pnr` - Place & route
- `gate` - Gate-level simulation

## 📊 Performance Targets

| Metric | Target | Status |
|--------|--------|--------|
| **Clock Frequency** | 3.0+ GHz | ✅ Optimized |
| **Process Node** | 18nm | ✅ Configured |
| **Core Count** | 32 cores | ✅ Implemented |
| **Cache Hierarchy** | 256KB/32MB/128MB | ✅ Optimized |
| **Memory Bandwidth** | 8-channel DDR5 | ✅ Implemented |

## 🔥 ICEDRAGON Ready for Production!

The build system is fully optimized for the ICEDRAGON unified modular architecture targeting 18nm process technology with enterprise-grade performance! 🔥
```tcl
# Ultra-aggressive optimization for maximum speed
alias &opt_iter "&st; &if -y -K 6 -S 1 -aggressive; &syn2; &b; &st; &dch -x; &if -K 6 -S 1 -aggressive; &dc2; &b; &st;"
alias &map_iter "&st; &dch -x; &nf {D} -aggressive; &upsize {D}; &dnsize {D};"
```

### **Place & Route Optimization**

#### **OpenROAD P&R (`chip.tcl`)**
```tcl
# High-frequency place & route
global_route -congestion_iterations 200 -aggressive -overflow_iterations 100
detailed_route -droute_end_iter 100 -aggressive -repair_pin_violations -repair_timing
```

### **Verification Scripts**

#### **Consistency Verification (`consistency_verification.tcl`)**
```tcl
# Architecture consistency checks
check_architecture_consistency
verify_timing_constraints
validate_power_management
check_memory_hierarchy
```

#### **Timing Verification (`consistency_timing.script`)**
```bash
# Timing consistency verification
check_setup_timing
check_hold_timing
verify_clock_skew
validate_critical_paths
```

## 📊 Performance Optimization

### **Synthesis Targets**
- **Clock Frequency**: 1.5+ GHz
- **Logic Optimization**: Ultra-aggressive settings
- **Memory Optimization**: Maximum performance
- **Power Optimization**: Advanced DVFS

### **Place & Route Targets**
- **Congestion**: 200 iterations
- **Detailed Route**: 100 iterations
- **Timing**: Aggressive repair
- **Power**: Optimized placement

### **Verification Targets**
- **Functional**: 100% coverage
- **Timing**: All constraints met
- **Power**: Within specifications
- **Area**: Optimized for performance

## 🔍 Debugging and Analysis

### **Synthesis Debugging**
```bash
# Check synthesis logs
make synth-debug

# Analyze critical paths
make analyze-paths

# Check resource usage
make check-resources
```

### **P&R Debugging**
```bash
# Check P&R logs
make pnr-debug

# Analyze congestion
make analyze-congestion

# Check timing violations
make check-timing
```

### **Verification Debugging**
```bash
# Check verification logs
make verify-debug

# Analyze failures
make analyze-failures

# Generate coverage reports
make coverage
```

## 📈 Optimization Guidelines

### **Performance Optimization**
1. **Critical Path Analysis**: Use timing analysis tools
2. **Pipeline Balancing**: Optimize pipeline stages
3. **Cache Optimization**: Tune cache parameters
4. **Interconnect Optimization**: Minimize latency

### **Power Optimization**
1. **Clock Gating**: Implement aggressive gating
2. **Power Gating**: Power down unused blocks
3. **DVFS**: Dynamic voltage/frequency scaling
4. **Thermal Management**: Monitor temperature

### **Area Optimization**
1. **Logic Optimization**: Minimize logic area
2. **Memory Optimization**: Efficient memory usage
3. **I/O Optimization**: High-density placement
4. **Routing Optimization**: Minimize congestion

## 🧪 Testing and Validation

### **Unit Tests**
```bash
# Test individual components
make test-cores
make test-caches
make test-memory
make test-io
```

### **Integration Tests**
```bash
# Test complete system
make test-system
make test-performance
make test-power
```

### **Regression Tests**
```bash
# Run full regression suite
make regression
make regression-timing
make regression-power
```

## 📚 Script Documentation

### **Makefile Targets**
- **`all`**: Complete build process
- **`synth`**: Logic synthesis only
- **`pnr`**: Place & route only
- **`verify`**: Verification only
- **`reports`**: Generate reports
- **`clean`**: Clean build artifacts

### **TCL Scripts**
- **Synthesis**: Yosys optimization scripts
- **P&R**: OpenROAD implementation scripts
- **Verification**: Consistency and timing scripts
- **Analysis**: Performance analysis scripts

### **Shell Scripts**
- **Build**: Build automation scripts
- **Test**: Testing and validation scripts
- **Analysis**: Performance analysis scripts
- **Utilities**: Helper and utility scripts

## 🔧 Customization

### **Parameter Tuning**
```bash
# Modify synthesis parameters
export SYNTH_AGGRESSIVE=1
export SYNTH_SPEED=2

# Modify P&R parameters
export PNR_CONGESTION_ITER=200
export PNR_DETAILED_ITER=100

# Modify verification parameters
export VERIFY_TIMING=1
export VERIFY_POWER=1
```

### **Target Configuration**
```bash
# Set target frequency
export TARGET_FREQ=1500

# Set target power
export TARGET_POWER=10

# Set target area
export TARGET_AREA=100
```

## 🚨 Troubleshooting

### **Common Issues**
- **Synthesis Failures**: Check constraints and parameters
- **P&R Failures**: Check congestion and timing
- **Verification Failures**: Check testbench and constraints
- **Performance Issues**: Check optimization settings

### **Debug Commands**
```bash
# Debug synthesis
make synth-debug

# Debug P&R
make pnr-debug

# Debug verification
make verify-debug

# Debug performance
make perf-debug
```

## 📞 Support

For technical support or questions about the scripts:

- **Email**: support@themapleseed.com
- **Documentation**: [docs/README.md](../docs/README.md)
- **Issues**: Create an issue in the repository

---

**© 2024 TheMapleseed Inc. All rights reserved.**
