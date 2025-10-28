// ICEDRAGON - NUMA-Aware Cache Coherence for 32+ Cores
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module numa_cache_coherence #(
    parameter int unsigned NUM_NODES = 8,          // NUMA nodes
    parameter int unsigned NUM_CORES = 32,          // Total cores
    parameter int unsigned L3_SIZE = 64*1024*1024, // Shared L3 cache
    parameter int unsigned L3_WAYS = 32,
    parameter int unsigned L3_BLOCKS = 64,
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic
) (
    input  logic                                    clk_i,
    input  logic                                    rst_ni,
    
    // Node interfaces
    input  axi_req_t [NUM_NODES-1:0]                  node_req_i,
    output axi_rsp_t [NUM_NODES-1:0]                 node_rsp_o,
    
    // Coherence state output
    output logic [NUM_NODES-1:0][2:0]               coherence_state_o
);

    // MESI state tracking per NUMA node
    typedef enum logic [2:0] {
        INVALID,   // I
        SHARED,    // S
        EXCLUSIVE, // E
        MODIFIED   // M
    } mesi_state_t;
    
    mesi_state_t [NUM_NODES-1:0] coherence_states;
    
    // Coherence directory (simplified for 32 cores)
    typedef struct packed {
        logic [1:0] state;         // MESI state
        logic [NUM_NODES-1:0] sharers;  // Which nodes share
        logic [AXI_ADDR_WIDTH-1:0] tag;
        logic valid;
    } coherence_entry_t;
    
    coherence_entry_t [NUM_NODES-1:0] coherence_dir;
    
    // Coherence protocol state machine
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            coherence_states <= {NUM_NODES{INVALID}};
            coherence_dir <= '0;
        end else begin
            // Process coherence requests from each node
            for (int node = 0; node < NUM_NODES; node++) begin
                if (node_req_i[node].aw_valid) begin
                    logic [AXI_ADDR_WIDTH-1:0] addr = node_req_i[node].aw_addr;
                    
                    // Check if any other node has this line in Modified state
                    logic remote_modified = 1'b0;
                    for (int other_node = 0; other_node < NUM_NODES; other_node++) begin
                        if (other_node != node && 
                            coherence_dir[other_node].state == MODIFIED &&
                            coherence_dir[other_node].valid) begin
                            remote_modified = 1'b1;
                            break;
                        end
                    end
                    
                    if (remote_modified) begin
                        // Invalidate remote cache and move to this node
                        coherence_states[node] <= MODIFIED;
                        coherence_dir[node].state <= MODIFIED;
                        coherence_dir[node].valid <= 1'b1;
                        coherence_dir[node].tag <= addr[31:6];  // Cache line tag
                    end else begin
                        // Check for shared state
                        logic has_sharers = 1'b0;
                        for (int other_node = 0; other_node < NUM_NODES; other_node++) begin
                            if (coherence_dir[other_node].valid && 
                                coherence_dir[other_node].tag == addr[31:6]) begin
                                has_sharers = 1'b1;
                                coherence_dir[other_node].sharers[node] <= 1'b1;
                            end
                        end
                        
                        if (has_sharers) begin
                            coherence_states[node] <= SHARED;
                            coherence_dir[node].state <= SHARED;
                            coherence_dir[node].valid <= 1'b1;
                            coherence_dir[node].tag <= addr[31:6];
                        end else begin
                            coherence_states[node] <= EXCLUSIVE;
                            coherence_dir[node].state <= EXCLUSIVE;
                            coherence_dir[node].valid <= 1'b1;
                            coherence_dir[node].tag <= addr[31:6];
                        end
                    end
                end
            end
        end
    end
    
    // Output coherence states
    always_comb begin
        for (int node = 0; node < NUM_NODES; node++) begin
            coherence_state_o[node] = coherence_states[node];
        end
    end

endmodule

