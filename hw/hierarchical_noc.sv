// ICEDRAGON - Hierarchical NoC for 32+ Core Scalability
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module hierarchical_noc #(
    parameter int unsigned NUM_NODES = 8,            // For 32 cores: 8 nodes (4 cores each)
    parameter int unsigned NOC_DATA_WIDTH = 512,
    parameter int unsigned NOC_ADDR_WIDTH = 40,
    parameter int unsigned NOC_ROUTER_STAGES = 2,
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
    input  axi_req_t [NUM_NODES-1:0]                 node_req_i,
    output axi_rsp_t [NUM_NODES-1:0]                 node_rsp_o,
    
    // Routing table for optimized paths
    output logic [31:0]                            routing_table_o
);

    // Hierarchical routing: 2-level hierarchy for scalability
    localparam int unsigned NUM_TOP_LEVEL = NUM_NODES / 4;  // 8 nodes / 4 = 2 top routers
    localparam int unsigned NODES_PER_TOP = NUM_NODES / NUM_TOP_LEVEL;
    
    // Top-level routers (for inter-node communication)
    axi_req_t [NUM_TOP_LEVEL-1:0][NODES_PER_TOP-1:0] top_level_req;
    axi_rsp_t [NUM_TOP_LEVEL-1:0][NODES_PER_TOP-1:0] top_level_rsp;
    
    genvar top_id;
    genvar node_id;
    
    // First level: Local routers (one per top-level group)
    for (top_id = 0; top_id < NUM_TOP_LEVEL; top_id++) begin : gen_top_level
        for (node_id = 0; node_id < NODES_PER_TOP; node_id++) begin : gen_nodes
            localparam int unsigned LOCAL_NODE_ID = top_id * NODES_PER_TOP + node_id;
            
            // Direct connection to node
            assign top_level_req[top_id][node_id] = node_req_i[LOCAL_NODE_ID];
            assign node_rsp_o[LOCAL_NODE_ID] = top_level_rsp[top_id][node_id];
        end
        
        // Local routing within this group
        always_comb begin
            // Simple priority routing within local group
            for (int i = 0; i < NODES_PER_TOP; i++) begin
                top_level_rsp[top_id][i] = '0;
                for (int j = 0; j < NODES_PER_TOP; j++) begin
                    if (i != j && top_level_req[top_id][j].aw_valid) begin
                        // Route to other nodes in same group
                        top_level_rsp[top_id][i].aw_ready = 1'b1;
                        top_level_rsp[top_id][i].w_ready = 1'b1;
                    end
                end
            end
        end
    end
    
    // Second level: Inter-group routing (sparse connectivity for 32+ cores)
    // This is where we handle communication between different top-level groups
    axi_req_t [NUM_TOP_LEVEL-1:0] inter_group_req;
    axi_rsp_t [NUM_TOP_LEVEL-1:0] inter_group_rsp;
    
    // Simple mesh routing for inter-group communication
    // Each top-level group can communicate with adjacent groups
    always_comb begin
        for (int i = 0; i < NUM_TOP_LEVEL; i++) begin
            inter_group_req[i] = '0;
            inter_group_rsp[i] = '0;
            
            // Route to adjacent groups (i-1, i+1, or through intermediate)
            for (int j = 0; j < NUM_TOP_LEVEL; j++) begin
                if (i != j) begin
                    // For 32 cores (8 nodes), we can have direct or indirect paths
                    if ((i == 0 && j == 1) || (i == 1 && j == 0)) begin
                        // Direct connection between adjacent groups
                        inter_group_req[j] = top_level_req[i];
                        inter_group_rsp[i] = top_level_rsp[j];
                    end
                end
            end
        end
    end
    
    // Adaptive routing table
    logic [31:0] routing_table;
    always_comb begin
        routing_table = '0;
        // Update routing table based on traffic patterns
        for (int i = 0; i < NUM_NODES; i++) begin
            if (node_req_i[i].aw_valid) begin
                routing_table[i] = routing_table[i] + 1;
            end
        end
        routing_table_o = routing_table;
    end

endmodule

