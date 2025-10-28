// ICEDRAGON - Modular DDR5 Memory Controller
// High-performance DDR5 controller with standardized interface
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module modular_ddr5_controller #(
    parameter int unsigned NUM_CHANNELS = 8,             // Number of DDR5 channels
    parameter int unsigned CHANNEL_WIDTH = 64,           // Data width per channel
    parameter int unsigned AXI_ADDR_WIDTH = 40,          // AXI address width
    parameter int unsigned AXI_DATA_WIDTH = 512,         // AXI data width
    parameter int unsigned AXI_ID_WIDTH = 8,             // AXI ID width
    parameter int unsigned AXI_USER_WIDTH = 8,           // AXI user width
    parameter int unsigned PIPELINE_STAGES = 12,         // Controller pipeline depth
    parameter int unsigned MAX_INFLIGHT_REQS = 64,       // Max concurrent requests
    parameter int unsigned BANK_GROUPS = 4,              // DDR5 bank groups
    parameter int unsigned BANKS_PER_GROUP = 4,          // Banks per group
    parameter int unsigned ROWS_PER_BANK = 32768,        // Rows per bank
    parameter int unsigned COLS_PER_ROW = 1024,          // Columns per row
    parameter module_config_t CTRL_CONFIG = '{module_id: 32'h2000, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd128, max_latency: 32'd16, power_consumption: 32'd500, area_estimate: 32'd2000}
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Standardized memory controller interface
    input  memory_controller_if_t    mem_req_i,
    output memory_controller_if_t    mem_rsp_o,
    
    // DDR5 Physical Interface
    output logic [NUM_CHANNELS-1:0] ddr5_ck_t,
    output logic [NUM_CHANNELS-1:0] ddr5_ck_c,
    output logic [NUM_CHANNELS-1:0] ddr5_cs_n,
    output logic [NUM_CHANNELS-1:0] ddr5_cke,
    output logic [NUM_CHANNELS-1:0] ddr5_odt,
    output logic [NUM_CHANNELS-1:0] ddr5_reset_n,
    output logic [NUM_CHANNELS-1:0][15:0] ddr5_addr,
    output logic [NUM_CHANNELS-1:0][2:0]  ddr5_ba,
    output logic [NUM_CHANNELS-1:0][1:0]  ddr5_bg,
    output logic [NUM_CHANNELS-1:0] ddr5_act_n,
    output logic [NUM_CHANNELS-1:0] ddr5_we_n,
    output logic [NUM_CHANNELS-1:0] ddr5_cas_n,
    output logic [NUM_CHANNELS-1:0] ddr5_ras_n,
    output logic [NUM_CHANNELS-1:0] ddr5_parity,
    output logic [NUM_CHANNELS-1:0] ddr5_alert_n,
    inout  logic [NUM_CHANNELS-1:0][CHANNEL_WIDTH-1:0] ddr5_dq,
    inout  logic [NUM_CHANNELS-1:0][CHANNEL_WIDTH/8-1:0] ddr5_dqs_t,
    inout  logic [NUM_CHANNELS-1:0][CHANNEL_WIDTH/8-1:0] ddr5_dqs_c,
    inout  logic [NUM_CHANNELS-1:0] ddr5_dm_dbi_n,
    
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
    
    // DDR5 Command State Machine
    typedef enum logic [3:0] {
        IDLE,
        ACTIVE,
        READ,
        WRITE,
        PRECHARGE,
        REFRESH,
        ZQ_CAL,
        ERROR
    } ddr5_cmd_state_t;
    
    // Bank state tracking
    typedef enum logic [2:0] {
        BANK_IDLE,
        BANK_ACTIVE,
        BANK_PRECHARGING,
        BANK_REFRESHING
    } bank_state_t;
    
    // DDR5 command structure
    typedef struct packed {
        logic [15:0] addr;
        logic [2:0]  ba;
        logic [1:0]  bg;
        logic        act_n;
        logic        we_n;
        logic        cas_n;
        logic        ras_n;
        logic        parity;
    } ddr5_cmd_t;
    
    // Internal signals
    ddr5_cmd_state_t [NUM_CHANNELS-1:0] channel_state_q, channel_state_d;
    bank_state_t [NUM_CHANNELS-1:0][BANK_GROUPS-1:0][BANKS_PER_GROUP-1:0] bank_states_q, bank_states_d;
    logic [NUM_CHANNELS-1:0][31:0] row_addr_q, row_addr_d;
    logic [NUM_CHANNELS-1:0][31:0] col_addr_q, col_addr_d;
    logic [NUM_CHANNELS-1:0][2:0]  active_ba_q, active_ba_d;
    logic [NUM_CHANNELS-1:0][1:0]  active_bg_q, active_bg_d;
    
    // Command queue
    ddr5_cmd_t [NUM_CHANNELS-1:0][MAX_INFLIGHT_REQS-1:0] cmd_queue_q, cmd_queue_d;
    logic [NUM_CHANNELS-1:0][$clog2(MAX_INFLIGHT_REQS)-1:0] cmd_queue_head_q, cmd_queue_head_d;
    logic [NUM_CHANNELS-1:0][$clog2(MAX_INFLIGHT_REQS)-1:0] cmd_queue_tail_q, cmd_queue_tail_d;
    
    // Performance counters
    logic [31:0] read_count_q, read_count_d;
    logic [31:0] write_count_q, write_count_d;
    logic [31:0] refresh_count_q, refresh_count_d;
    logic [31:0] error_count_q, error_count_d;
    
    // DDR5 Command Generation
    function automatic ddr5_cmd_t generate_ddr5_cmd(
        input logic [39:0] addr,
        input logic [2:0]  cmd_type,
        input logic [2:0]  ba,
        input logic [1:0]  bg
    );
        ddr5_cmd_t cmd;
        
        cmd.addr = addr[15:0];
        cmd.ba = ba;
        cmd.bg = bg;
        cmd.parity = ^{addr[15:0], ba, bg, cmd_type};
        
        case (cmd_type)
            3'b000: begin // ACT (Activate)
                cmd.act_n = 1'b0;
                cmd.we_n = 1'b1;
                cmd.cas_n = 1'b1;
                cmd.ras_n = 1'b0;
            end
            3'b001: begin // RD (Read)
                cmd.act_n = 1'b1;
                cmd.we_n = 1'b1;
                cmd.cas_n = 1'b0;
                cmd.ras_n = 1'b1;
            end
            3'b010: begin // WR (Write)
                cmd.act_n = 1'b1;
                cmd.we_n = 1'b0;
                cmd.cas_n = 1'b0;
                cmd.ras_n = 1'b1;
            end
            3'b011: begin // PRE (Precharge)
                cmd.act_n = 1'b1;
                cmd.we_n = 1'b0;
                cmd.cas_n = 1'b1;
                cmd.ras_n = 1'b0;
            end
            3'b100: begin // REF (Refresh)
                cmd.act_n = 1'b1;
                cmd.we_n = 1'b1;
                cmd.cas_n = 1'b0;
                cmd.ras_n = 1'b0;
            end
            default: begin // NOP
                cmd.act_n = 1'b1;
                cmd.we_n = 1'b1;
                cmd.cas_n = 1'b1;
                cmd.ras_n = 1'b1;
            end
        endcase
        
        generate_ddr5_cmd = cmd;
    endfunction
    
    // Channel state machine
    genvar ch;
    generate
        for (ch = 0; ch < NUM_CHANNELS; ch++) begin : gen_channels
            always_ff @(posedge clk_i or negedge rst_ni) begin
                if (!rst_ni) begin
                    channel_state_q[ch] <= IDLE;
                    bank_states_q[ch] <= '{default: BANK_IDLE};
                    row_addr_q[ch] <= 0;
                    col_addr_q[ch] <= 0;
                    active_ba_q[ch] <= 0;
                    active_bg_q[ch] <= 0;
                    cmd_queue_q[ch] <= '{default: '0};
                    cmd_queue_head_q[ch] <= 0;
                    cmd_queue_tail_q[ch] <= 0;
                end else begin
                    channel_state_q[ch] <= channel_state_d[ch];
                    bank_states_q[ch] <= bank_states_d[ch];
                    row_addr_q[ch] <= row_addr_d[ch];
                    col_addr_q[ch] <= col_addr_d[ch];
                    active_ba_q[ch] <= active_ba_d[ch];
                    active_bg_q[ch] <= active_bg_d[ch];
                    cmd_queue_q[ch] <= cmd_queue_d[ch];
                    cmd_queue_head_q[ch] <= cmd_queue_head_d[ch];
                    cmd_queue_tail_q[ch] <= cmd_queue_tail_d[ch];
                end
            end
            
            // DDR5 command output
            assign ddr5_addr[ch] = cmd_queue_q[ch][cmd_queue_head_q[ch]].addr;
            assign ddr5_ba[ch] = cmd_queue_q[ch][cmd_queue_head_q[ch]].ba;
            assign ddr5_bg[ch] = cmd_queue_q[ch][cmd_queue_head_q[ch]].bg;
            assign ddr5_act_n[ch] = cmd_queue_q[ch][cmd_queue_head_q[ch]].act_n;
            assign ddr5_we_n[ch] = cmd_queue_q[ch][cmd_queue_head_q[ch]].we_n;
            assign ddr5_cas_n[ch] = cmd_queue_q[ch][cmd_queue_head_q[ch]].cas_n;
            assign ddr5_ras_n[ch] = cmd_queue_q[ch][cmd_queue_head_q[ch]].ras_n;
            assign ddr5_parity[ch] = cmd_queue_q[ch][cmd_queue_head_q[ch]].parity;
        end
    endgenerate
    
    // Performance counter updates
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            read_count_q <= 0;
            write_count_q <= 0;
            refresh_count_q <= 0;
            error_count_q <= 0;
        end else begin
            read_count_q <= read_count_d;
            write_count_q <= write_count_d;
            refresh_count_q <= refresh_count_d;
            error_count_q <= error_count_d;
        end
    end
    
    // DDR5 initialization and control
    assign ddr5_ck_t = {NUM_CHANNELS{1'b1}};
    assign ddr5_ck_c = {NUM_CHANNELS{1'b0}};
    assign ddr5_cs_n = {NUM_CHANNELS{1'b0}};
    assign ddr5_cke = {NUM_CHANNELS{1'b1}};
    assign ddr5_odt = {NUM_CHANNELS{1'b0}};
    assign ddr5_reset_n = {NUM_CHANNELS{rst_ni}};
    assign ddr5_alert_n = {NUM_CHANNELS{1'b1}};

endmodule

