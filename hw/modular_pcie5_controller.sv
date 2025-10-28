// ICEDRAGON - Modular PCIe 5.0 Controller
// High-performance PCIe 5.0 controller with standardized interface
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module modular_pcie5_controller #(
    parameter int unsigned NUM_LANES = 128,             // Number of PCIe lanes
    parameter int unsigned NUM_SLOTS = 8,              // Number of PCIe slots (16 lanes each)
    parameter int unsigned LANE_WIDTH = 32,            // Data width per lane
    parameter int unsigned AXI_ADDR_WIDTH = 40,       // AXI address width
    parameter int unsigned AXI_DATA_WIDTH = 512,      // AXI data width
    parameter int unsigned AXI_ID_WIDTH = 8,          // AXI ID width
    parameter int unsigned AXI_USER_WIDTH = 8,        // AXI user width
    parameter int unsigned PIPELINE_STAGES = 6,       // Controller pipeline depth
    parameter int unsigned MAX_INFLIGHT_REQS = 128,   // Max concurrent requests
    parameter int unsigned NUM_FUNCTIONS = 64,        // Number of PCIe functions
    parameter int unsigned NUM_VFS = 2048,            // Number of virtual functions
    parameter int unsigned NUM_MSI_VECTORS = 256,    // Number of MSI vectors
    parameter int unsigned NUM_MSIX_VECTORS = 16384,  // Number of MSI-X vectors
    parameter int unsigned PCIE_SPEED = 32,           // PCIe speed in GT/s
    parameter module_config_t CTRL_CONFIG = '{module_id: 32'h2002, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd256, max_latency: 32'd8, power_consumption: 32'd600, area_estimate: 32'd3000}
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Standardized memory controller interface
    input  memory_controller_if_t    mem_req_i,
    output memory_controller_if_t    mem_rsp_o,
    
    // PCIe 5.0 Physical Interface
    input  logic [NUM_LANES-1:0]    pcie_rx_clk,
    output logic [NUM_LANES-1:0]    pcie_tx_clk,
    input  logic [NUM_LANES-1:0][LANE_WIDTH-1:0] pcie_rx_data,
    output logic [NUM_LANES-1:0][LANE_WIDTH-1:0] pcie_tx_data,
    input  logic [NUM_LANES-1:0]    pcie_rx_valid,
    output logic [NUM_LANES-1:0]    pcie_tx_valid,
    input  logic [NUM_LANES-1:0]    pcie_rx_ready,
    output logic [NUM_LANES-1:0]    pcie_tx_ready,
    
    // PCIe Configuration Interface
    input  logic [NUM_FUNCTIONS-1:0][31:0] pcie_config_req,
    output logic [NUM_FUNCTIONS-1:0][31:0] pcie_config_rsp,
    
    // Interrupt Interface
    input  logic [NUM_MSI_VECTORS-1:0] msi_req,
    output logic [NUM_MSI_VECTORS-1:0] msi_ack,
    input  logic [NUM_MSIX_VECTORS-1:0] msix_req,
    output logic [NUM_MSIX_VECTORS-1:0] msix_ack,
    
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
    
    // PCIe 5.0 Protocol State Machine
    typedef enum logic [3:0] {
        PCIE_IDLE,
        PCIE_LINK_TRAINING,
        PCIE_ACTIVE,
        PCIE_MEMORY_READ,
        PCIE_MEMORY_WRITE,
        PCIE_CONFIG_READ,
        PCIE_CONFIG_WRITE,
        PCIE_INTERRUPT,
        PCIE_ERROR
    } pcie_state_t;
    
    // PCIe 5.0 Transaction Types
    typedef enum logic [7:0] {
        PCIE_MEM_READ_REQ = 8'h00,
        PCIE_MEM_WRITE_REQ = 8'h01,
        PCIE_MEM_RD_RSP = 8'h02,
        PCIE_MEM_WR_RSP = 8'h03,
        PCIE_IO_READ_REQ = 8'h04,
        PCIE_IO_WRITE_REQ = 8'h05,
        PCIE_IO_RD_RSP = 8'h06,
        PCIE_IO_WR_RSP = 8'h07,
        PCIE_CFG_READ_REQ = 8'h08,
        PCIE_CFG_WRITE_REQ = 8'h09,
        PCIE_CFG_RD_RSP = 8'h0A,
        PCIE_CFG_WR_RSP = 8'h0B,
        PCIE_MSG_REQ = 8'h10,
        PCIE_MSG_RSP = 8'h11,
        PCIE_MSI_REQ = 8'h20,
        PCIE_MSIX_REQ = 8'h21
    } pcie_transaction_type_t;
    
    // PCIe 5.0 Transaction Structure
    typedef struct packed {
        pcie_transaction_type_t trans_type;
        logic [39:0]           addr;
        logic [511:0]          data;
        logic [7:0]            byte_enable;
        logic [7:0]            requester_id;
        logic [7:0]            completer_id;
        logic [7:0]            transaction_id;
        logic [2:0]            transaction_class;
        logic [1:0]            transaction_attr;
        logic                  valid;
        logic                  ready;
    } pcie_transaction_t;
    
    // Internal signals
    pcie_state_t [NUM_LANES-1:0] lane_state_q, lane_state_d;
    pcie_transaction_t [NUM_LANES-1:0][MAX_INFLIGHT_REQS-1:0] transaction_queue_q, transaction_queue_d;
    logic [NUM_LANES-1:0][$clog2(MAX_INFLIGHT_REQS)-1:0] queue_head_q, queue_head_d;
    logic [NUM_LANES-1:0][$clog2(MAX_INFLIGHT_REQS)-1:0] queue_tail_q, queue_tail_d;
    
    // PCIe Configuration Space
    logic [NUM_FUNCTIONS-1:0][31:0][31:0] config_space_q, config_space_d;
    
    // Performance counters
    logic [31:0] memory_read_count_q, memory_read_count_d;
    logic [31:0] memory_write_count_q, memory_write_count_d;
    logic [31:0] config_read_count_q, config_read_count_d;
    logic [31:0] config_write_count_q, config_write_count_d;
    logic [31:0] interrupt_count_q, interrupt_count_d;
    
    // PCIe 5.0 Transaction Processing
    function automatic pcie_transaction_t process_pcie_transaction(
        input memory_controller_if_t mem_req,
        input logic [7:0] requester_id,
        input logic [7:0] completer_id
    );
        pcie_transaction_t pcie_trans;
        
        pcie_trans.addr = mem_req.addr;
        pcie_trans.data = mem_req.data;
        pcie_trans.byte_enable = mem_req.byte_enable;
        pcie_trans.requester_id = requester_id;
        pcie_trans.completer_id = completer_id;
        pcie_trans.transaction_id = $random();
        pcie_trans.transaction_class = 3'b000; // Memory
        pcie_trans.transaction_attr = 2'b00;   // Normal
        pcie_trans.valid = mem_req.valid;
        pcie_trans.ready = 1'b1;
        
        if (mem_req.write_enable) begin
            pcie_trans.trans_type = PCIE_MEM_WRITE_REQ;
        end else begin
            pcie_trans.trans_type = PCIE_MEM_READ_REQ;
        end
        
        process_pcie_transaction = pcie_trans;
    endfunction
    
    // Lane state machine
    genvar lane;
    generate
        for (lane = 0; lane < NUM_LANES; lane++) begin : gen_lanes
            always_ff @(posedge clk_i or negedge rst_ni) begin
                if (!rst_ni) begin
                    lane_state_q[lane] <= PCIE_IDLE;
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
            
            // PCIe data output
            assign pcie_tx_data[lane] = transaction_queue_q[lane][queue_head_q[lane]].data[LANE_WIDTH-1:0];
            assign pcie_tx_valid[lane] = transaction_queue_q[lane][queue_head_q[lane]].valid;
            assign pcie_tx_ready[lane] = pcie_rx_ready[lane];
        end
    endgenerate
    
    // PCIe Configuration Space
    genvar func;
    generate
        for (func = 0; func < NUM_FUNCTIONS; func++) begin : gen_config_space
            always_ff @(posedge clk_i or negedge rst_ni) begin
                if (!rst_ni) begin
                    config_space_q[func] <= '{default: 32'h0};
                end else begin
                    config_space_q[func] <= config_space_d[func];
                end
            end
            
            // Configuration response
            assign pcie_config_rsp[func] = config_space_q[func][pcie_config_req[func][7:0]];
        end
    endgenerate
    
    // Performance counter updates
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            memory_read_count_q <= 0;
            memory_write_count_q <= 0;
            config_read_count_q <= 0;
            config_write_count_q <= 0;
            interrupt_count_q <= 0;
        end else begin
            memory_read_count_q <= memory_read_count_d;
            memory_write_count_q <= memory_write_count_d;
            config_read_count_q <= config_read_count_d;
            config_write_count_q <= config_write_count_d;
            interrupt_count_q <= interrupt_count_d;
        end
    end
    
    // PCIe 5.0 link training and initialization
    assign pcie_tx_clk = {NUM_LANES{clk_i}};
    
    // Interrupt handling
    assign msi_ack = msi_req;
    assign msix_ack = msix_req;

endmodule

