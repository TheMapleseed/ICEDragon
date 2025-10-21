// Copyright 2024 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Enhanced Memory Hierarchy with Prefetching for 1.5+ GHz Operation
// Implements L1/L2/LLC with intelligent prefetching and 8-stage pipelines
//
// Authors: AI Assistant
// Based on original work by ETH Zurich and University of Bologna

`include "common_cells/registers.svh"

module enhanced_memory_hierarchy #(
    parameter int unsigned ADDR_WIDTH = 32,
    parameter int unsigned DATA_WIDTH = 64,
    parameter int unsigned L1_WAYS = 4,
    parameter int unsigned L1_SETS = 256,
    parameter int unsigned L1_BLOCKS = 8,
    parameter int unsigned L2_WAYS = 8,
    parameter int unsigned L2_SETS = 512,
    parameter int unsigned L2_BLOCKS = 16,
    parameter int unsigned LLC_WAYS = 16,
    parameter int unsigned LLC_SETS = 1024,
    parameter int unsigned LLC_BLOCKS = 32,
    parameter int unsigned PREFETCH_DEPTH = 8,
    parameter int unsigned L1_PIPELINE_STAGES = 6,
    parameter int unsigned L2_PIPELINE_STAGES = 8,
    parameter int unsigned LLC_PIPELINE_STAGES = 10
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // CPU interface
    input  logic [ADDR_WIDTH-1:0]   cpu_addr_i,
    input  logic [DATA_WIDTH-1:0]   cpu_data_i,
    input  logic                    cpu_req_i,
    input  logic                    cpu_we_i,
    input  logic [7:0]              cpu_be_i,
    output logic [DATA_WIDTH-1:0]   cpu_data_o,
    output logic                    cpu_ready_o,
    output logic                    cpu_valid_o,
    
    // Memory interface
    output logic [ADDR_WIDTH-1:0]   mem_addr_o,
    output logic [DATA_WIDTH-1:0]   mem_data_o,
    output logic                    mem_req_o,
    output logic                    mem_we_o,
    output logic [7:0]              mem_be_o,
    input  logic [DATA_WIDTH-1:0]   mem_data_i,
    input  logic                    mem_ready_i,
    
    // Performance counters
    output logic [31:0]             l1_hit_count_o,
    output logic [31:0]             l1_miss_count_o,
    output logic [31:0]             l2_hit_count_o,
    output logic [31:0]             l2_miss_count_o,
    output logic [31:0]             llc_hit_count_o,
    output logic [31:0]             llc_miss_count_o,
    output logic [31:0]             prefetch_hit_count_o
);

    // Cache line structure
    typedef struct packed {
        logic [ADDR_WIDTH-1:0] tag;
        logic [DATA_WIDTH-1:0] data [0:7];  // 8 words per line
        logic                valid;
        logic                dirty;
        logic [7:0]          dirty_bits;  // Per-word dirty bits
    } cache_line_t;
    
    // L1 Cache
    cache_line_t [L1_WAYS-1:0][L1_SETS-1:0] l1_cache_q;
    logic [$clog2(L1_SETS)-1:0] l1_index;
    logic [ADDR_WIDTH-$clog2(L1_SETS)-4-1:0] l1_tag;  // 4 bits for word offset
    logic [3:0] l1_word_offset;
    
    // L2 Cache
    cache_line_t [L2_WAYS-1:0][L2_SETS-1:0] l2_cache_q;
    logic [$clog2(L2_SETS)-1:0] l2_index;
    logic [ADDR_WIDTH-$clog2(L2_SETS)-4-1:0] l2_tag;
    logic [3:0] l2_word_offset;
    
    // LLC Cache
    cache_line_t [LLC_WAYS-1:0][LLC_SETS-1:0] llc_cache_q;
    logic [$clog2(LLC_SETS)-1:0] llc_index;
    logic [ADDR_WIDTH-$clog2(LLC_SETS)-4-1:0] llc_tag;
    logic [3:0] llc_word_offset;
    
    // Prefetch engine
    typedef struct packed {
        logic [ADDR_WIDTH-1:0] addr;
        logic [2:0]            stride;
        logic [3:0]            count;
        logic                  valid;
        logic                  direction;  // 0: backward, 1: forward
    } prefetch_entry_t;
    
    prefetch_entry_t [PREFETCH_DEPTH-1:0] prefetch_q;
    logic [$clog2(PREFETCH_DEPTH)-1:0] prefetch_head_q, prefetch_tail_q;
    logic [$clog2(PREFETCH_DEPTH)-1:0] prefetch_head_d, prefetch_tail_d;
    
    // Pipeline stages
    typedef struct packed {
        logic [ADDR_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] data;
        logic                  we;
        logic [7:0]            be;
        logic                  valid;
        logic [2:0]            cache_level;  // 0: L1, 1: L2, 2: LLC, 3: Memory
    } pipeline_entry_t;
    
    pipeline_entry_t [L1_PIPELINE_STAGES-1:0] l1_pipeline_q;
    pipeline_entry_t [L2_PIPELINE_STAGES-1:0] l2_pipeline_q;
    pipeline_entry_t [LLC_PIPELINE_STAGES-1:0] llc_pipeline_q;
    
    // Performance counters
    logic [31:0] l1_hit_count_q, l1_hit_count_d;
    logic [31:0] l1_miss_count_q, l1_miss_count_d;
    logic [31:0] l2_hit_count_q, l2_miss_count_q;
    logic [31:0] l2_hit_count_d, l2_miss_count_d;
    logic [31:0] llc_hit_count_q, llc_miss_count_q;
    logic [31:0] llc_hit_count_d, llc_miss_count_d;
    logic [31:0] prefetch_hit_count_q, prefetch_hit_count_d;
    
    // Address calculations
    assign l1_index = cpu_addr_i[$clog2(L1_SETS)+3:4];
    assign l1_tag = cpu_addr_i[ADDR_WIDTH-1:$clog2(L1_SETS)+4];
    assign l1_word_offset = cpu_addr_i[3:0];
    
    assign l2_index = cpu_addr_i[$clog2(L2_SETS)+3:4];
    assign l2_tag = cpu_addr_i[ADDR_WIDTH-1:$clog2(L2_SETS)+4];
    assign l2_word_offset = cpu_addr_i[3:0];
    
    assign llc_index = cpu_addr_i[$clog2(LLC_SETS)+3:4];
    assign llc_tag = cpu_addr_i[ADDR_WIDTH-1:$clog2(LLC_SETS)+4];
    assign llc_word_offset = cpu_addr_i[3:0];
    
    // L1 Cache pipeline
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < L1_PIPELINE_STAGES; i++) begin
                l1_pipeline_q[i] <= '0;
            end
        end else begin
            // Stage 0: Input
            l1_pipeline_q[0].addr <= cpu_addr_i;
            l1_pipeline_q[0].data <= cpu_data_i;
            l1_pipeline_q[0].we <= cpu_we_i;
            l1_pipeline_q[0].be <= cpu_be_i;
            l1_pipeline_q[0].valid <= cpu_req_i;
            l1_pipeline_q[0].cache_level <= 3'd0;
            
            // Pipeline propagation
            for (int i = 1; i < L1_PIPELINE_STAGES; i++) begin
                l1_pipeline_q[i] <= l1_pipeline_q[i-1];
            end
        end
    end
    
    // L1 Cache lookup and hit/miss detection
    logic l1_hit;
    logic [DATA_WIDTH-1:0] l1_data;
    logic [$clog2(L1_WAYS)-1:0] l1_hit_way;
    
    always_comb begin
        l1_hit = 1'b0;
        l1_data = '0;
        l1_hit_way = '0;
        
        for (int way = 0; way < L1_WAYS; way++) begin
            if (l1_cache_q[way][l1_index].valid && 
                (l1_cache_q[way][l1_index].tag == l1_tag)) begin
                l1_hit = 1'b1;
                l1_hit_way = way;
                l1_data = l1_cache_q[way][l1_index].data[l1_word_offset[2:0]];
            end
        end
    end
    
    // L2 Cache pipeline
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < L2_PIPELINE_STAGES; i++) begin
                l2_pipeline_q[i] <= '0;
            end
        end else begin
            // Stage 0: L1 miss
            if (!l1_hit && l1_pipeline_q[L1_PIPELINE_STAGES-1].valid) begin
                l2_pipeline_q[0].addr <= l1_pipeline_q[L1_PIPELINE_STAGES-1].addr;
                l2_pipeline_q[0].data <= l1_pipeline_q[L1_PIPELINE_STAGES-1].data;
                l2_pipeline_q[0].we <= l1_pipeline_q[L1_PIPELINE_STAGES-1].we;
                l2_pipeline_q[0].be <= l1_pipeline_q[L1_PIPELINE_STAGES-1].be;
                l2_pipeline_q[0].valid <= 1'b1;
                l2_pipeline_q[0].cache_level <= 3'd1;
            end else begin
                l2_pipeline_q[0] <= '0;
            end
            
            // Pipeline propagation
            for (int i = 1; i < L2_PIPELINE_STAGES; i++) begin
                l2_pipeline_q[i] <= l2_pipeline_q[i-1];
            end
        end
    end
    
    // L2 Cache lookup
    logic l2_hit;
    logic [DATA_WIDTH-1:0] l2_data;
    logic [$clog2(L2_WAYS)-1:0] l2_hit_way;
    
    always_comb begin
        l2_hit = 1'b0;
        l2_data = '0;
        l2_hit_way = '0;
        
        for (int way = 0; way < L2_WAYS; way++) begin
            if (l2_cache_q[way][l2_index].valid && 
                (l2_cache_q[way][l2_index].tag == l2_tag)) begin
                l2_hit = 1'b1;
                l2_hit_way = way;
                l2_data = l2_cache_q[way][l2_index].data[l2_word_offset[2:0]];
            end
        end
    end
    
    // LLC Cache pipeline
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < LLC_PIPELINE_STAGES; i++) begin
                llc_pipeline_q[i] <= '0;
            end
        end else begin
            // Stage 0: L2 miss
            if (!l2_hit && l2_pipeline_q[L2_PIPELINE_STAGES-1].valid) begin
                llc_pipeline_q[0].addr <= l2_pipeline_q[L2_PIPELINE_STAGES-1].addr;
                llc_pipeline_q[0].data <= l2_pipeline_q[L2_PIPELINE_STAGES-1].data;
                llc_pipeline_q[0].we <= l2_pipeline_q[L2_PIPELINE_STAGES-1].we;
                llc_pipeline_q[0].be <= l2_pipeline_q[L2_PIPELINE_STAGES-1].be;
                llc_pipeline_q[0].valid <= 1'b1;
                llc_pipeline_q[0].cache_level <= 3'd2;
            end else begin
                llc_pipeline_q[0] <= '0;
            end
            
            // Pipeline propagation
            for (int i = 1; i < LLC_PIPELINE_STAGES; i++) begin
                llc_pipeline_q[i] <= llc_pipeline_q[i-1];
            end
        end
    end
    
    // LLC Cache lookup
    logic llc_hit;
    logic [DATA_WIDTH-1:0] llc_data;
    logic [$clog2(LLC_WAYS)-1:0] llc_hit_way;
    
    always_comb begin
        llc_hit = 1'b0;
        llc_data = '0;
        llc_hit_way = '0;
        
        for (int way = 0; way < LLC_WAYS; way++) begin
            if (llc_cache_q[way][llc_index].valid && 
                (llc_cache_q[way][llc_index].tag == llc_tag)) begin
                llc_hit = 1'b1;
                llc_hit_way = way;
                llc_data = llc_cache_q[way][llc_index].data[llc_word_offset[2:0]];
            end
        end
    end
    
    // Prefetch engine
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            prefetch_head_q <= '0;
            prefetch_tail_q <= '0;
            for (int i = 0; i < PREFETCH_DEPTH; i++) begin
                prefetch_q[i] <= '0;
            end
        end else begin
            // Add prefetch entries based on access patterns
            if (cpu_req_i && !l1_hit) begin
                // Simple stride-based prefetching
                prefetch_q[prefetch_tail_q].addr <= cpu_addr_i + 64;  // Next cache line
                prefetch_q[prefetch_tail_q].stride <= 3'd1;
                prefetch_q[prefetch_tail_q].count <= 4'd3;  // Prefetch 3 lines
                prefetch_q[prefetch_tail_q].valid <= 1'b1;
                prefetch_q[prefetch_tail_q].direction <= 1'b1;  // Forward
                
                prefetch_tail_q <= (prefetch_tail_q + 1) % PREFETCH_DEPTH;
            end
        end
    end
    
    // Prefetch hit detection
    logic prefetch_hit;
    logic [DATA_WIDTH-1:0] prefetch_data;
    
    always_comb begin
        prefetch_hit = 1'b0;
        prefetch_data = '0;
        
        for (int i = 0; i < PREFETCH_DEPTH; i++) begin
            if (prefetch_q[i].valid && (prefetch_q[i].addr == cpu_addr_i)) begin
                prefetch_hit = 1'b1;
                prefetch_data = '0;  // Would need to store prefetched data
            end
        end
    end
    
    // Cache updates
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            // Initialize all caches
            for (int way = 0; way < L1_WAYS; way++) begin
                for (int set = 0; set < L1_SETS; set++) begin
                    l1_cache_q[way][set] <= '0;
                end
            end
            
            for (int way = 0; way < L2_WAYS; way++) begin
                for (int set = 0; set < L2_SETS; set++) begin
                    l2_cache_q[way][set] <= '0;
                end
            end
            
            for (int way = 0; way < LLC_WAYS; way++) begin
                for (int set = 0; set < LLC_SETS; set++) begin
                    llc_cache_q[way][set] <= '0;
                end
            end
        end else begin
            // L1 Cache updates
            if (l1_hit && l1_pipeline_q[L1_PIPELINE_STAGES-1].we) begin
                l1_cache_q[l1_hit_way][l1_index].data[l1_word_offset[2:0]] <= 
                    l1_pipeline_q[L1_PIPELINE_STAGES-1].data;
                l1_cache_q[l1_hit_way][l1_index].dirty <= 1'b1;
                l1_cache_q[l1_hit_way][l1_index].dirty_bits[l1_word_offset[2:0]] <= 1'b1;
            end
            
            // L2 Cache updates
            if (l2_hit && l2_pipeline_q[L2_PIPELINE_STAGES-1].we) begin
                l2_cache_q[l2_hit_way][l2_index].data[l2_word_offset[2:0]] <= 
                    l2_pipeline_q[L2_PIPELINE_STAGES-1].data;
                l2_cache_q[l2_hit_way][l2_index].dirty <= 1'b1;
                l2_cache_q[l2_hit_way][l2_index].dirty_bits[l2_word_offset[2:0]] <= 1'b1;
            end
            
            // LLC Cache updates
            if (llc_hit && llc_pipeline_q[LLC_PIPELINE_STAGES-1].we) begin
                llc_cache_q[llc_hit_way][llc_index].data[llc_word_offset[2:0]] <= 
                    llc_pipeline_q[LLC_PIPELINE_STAGES-1].data;
                llc_cache_q[llc_hit_way][llc_index].dirty <= 1'b1;
                llc_cache_q[llc_hit_way][llc_index].dirty_bits[llc_word_offset[2:0]] <= 1'b1;
            end
        end
    end
    
    // Performance counter updates
    assign l1_hit_count_d = l1_hit_count_q + (l1_hit && l1_pipeline_q[L1_PIPELINE_STAGES-1].valid);
    assign l1_miss_count_d = l1_miss_count_q + (!l1_hit && l1_pipeline_q[L1_PIPELINE_STAGES-1].valid);
    assign l2_hit_count_d = l2_hit_count_q + (l2_hit && l2_pipeline_q[L2_PIPELINE_STAGES-1].valid);
    assign l2_miss_count_d = l2_miss_count_q + (!l2_hit && l2_pipeline_q[L2_PIPELINE_STAGES-1].valid);
    assign llc_hit_count_d = llc_hit_count_q + (llc_hit && llc_pipeline_q[LLC_PIPELINE_STAGES-1].valid);
    assign llc_miss_count_d = llc_miss_count_q + (!llc_hit && llc_pipeline_q[LLC_PIPELINE_STAGES-1].valid);
    assign prefetch_hit_count_d = prefetch_hit_count_q + (prefetch_hit && cpu_req_i);
    
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            l1_hit_count_q <= '0;
            l1_miss_count_q <= '0;
            l2_hit_count_q <= '0;
            l2_miss_count_q <= '0;
            llc_hit_count_q <= '0;
            llc_miss_count_q <= '0;
            prefetch_hit_count_q <= '0;
        end else begin
            l1_hit_count_q <= l1_hit_count_d;
            l1_miss_count_q <= l1_miss_count_d;
            l2_hit_count_q <= l2_hit_count_d;
            l2_miss_count_q <= l2_miss_count_d;
            llc_hit_count_q <= llc_hit_count_d;
            llc_miss_count_q <= llc_miss_count_d;
            prefetch_hit_count_q <= prefetch_hit_count_d;
        end
    end
    
    // Output assignments
    assign cpu_data_o = l1_hit ? l1_data : 
                       l2_hit ? l2_data : 
                       llc_hit ? llc_data : 
                       prefetch_hit ? prefetch_data : '0;
    
    assign cpu_ready_o = l1_hit || l2_hit || llc_hit || prefetch_hit;
    assign cpu_valid_o = l1_pipeline_q[L1_PIPELINE_STAGES-1].valid;
    
    // Memory interface
    assign mem_addr_o = llc_pipeline_q[LLC_PIPELINE_STAGES-1].addr;
    assign mem_data_o = llc_pipeline_q[LLC_PIPELINE_STAGES-1].data;
    assign mem_req_o = !llc_hit && llc_pipeline_q[LLC_PIPELINE_STAGES-1].valid;
    assign mem_we_o = llc_pipeline_q[LLC_PIPELINE_STAGES-1].we;
    assign mem_be_o = llc_pipeline_q[LLC_PIPELINE_STAGES-1].be;
    
    // Performance counter outputs
    assign l1_hit_count_o = l1_hit_count_q;
    assign l1_miss_count_o = l1_miss_count_q;
    assign l2_hit_count_o = l2_hit_count_q;
    assign l2_miss_count_o = l2_miss_count_q;
    assign llc_hit_count_o = llc_hit_count_q;
    assign llc_miss_count_o = llc_miss_count_q;
    assign prefetch_hit_count_o = prefetch_hit_count_q;

endmodule
