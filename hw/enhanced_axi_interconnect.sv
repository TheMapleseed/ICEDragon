// Copyright 2024 High-Performance Basilisk SoC
// Enhanced AXI4 Interconnect for High-Performance Computing
// SPDX-License-Identifier: Apache-2.0

module enhanced_axi_interconnect #(
    parameter int unsigned NUM_MASTERS = 8,
    parameter int unsigned NUM_SLAVES = 16,
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,  // 64-byte cache lines
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    
    // Performance Parameters
    parameter int unsigned MAX_TRANSACTIONS = 64,  // Increased from 16
    parameter int unsigned ARBITER_TYPE = 1,      // 0: Round-robin, 1: Priority-based
    parameter int unsigned PIPELINE_STAGES = 4,   // Pipeline depth
    parameter int unsigned QOS_ENABLE = 1,         // Quality of Service
    
    // Memory Map
    parameter int unsigned NUM_ADDR_RULES = 16,
    
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic,
    parameter type axi_rule_t = logic
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Master Interfaces
    input  axi_req_t                 mst_req_i [NUM_MASTERS-1:0],
    output axi_rsp_t                 mst_rsp_o [NUM_MASTERS-1:0],
    
    // Slave Interfaces
    output axi_req_t                 slv_req_o [NUM_SLAVES-1:0],
    input  axi_rsp_t                 slv_rsp_i [NUM_SLAVES-1:0],
    
    // Address Rules
    input  axi_rule_t                addr_rules_i [NUM_ADDR_RULES-1:0],
    
    // Performance Monitoring
    output logic [31:0]              perf_master_requests [NUM_MASTERS-1:0],
    output logic [31:0]              perf_slave_requests [NUM_SLAVES-1:0],
    output logic [31:0]              perf_arbitration_cycles,
    output logic [31:0]              perf_contention_cycles,
    output logic [31:0]              perf_total_bandwidth,
    
    // Configuration
    input  logic [NUM_MASTERS-1:0]  master_enable_i,
    input  logic [NUM_SLAVES-1:0]   slave_enable_i,
    input  logic [2:0]               qos_level_i [NUM_MASTERS-1:0]
);

    // Internal signals
    logic [NUM_MASTERS-1:0]          master_grant;
    logic [NUM_SLAVES-1:0]           slave_grant;
    logic [NUM_MASTERS-1:0]          master_valid;
    logic [NUM_SLAVES-1:0]           slave_valid;
    
    // Transaction tracking
    typedef struct packed {
        logic [AXI_ID_WIDTH-1:0]     id;
        logic [2:0]                  master_id;
        logic [3:0]                  slave_id;
        logic [AXI_ADDR_WIDTH-1:0]   addr;
        logic [7:0]                  len;
        logic [2:0]                  size;
        logic [1:0]                  burst;
        logic                        write;
        logic                        valid;
        logic [7:0]                  timeout;
        logic [2:0]                  qos_level;
    } transaction_t;
    
    transaction_t active_transactions [MAX_TRANSACTIONS-1:0];
    logic [5:0]                      transaction_head;
    logic [5:0]                      transaction_tail;
    logic                             transaction_full;
    logic                             transaction_empty;
    
    // Arbitration logic
    logic [2:0]                      current_master;
    logic [3:0]                      current_slave;
    logic [2:0]                      arbitration_state;
    logic [7:0]                      arbitration_timer;
    
    // Performance counters
    logic [31:0]                     master_request_count [NUM_MASTERS-1:0];
    logic [31:0]                     slave_request_count [NUM_SLAVES-1:0];
    logic [31:0]                     arbitration_cycle_count;
    logic [31:0]                     contention_cycle_count;
    logic [31:0]                     total_bandwidth_counter;
    
    // Address decoding
    logic [NUM_SLAVES-1:0]           addr_decode [NUM_MASTERS-1:0];
    logic [NUM_SLAVES-1:0]           addr_hit [NUM_MASTERS-1:0];
    
    // Generate address decoders for each master
    for (genvar m = 0; m < NUM_MASTERS; m++) begin : gen_addr_decoders
        always_comb begin
            addr_hit[m] = '0;
            for (int r = 0; r < NUM_ADDR_RULES; r++) begin
                if (addr_rules_i[r].idx < NUM_SLAVES) begin
                    if ((mst_req_i[m].ar.addr >= addr_rules_i[r].start_addr) &&
                        (mst_req_i[m].ar.addr < addr_rules_i[r].end_addr)) begin
                        addr_hit[m][addr_rules_i[r].idx] = 1'b1;
                    end
                end
            end
        end
    end
    
    // Master arbitration
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            current_master <= '0;
            arbitration_state <= '0;
            arbitration_timer <= '0;
        end else begin
            case (arbitration_state)
                3'b000: begin // Idle
                    if (|master_valid) begin
                        arbitration_state <= 3'b001;
                        arbitration_timer <= '0;
                    end
                end
                3'b001: begin // Arbitration
                    if (arbitration_timer < 8'd7) begin
                        arbitration_timer <= arbitration_timer + 1;
                    end else begin
                        // Priority-based arbitration
                        if (ARBITER_TYPE == 1) begin
                            // Find highest priority master
                            for (int m = NUM_MASTERS-1; m >= 0; m--) begin
                                if (master_valid[m] && master_enable_i[m]) begin
                                    current_master <= m[2:0];
                                    break;
                                end
                            end
                        end else begin
                            // Round-robin arbitration
                            for (int m = 0; m < NUM_MASTERS; m++) begin
                                int idx = (current_master + m + 1) % NUM_MASTERS;
                                if (master_valid[idx] && master_enable_i[idx]) begin
                                    current_master <= idx[2:0];
                                    break;
                                end
                            end
                        end
                        arbitration_state <= 3'b010;
                    end
                end
                3'b010: begin // Grant
                    if (master_grant[current_master]) begin
                        arbitration_state <= 3'b011;
                    end
                end
                3'b011: begin // Active
                    if (!master_valid[current_master]) begin
                        arbitration_state <= 3'b000;
                    end
                end
                default: begin
                    arbitration_state <= 3'b000;
                end
            endcase
        end
    end
    
    // Slave arbitration
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            current_slave <= '0;
        end else begin
            // Find target slave for current master
            for (int s = 0; s < NUM_SLAVES; s++) begin
                if (addr_hit[current_master][s] && slave_enable_i[s]) begin
                    current_slave <= s[3:0];
                    break;
                end
            end
        end
    end
    
    // Transaction management
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            transaction_head <= '0;
            transaction_tail <= '0;
            transaction_full <= 1'b0;
            transaction_empty <= 1'b1;
            for (int i = 0; i < MAX_TRANSACTIONS; i++) begin
                active_transactions[i].valid <= 1'b0;
            end
        end else begin
            // Add new transactions
            if (mst_req_i[current_master].ar_valid && !transaction_full) begin
                active_transactions[transaction_tail].id <= mst_req_i[current_master].ar.id;
                active_transactions[transaction_tail].master_id <= current_master;
                active_transactions[transaction_tail].slave_id <= current_slave;
                active_transactions[transaction_tail].addr <= mst_req_i[current_master].ar.addr;
                active_transactions[transaction_tail].len <= mst_req_i[current_master].ar.len;
                active_transactions[transaction_tail].size <= mst_req_i[current_master].ar.size;
                active_transactions[transaction_tail].burst <= mst_req_i[current_master].ar.burst;
                active_transactions[transaction_tail].write <= 1'b0;
                active_transactions[transaction_tail].valid <= 1'b1;
                active_transactions[transaction_tail].timeout <= '0;
                active_transactions[transaction_tail].qos_level <= qos_level_i[current_master];
                transaction_tail <= transaction_tail + 1;
            end
            
            if (mst_req_i[current_master].aw_valid && !transaction_full) begin
                active_transactions[transaction_tail].id <= mst_req_i[current_master].aw.id;
                active_transactions[transaction_tail].master_id <= current_master;
                active_transactions[transaction_tail].slave_id <= current_slave;
                active_transactions[transaction_tail].addr <= mst_req_i[current_master].aw.addr;
                active_transactions[transaction_tail].len <= mst_req_i[current_master].aw.len;
                active_transactions[transaction_tail].size <= mst_req_i[current_master].aw.size;
                active_transactions[transaction_tail].burst <= mst_req_i[current_master].aw.burst;
                active_transactions[transaction_tail].write <= 1'b1;
                active_transactions[transaction_tail].valid <= 1'b1;
                active_transactions[transaction_tail].timeout <= '0;
                active_transactions[transaction_tail].qos_level <= qos_level_i[current_master];
                transaction_tail <= transaction_tail + 1;
            end
            
            // Complete transactions
            if (slv_rsp_i[current_slave].r_valid && slv_rsp_i[current_slave].r.last) begin
                active_transactions[transaction_head].valid <= 1'b0;
                transaction_head <= transaction_head + 1;
            end
            
            if (slv_rsp_i[current_slave].b_valid) begin
                active_transactions[transaction_head].valid <= 1'b0;
                transaction_head <= transaction_head + 1;
            end
            
            // Update transaction timeouts
            for (int i = 0; i < MAX_TRANSACTIONS; i++) begin
                if (active_transactions[i].valid) begin
                    if (active_transactions[i].timeout < 8'd255) begin
                        active_transactions[i].timeout <= active_transactions[i].timeout + 1;
                    end else begin
                        // Transaction timeout
                        active_transactions[i].valid <= 1'b0;
                    end
                end
            end
            
            // Update queue status
            transaction_full <= (transaction_tail + 1 == transaction_head);
            transaction_empty <= (transaction_head == transaction_tail);
        end
    end
    
    // Performance monitoring
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int m = 0; m < NUM_MASTERS; m++) begin
                master_request_count[m] <= '0;
            end
            for (int s = 0; s < NUM_SLAVES; s++) begin
                slave_request_count[s] <= '0;
            end
            arbitration_cycle_count <= '0;
            contention_cycle_count <= '0;
            total_bandwidth_counter <= '0;
        end else begin
            // Count master requests
            for (int m = 0; m < NUM_MASTERS; m++) begin
                if (mst_req_i[m].ar_valid || mst_req_i[m].aw_valid) begin
                    master_request_count[m] <= master_request_count[m] + 1;
                end
            end
            
            // Count slave requests
            for (int s = 0; s < NUM_SLAVES; s++) begin
                if (slv_req_o[s].ar_valid || slv_req_o[s].aw_valid) begin
                    slave_request_count[s] <= slave_request_count[s] + 1;
                end
            end
            
            // Count arbitration cycles
            if (arbitration_state == 3'b001) begin
                arbitration_cycle_count <= arbitration_cycle_count + 1;
            end
            
            // Count contention cycles
            if (|master_valid && !master_grant[current_master]) begin
                contention_cycle_count <= contention_cycle_count + 1;
            end
            
            // Count total bandwidth
            if (|master_valid && master_grant[current_master]) begin
                total_bandwidth_counter <= total_bandwidth_counter + 1;
            end
        end
    end
    
    // Master grant logic
    always_comb begin
        master_grant = '0;
        if (arbitration_state == 3'b010 || arbitration_state == 3'b011) begin
            master_grant[current_master] = 1'b1;
        end
    end
    
    // Slave grant logic
    always_comb begin
        slave_grant = '0;
        if (arbitration_state == 3'b010 || arbitration_state == 3'b011) begin
            slave_grant[current_slave] = 1'b1;
        end
    end
    
    // Master valid logic
    always_comb begin
        for (int m = 0; m < NUM_MASTERS; m++) begin
            master_valid[m] = (mst_req_i[m].ar_valid || mst_req_i[m].aw_valid) && 
                             master_enable_i[m];
        end
    end
    
    // Slave valid logic
    always_comb begin
        for (int s = 0; s < NUM_SLAVES; s++) begin
            slave_valid[s] = slave_enable_i[s];
        end
    end
    
    // Master response assignments
    for (genvar m = 0; m < NUM_MASTERS; m++) begin : gen_master_responses
        assign mst_rsp_o[m].ar_ready = master_grant[m] && slave_grant[current_slave];
        assign mst_rsp_o[m].aw_ready = master_grant[m] && slave_grant[current_slave];
        assign mst_rsp_o[m].w_ready = master_grant[m] && slave_grant[current_slave];
        assign mst_rsp_o[m].r_valid = slave_rsp_i[current_slave].r_valid;
        assign mst_rsp_o[m].r_data = slave_rsp_i[current_slave].r_data;
        assign mst_rsp_o[m].r_resp = slave_rsp_i[current_slave].r_resp;
        assign mst_rsp_o[m].r_last = slave_rsp_i[current_slave].r_last;
        assign mst_rsp_o[m].r_id = slave_rsp_i[current_slave].r_id;
        assign mst_rsp_o[m].b_valid = slave_rsp_i[current_slave].b_valid;
        assign mst_rsp_o[m].b_resp = slave_rsp_i[current_slave].b_resp;
        assign mst_rsp_o[m].b_id = slave_rsp_i[current_slave].b_id;
    end
    
    // Slave request assignments
    for (genvar s = 0; s < NUM_SLAVES; s++) begin : gen_slave_requests
        assign slv_req_o[s].ar_valid = master_grant[current_master] && slave_grant[s] && 
                                      mst_req_i[current_master].ar_valid;
        assign slv_req_o[s].ar_addr = mst_req_i[current_master].ar.addr;
        assign slv_req_o[s].ar_prot = mst_req_i[current_master].ar.prot;
        assign slv_req_o[s].ar_id = mst_req_i[current_master].ar.id;
        assign slv_req_o[s].ar_user = mst_req_i[current_master].ar.user;
        assign slv_req_o[s].ar_len = mst_req_i[current_master].ar.len;
        assign slv_req_o[s].ar_size = mst_req_i[current_master].ar.size;
        assign slv_req_o[s].ar_burst = mst_req_i[current_master].ar.burst;
        assign slv_req_o[s].ar_lock = mst_req_i[current_master].ar.lock;
        assign slv_req_o[s].ar_cache = mst_req_i[current_master].ar.cache;
        assign slv_req_o[s].ar_qos = mst_req_i[current_master].ar.qos;
        assign slv_req_o[s].ar_region = mst_req_i[current_master].ar.region;
        
        assign slv_req_o[s].aw_valid = master_grant[current_master] && slave_grant[s] && 
                                      mst_req_i[current_master].aw_valid;
        assign slv_req_o[s].aw_addr = mst_req_i[current_master].aw.addr;
        assign slv_req_o[s].aw_prot = mst_req_i[current_master].aw.prot;
        assign slv_req_o[s].aw_id = mst_req_i[current_master].aw.id;
        assign slv_req_o[s].aw_user = mst_req_i[current_master].aw.user;
        assign slv_req_o[s].aw_len = mst_req_i[current_master].aw.len;
        assign slv_req_o[s].aw_size = mst_req_i[current_master].aw.size;
        assign slv_req_o[s].aw_burst = mst_req_i[current_master].aw.burst;
        assign slv_req_o[s].aw_lock = mst_req_i[current_master].aw.lock;
        assign slv_req_o[s].aw_cache = mst_req_i[current_master].aw.cache;
        assign slv_req_o[s].aw_qos = mst_req_i[current_master].aw.qos;
        assign slv_req_o[s].aw_region = mst_req_i[current_master].aw.region;
        
        assign slv_req_o[s].w_valid = master_grant[current_master] && slave_grant[s] && 
                                     mst_req_i[current_master].w_valid;
        assign slv_req_o[s].w_data = mst_req_i[current_master].w_data;
        assign slv_req_o[s].w_strb = mst_req_i[current_master].w_strb;
        assign slv_req_o[s].w_last = mst_req_i[current_master].w.last;
        assign slv_req_o[s].w_user = mst_req_i[current_master].w.user;
        
        assign slv_req_o[s].r_ready = master_grant[current_master] && slave_grant[s];
        assign slv_req_o[s].b_ready = master_grant[current_master] && slave_grant[s];
    end
    
    // Performance output assignments
    for (genvar m = 0; m < NUM_MASTERS; m++) begin : gen_perf_masters
        assign perf_master_requests[m] = master_request_count[m];
    end
    
    for (genvar s = 0; s < NUM_SLAVES; s++) begin : gen_perf_slaves
        assign perf_slave_requests[s] = slave_request_count[s];
    end
    
    assign perf_arbitration_cycles = arbitration_cycle_count;
    assign perf_contention_cycles = contention_cycle_count;
    assign perf_total_bandwidth = total_bandwidth_counter;

endmodule
