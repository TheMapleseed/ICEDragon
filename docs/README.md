# 🔧 Basilisk SoC Hardware Documentation

This directory contains comprehensive documentation for the Basilisk SoC hardware implementation.

## 📁 Documentation Structure

### **Architecture Documentation**
- **`CONSISTENCY_REVIEW.md`** - Architecture consistency review and verification
- **`ARCHITECTURE_OVERVIEW.md`** - Detailed architecture overview
- **`PERFORMANCE_ANALYSIS.md`** - Performance analysis and benchmarks

### **Implementation Guides**
- **`SYNTHESIS_GUIDE.md`** - Logic synthesis optimization guide
- **`P&R_GUIDE.md`** - Place & route implementation guide
- **`VERIFICATION_GUIDE.md`** - Verification methodology and procedures

### **API Documentation**
- **`INTERFACE_SPECS.md`** - Interface specifications and protocols
- **`REGISTER_MAP.md`** - Register map and memory layout
- **`INSTRUCTION_SET.md`** - Complete instruction set documentation

## 🏗️ Hardware Components

### **Core Subsystem**
- **Quad-Core RISC-V Architecture**
  - 4x 64-bit RISC-V CVA6 cores
  - Full RV64IMAFDC instruction set support
  - Out-of-order execution with advanced branch prediction
  - MESI cache coherency protocol

### **Memory Subsystem**
- **L1 Cache (Per Core)**
  - 32KB instruction cache (4-way, 8-byte blocks)
  - 32KB data cache (4-way, 8-byte blocks)
  - 2-cycle access latency

- **L2 Cache (Shared)**
  - 512KB shared cache (8-way, 16-byte blocks)
  - 4-cycle access latency
  - MESI coherency support

- **L3 Cache (Shared)**
  - 8MB shared cache (16-way, 32-byte blocks)
  - 8-cycle access latency
  - Advanced prefetching

### **Memory Controllers**
- **DDR5 Controller**
  - 8-channel DDR5-6400 (3.2 GHz)
  - 410 Gbps total bandwidth
  - Advanced multi-channel load balancing
  - Performance monitoring

- **CXL 3.0 Controller**
  - 16-lane CXL 3.0 (32 GT/s per lane)
  - 512 Gbps theoretical bandwidth
  - MESI coherency protocol
  - 64GB memory expansion capability

### **I/O Subsystem**
- **PCIe 5.0 Controller**
  - 64 lanes (4x 16-lane slots)
  - 2,048 Gbps total bandwidth
  - 32 PCIe functions, 1,024 VFs
  - Advanced DMA engine

- **Enhanced AXI Interconnect**
  - 8 masters, 16 slaves
  - 512-bit data width
  - Priority-based arbitration
  - QoS support

## 🔧 Implementation Details

### **Synthesis Optimization**
- **Ultra-Aggressive Settings**
  - Yosys with `-aggressive` flags
  - ABC speed optimization
  - Memory optimization for maximum performance

### **Place & Route**
- **High-Frequency P&R**
  - OpenROAD with aggressive settings
  - 200 congestion iterations
  - 100 detailed route iterations
  - Timing-driven optimization

### **Power Management**
- **Dynamic Voltage & Frequency Scaling**
  - 8 voltage levels
  - 8 frequency levels
  - 4 power domains
  - Thermal monitoring

## 📊 Performance Characteristics

### **Timing**
- **Target Clock**: 1.5+ GHz
- **Critical Path**: Optimized for maximum frequency
- **Setup/Hold**: Meets timing requirements
- **Clock Skew**: Minimized with balanced clock tree

### **Power**
- **Dynamic Power**: Optimized with DVFS
- **Leakage Power**: Controlled with power gating
- **Thermal**: Monitored and managed
- **Efficiency**: Advanced power management

### **Area**
- **Core Area**: Optimized for performance
- **Memory Area**: Efficient cache implementation
- **I/O Area**: High-density pad placement
- **Total Area**: Optimized for target process

## 🧪 Verification

### **Functional Verification**
- **Unit Tests**: Individual component testing
- **Integration Tests**: System-level testing
- **Performance Tests**: Benchmark validation
- **Stress Tests**: Maximum load testing

### **Timing Verification**
- **Static Timing Analysis**: Critical path analysis
- **Hold Time Checks**: Minimum delay verification
- **Clock Domain Crossing**: CDC verification
- **Power Analysis**: Dynamic and static power

### **Physical Verification**
- **Design Rule Checks**: DRC compliance
- **Layout vs. Schematic**: LVS verification
- **Antenna Checks**: ESD protection
- **Metal Density**: Process requirements

## 🚀 Getting Started

### **Prerequisites**
- Yosys (Logic synthesis)
- OpenROAD (Place & route)
- IHP 130nm BiCMOS PDK
- SystemVerilog compiler
- Make build system

### **Build Process**
```bash
# Navigate to project root
cd ICEDragon

# Run synthesis
make synth

# Run place & route
make pnr

# Run verification
make verify

# Generate reports
make reports
```

### **Customization**
- **Core Count**: Modify `NUM_CORES` parameter
- **Cache Size**: Adjust cache parameters
- **Memory Size**: Configure memory controllers
- **I/O Configuration**: Modify I/O controllers

## 📈 Optimization Guidelines

### **Performance Optimization**
1. **Critical Path Analysis**: Identify and optimize critical paths
2. **Pipeline Balancing**: Balance pipeline stages for maximum frequency
3. **Cache Optimization**: Optimize cache parameters for hit rate
4. **Interconnect Optimization**: Minimize latency and maximize bandwidth

### **Power Optimization**
1. **Clock Gating**: Implement aggressive clock gating
2. **Power Gating**: Power down unused blocks
3. **DVFS**: Dynamic voltage and frequency scaling
4. **Thermal Management**: Monitor and control temperature

### **Area Optimization**
1. **Logic Optimization**: Minimize logic area
2. **Memory Optimization**: Efficient memory implementation
3. **I/O Optimization**: High-density pad placement
4. **Routing Optimization**: Minimize routing congestion

## 🔍 Troubleshooting

### **Common Issues**
- **Timing Violations**: Check critical paths and constraints
- **Power Issues**: Verify power management implementation
- **Area Violations**: Optimize logic and memory usage
- **Verification Failures**: Check testbench and constraints

### **Debug Tools**
- **Yosys**: Logic synthesis debugging
- **OpenROAD**: Place & route debugging
- **Verilog Simulators**: Functional debugging
- **Timing Analyzers**: Timing verification

## 📚 References

- **RISC-V Specification**: [riscv.org](https://riscv.org/)
- **PCIe 5.0 Specification**: [pcisig.com](https://pcisig.com/)
- **DDR5 Specification**: [jedec.org](https://www.jedec.org/)
- **CXL 3.0 Specification**: [computeexpresslink.org](https://computeexpresslink.org/)
- **IHP PDK Documentation**: [ihp-microelectronics.com](https://www.ihp-microelectronics.com/)

---

**For technical support or questions, contact: support@themapleseed.com**
