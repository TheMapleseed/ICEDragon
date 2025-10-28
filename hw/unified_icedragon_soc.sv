// ICEDRAGON - Unified Scalable SoC Architecture
// Single SoC implementation supporting 4-32+ cores with modular design
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module unified_icedragon_soc #(
    parameter int unsigned NUM_CORES = 32,              // Number of cores (4-32+)
    parameter int unsigned NUM_NODES = 1,               // Number of NUMA nodes
    parameter int unsigned CORES_PER_NODE = 32,         // Cores per NUMA node
    parameter int unsigned CORE_ID_WIDTH = 5,           // Core ID width
    parameter int unsigned NODE_ID_WIDTH = 1,           // Node ID width
    parameter int unsigned XLEN = 64,                   // Architecture width
    parameter logic [31:0] ISA_EXTENSIONS = 32'h00000020, // RV64IMAFDC
    parameter int unsigned L1I_SIZE = 256*1024,        // L1I cache size per core
    parameter int unsigned L1D_SIZE = 256*1024,        // L1D cache size per core
    parameter int unsigned L1_WAYS = 8,                 // L1 associativity
    parameter int unsigned L1_BLOCKS = 16,             // L1 blocks
    parameter int unsigned L2_SIZE = 32*1024*1024,     // L2 cache size per node
    parameter int unsigned L2_WAYS = 16,                // L2 associativity
    parameter int unsigned L2_BLOCKS = 32,              // L2 blocks
    parameter int unsigned L3_SIZE = 128*1024*1024,     // L3 cache size shared
    parameter int unsigned L3_WAYS = 32,                // L3 associativity
    parameter int unsigned L3_BLOCKS = 64,              // L3 blocks
    parameter int unsigned NOC_DATA_WIDTH = 512,        // NoC data width
    parameter int unsigned NOC_ADDR_WIDTH = 40,         // NoC address width
    parameter int unsigned NOC_ROUTER_STAGES = 3,       // NoC router pipeline stages
    parameter int unsigned AXI_ADDR_WIDTH = 40,         // AXI address width
    parameter int unsigned AXI_DATA_WIDTH = 512,        // AXI data width
    parameter int unsigned AXI_ID_WIDTH = 8,            // AXI ID width
    parameter int unsigned AXI_USER_WIDTH = 8,          // AXI user width
    parameter int unsigned DVFS_LEVELS = 8,             // DVFS levels
    parameter int unsigned THERMAL_THRESHOLDS = 4       // Thermal thresholds
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Core control
    output logic [NUM_CORES-1:0]    core_halt_o,
    output logic [NUM_CORES-1:0]    core_resume_o,
    
    // Interrupts
    input  logic [NUM_CORES-1:0][63:0] intr_ext_i,
    output logic [NUM_CORES-1:0][15:0] intr_local_o,
    
    // Memory interface
    output memory_controller_if_t  mem_req_o,
    input  memory_controller_if_t   mem_rsp_i,
    
    // Debug interface
    input  debug_if_t               dbg_req_i,
    output debug_if_t               dbg_rsp_o,
    
    // Performance monitoring
    output performance_monitor_if_t perf_counter_o
);

    // Core instances
    riscv_core_64bit [NUM_CORES-1:0] i_cores;
    
    // Unified cache controllers
    unified_cache_controller [NUM_CORES-1:0] i_l1i_caches;
    unified_cache_controller [NUM_CORES-1:0] i_l1d_caches;
    unified_cache_controller [NUM_NODES-1:0] i_l2_caches;
    unified_cache_controller i_l3_cache;
    
    // Interconnect
    interconnect_if_t [NUM_CORES-1:0] core_interfaces;
    interconnect_if_t [NUM_NODES-1:0] node_interfaces;
    
    // Power management
    power_management_if_t power_status;
    
    // Performance monitoring
    performance_monitor_if_t [NUM_CORES-1:0] core_perf;
    performance_monitor_if_t [NUM_NODES-1:0] node_perf;
    
    // Core instantiation
    genvar core_id;
    generate
        for (core_id = 0; core_id < NUM_CORES; core_id++) begin : gen_cores
            riscv_core_64bit #(
                .XLEN(XLEN),
                .ISA_EXTENSIONS(ISA_EXTENSIONS),
                .L1I_SIZE(L1I_SIZE),
                .L1D_SIZE(L1D_SIZE),
                .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
                .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
                .AXI_ID_WIDTH(AXI_ID_WIDTH),
                .AXI_USER_WIDTH(AXI_USER_WIDTH)
            ) i_core (
                .clk_i(clk_i),
                .rst_ni(rst_ni),
                .core_id_i(core_id[CORE_ID_WIDTH-1:0]),
                .halt_o(core_halt_o[core_id]),
                .resume_o(core_resume_o[core_id]),
                .intr_ext_i(intr_ext_i[core_id]),
                .intr_local_o(intr_local_o[core_id]),
                .mem_req_o(core_interfaces[core_id].req),
                .mem_rsp_i(core_interfaces[core_id].rsp),
                .dbg_req_i(dbg_req_i),
                .dbg_rsp_o(dbg_rsp_o),
                .perf_counter_o(core_perf[core_id])
            );
        end
    endgenerate
    
    // L1 Cache instantiation
    genvar cache_id;
    generate
        for (cache_id = 0; cache_id < NUM_CORES; cache_id++) begin : gen_l1_caches
            // L1I Cache
            unified_cache_controller #(
                .CACHE_SIZE(L1I_SIZE),
                .CACHE_WAYS(L1_WAYS),
                .CACHE_BLOCKS(L1_BLOCKS),
                .CACHE_LINE_SIZE(64),
                .PIPELINE_STAGES(2),
                .MAX_INFLIGHT_REQS(4),
                .CACHE_CONFIG('{module_id: 32'h1001, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd8, max_latency: 32'd2, power_consumption: 32'd50, area_estimate: 32'd200})
            ) i_l1i_cache (
                .clk_i(clk_i),
                .rst_ni(rst_ni),
                .cache_req_i(core_interfaces[cache_id].req),
                .cache_rsp_o(core_interfaces[cache_id].rsp),
                .mem_req_o(node_interfaces[cache_id/NUM_NODES].req),
                .mem_rsp_i(node_interfaces[cache_id/NUM_NODES].rsp),
                .enable_i(1'b1),
                .reset_unit_i(1'b0),
                .status_o(),
                .perf_o()
            );
            
            // L1D Cache
            unified_cache_controller #(
                .CACHE_SIZE(L1D_SIZE),
                .CACHE_WAYS(L1_WAYS),
                .CACHE_BLOCKS(L1_BLOCKS),
                .CACHE_LINE_SIZE(64),
                .PIPELINE_STAGES(2),
                .MAX_INFLIGHT_REQS(8),
                .CACHE_CONFIG('{module_id: 32'h1002, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd16, max_latency: 32'd2, power_consumption: 32'd75, area_estimate: 32'd300})
            ) i_l1d_cache (
                .clk_i(clk_i),
                .rst_ni(rst_ni),
                .cache_req_i(core_interfaces[cache_id].req),
                .cache_rsp_o(core_interfaces[cache_id].rsp),
                .mem_req_o(node_interfaces[cache_id/NUM_NODES].req),
                .mem_rsp_i(node_interfaces[cache_id/NUM_NODES].rsp),
                .enable_i(1'b1),
                .reset_unit_i(1'b0),
                .status_o(),
                .perf_o()
            );
        end
    endgenerate
    
    // L2 Cache instantiation
    genvar node_id;
    generate
        for (node_id = 0; node_id < NUM_NODES; node_id++) begin : gen_l2_caches
            unified_cache_controller #(
                .CACHE_SIZE(L2_SIZE),
                .CACHE_WAYS(L2_WAYS),
                .CACHE_BLOCKS(L2_BLOCKS),
                .CACHE_LINE_SIZE(64),
                .PIPELINE_STAGES(3),
                .MAX_INFLIGHT_REQS(16),
                .CACHE_CONFIG('{module_id: 32'h1003, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd32, max_latency: 32'd4, power_consumption: 32'd150, area_estimate: 32'd1000})
            ) i_l2_cache (
                .clk_i(clk_i),
                .rst_ni(rst_ni),
                .cache_req_i(node_interfaces[node_id].req),
                .cache_rsp_o(node_interfaces[node_id].rsp),
                .mem_req_o(mem_req_o),
                .mem_rsp_i(mem_rsp_i),
                .enable_i(1'b1),
                .reset_unit_i(1'b0),
                .status_o(),
                .perf_o(node_perf[node_id])
            );
        end
    endgenerate
    
    // L3 Cache instantiation
    unified_cache_controller #(
        .CACHE_SIZE(L3_SIZE),
        .CACHE_WAYS(L3_WAYS),
        .CACHE_BLOCKS(L3_BLOCKS),
        .CACHE_LINE_SIZE(64),
        .PIPELINE_STAGES(4),
        .MAX_INFLIGHT_REQS(32),
        .CACHE_CONFIG('{module_id: 32'h1004, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd64, max_latency: 32'd8, power_consumption: 32'd300, area_estimate: 32'd2000})
    ) i_l3_cache (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .cache_req_i(mem_req_o),
        .cache_rsp_o(mem_rsp_i),
        .mem_req_o(mem_req_o),
        .mem_rsp_i(mem_rsp_i),
        .enable_i(1'b1),
        .reset_unit_i(1'b0),
        .status_o(),
        .perf_o(perf_counter_o)
    );

endmodule

