// ICEDRAGON - NUMA Node Implementation (4 cores per node)
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module numa_node #(
    parameter int unsigned NUM_CORES_PER_NODE = 32,   // 32 cores per NUMA node
    parameter int unsigned NODE_ID = 0,
    parameter int unsigned XLEN = 64,
    parameter int unsigned ISA_EXTENSIONS = 32'h00000020,
    parameter int unsigned L1I_SIZE = 256*1024,         // 256KB L1I per core (2x larger)
    parameter int unsigned L1D_SIZE = 256*1024,         // 256KB L1D per core (2x larger)
    parameter int unsigned L1_WAYS = 8,
    parameter int unsigned L1_BLOCKS = 16,
    parameter int unsigned L2_SIZE = 32*1024*1024,     // 32MB local L2 for 32-core NUMA node (2x larger)
    parameter int unsigned L2_WAYS = 16,
    parameter int unsigned L2_BLOCKS = 32,
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic
) (
    input  logic                                    clk_i,
    input  logic                                    rst_ni,
    
    // Node Control
    input  logic                                    node_enable_i,
    output logic                                    node_active_o,
    
    // Interrupts
    input  logic [63:0]                            intr_ext_i,
    output logic [NUM_CORES_PER_NODE-1:0][15:0]    intr_local_o,
    
    // Local Memory Interface (NUMA)
    output axi_req_t                                local_mem_req_o,
    input  axi_rsp_t                               local_mem_rsp_i,
    
    // NoC Interface (for remote memory)
    input  axi_req_t                                noc_req_i,
    output axi_rsp_t                               noc_rsp_o,
    
    // Debug
    input  logic [NUM_CORES_PER_NODE-1:0]           dbg_req_i,
    output logic [NUM_CORES_PER_NODE-1:0]           dbg_rsp_o,
    
    // Performance
    output logic [NUM_CORES_PER_NODE-1:0][31:0]    perf_counter_o
);

    // Local core-to-L2 interfaces
    axi_req_t [NUM_CORES_PER_NODE-1:0] core_to_l2_req;
    axi_rsp_t [NUM_CORES_PER_NODE-1:0] core_to_l2_rsp;
    
    // L2-to-NoC/memory interfaces
    axi_req_t l2_to_noc_req;
    axi_rsp_t l2_to_noc_rsp;
    
    // Core instances
    genvar core_id;
    
    for (core_id = 0; core_id < NUM_CORES_PER_NODE; core_id++) begin : gen_cores
        riscv_core_64bit #(
            .CORE_ID(NODE_ID * NUM_CORES_PER_NODE + core_id),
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
            .clk_i,
            .rst_ni,
            .core_id_i(core_id),
            .halt_o(),
            .resume_i(),
            .intr_ext_i(intr_ext_i),
            .intr_local_o(intr_local_o[core_id]),
            .axi_req_o(core_to_l2_req[core_id]),
            .axi_rsp_i(core_to_l2_rsp[core_id]),
            .dbg_req_i(dbg_req_i[core_id]),
            .dbg_rsp_o(dbg_rsp_o[core_id]),
            .perf_counter_o(perf_counter_o[core_id])
        );
    end
    
    // Local L2 Cache (NUMA node local cache)
    l2_cache_shared #(
        .NUM_CORES(NUM_CORES_PER_NODE),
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
        .l3_req_o(l2_to_noc_req),  // Goes to NoC for NUMA
        .l3_rsp_i(l2_to_noc_rsp)
    );
    
    // NUMA-aware memory routing
    // Local memory access goes to local_mem, remote goes to NoC
    logic [AXI_ADDR_WIDTH-1:0] mem_addr;
    assign mem_addr = l2_to_noc_req.aw_addr;
    
    logic is_local_access;
    localparam int unsigned NUMA_NODE_SIZE = 8*1024*1024*1024; // 8GB per node
    assign is_local_access = (mem_addr >= (NODE_ID * NUMA_NODE_SIZE)) && 
                             (mem_addr < ((NODE_ID + 1) * NUMA_NODE_SIZE));
    
    // Route based on address
    always_comb begin
        if (is_local_access) begin
            local_mem_req_o = l2_to_noc_req;
            l2_to_noc_rsp = local_mem_rsp_i;
            noc_rsp_o = '0;
        end else begin
            noc_req_i = l2_to_noc_req;
            l2_to_noc_rsp = noc_rsp_o;
            local_mem_req_o = '0;
        end
    end
    
    // Node activity tracking
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            node_active_o <= 1'b0;
        end else begin
            node_active_o <= node_enable_i;
        end
    end

endmodule

