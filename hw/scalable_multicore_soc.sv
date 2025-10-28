// ICEDRAGON - Scalable 32-Core Architecture (4 to 32+ cores)
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module scalable_multicore_soc #(
    // Scalable Configuration - 32 to 128+ cores
    parameter int unsigned NUM_CORES = 32,               // DEFAULT: 32 cores
    parameter int unsigned NUM_NODES = 1,                // DEFAULT: 1 NUMA node (32 cores per node)
    parameter int unsigned CORES_PER_NODE = 32,          // 32 cores per NUMA node
    parameter int unsigned CORE_ID_WIDTH = $clog2(NUM_CORES),
    parameter int unsigned NODE_ID_WIDTH = $clog2(NUM_NODES),
    
    // RISC-V Configuration - Full 64-bit Support
    parameter int unsigned XLEN = 64,                   // 64-bit architecture
    parameter int unsigned ISA_EXTENSIONS = 32'h00000020, // RV64IMAFDC
    
    // Per-Node Cache Configuration (Scales with NUM_NODES)
    parameter int unsigned L1I_SIZE = 256*1024,         // 256KB L1I per core (2x larger)
    parameter int unsigned L1D_SIZE = 256*1024,         // 256KB L1D per core (2x larger)
    parameter int unsigned L1_WAYS = 8,
    parameter int unsigned L1_BLOCKS = 16,
    
    // NUMA Node Local L2 Cache - 32-Core NUMA Node
    parameter int unsigned L2_SIZE = 32*1024*1024,      // 32MB L2 per 32-core NUMA node (2x larger)
    parameter int unsigned L2_WAYS = 16,
    parameter int unsigned L2_BLOCKS = 32,
    
    // Shared L3 Cache - 32-Core NUMA Node
    parameter int unsigned L3_SIZE = 128*1024*1024,     // 128MB L3 for 32-core NUMA node (2x larger)
    parameter int unsigned L3_WAYS = 32,
    parameter int unsigned L3_BLOCKS = 64,
    
    // NoC Configuration for Scalability
    parameter int unsigned NOC_DATA_WIDTH = 512,
    parameter int unsigned NOC_ADDR_WIDTH = 40,
    parameter int unsigned NOC_ROUTER_STAGES = 2,
    
    // AXI Configuration
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    
    // DVFS Configuration
    parameter int unsigned DVFS_LEVELS = 8,
    parameter int unsigned THERMAL_THRESHOLDS = 4,
    
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic
) (
    // Clock and Reset
    input  logic                                    clk_sys_i,      // System clock
    input  logic                                    rst_ni,
    
    // NUMA Node Management
    output logic [NUM_NODES-1:0]                  node_active_o,
    input  logic [NUM_NODES-1:0]                   node_enable_i,
    input  logic [NUM_NODES-1:0][7:0]              node_freq_target_i,
    
    // Core Control
    input  logic [NUM_CORES-1:0][7:0]              core_freq_target_i,
    output logic [NUM_CORES-1:0]                   core_active_o,
    
    // Interrupts
    input  logic [63:0]                            intr_ext_i,
    output logic [NUM_CORES-1:0][15:0]             intr_local_o,
    
    // Memory Interfaces - NUMA-aware
    output axi_req_t [NUM_NODES-1:0]               mem_req_o,
    input  axi_rsp_t [NUM_NODES-1:0]              mem_rsp_i,
    
    // Debug
    input  logic [NUM_CORES-1:0]                  dbg_req_i,
    output logic [NUM_CORES-1:0]                  dbg_rsp_o,
    
    // Performance Monitoring
    output logic [NUM_CORES-1:0][31:0]             perf_counter_o,
    output logic [NUM_NODES-1:0][31:0]             node_perf_o
);

    // NUMA Node Instances - 32 cores per node
    genvar node_id;
    genvar core_id;
    
    // NUMA node clock domains
    logic [NUM_NODES-1:0] node_clocks;
    
    // Generate NUMA nodes (32 cores per node)
    for (node_id = 0; node_id < NUM_NODES; node_id++) begin : gen_nodes
        numa_node #(
            .NUM_CORES_PER_NODE(CORES_PER_NODE),
            .NODE_ID(node_id),
            .XLEN(XLEN),
            .ISA_EXTENSIONS(ISA_EXTENSIONS),
            .L1I_SIZE(L1I_SIZE),
            .L1D_SIZE(L1D_SIZE),
            .L1_WAYS(L1_WAYS),
            .L1_BLOCKS(L1_BLOCKS),
            .L2_SIZE(L2_SIZE),
            .L2_WAYS(L2_WAYS),
            .L2_BLOCKS(L2_BLOCKS),
            .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
            .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
            .AXI_ID_WIDTH(AXI_ID_WIDTH),
            .AXI_USER_WIDTH(AXI_USER_WIDTH),
            .axi_req_t(axi_req_t),
            .axi_rsp_t(axi_rsp_t)
        ) i_numa_node (
            .clk_i(clk_sys_i),
            .rst_ni,
            .node_enable_i(node_enable_i[node_id]),
            .node_active_o(node_active_o[node_id]),
            .intr_ext_i(intr_ext_i),
            .intr_local_o(intr_local_o[node_id*CORES_PER_NODE +: CORES_PER_NODE]),
            .local_mem_req_o(mem_req_o[node_id]),
            .local_mem_rsp_i(mem_rsp_i[node_id]),
            .noc_req_i(),
            .noc_rsp_o(),
            .dbg_req_i(dbg_req_i[node_id*CORES_PER_NODE +: CORES_PER_NODE]),
            .dbg_rsp_o(dbg_rsp_o[node_id*CORES_PER_NODE +: CORES_PER_NODE]),
            .perf_counter_o(perf_counter_o[node_id*CORES_PER_NODE +: CORES_PER_NODE])
        );
        
        always_comb begin
            node_perf_o[node_id] = 0;
            for (int i = 0; i < CORES_PER_NODE; i++) begin
                node_perf_o[node_id] += perf_counter_o[node_id*CORES_PER_NODE + i];
            end
        end
    end
    
    // Hierarchical NoC for inter-node communication
    hierarchical_noc #(
        .NUM_NODES(NUM_NODES),
        .NOC_DATA_WIDTH(NOC_DATA_WIDTH),
        .NOC_ADDR_WIDTH(NOC_ADDR_WIDTH),
        .NOC_ROUTER_STAGES(NOC_ROUTER_STAGES),
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .AXI_USER_WIDTH(AXI_USER_WIDTH),
        .axi_req_t(axi_req_t),
        .axi_rsp_t(axi_rsp_t)
    ) i_hierarchical_noc (
        .clk_i(clk_sys_i),
        .rst_ni,
        .node_req_i(),
        .node_rsp_o(),
        .routing_table_o()
    );
    
    // NUMA-aware cache coherence
    numa_cache_coherence #(
        .NUM_NODES(NUM_NODES),
        .NUM_CORES(NUM_CORES),
        .L3_SIZE(L3_SIZE),
        .L3_WAYS(L3_WAYS),
        .L3_BLOCKS(L3_BLOCKS),
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .AXI_USER_WIDTH(AXI_USER_WIDTH),
        .axi_req_t(axi_req_t),
        .axi_rsp_t(axi_rsp_t)
    ) i_numa_cache_coherence (
        .clk_i(clk_sys_i),
        .rst_ni,
        .node_req_i(),
        .node_rsp_o(),
        .coherence_state_o()
    );
    
    // Advanced DVFS with per-core control
    advanced_dvfs_controller #(
        .NUM_DOMAINS(NUM_CORES),
        .VOLTAGE_LEVELS(DVFS_LEVELS),
        .FREQ_LEVELS(DVFS_LEVELS),
        .THERMAL_THRESHOLDS(THERMAL_THRESHOLDS)
    ) i_advanced_dvfs (
        .clk_i(clk_sys_i),
        .rst_ni,
        .perf_monitor_i(core_active_o),
        .thermal_monitor_i(),
        .power_monitor_i(),
        .performance_target_i(8'd50),
        .thermal_limit_i(8'd80),
        .power_limit_i(8'd90),
        .dvfs_enable_i(1'b1),
        .voltage_level_o(),
        .freq_level_o()
    );
    
    // Task scheduling and load balancing for 32 cores
    advanced_load_balancer #(
        .NUM_CORES(NUM_CORES),
        .NUM_NODES(NUM_NODES),
        .HISTORY_DEPTH(32)
    ) i_load_balancer (
        .clk_i(clk_sys_i),
        .rst_ni,
        .core_load_i(),
        .node_load_i(),
        .core_active_o(core_active_o),
        .scheduling_decisions_o()
    );

endmodule

