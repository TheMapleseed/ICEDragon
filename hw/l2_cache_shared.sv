// Copyright 2024 High-Performance Basilisk SoC
// Shared L2 Cache for Quad-Core System
// SPDX-License-Identifier: Apache-2.0

module l2_cache_shared #(
    parameter int unsigned NUM_CORES = 4,
    parameter int unsigned CORE_ID_WIDTH = 2,
    
    // Cache Configuration - Enhanced Size
    parameter int unsigned L2_SIZE = 4*1024*1024,         // 4MB L2 (8x larger)
    parameter int unsigned L2_WAYS = 16,                   // 16-way set associative
    parameter int unsigned L2_BLOCKS = 32,                // 32-byte blocks
    parameter int unsigned L2_BLOCK_WIDTH = 5,            // log2(32)
    parameter int unsigned L2_SETS = L2_SIZE / (L2_WAYS * L2_BLOCKS),
    parameter int unsigned L2_SET_WIDTH = $clog2(L2_SETS),
    parameter int unsigned L2_WAY_WIDTH = $clog2(L2_WAYS),
    
    // Performance Parameters
    parameter int unsigned PIPELINE_STAGES = 6,           // 6-stage pipeline
    parameter int unsigned MAX_OUTSTANDING_REQS = 32,
    parameter int unsigned REQ_ID_WIDTH = 5,
    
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
    
    // Core interfaces
    input  axi_req_t                 core_req_i [NUM_CORES-1:0],
    output axi_rsp_t                 core_rsp_o [NUM_CORES-1:0],
    
    // L3 interface
    output axi_req_t                 l3_req_o,
    input  axi_rsp_t                 l3_rsp_i,
    
    // Performance monitoring
    output logic [31:0]             l2_stats_o
);

    // Cache Tag Structure
    typedef struct packed {
        logic [AXI_ADDR_WIDTH-L2_SET_WIDTH-L2_BLOCK_WIDTH-1:0] tag;
        logic [CORE_ID_WIDTH-1:0] owner_core;
        logic valid;
        logic dirty;
        logic [7:0] lru_counter;
    } cache_tag_t;
    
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
        logic [L2_SET_WIDTH-1:0] set_addr;
        logic [L2_WAY_WIDTH-1:0] way_addr;
    } req_entry_t;
    
    // Cache Arrays
    cache_tag_t cache_tags [L2_SETS-1:0][L2_WAYS-1:0];
    logic [AXI_DATA_WIDTH-1:0] cache_data [L2_SETS-1:0][L2_WAYS-1:0];
    
    // Request Queue
    req_entry_t req_queue [MAX_OUTSTANDING_REQS-1:0];
    logic [REQ_ID_WIDTH-1:0] req_queue_head;
    logic [REQ_ID_WIDTH-1:0] req_queue_tail;
    logic req_queue_full;
    logic req_queue_empty;
    
    // Pipeline Registers
    req_entry_t pipeline [PIPELINE_STAGES-1:0];
    logic [PIPELINE_STAGES-1:0] pipeline_valid;
    
    // Performance Counters
    logic [31:0] cache_hits;
    logic [31:0] cache_misses;
    logic [31:0] writebacks;
    logic [31:0] evictions;
    
    // Address decoding
    logic [L2_SET_WIDTH-1:0] req_set_addr;
    logic [L2_WAY_WIDTH-1:0] req_way_addr;
    logic [AXI_ADDR_WIDTH-L2_SET_WIDTH-L2_BLOCK_WIDTH-1:0] req_tag;
    
    // Cache hit detection
    function automatic logic cache_hit_detect(
        input logic [AXI_ADDR_WIDTH-1:0] addr,
        output logic [L2_WAY_WIDTH-1:0] hit_way,
        output logic hit
    );
        logic [L2_SET_WIDTH-1:0] set_addr;
        logic [AXI_ADDR_WIDTH-L2_SET_WIDTH-L2_BLOCK_WIDTH-1:0] tag;
        
        set_addr = addr[L2_SET_WIDTH+L2_BLOCK_WIDTH-1:L2_BLOCK_WIDTH];
        tag = addr[AXI_ADDR_WIDTH-1:L2_SET_WIDTH+L2_BLOCK_WIDTH];
        
        hit = 1'b0;
        hit_way = '0;
        
        for (int way = 0; way < L2_WAYS; way++) begin
            if (cache_tags[set_addr][way].valid && 
                cache_tags[set_addr][way].tag == tag) begin
                hit = 1'b1;
                hit_way = way[L2_WAY_WIDTH-1:0];
                break;
            end
        end
    endfunction
    
    // LRU replacement
    function automatic logic [L2_WAY_WIDTH-1:0] lru_replacement(
        input logic [L2_SET_WIDTH-1:0] set_addr
    );
        logic [L2_WAY_WIDTH-1:0] lru_way;
        logic [7:0] min_counter;
        
        min_counter = 8'hFF;
        lru_way = '0;
        
        for (int way = 0; way < L2_WAYS; way++) begin
            if (cache_tags[set_addr][way].lru_counter < min_counter) begin
                min_counter = cache_tags[set_addr][way].lru_counter;
                lru_way = way[L2_WAY_WIDTH-1:0];
            end
        end
        
        return lru_way;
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
            
            for (int i = 0; i < PIPELINE_STAGES; i++) begin
                pipeline_valid[i] <= 1'b0;
            end
            
            for (int i = 0; i < L2_SETS; i++) begin
                for (int j = 0; j < L2_WAYS; j++) begin
                    cache_tags[i][j].valid <= 1'b0;
                    cache_tags[i][j].dirty <= 1'b0;
                    cache_tags[i][j].tag <= '0;
                    cache_tags[i][j].owner_core <= '0;
                    cache_tags[i][j].lru_counter <= '0;
                    cache_data[i][j] <= '0;
                end
            end
            
            cache_hits <= '0;
            cache_misses <= '0;
            writebacks <= '0;
            evictions <= '0;
            
        end else begin
            // Process incoming requests from cores
            for (int core_id = 0; core_id < NUM_CORES; core_id++) begin
                if (core_req_i[core_id].req && !req_queue_full) begin
                    // Decode address
                    req_set_addr = core_req_i[core_id].addr[L2_SET_WIDTH+L2_BLOCK_WIDTH-1:L2_BLOCK_WIDTH];
                    req_tag = core_req_i[core_id].addr[AXI_ADDR_WIDTH-1:L2_SET_WIDTH+L2_BLOCK_WIDTH];
                    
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
                    req_queue[req_queue_tail].set_addr <= req_set_addr;
                    req_queue[req_queue_tail].way_addr <= '0; // Will be determined later
                    
                    req_queue_tail <= req_queue_tail + 1;
                    req_queue_empty <= 1'b0;
                    if (req_queue_tail + 1 == req_queue_head) req_queue_full <= 1'b1;
                end
            end
            
            // Pipeline Stage 0: Request Queue to Pipeline
            if (!req_queue_empty && !pipeline_valid[0]) begin
                pipeline[0] <= req_queue[req_queue_head];
                pipeline_valid[0] <= 1'b1;
                
                // Remove from queue
                req_queue[req_queue_head].valid <= 1'b0;
                req_queue_head <= req_queue_head + 1;
                req_queue_full <= 1'b0;
                if (req_queue_head + 1 == req_queue_tail) req_queue_empty <= 1'b1;
            end
            
            // Pipeline Stage 1: Cache Lookup
            if (pipeline_valid[0]) begin
                logic [L2_WAY_WIDTH-1:0] hit_way;
                logic hit = cache_hit_detect(pipeline[0].addr, hit_way, hit);
                
                pipeline[1] <= pipeline[0];
                pipeline[1].way_addr <= hit_way;
                pipeline_valid[1] <= 1'b1;
                
                if (hit) begin
                    cache_hits <= cache_hits + 1;
                end else begin
                    cache_misses <= cache_misses + 1;
                end
            end
            
            // Pipeline Stage 2: Cache Access
            if (pipeline_valid[1]) begin
                pipeline[2] <= pipeline[1];
                pipeline_valid[2] <= 1'b1;
                
                // Update LRU counter
                for (int way = 0; way < L2_WAYS; way++) begin
                    if (way == pipeline[1].way_addr) begin
                        cache_tags[pipeline[1].set_addr][way].lru_counter <= 8'h00;
                    end else if (cache_tags[pipeline[1].set_addr][way].valid) begin
                        cache_tags[pipeline[1].set_addr][way].lru_counter <= 
                            cache_tags[pipeline[1].set_addr][way].lru_counter + 1;
                    end
                end
            end
            
            // Pipeline Stage 3: Data Access
            if (pipeline_valid[2]) begin
                pipeline[3] <= pipeline[2];
                pipeline_valid[3] <= 1'b1;
                
                // Read from cache
                if (!pipeline[2].we) begin
                    pipeline[3].data <= cache_data[pipeline[2].set_addr][pipeline[2].way_addr];
                end
            end
            
            // Pipeline Stage 4: Write/Eviction
            if (pipeline_valid[3]) begin
                pipeline[4] <= pipeline[3];
                pipeline_valid[4] <= 1'b1;
                
                // Write to cache
                if (pipeline[3].we) begin
                    cache_data[pipeline[3].set_addr][pipeline[3].way_addr] <= pipeline[3].data;
                    cache_tags[pipeline[3].set_addr][pipeline[3].way_addr].dirty <= 1'b1;
                end
                
                // Handle eviction if needed
                if (!cache_tags[pipeline[3].set_addr][pipeline[3].way_addr].valid) begin
                    logic [L2_WAY_WIDTH-1:0] evict_way = lru_replacement(pipeline[3].set_addr);
                    
                    if (cache_tags[pipeline[3].set_addr][evict_way].dirty) begin
                        // Writeback to L3
                        l3_req_o.addr <= {cache_tags[pipeline[3].set_addr][evict_way].tag, 
                                         pipeline[3].set_addr, {L2_BLOCK_WIDTH{1'b0}}};
                        l3_req_o.data <= cache_data[pipeline[3].set_addr][evict_way];
                        l3_req_o.we <= 1'b1;
                        l3_req_o.be <= 8'hFF;
                        l3_req_o.req <= 1'b1;
                        l3_req_o.id <= {pipeline[3].core_id, 6'b000000};
                        l3_req_o.user <= '0;
                        
                        writebacks <= writebacks + 1;
                    end
                    
                    evictions <= evictions + 1;
                end
            end
            
            // Pipeline Stage 5: Response Generation
            if (pipeline_valid[4]) begin
                pipeline[5] <= pipeline[4];
                pipeline_valid[5] <= 1'b1;
                
                // Update cache tag
                cache_tags[pipeline[4].set_addr][pipeline[4].way_addr].valid <= 1'b1;
                cache_tags[pipeline[4].set_addr][pipeline[4].way_addr].tag <= 
                    pipeline[4].addr[AXI_ADDR_WIDTH-1:L2_SET_WIDTH+L2_BLOCK_WIDTH];
                cache_tags[pipeline[4].set_addr][pipeline[4].way_addr].owner_core <= pipeline[4].core_id;
            end
            
            // Pipeline Stage 6: Response Completion
            if (pipeline_valid[5]) begin
                pipeline_valid[5] <= 1'b0;
                
                // Send response to core
                core_rsp_o[pipeline[5].core_id].rsp <= 1'b1;
                core_rsp_o[pipeline[5].core_id].data <= pipeline[5].data;
                core_rsp_o[pipeline[5].core_id].id <= pipeline[5].id;
                core_rsp_o[pipeline[5].core_id].user <= pipeline[5].user;
            end
            
            // Shift pipeline
            for (int i = 0; i < PIPELINE_STAGES-1; i++) begin
                if (!pipeline_valid[i+1] && pipeline_valid[i]) begin
                    pipeline[i+1] <= pipeline[i];
                    pipeline_valid[i+1] <= pipeline_valid[i];
                    pipeline_valid[i] <= 1'b0;
                end
            end
        end
    end
    
    // Response generation
    always_comb begin
        for (int core_id = 0; core_id < NUM_CORES; core_id++) begin
            core_rsp_o[core_id].gnt = !req_queue_full;
        end
        
        l3_req_o.gnt = 1'b0; // Placeholder
    end
    
    // Performance monitoring
    assign l2_stats_o = {cache_hits[15:0], cache_misses[15:0]};

endmodule
