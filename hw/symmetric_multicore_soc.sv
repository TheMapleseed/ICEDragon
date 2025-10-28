// ICEDRAGON - Simple Scalable Multi-Core Architecture
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module symmetric_multicore_soc #(
    // Scalable Core Configuration
    parameter int unsigned NUM_CORES = 4,              // Configurable: 4, 8, 16, or 32 cores
    parameter int unsigned CORE_ID_WIDTH = $clog2(NUM_CORES),
    
    // RISC-V Configuration - Full 64-bit Support
    parameter int unsigned XLEN = 64,                 // 64-bit architecture
    parameter int unsigned ISA_EXTENSIONS = 32'h00000020, // RV64IMAFDC
    
    // Cache Configuration - Symmetric Design
    parameter int unsigned L1I_SIZE = 128*1024,        // 128KB L1I per core
    parameter int unsigned L1D_SIZE = 128*1024,        // 128KB L1D per core
    parameter int unsigned L1_WAYS = 8,                // 8-way set associative
    parameter int unsigned L1_BLOCKS = 16,             // 16-byte blocks
    
    // Shared L2 Cache - Scales with core count
    parameter int unsigned L2_SIZE = NUM_CORES * 512*1024, // 512KB per core in L2
    parameter int unsigned L2_WAYS = 16,                 // 16-way set associative
    parameter int unsigned L2_BLOCKS = 32,             // 32-byte blocks
    
    // Shared L3 Cache - Scales with core count
    parameter int unsigned L3_SIZE = NUM_CORES * 4*1024*1024, // 4MB per core in L3
    parameter int unsigned L3_WAYS = 32,                // 32-way set associative
    parameter int unsigned L3_BLOCKS = 64,               // 64-byte blocks
    
    // Memory Configuration
    parameter int unsigned MEMORY_SIZE = 64*1024*1024*1024, // 64GB
    parameter int unsigned MEMORY_BASE = 40'h80000000,
    
    // Network-on-Chip (NoC) Configuration
    parameter int unsigned NOC_DATA_WIDTH = 512,       // NoC data width
    parameter int unsigned NOC_ADDR_WIDTH = 40,        // NoC address width
    parameter int unsigned NOC_ROUTER_PIPELINE = 2,     // Router pipeline stages
    
    // AXI Configuration
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    
    // Interrupt Configuration
    parameter int unsigned NUM_INTERRUPTS = 64,
    parameter int unsigned NUM_LOCAL_INTERRUPTS = 16,
    
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic
) (
    // Clock Domains - Simple and Scalable
    input  logic                                    clk_sys_i,      // System clock (shared)
    input  logic                                    rst_ni,
    
    // Core Control
    output logic [NUM_CORES-1:0]                   core_active_o,
    input  logic [NUM_CORES-1:0]                   core_enable_i,  // Per-core enable
    input  logic [NUM_CORES-1:0][7:0]              core_freq_target_i, // DVFS targets
    
    // Interrupts
    input  logic [NUM_INTERRUPTS-1:0]              intr_ext_i,
    output logic [NUM_CORES-1:0][NUM_LOCAL_INTERRUPTS-1:0] intr_local_o,
    
    // Memory Interface - Scales automatically
    output axi_req_t                               mem_req_o,
    input  axi_rsp_t                               mem_rsp_i,
    
    // Debug Interface
    input  logic [NUM_CORES-1:0]                   dbg_req_i,
    output logic [NUM_CORES-1:0]                   dbg_rsp_o,
    
    // Performance Monitoring
    output logic [NUM_CORES-1:0][31:0]             perf_counter_o,
    output logic [31:0]                            system_perf_o
);

    // Core-to-NoC interfaces
    axi_req_t [NUM_CORES-1:0] core_to_noc_req;
    axi_rsp_t [NUM_CORES-1:0] core_to_noc_rsp;
    
    // Core instances - Symmetric and scalable
    genvar core_id;
    
    for (core_id = 0; core_id < NUM_CORES; core_id++) begin : gen_cores
        riscv_core_64bit #(
            .CORE_ID(core_id),
            .XLEN(XLEN),
            .ISA_EXTENSIONS(ISA_EXTENSIONS),
            .PMA_REGIONS(16),
            .PMP_REGIONS(16),
            .L1I_SIZE(L1I_SIZE),
            .L1D_SIZE(L1D_SIZE),
            .L1I_WAYS(L1_WAYS),
            .L1D_WAYS(L1_WAYS),
            .L1I_BLOCKS(L1_BLOCKS),
            .L1D_BLOCKS(L1_BLOCKS),
            .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
            .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
            .AXI_ID_WIDTH(AXI_ID_WIDTH),
            .AXI_USER_WIDTH(AXI_USER_WIDTH),
            .axi_req_t(axi_req_t),
            .axi_rsp_t(axi_rsp_t)
        ) i_core (
            .clk_i(clk_sys_i),  // Shared system clock
            .rst_ni,
            .core_id_i(core_id[CORE_ID_WIDTH-1:0]),
            .halt_o(),
            .resume_i(),
            .intr_ext_i(intr_ext_i),
            .intr_local_o(intr_local_o[core_id]),
            .axi_req_o(core_to_noc_req[core_id]),
            .axi_rsp_i(core_to_noc_rsp[core_id]),
            .dbg_req_i(dbg_req_i[core_id]),
            .dbg_rsp_o(dbg_rsp_o[core_id]),
            .perf_counter_o(perf_counter_o[core_id])
        );
        
        // Core activity detection
        always_ff @(posedge clk_sys_i or negedge rst_ni) begin
            if (!rst_ni) begin
                core_active_o[core_id] <= 1'b0;
            end else begin
                core_active_o[core_id] <= core_enable_i[core_id];
            end
        end
    end
    
    // Network-on-Chip (NoC) for scalable interconnect
    noc_mesh #(
        .NUM_CORES(NUM_CORES),
        .DATA_WIDTH(NOC_DATA_WIDTH),
        .ADDR_WIDTH(NOC_ADDR_WIDTH),
        .ROUTER_PIPELINE(NOC_ROUTER_PIPELINE),
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .AXI_USER_WIDTH(AXI_USER_WIDTH),
        .axi_req_t(axi_req_t),
        .axi_rsp_t(axi_rsp_t)
    ) i_noc_mesh (
        .clk_i(clk_sys_i),
        .rst_ni,
        .core_req_i(core_to_noc_req),
        .core_rsp_o(core_to_noc_rsp),
        .mem_req_o(mem_req_o),
        .mem_rsp_i(mem_rsp_i),
        .load_balance_i(core_active_o),  // Load balancing input
        .routing_table_o()  // Adaptive routing
    );
    
    // Shared L2/L3 Cache System - Scales with core count
    shared_cache_hierarchy #(
        .NUM_CORES(NUM_CORES),
        .L2_SIZE(L2_SIZE),
        .L3_SIZE(L3_SIZE),
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .AXI_USER_WIDTH(AXI_USER_WIDTH),
        .axi_req_t(axi_req_t),
        .axi_rsp_t(axi_rsp_t)
    ) i_shared_cache (
        .clk_i(clk_sys_i),
        .rst_ni,
        .noc_req_i(),
        .noc_rsp_o(),
        .mem_req_o(),
        .mem_rsp_i()
    );
    
    // System Performance Aggregation
    always_comb begin
        int perf_sum = 0;
        for (int i = 0; i < NUM_CORES; i++) begin
            perf_sum += perf_counter_o[i];
        end
        system_perf_o = perf_sum / NUM_CORES;
    end

endmodule

