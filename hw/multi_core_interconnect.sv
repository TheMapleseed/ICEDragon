// Copyright 2024 High-Performance Basilisk SoC
// Multi-Core Interconnect for Quad-Core System
// SPDX-License-Identifier: Apache-2.0

module multi_core_interconnect #(
    parameter int unsigned NUM_CORES = 4,
    parameter int unsigned CORE_ID_WIDTH = 2,
    
    // Interconnect Configuration
    parameter int unsigned NUM_MASTERS = 8,               // 4 cores + 4 DMA engines
    parameter int unsigned NUM_SLAVES = 16,               // Memory + peripherals
    parameter int unsigned MAX_TRANSACTIONS = 128,        // Increased for multi-core
    parameter int unsigned ARBITER_TYPE = 1,              // Priority-based arbitration
    parameter int unsigned PIPELINE_STAGES = 6,          // 6-stage pipeline
    parameter int unsigned QOS_ENABLE = 1,                // Quality of Service
    
    // Performance Parameters
    parameter int unsigned CORE_PRIORITY [NUM_CORES-1:0] = {2'b11, 2'b10, 2'b01, 2'b00}, // Core priorities
    parameter int unsigned DMA_PRIORITY = 2'b00,          // DMA priority
    parameter int unsigned MEMORY_PRIORITY = 2'b11,       // Memory priority
    
    // AXI Configuration
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    
    // Memory Map
    parameter int unsigned NUM_ADDR_RULES = 16,
    
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic,
    parameter type axi_rule_t = logic
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Core interfaces
    input  axi_req_t                 core_req_i [NUM_CORES-1:0],
    output axi_rsp_t                 core_rsp_o [NUM_CORES-1:0],
    
    // DMA interfaces
    input  axi_req_t                 dma_req_i [NUM_CORES-1:0],
    output axi_rsp_t                 dma_rsp_o [NUM_CORES-1:0],
    
    // Memory interfaces
    output axi_req_t                 mem_req_o [NUM_SLAVES-1:0],
    input  axi_rsp_t                 mem_rsp_i [NUM_SLAVES-1:0],
    
    // Performance monitoring
    output logic [31:0]             interconnect_stats_o
);

    // Master interfaces (cores + DMA)
    axi_req_t mst_req_i [NUM_MASTERS-1:0];
    axi_rsp_t mst_rsp_o [NUM_MASTERS-1:0];
    
    // Slave interfaces
    axi_req_t slv_req_o [NUM_SLAVES-1:0];
    axi_rsp_t slv_rsp_i [NUM_SLAVES-1:0];
    
    // Address rules
    axi_rule_t addr_rules [NUM_ADDR_RULES-1:0];
    
    // Request Queue Entry
    typedef struct packed {
        logic [CORE_ID_WIDTH-1:0] master_id;
        logic [AXI_ADDR_WIDTH-1:0] addr;
        logic [AXI_DATA_WIDTH-1:0] data;
        logic [AXI_ID_WIDTH-1:0] id;
        logic [AXI_USER_WIDTH-1:0] user;
        logic we;
        logic [7:0] be;
        logic valid;
        logic [2:0] priority;
        logic [7:0] qos;
    } req_entry_t;
    
    // Request Queue
    req_entry_t req_queue [MAX_TRANSACTIONS-1:0];
    logic [$clog2(MAX_TRANSACTIONS)-1:0] req_queue_head;
    logic [$clog2(MAX_TRANSACTIONS)-1:0] req_queue_tail;
    logic req_queue_full;
    logic req_queue_empty;
    
    // Pipeline Registers
    req_entry_t pipeline [PIPELINE_STAGES-1:0];
    logic [PIPELINE_STAGES-1:0] pipeline_valid;
    
    // Arbitration
    logic [NUM_MASTERS-1:0] master_grant;
    logic [NUM_SLAVES-1:0] slave_grant;
    logic [2:0] current_priority;
    
    // Performance Counters
    logic [31:0] total_transactions;
    logic [31:0] core_transactions [NUM_CORES-1:0];
    logic [31:0] dma_transactions [NUM_CORES-1:0];
    logic [31:0] memory_transactions [NUM_SLAVES-1:0];
    logic [31:0] arbitration_cycles;
    logic [31:0] pipeline_stalls;
    
    // Address decoding
    function automatic logic [NUM_SLAVES-1:0] addr_decode(
        input logic [AXI_ADDR_WIDTH-1:0] addr
    );
        logic [NUM_SLAVES-1:0] decode_result;
        decode_result = '0;
        
        // Memory map decoding
        case (addr[39:36])
            4'h8: decode_result[0] = 1'b1;  // DDR5 Memory
            4'h9: decode_result[1] = 1'b1;  // CXL Memory
            4'hA: decode_result[2] = 1'b1;  // PCIe Memory
            4'hB: decode_result[3] = 1'b1;  // Reserved
            4'hC: decode_result[4] = 1'b1;  // Reserved
            4'hD: decode_result[5] = 1'b1;  // Reserved
            4'hE: decode_result[6] = 1'b1;  // Reserved
            4'hF: decode_result[7] = 1'b1;  // Reserved
            default: decode_result = '0;
        endcase
        
        return decode_result;
    endfunction
    
    // Priority-based arbitration
    function automatic logic [NUM_MASTERS-1:0] priority_arbitration(
        input logic [NUM_MASTERS-1:0] requests,
        input logic [2:0] priority_level
    );
        logic [NUM_MASTERS-1:0] grant;
        grant = '0;
        
        // Grant highest priority requests first
        for (int i = 0; i < NUM_MASTERS; i++) begin
            if (requests[i] && (i < NUM_CORES ? CORE_PRIORITY[i] == priority_level : DMA_PRIORITY == priority_level)) begin
                grant[i] = 1'b1;
                break;
            end
        end
        
        return grant;
    endfunction
    
    // Request Processing
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            req_queue_head <= '0;
            req_queue_tail <= '0;
            req_queue_full <= 1'b0;
            req_queue_empty <= 1'b1;
            
            for (int i = 0; i < MAX_TRANSACTIONS; i++) begin
                req_queue[i].valid <= 1'b0;
            end
            
            for (int i = 0; i < PIPELINE_STAGES; i++) begin
                pipeline_valid[i] <= 1'b0;
            end
            
            master_grant <= '0;
            slave_grant <= '0;
            current_priority <= 3'b111; // Start with highest priority
            
            total_transactions <= '0;
            for (int i = 0; i < NUM_CORES; i++) begin
                core_transactions[i] <= '0;
                dma_transactions[i] <= '0;
            end
            for (int i = 0; i < NUM_SLAVES; i++) begin
                memory_transactions[i] <= '0;
            end
            arbitration_cycles <= '0;
            pipeline_stalls <= '0;
            
        end else begin
            // Collect requests from masters
            for (int i = 0; i < NUM_MASTERS; i++) begin
                if (mst_req_i[i].req && !req_queue_full) begin
                    // Add request to queue
                    req_queue[req_queue_tail].master_id <= i[CORE_ID_WIDTH-1:0];
                    req_queue[req_queue_tail].addr <= mst_req_i[i].addr;
                    req_queue[req_queue_tail].data <= mst_req_i[i].data;
                    req_queue[req_queue_tail].id <= mst_req_i[i].id;
                    req_queue[req_queue_tail].user <= mst_req_i[i].user;
                    req_queue[req_queue_tail].we <= mst_req_i[i].we;
                    req_queue[req_queue_tail].be <= mst_req_i[i].be;
                    req_queue[req_queue_tail].valid <= 1'b1;
                    req_queue[req_queue_tail].priority <= (i < NUM_CORES) ? CORE_PRIORITY[i] : DMA_PRIORITY;
                    req_queue[req_queue_tail].qos <= mst_req_i[i].user[7:0]; // Extract QoS from user field
                    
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
            
            // Pipeline Stage 1: Address Decoding
            if (pipeline_valid[0]) begin
                pipeline[1] <= pipeline[0];
                pipeline_valid[1] <= 1'b1;
                
                // Decode address to determine target slave
                slave_grant <= addr_decode(pipeline[0].addr);
            end
            
            // Pipeline Stage 2: Arbitration
            if (pipeline_valid[1]) begin
                pipeline[2] <= pipeline[1];
                pipeline_valid[2] <= 1'b1;
                
                // Priority-based arbitration
                master_grant <= priority_arbitration({NUM_MASTERS{1'b1}}, pipeline[1].priority);
                arbitration_cycles <= arbitration_cycles + 1;
            end
            
            // Pipeline Stage 3: Request Forwarding
            if (pipeline_valid[2]) begin
                pipeline[3] <= pipeline[2];
                pipeline_valid[3] <= 1'b1;
                
                // Forward request to target slave
                for (int i = 0; i < NUM_SLAVES; i++) begin
                    if (slave_grant[i]) begin
                        slv_req_o[i].addr <= pipeline[2].addr;
                        slv_req_o[i].data <= pipeline[2].data;
                        slv_req_o[i].we <= pipeline[2].we;
                        slv_req_o[i].be <= pipeline[2].be;
                        slv_req_o[i].req <= 1'b1;
                        slv_req_o[i].id <= pipeline[2].id;
                        slv_req_o[i].user <= pipeline[2].user;
                    end
                end
            end
            
            // Pipeline Stage 4: Response Collection
            if (pipeline_valid[3]) begin
                pipeline[4] <= pipeline[3];
                pipeline_valid[4] <= 1'b1;
                
                // Collect response from target slave
                for (int i = 0; i < NUM_SLAVES; i++) begin
                    if (slave_grant[i] && slv_rsp_i[i].rsp) begin
                        pipeline[4].data <= slv_rsp_i[i].data;
                    end
                end
            end
            
            // Pipeline Stage 5: Response Forwarding
            if (pipeline_valid[4]) begin
                pipeline[5] <= pipeline[4];
                pipeline_valid[5] <= 1'b1;
                
                // Forward response to requesting master
                for (int i = 0; i < NUM_MASTERS; i++) begin
                    if (master_grant[i]) begin
                        mst_rsp_o[i].rsp <= 1'b1;
                        mst_rsp_o[i].data <= pipeline[4].data;
                        mst_rsp_o[i].id <= pipeline[4].id;
                        mst_rsp_o[i].user <= pipeline[4].user;
                    end
                end
            end
            
            // Pipeline Stage 6: Completion
            if (pipeline_valid[5]) begin
                pipeline_valid[5] <= 1'b0;
                
                // Update performance counters
                total_transactions <= total_transactions + 1;
                
                if (pipeline[5].master_id < NUM_CORES) begin
                    core_transactions[pipeline[5].master_id] <= core_transactions[pipeline[5].master_id] + 1;
                end else begin
                    dma_transactions[pipeline[5].master_id - NUM_CORES] <= dma_transactions[pipeline[5].master_id - NUM_CORES] + 1;
                end
                
                for (int i = 0; i < NUM_SLAVES; i++) begin
                    if (slave_grant[i]) begin
                        memory_transactions[i] <= memory_transactions[i] + 1;
                    end
                end
            end
            
            // Shift pipeline
            for (int i = 0; i < PIPELINE_STAGES-1; i++) begin
                if (!pipeline_valid[i+1] && pipeline_valid[i]) begin
                    pipeline[i+1] <= pipeline[i];
                    pipeline_valid[i+1] <= pipeline_valid[i];
                    pipeline_valid[i] <= 1'b0;
                end
            end
            
            // Handle pipeline stalls
            if (pipeline_valid[0] && !pipeline_valid[1]) begin
                pipeline_stalls <= pipeline_stalls + 1;
            end
        end
    end
    
    // Master interface connections
    genvar i;
    for (i = 0; i < NUM_CORES; i++) begin : gen_core_connections
        assign mst_req_i[i] = core_req_i[i];
        assign core_rsp_o[i] = mst_rsp_o[i];
    end
    
    for (i = 0; i < NUM_CORES; i++) begin : gen_dma_connections
        assign mst_req_i[i + NUM_CORES] = dma_req_i[i];
        assign dma_rsp_o[i] = mst_rsp_o[i + NUM_CORES];
    end
    
    // Slave interface connections
    for (i = 0; i < NUM_SLAVES; i++) begin : gen_slave_connections
        assign mem_req_o[i] = slv_req_o[i];
        assign slv_rsp_i[i] = mem_rsp_i[i];
    end
    
    // Response generation
    always_comb begin
        // Grant requests when queue has space
        for (int i = 0; i < NUM_MASTERS; i++) begin
            mst_rsp_o[i].gnt = !req_queue_full;
        end
        
        // Grant slaves when they can accept requests
        for (int i = 0; i < NUM_SLAVES; i++) begin
            slv_req_o[i].gnt = 1'b1; // Assume slaves can always accept
        end
    end
    
    // Performance monitoring
    assign interconnect_stats_o = {total_transactions[15:0], arbitration_cycles[15:0]};

endmodule
