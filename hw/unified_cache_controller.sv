// ICEDRAGON - Unified Cache Controller
// Consolidates L1, L2, L3 cache functionality with standardized interface
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module unified_cache_controller #(
    parameter int unsigned CACHE_SIZE = 32*1024,      // Cache size in bytes
    parameter int unsigned CACHE_WAYS = 4,              // Associativity
    parameter int unsigned CACHE_BLOCKS = 8,            // Number of blocks
    parameter int unsigned CACHE_LINE_SIZE = 64,       // Cache line size in bytes
    parameter int unsigned PIPELINE_STAGES = 2,         // Pipeline depth
    parameter int unsigned MAX_INFLIGHT_REQS = 8,       // Max concurrent requests
    parameter module_config_t CACHE_CONFIG = '{module_id: 32'h1000, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd16, max_latency: 32'd4, power_consumption: 32'd100, area_estimate: 32'd500}
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Standardized cache interface
    input  cache_if_t               cache_req_i,
    output cache_if_t               cache_rsp_o,
    
    // Memory interface
    output memory_controller_if_t   mem_req_o,
    input  memory_controller_if_t   mem_rsp_i,
    
    // Module control
    input  logic                    enable_i,
    input  logic                    reset_unit_i,
    output module_status_t         status_o,
    
    // Performance monitoring
    output performance_monitor_if_t perf_o
);

    // Cache state machine
    typedef enum logic [2:0] {
        IDLE,
        TAG_CHECK,
        DATA_ACCESS,
        MISS_HANDLING,
        WRITE_BACK
    } cache_state_t;
    
    // Cache line structure
    typedef struct packed {
        logic [CACHE_BLOCKS-1:0] valid;
        logic [CACHE_BLOCKS-1:0] dirty;
        logic [CACHE_BLOCKS-1:0][$clog2(CACHE_SIZE/CACHE_LINE_SIZE)-1:0] tag;
        logic [CACHE_BLOCKS-1:0][CACHE_LINE_SIZE*8-1:0] data;
    } cache_line_t;
    
    // Internal signals
    cache_state_t state_q, state_d;
    cache_if_t pending_req_q, pending_req_d;
    logic [CACHE_WAYS-1:0] way_hit;
    logic [CACHE_WAYS-1:0] way_valid;
    logic [CACHE_WAYS-1:0] way_dirty;
    logic [$clog2(CACHE_SIZE/CACHE_LINE_SIZE)-1:0] req_tag;
    logic [$clog2(CACHE_SIZE/CACHE_LINE_SIZE/CACHE_WAYS)-1:0] req_index;
    logic [$clog2(CACHE_LINE_SIZE)-1:0] req_offset;
    
    // Cache arrays
    cache_line_t [CACHE_WAYS-1:0] cache_array;
    
    // Performance counters
    logic [31:0] hit_count_q, hit_count_d;
    logic [31:0] miss_count_q, miss_count_d;
    logic [31:0] access_count_q, access_count_d;
    
    // Address decomposition
    assign req_tag = cache_req_i.addr[$bits(cache_req_i.addr)-1:$bits(cache_req_i.addr)-$bits(req_tag)];
    assign req_index = cache_req_i.addr[$bits(cache_req_i.addr)-$bits(req_tag)-1:$bits(req_offset)];
    assign req_offset = cache_req_i.addr[$bits(req_offset)-1:0];
    
    // Hit detection
    always_comb begin
        way_hit = 0;
        way_valid = 0;
        way_dirty = 0;
        
        for (int i = 0; i < CACHE_WAYS; i++) begin
            way_valid[i] = cache_array[i].valid[req_index];
            way_dirty[i] = cache_array[i].dirty[req_index];
            
            if (cache_array[i].valid[req_index] && 
                cache_array[i].tag[req_index] == req_tag) begin
                way_hit[i] = 1'b1;
            end
        end
    end
    
    // State machine
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            state_q <= IDLE;
            pending_req_q <= '0;
            hit_count_q <= 0;
            miss_count_q <= 0;
            access_count_q <= 0;
        end else begin
            state_q <= state_d;
            pending_req_q <= pending_req_d;
            hit_count_q <= hit_count_d;
            miss_count_q <= miss_count_d;
            access_count_q <= access_count_d;
        end
    end
    
    // Cache state machine logic
    always_comb begin
        state_d = state_q;
        pending_req_d = pending_req_q;
        hit_count_d = hit_count_q;
        miss_count_q = miss_count_q;
        access_count_d = access_count_q;
        
        cache_rsp_o = '0;
        mem_req_o = '0;
        
        case (state_q)
            IDLE: begin
                if (cache_req_i.valid) begin
                    pending_req_d = cache_req_i;
                    access_count_d = access_count_q + 1;
                    state_d = TAG_CHECK;
                end
            end
            
            TAG_CHECK: begin
                if (|way_hit) begin
                    // Cache hit
                    hit_count_d = hit_count_q + 1;
                    cache_rsp_o.valid = 1'b1;
                    cache_rsp_o.data = cache_array[way_hit].data[req_index];
                    cache_rsp_o.hit = 1'b1;
                    state_d = IDLE;
                end else begin
                    // Cache miss
                    miss_count_d = miss_count_q + 1;
                    state_d = MISS_HANDLING;
                end
            end
            
            MISS_HANDLING: begin
                // Request data from memory
                mem_req_o.valid = 1'b1;
                mem_req_o.addr = {req_tag, req_index, req_offset};
                mem_req_o.write_enable = 1'b0;
                mem_req_o.data = '0;
                
                if (mem_rsp_i.valid) begin
                    // Allocate cache line
                    // TODO: Implement LRU replacement
                    cache_rsp_o.valid = 1'b1;
                    cache_rsp_o.data = mem_rsp_i.data;
                    cache_rsp_o.hit = 1'b0;
                    state_d = IDLE;
                end
            end
            
            default: state_d = IDLE;
        endcase
    end
    
    // Status and performance monitoring
    assign status_o.active = (state_q != IDLE);
    assign status_o.ready = (state_q == IDLE);
    assign status_o.error = 1'b0;
    assign status_o.error_code = 8'h00;
    assign status_o.status_flags = {16'h0, state_q};
    assign status_o.performance_counters = access_count_q;
    
    assign perf_o.cycle_count = 0;  // TODO: Implement cycle counting
    assign perf_o.instruction_count = access_count_q;
    assign perf_o.cache_hit_count = hit_count_q;
    assign perf_o.cache_miss_count = miss_count_q;
    assign perf_o.cache_miss_count = miss_count_q;
    assign perf_o.branch_mispredict_count = 0;
    assign perf_o.memory_access_count = access_count_q;
    assign perf_o.vector_operation_count = 0;
    assign perf_o.matrix_operation_count = 0;
    assign perf_o.utilization_percent = (access_count_q > 0) ? (hit_count_q * 100 / access_count_q) : 0;
    assign perf_o.efficiency_percent = perf_o.utilization_percent;

endmodule

