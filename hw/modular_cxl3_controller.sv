// ICEDRAGON - Modular CXL 3.0 Controller
// Compute Express Link 3.0 controller with standardized interface
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module modular_cxl3_controller #(
    parameter int unsigned NUM_LANES = 16,              // Number of CXL lanes
    parameter int unsigned LANE_WIDTH = 32,             // Data width per lane
    parameter int unsigned AXI_ADDR_WIDTH = 40,         // AXI address width
    parameter int unsigned AXI_DATA_WIDTH = 512,        // AXI data width
    parameter int unsigned AXI_ID_WIDTH = 8,            // AXI ID width
    parameter int unsigned AXI_USER_WIDTH = 8,           // AXI user width
    parameter int unsigned PIPELINE_STAGES = 8,         // Controller pipeline depth
    parameter int unsigned MAX_INFLIGHT_REQS = 32,      // Max concurrent requests
    parameter int unsigned MEMORY_EXPANSION_SIZE = 64*1024*1024*1024, // 64GB expansion
    parameter int unsigned COHERENCY_DOMAINS = 4,       // Number of coherency domains
    parameter module_config_t CTRL_CONFIG = '{module_id: 32'h2001, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd64, max_latency: 32'd12, power_consumption: 32'd400, area_estimate: 32'd1500}
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Standardized memory controller interface
    input  memory_controller_if_t    mem_req_i,
    output memory_controller_if_t    mem_rsp_o,
    
    // CXL 3.0 Physical Interface
    input  logic [NUM_LANES-1:0]    cxl_rx_clk,
    output logic [NUM_LANES-1:0]    cxl_tx_clk,
    input  logic [NUM_LANES-1:0][LANE_WIDTH-1:0] cxl_rx_data,
    output logic [NUM_LANES-1:0][LANE_WIDTH-1:0] cxl_tx_data,
    input  logic [NUM_LANES-1:0]    cxl_rx_valid,
    output logic [NUM_LANES-1:0]    cxl_tx_valid,
    input  logic [NUM_LANES-1:0]    cxl_rx_ready,
    output logic [NUM_LANES-1:0]    cxl_tx_ready,
    
    // Module control
    input  logic                    enable_i,
    input  logic                    reset_unit_i,
    output module_status_t         status_o,
    
    // Performance monitoring
    output performance_monitor_if_t perf_o
);

    // Internal controller using base class
    memory_controller_if_t base_req, base_rsp;
    
    controller_base #(
        .CONTROLLER_ID(CTRL_CONFIG.module_id),
        .MAX_INFLIGHT_REQS(MAX_INFLIGHT_REQS),
        .PIPELINE_STAGES(PIPELINE_STAGES),
        .CTRL_CONFIG(CTRL_CONFIG)
    ) i_base_controller (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .req_i(mem_req_i),
        .rsp_o(mem_rsp_o),
        .enable_i(enable_i),
        .reset_unit_i(reset_unit_i),
        .status_o(status_o),
        .perf_o(perf_o)
    );
    
    // CXL 3.0 Protocol State Machine
    typedef enum logic [3:0] {
        CXL_IDLE,
        CXL_LINK_TRAINING,
        CXL_ACTIVE,
        CXL_MEMORY_READ,
        CXL_MEMORY_WRITE,
        CXL_COHERENCY_REQUEST,
        CXL_COHERENCY_RESPONSE,
        CXL_ERROR
    } cxl_state_t;
    
    // CXL 3.0 Transaction Types
    typedef enum logic [7:0] {
        CXL_MEM_READ_REQ = 8'h00,
        CXL_MEM_WRITE_REQ = 8'h01,
        CXL_MEM_RD_RSP = 8'h02,
        CXL_MEM_WR_RSP = 8'h03,
        CXL_COHERENCY_REQ = 8'h10,
        CXL_COHERENCY_RSP = 8'h11,
        CXL_FLIT_HEADER = 8'h20,
        CXL_FLIT_DATA = 8'h21,
        CXL_FLIT_TAIL = 8'h22
    } cxl_transaction_type_t;
    
    // CXL 3.0 Transaction Structure
    typedef struct packed {
        cxl_transaction_type_t trans_type;
        logic [39:0]          addr;
        logic [511:0]         data;
        logic [7:0]           byte_enable;
        logic [2:0]           coherency_state;
        logic [7:0]           transaction_id;
        logic [3:0]           coherency_domain;
        logic                 valid;
        logic                 ready;
    } cxl_transaction_t;
    
    // Internal signals
    cxl_state_t [NUM_LANES-1:0] lane_state_q, lane_state_d;
    cxl_transaction_t [NUM_LANES-1:0][MAX_INFLIGHT_REQS-1:0] transaction_queue_q, transaction_queue_d;
    logic [NUM_LANES-1:0][$clog2(MAX_INFLIGHT_REQS)-1:0] queue_head_q, queue_head_d;
    logic [NUM_LANES-1:0][$clog2(MAX_INFLIGHT_REQS)-1:0] queue_tail_q, queue_tail_d;
    
    // Coherency tracking
    logic [COHERENCY_DOMAINS-1:0][2:0] coherency_state_q, coherency_state_d;
    logic [COHERENCY_DOMAINS-1:0][39:0] coherency_addr_q, coherency_addr_d;
    
    // Performance counters
    logic [31:0] memory_read_count_q, memory_read_count_d;
    logic [31:0] memory_write_count_q, memory_write_count_d;
    logic [31:0] coherency_request_count_q, coherency_request_count_d;
    logic [31:0] coherency_response_count_q, coherency_response_count_d;
    
    // CXL 3.0 Transaction Processing
    function automatic cxl_transaction_t process_cxl_transaction(
        input memory_controller_if_t mem_req,
        input logic [2:0] coherency_state,
        input logic [3:0] coherency_domain
    );
        cxl_transaction_t cxl_trans;
        
        cxl_trans.addr = mem_req.addr;
        cxl_trans.data = mem_req.data;
        cxl_trans.byte_enable = mem_req.byte_enable;
        cxl_trans.coherency_state = coherency_state;
        cxl_trans.coherency_domain = coherency_domain;
        cxl_trans.transaction_id = $random();
        cxl_trans.valid = mem_req.valid;
        cxl_trans.ready = 1'b1;
        
        if (mem_req.write_enable) begin
            cxl_trans.trans_type = CXL_MEM_WRITE_REQ;
        end else begin
            cxl_trans.trans_type = CXL_MEM_READ_REQ;
        end
        
        process_cxl_transaction = cxl_trans;
    endfunction
    
    // Lane state machine
    genvar lane;
    generate
        for (lane = 0; lane < NUM_LANES; lane++) begin : gen_lanes
            always_ff @(posedge clk_i or negedge rst_ni) begin
                if (!rst_ni) begin
                    lane_state_q[lane] <= CXL_IDLE;
                    transaction_queue_q[lane] <= '{default: '0};
                    queue_head_q[lane] <= 0;
                    queue_tail_q[lane] <= 0;
                end else begin
                    lane_state_q[lane] <= lane_state_d[lane];
                    transaction_queue_q[lane] <= transaction_queue_d[lane];
                    queue_head_q[lane] <= queue_head_d[lane];
                    queue_tail_q[lane] <= queue_tail_d[lane];
                end
            end
            
            // CXL data output
            assign cxl_tx_data[lane] = transaction_queue_q[lane][queue_head_q[lane]].data[LANE_WIDTH-1:0];
            assign cxl_tx_valid[lane] = transaction_queue_q[lane][queue_head_q[lane]].valid;
            assign cxl_tx_ready[lane] = cxl_rx_ready[lane];
        end
    endgenerate
    
    // Coherency state tracking
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            coherency_state_q <= '{default: 3'b000}; // Invalid state
            coherency_addr_q <= '{default: 40'h0};
        end else begin
            coherency_state_q <= coherency_state_d;
            coherency_addr_q <= coherency_addr_d;
        end
    end
    
    // Performance counter updates
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            memory_read_count_q <= 0;
            memory_write_count_q <= 0;
            coherency_request_count_q <= 0;
            coherency_response_count_q <= 0;
        end else begin
            memory_read_count_q <= memory_read_count_d;
            memory_write_count_q <= memory_write_count_d;
            coherency_request_count_q <= coherency_request_count_d;
            coherency_response_count_q <= coherency_response_count_d;
        end
    end
    
    // CXL 3.0 link training and initialization
    assign cxl_tx_clk = {NUM_LANES{clk_i}};

endmodule

