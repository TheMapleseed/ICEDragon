// Copyright 2024 High-Performance Basilisk SoC
// MESI Cache Coherency Protocol for Quad-Core System
// SPDX-License-Identifier: Apache-2.0

module mesi_cache_coherency #(
    parameter int unsigned NUM_CORES = 4,
    parameter int unsigned CORE_ID_WIDTH = 2,
    parameter int unsigned CACHE_LINE_SIZE = 64,        // 64-byte cache lines
    parameter int unsigned CACHE_LINE_WIDTH = 6,         // log2(64)
    parameter int unsigned NUM_SETS = 1024,               // 1024 sets per cache
    parameter int unsigned SET_WIDTH = 10,               // log2(1024)
    parameter int unsigned NUM_WAYS = 4,                 // 4-way set associative
    parameter int unsigned WAY_WIDTH = 2,                // log2(4)
    
    // Coherency Protocol Parameters
    parameter int unsigned PROTOCOL_STATES = 4,          // MESI: Modified, Exclusive, Shared, Invalid
    parameter int unsigned STATE_WIDTH = 2,              // log2(4)
    
    // Snoop Filter Parameters
    parameter int unsigned SNOOP_FILTER_SIZE = 1024,     // 1024 entries
    parameter int unsigned SNOOP_FILTER_WIDTH = 10,     // log2(1024)
    
    // Performance Parameters
    parameter int unsigned MAX_OUTSTANDING_REQS = 16,
    parameter int unsigned REQ_ID_WIDTH = 4,
    
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Core interfaces
    input  axi_req_t                 core_req_i [NUM_CORES-1:0],
    output axi_rsp_t                 core_rsp_o [NUM_CORES-1:0],
    
    // Memory interface
    output axi_req_t                 mem_req_o,
    input  axi_rsp_t                 mem_rsp_i,
    
    // Snoop interfaces
    output logic [NUM_CORES-1:0]    snoop_req_o,
    input  logic [NUM_CORES-1:0]    snoop_rsp_i,
    
    // Performance monitoring
    output logic [31:0]             coherency_stats_o
);

    // MESI Protocol States
    localparam MODIFIED   = 2'b00;
    localparam EXCLUSIVE  = 2'b01;
    localparam SHARED     = 2'b10;
    localparam INVALID    = 2'b11;
    
    // Snoop Filter Entry
    typedef struct packed {
        logic [NUM_CORES-1:0] valid;      // Valid bit per core
        logic [NUM_CORES-1:0] dirty;      // Dirty bit per core
        logic [NUM_CORES-1:0][STATE_WIDTH-1:0] state; // MESI state per core
        logic [SET_WIDTH-1:0] set_addr;    // Set address
        logic [WAY_WIDTH-1:0] way_addr;    // Way address
    } snoop_filter_entry_t;
    
    // Request Queue Entry
    typedef struct packed {
        logic [CORE_ID_WIDTH-1:0] core_id;
        logic [AXI_ADDR_WIDTH-1:0] addr;
        logic [AXI_DATA_WIDTH-1:0] data;
        logic [AXI_ID_WIDTH-1:0] id;
        logic [AXI_USER_WIDTH-1:0] user;
        logic we;
        logic [7:0] be;
        logic valid;
        logic [REQ_ID_WIDTH-1:0] req_id;
    } req_queue_entry_t;
    
    // Snoop Filter
    snoop_filter_entry_t snoop_filter [SNOOP_FILTER_SIZE-1:0];
    logic [SNOOP_FILTER_WIDTH-1:0] snoop_filter_ptr;
    
    // Request Queue
    req_queue_entry_t req_queue [MAX_OUTSTANDING_REQS-1:0];
    logic [REQ_ID_WIDTH-1:0] req_queue_head;
    logic [REQ_ID_WIDTH-1:0] req_queue_tail;
    logic req_queue_full;
    logic req_queue_empty;
    
    // Core Cache States (per core, per set, per way)
    logic [NUM_CORES-1:0][NUM_SETS-1:0][NUM_WAYS-1:0][STATE_WIDTH-1:0] core_cache_states;
    logic [NUM_CORES-1:0][NUM_SETS-1:0][NUM_WAYS-1:0] core_cache_valid;
    logic [NUM_CORES-1:0][NUM_SETS-1:0][NUM_WAYS-1:0] core_cache_dirty;
    
    // Performance Counters
    logic [31:0] cache_hits;
    logic [31:0] cache_misses;
    logic [31:0] snoop_hits;
    logic [31:0] snoop_misses;
    logic [31:0] coherency_transitions;
    
    // Address decoding
    logic [SET_WIDTH-1:0] req_set_addr;
    logic [WAY_WIDTH-1:0] req_way_addr;
    logic [AXI_ADDR_WIDTH-SET_WIDTH-CACHE_LINE_WIDTH-1:0] req_tag;
    
    // Snoop Filter Lookup
    function automatic logic snoop_filter_lookup(
        input logic [AXI_ADDR_WIDTH-1:0] addr,
        output logic [NUM_CORES-1:0] valid_cores,
        output logic [NUM_CORES-1:0] dirty_cores,
        output logic [NUM_CORES-1:0][STATE_WIDTH-1:0] states
    );
        logic [SNOOP_FILTER_WIDTH-1:0] index;
        logic [SET_WIDTH-1:0] set_addr;
        logic [WAY_WIDTH-1:0] way_addr;
        
        set_addr = addr[SET_WIDTH+CACHE_LINE_WIDTH-1:CACHE_LINE_WIDTH];
        way_addr = addr[WAY_WIDTH+CACHE_LINE_WIDTH-1:CACHE_LINE_WIDTH];
        index = {set_addr, way_addr};
        
        if (snoop_filter[index].set_addr == set_addr && snoop_filter[index].way_addr == way_addr) begin
            valid_cores = snoop_filter[index].valid;
            dirty_cores = snoop_filter[index].dirty;
            states = snoop_filter[index].state;
            return 1'b1;
        end else begin
            valid_cores = '0;
            dirty_cores = '0;
            states = '0;
            return 1'b0;
        end
    endfunction
    
    // MESI Protocol State Machine
    function automatic logic [STATE_WIDTH-1:0] mesi_state_transition(
        input logic [STATE_WIDTH-1:0] current_state,
        input logic is_read,
        input logic is_write,
        input logic is_snoop_read,
        input logic is_snoop_write,
        input logic is_snoop_invalidate
    );
        case (current_state)
            MODIFIED: begin
                if (is_snoop_read) return SHARED;
                else if (is_snoop_write || is_snoop_invalidate) return INVALID;
                else return current_state;
            end
            EXCLUSIVE: begin
                if (is_snoop_read) return SHARED;
                else if (is_snoop_write || is_snoop_invalidate) return INVALID;
                else if (is_write) return MODIFIED;
                else return current_state;
            end
            SHARED: begin
                if (is_snoop_write || is_snoop_invalidate) return INVALID;
                else if (is_write) return MODIFIED;
                else return current_state;
            end
            INVALID: begin
                if (is_read && !is_snoop_read) return EXCLUSIVE;
                else if (is_write && !is_snoop_write) return MODIFIED;
                else return current_state;
            end
            default: return current_state;
        endcase
    endfunction
    
    // Request Processing
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            req_queue_head <= '0;
            req_queue_tail <= '0;
            req_queue_full <= 1'b0;
            req_queue_empty <= 1'b1;
            
            for (int i = 0; i < MAX_OUTSTANDING_REQS; i++) begin
                req_queue[i].valid <= 1'b0;
            end
            
            for (int i = 0; i < NUM_CORES; i++) begin
                for (int j = 0; j < NUM_SETS; j++) begin
                    for (int k = 0; k < NUM_WAYS; k++) begin
                        core_cache_states[i][j][k] <= INVALID;
                        core_cache_valid[i][j][k] <= 1'b0;
                        core_cache_dirty[i][j][k] <= 1'b0;
                    end
                end
            end
            
            for (int i = 0; i < SNOOP_FILTER_SIZE; i++) begin
                snoop_filter[i].valid <= '0;
                snoop_filter[i].dirty <= '0;
                snoop_filter[i].state <= '0;
                snoop_filter[i].set_addr <= '0;
                snoop_filter[i].way_addr <= '0;
            end
            
            cache_hits <= '0;
            cache_misses <= '0;
            snoop_hits <= '0;
            snoop_misses <= '0;
            coherency_transitions <= '0;
            
        end else begin
            // Process incoming requests from cores
            for (int core_id = 0; core_id < NUM_CORES; core_id++) begin
                if (core_req_i[core_id].req && !req_queue_full) begin
                    // Add request to queue
                    req_queue[req_queue_tail].core_id <= core_id[CORE_ID_WIDTH-1:0];
                    req_queue[req_queue_tail].addr <= core_req_i[core_id].addr;
                    req_queue[req_queue_tail].data <= core_req_i[core_id].data;
                    req_queue[req_queue_tail].id <= core_req_i[core_id].id;
                    req_queue[req_queue_tail].user <= core_req_i[core_id].user;
                    req_queue[req_queue_tail].we <= core_req_i[core_id].we;
                    req_queue[req_queue_tail].be <= core_req_i[core_id].be;
                    req_queue[req_queue_tail].valid <= 1'b1;
                    req_queue[req_queue_tail].req_id <= req_queue_tail;
                    
                    req_queue_tail <= req_queue_tail + 1;
                    req_queue_empty <= 1'b0;
                    if (req_queue_tail + 1 == req_queue_head) req_queue_full <= 1'b1;
                end
            end
            
            // Process request queue
            if (!req_queue_empty) begin
                req_queue_entry_t current_req = req_queue[req_queue_head];
                
                // Decode address
                req_set_addr = current_req.addr[SET_WIDTH+CACHE_LINE_WIDTH-1:CACHE_LINE_WIDTH];
                req_way_addr = current_req.addr[WAY_WIDTH+CACHE_LINE_WIDTH-1:CACHE_LINE_WIDTH];
                req_tag = current_req.addr[AXI_ADDR_WIDTH-1:SET_WIDTH+CACHE_LINE_WIDTH];
                
                // Check snoop filter
                logic [NUM_CORES-1:0] valid_cores;
                logic [NUM_CORES-1:0] dirty_cores;
                logic [NUM_CORES-1:0][STATE_WIDTH-1:0] states;
                logic snoop_hit = snoop_filter_lookup(current_req.addr, valid_cores, dirty_cores, states);
                
                if (snoop_hit) begin
                    snoop_hits <= snoop_hits + 1;
                    
                    // Handle coherency protocol
                    for (int core_id = 0; core_id < NUM_CORES; core_id++) begin
                        if (valid_cores[core_id]) begin
                            logic [STATE_WIDTH-1:0] old_state = states[core_id];
                            logic [STATE_WIDTH-1:0] new_state = mesi_state_transition(
                                old_state,
                                !current_req.we,  // is_read
                                current_req.we,    // is_write
                                1'b0,              // is_snoop_read
                                1'b0,              // is_snoop_write
                                1'b0               // is_snoop_invalidate
                            );
                            
                            if (old_state != new_state) begin
                                core_cache_states[core_id][req_set_addr][req_way_addr] <= new_state;
                                coherency_transitions <= coherency_transitions + 1;
                            end
                        end
                    end
                    
                    // Send snoop requests to other cores
                    for (int core_id = 0; core_id < NUM_CORES; core_id++) begin
                        if (core_id != current_req.core_id && valid_cores[core_id]) begin
                            snoop_req_o[core_id] <= 1'b1;
                        end
                    end
                    
                    cache_hits <= cache_hits + 1;
                    
                end else begin
                    snoop_misses <= snoop_misses + 1;
                    cache_misses <= cache_misses + 1;
                    
                    // Forward to memory
                    mem_req_o.addr <= current_req.addr;
                    mem_req_o.data <= current_req.data;
                    mem_req_o.we <= current_req.we;
                    mem_req_o.be <= current_req.be;
                    mem_req_o.req <= 1'b1;
                    mem_req_o.id <= current_req.id;
                    mem_req_o.user <= current_req.user;
                end
                
                // Remove processed request
                req_queue[req_queue_head].valid <= 1'b0;
                req_queue_head <= req_queue_head + 1;
                req_queue_full <= 1'b0;
                if (req_queue_head + 1 == req_queue_tail) req_queue_empty <= 1'b1;
            end
            
            // Handle snoop responses
            for (int core_id = 0; core_id < NUM_CORES; core_id++) begin
                if (snoop_rsp_i[core_id]) begin
                    snoop_req_o[core_id] <= 1'b0;
                end
            end
            
            // Update snoop filter
            if (mem_rsp_i.rsp) begin
                logic [SNOOP_FILTER_WIDTH-1:0] index;
                index = {req_set_addr, req_way_addr};
                
                snoop_filter[index].valid[current_req.core_id] <= 1'b1;
                snoop_filter[index].dirty[current_req.core_id] <= current_req.we;
                snoop_filter[index].state[current_req.core_id] <= current_req.we ? MODIFIED : EXCLUSIVE;
                snoop_filter[index].set_addr <= req_set_addr;
                snoop_filter[index].way_addr <= req_way_addr;
            end
        end
    end
    
    // Response generation
    always_comb begin
        for (int core_id = 0; core_id < NUM_CORES; core_id++) begin
            core_rsp_o[core_id].rsp = 1'b0;
            core_rsp_o[core_id].data = '0;
            core_rsp_o[core_id].id = '0;
            core_rsp_o[core_id].user = '0;
            core_rsp_o[core_id].gnt = 1'b0;
        end
        
        // Grant requests when queue has space
        for (int core_id = 0; core_id < NUM_CORES; core_id++) begin
            core_rsp_o[core_id].gnt = !req_queue_full;
        end
        
        // Send responses when available
        if (mem_rsp_i.rsp) begin
            core_rsp_o[req_queue[req_queue_head].core_id].rsp = 1'b1;
            core_rsp_o[req_queue[req_queue_head].core_id].data = mem_rsp_i.data;
            core_rsp_o[req_queue[req_queue_head].core_id].id = mem_rsp_i.id;
            core_rsp_o[req_queue[req_queue_head].core_id].user = mem_rsp_i.user;
        end
    end
    
    // Performance monitoring
    assign coherency_stats_o = {cache_hits[15:0], cache_misses[15:0]};

endmodule
