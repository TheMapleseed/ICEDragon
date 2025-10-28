// ICEDRAGON - Scalable Network-on-Chip (NoC) Mesh Interconnect
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module noc_mesh #(
    parameter int unsigned NUM_CORES = 4,              // Scalable: 4, 8, 16, 32
    parameter int unsigned DATA_WIDTH = 512,
    parameter int unsigned ADDR_WIDTH = 40,
    parameter int unsigned ROUTER_PIPELINE = 2,        // Pipeline stages per router
    
    // AXI Configuration
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic
) (
    input  logic                                    clk_i,
    input  logic                                    rst_ni,
    
    // Core interfaces (one per core)
    input  axi_req_t [NUM_CORES-1:0]                core_req_i,
    output axi_rsp_t [NUM_CORES-1:0]                core_rsp_o,
    
    // Memory interface
    output axi_req_t                               mem_req_o,
    input  axi_rsp_t                               mem_rsp_i,
    
    // Load balancing signals
    input  logic [NUM_CORES-1:0]                   load_balance_i,
    output logic [31:0]                            routing_table_o
);

    // NoC internal signals
    typedef struct packed {
        logic [ADDR_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] data;
        logic [7:0] id;
        logic valid;
        logic [3:0] src_core;
        logic [3:0] dest_core;
    } noc_packet_t;
    
    noc_packet_t [NUM_CORES-1:0] core_req_packet;
    noc_packet_t [NUM_CORES-1:0] core_rsp_packet;
    
    // Packetize core requests
    for (genvar i = 0; i < NUM_CORES; i++) begin : gen_packetize
        always_comb begin
            core_req_packet[i].addr = core_req_i[i].aw_addr;
            core_req_packet[i].data = core_req_i[i].w_data;
            core_req_packet[i].id = core_req_i[i].aw_id;
            core_req_packet[i].valid = core_req_i[i].aw_valid;
            core_req_packet[i].src_core = i;
            // Simple destination routing: memory = NUM_CORES
            core_req_packet[i].dest_core = NUM_CORES;
        end
    end
    
    // Simple load balancing logic
    logic [NUM_CORES-1:0][31:0] core_load;
    logic [31:0] total_load;
    
    always_comb begin
        total_load = 0;
        for (int i = 0; i < NUM_CORES; i++) begin
            core_load[i] = load_balance_i[i] ? 32'h1 : 32'h0;
            total_load += core_load[i];
        end
        
        // Simple round-robin routing when cores are active
        if (total_load > 0) begin
            routing_table_o = total_load;
        end else begin
            routing_table_o = 32'h0;
        end
    end
    
    // Simple arbitration for memory access
    logic [NUM_CORES-1:0] arbiter_grant;
    logic [NUM_CORES-1:0] arbiter_request;
    
    always_comb begin
        arbiter_request = '0;
        for (int i = 0; i < NUM_CORES; i++) begin
            arbiter_request[i] = core_req_packet[i].valid && load_balance_i[i];
        end
        
        // Simple priority arbitration
        arbiter_grant = '0;
        for (int i = 0; i < NUM_CORES; i++) begin
            if (arbiter_request[i]) begin
                arbiter_grant[i] = 1'b1;
                break;
            end
        end
    end
    
    // Forward winning request to memory
    always_comb begin
        mem_req_o = '0;
        for (int i = 0; i < NUM_CORES; i++) begin
            if (arbiter_grant[i]) begin
                mem_req_o.aw_addr = core_req_i[i].aw_addr;
                mem_req_o.aw_valid = core_req_i[i].aw_valid;
                mem_req_o.aw_id = core_req_i[i].aw_id;
                mem_req_o.w_data = core_req_i[i].w_data;
                mem_req_o.w_valid = core_req_i[i].w_valid;
                mem_req_o.w_last = core_req_i[i].w_last;
                mem_req_o.aw_len = core_req_i[i].aw_len;
                mem_req_o.aw_burst = core_req_i[i].aw_burst;
                mem_req_o.aw_size = core_req_i[i].aw_size;
            end
        end
    end
    
    // Forward response back to requesting core
    always_comb begin
        for (int i = 0; i < NUM_CORES; i++) begin
            if (arbiter_grant[i]) begin
                core_rsp_o[i] = mem_rsp_i;
            end else begin
                core_rsp_o[i] = '0;
            end
        end
    end

endmodule

