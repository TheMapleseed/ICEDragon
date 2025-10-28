// ICEDRAGON - Scalable Shared Cache Hierarchy
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module shared_cache_hierarchy #(
    parameter int unsigned NUM_CORES = 4,              // Scales with core count
    parameter int unsigned L2_SIZE = 2*1024*1024,     // 2MB base (scales with cores)
    parameter int unsigned L3_SIZE = 16*1024*1024,    // 16MB base (scales with cores)
    
    // AXI Configuration
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // NoC interface
    input  axi_req_t                noc_req_i,
    output axi_rsp_t                noc_rsp_o,
    
    // Memory interface
    output axi_req_t                mem_req_o,
    input  axi_rsp_t               mem_rsp_i,
    
    // Cache statistics
    output logic [31:0]            l2_hits_o,
    output logic [31:0]            l2_misses_o,
    output logic [31:0]            l3_hits_o,
    output logic [31:0]            l3_misses_o
);

    // Simple shared cache - scales automatically
    localparam int unsigned L2_WAYS = 16;
    localparam int unsigned L2_BLOCKS = 32;
    localparam int unsigned L3_WAYS = 32;
    localparam int unsigned L3_BLOCKS = 64;
    
    // Internal signals
    axi_req_t l2_to_l3_req;
    axi_rsp_t l2_to_l3_rsp;
    
    // L2 Cache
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
        .core_req_i({noc_req_i}),
        .core_rsp_o({noc_rsp_o}),
        .l3_req_o(l2_to_l3_req),
        .l3_rsp_i(l2_to_l3_rsp),
        .l2_stats_o()
    );
    
    // L3 Cache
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
        .mem_rsp_i(mem_rsp_i),
        .l3_stats_o()
    );
    
    // Cache statistics tracking
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            l2_hits_o <= '0;
            l2_misses_o <= '0;
            l3_hits_o <= '0;
            l3_misses_o <= '0;
        end else begin
            // Simplified: update based on requests
            if (l2_to_l3_req.aw_valid) begin
                l2_misses_o <= l2_misses_o + 1;
            end
            if (mem_req_o.aw_valid) begin
                l3_misses_o <= l3_misses_o + 1;
            end
        end
    end

endmodule

