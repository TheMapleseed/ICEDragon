// Copyright 2024 High-Performance Basilisk SoC
// Quad-Core RISC-V SoC with Full 64-bit Support
// SPDX-License-Identifier: Apache-2.0

module quad_core_riscv_soc #(
    // Core Configuration
    parameter int unsigned NUM_CORES = 4,
    parameter int unsigned CORE_ID_WIDTH = 2,
    
    // RISC-V Configuration - Full 64-bit Support
    parameter int unsigned XLEN = 64,                    // 64-bit architecture
    parameter int unsigned ISA_EXTENSIONS = 32'h00000020, // RV64IMAFDC (64-bit + extensions)
    parameter int unsigned PMA_REGIONS = 16,
    parameter int unsigned PMP_REGIONS = 16,
    
    // Cache Configuration
    parameter int unsigned L1I_SIZE = 32*1024,            // 32KB L1I per core
    parameter int unsigned L1D_SIZE = 32*1024,            // 32KB L1D per core
    parameter int unsigned L1I_WAYS = 4,
    parameter int unsigned L1D_WAYS = 4,
    parameter int unsigned L1I_BLOCKS = 8,
    parameter int unsigned L1D_BLOCKS = 8,
    
    // L2 Cache (Shared)
    parameter int unsigned L2_SIZE = 512*1024,             // 512KB L2 shared
    parameter int unsigned L2_WAYS = 8,
    parameter int unsigned L2_BLOCKS = 16,
    
    // L3 Cache (Shared)
    parameter int unsigned L3_SIZE = 8*1024*1024,          // 8MB L3 shared
    parameter int unsigned L3_WAYS = 16,
    parameter int unsigned L3_BLOCKS = 32,
    
    // Memory Configuration
    parameter int unsigned MEMORY_SIZE = 64*1024*1024*1024, // 64GB
    parameter int unsigned MEMORY_BASE = 40'h80000000,
    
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
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Core-specific interfaces
    output logic [NUM_CORES-1:0]    core_halt_o,
    output logic [NUM_CORES-1:0]    core_resume_o,
    
    // Interrupt interfaces
    input  logic [NUM_INTERRUPTS-1:0] intr_ext_i,
    output logic [NUM_CORES-1:0][NUM_LOCAL_INTERRUPTS-1:0] intr_local_o,
    
    // Memory interfaces
    output axi_req_t                 mem_req_o,
    input  axi_rsp_t                 mem_rsp_i,
    
    // Debug interfaces
    input  logic [NUM_CORES-1:0]    dbg_req_i,
    output logic [NUM_CORES-1:0]    dbg_rsp_o,
    
    // Performance monitoring
    output logic [NUM_CORES-1:0][31:0] perf_counter_o
);

    // Core instances
    genvar core_id;
    
    // Core-to-L2 AXI interfaces
    axi_req_t [NUM_CORES-1:0] core_to_l2_req;
    axi_rsp_t [NUM_CORES-1:0] core_to_l2_rsp;
    
    // L2-to-L3 AXI interface
    axi_req_t l2_to_l3_req;
    axi_rsp_t l2_to_l3_rsp;
    
    // Core instances with full 64-bit RISC-V support
    for (core_id = 0; core_id < NUM_CORES; core_id++) begin : gen_cores
        riscv_core_64bit #(
            .CORE_ID(core_id),
            .XLEN(XLEN),
            .ISA_EXTENSIONS(ISA_EXTENSIONS),
            .PMA_REGIONS(PMA_REGIONS),
            .PMP_REGIONS(PMP_REGIONS),
            .L1I_SIZE(L1I_SIZE),
            .L1D_SIZE(L1D_SIZE),
            .L1I_WAYS(L1I_WAYS),
            .L1D_WAYS(L1D_WAYS),
            .L1I_BLOCKS(L1I_BLOCKS),
            .L1D_BLOCKS(L1D_BLOCKS),
            .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
            .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
            .AXI_ID_WIDTH(AXI_ID_WIDTH),
            .AXI_USER_WIDTH(AXI_USER_WIDTH),
            .axi_req_t(axi_req_t),
            .axi_rsp_t(axi_rsp_t)
        ) i_core (
            .clk_i,
            .rst_ni,
            .core_id_i(core_id[CORE_ID_WIDTH-1:0]),
            .halt_o(core_halt_o[core_id]),
            .resume_i(core_resume_o[core_id]),
            .intr_ext_i(intr_ext_i),
            .intr_local_o(intr_local_o[core_id]),
            .axi_req_o(core_to_l2_req[core_id]),
            .axi_rsp_i(core_to_l2_rsp[core_id]),
            .dbg_req_i(dbg_req_i[core_id]),
            .dbg_rsp_o(dbg_rsp_o[core_id]),
            .perf_counter_o(perf_counter_o[core_id])
        );
    end
    
    // L2 Cache (Shared between cores)
    l2_cache_shared #(
        .NUM_CORES(NUM_CORES),
        .L2_SIZE(L2_SIZE),
        .L2_WAYS(L2_WAYS),
        .L2_BLOCKS(L2_BLOCKS),
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .AXI_USER_WIDTH(AXI_USER_WIDTH),
        .axi_req_t(axi_req_t),
        .axi_rsp_t(axi_rsp_t)
    ) i_l2_cache (
        .clk_i,
        .rst_ni,
        .core_req_i(core_to_l2_req),
        .core_rsp_o(core_to_l2_rsp),
        .l3_req_o(l2_to_l3_req),
        .l3_rsp_i(l2_to_l3_rsp)
    );
    
    // L3 Cache (Shared, connects to memory)
    l3_cache_shared #(
        .L3_SIZE(L3_SIZE),
        .L3_WAYS(L3_WAYS),
        .L3_BLOCKS(L3_BLOCKS),
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ID_WIDTH(AXI_ID_WIDTH),
        .AXI_USER_WIDTH(AXI_USER_WIDTH),
        .axi_req_t(axi_req_t),
        .axi_rsp_t(axi_rsp_t)
    ) i_l3_cache (
        .clk_i,
        .rst_ni,
        .l2_req_i(l2_to_l3_req),
        .l2_rsp_o(l2_to_l3_rsp),
        .mem_req_o(mem_req_o),
        .mem_rsp_i(mem_rsp_i)
    );

endmodule
