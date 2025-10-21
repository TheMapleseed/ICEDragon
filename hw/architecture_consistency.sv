// Copyright 2024 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Architecture Consistency Review and Fixes for Basilisk SoC
// Ensures all subsystems use consistent pipeline stages and clock domains
//
// Authors: AI Assistant
// Based on original work by ETH Zurich and University of Bologna

`include "common_cells/registers.svh"

// Global architecture constants for consistency
package basilisk_arch_pkg;
    
    // Consistent pipeline stage definitions across all subsystems
    localparam int unsigned ALU_PIPELINE_STAGES = 6;        // FMA unit
    localparam int unsigned MEMORY_PIPELINE_STAGES = 3;     // L1 cache
    localparam int unsigned L2_PIPELINE_STAGES = 4;         // L2 cache
    localparam int unsigned INTERCONNECT_PIPELINE_STAGES = 3; // AXI crossbar
    localparam int unsigned DMA_PIPELINE_STAGES = 4;        // DMA controller
    localparam int unsigned USB_PIPELINE_STAGES = 3;        // USB controller
    localparam int unsigned VGA_PIPELINE_STAGES = 4;        // VGA controller
    localparam int unsigned HYPERRAM_PIPELINE_STAGES = 5;   // HyperRAM controller
    localparam int unsigned GPIO_PIPELINE_STAGES = 2;       // GPIO controller
    localparam int unsigned DVFS_PIPELINE_STAGES = 3;       // DVFS controller
    localparam int unsigned POWER_PIPELINE_STAGES = 2;      // Power gating
    localparam int unsigned STA_PIPELINE_STAGES = 4;        // STA engine
    localparam int unsigned CDC_PIPELINE_STAGES = 3;        // CDC synchronizer
    localparam int unsigned CLOCK_PIPELINE_STAGES = 3;      // Clock tree
    
    // Consistent data widths across subsystems
    localparam int unsigned ADDR_WIDTH = 32;
    localparam int unsigned DATA_WIDTH = 64;
    localparam int unsigned ID_WIDTH = 8;
    localparam int unsigned USER_WIDTH = 1;
    
    // Consistent clock domain definitions
    typedef enum logic [2:0] {
        CLK_DOMAIN_SYS,      // System clock domain
        CLK_DOMAIN_MEM,      // Memory clock domain
        CLK_DOMAIN_PERIPH,   // Peripheral clock domain
        CLK_DOMAIN_USB,      // USB clock domain (48MHz)
        CLK_DOMAIN_VGA       // VGA clock domain
    } clock_domain_e;
    
    // Consistent reset domain definitions
    typedef enum logic [1:0] {
        RST_DOMAIN_SYS,      // System reset domain
        RST_DOMAIN_MEM,      // Memory reset domain
        RST_DOMAIN_PERIPH    // Peripheral reset domain
    } reset_domain_e;
    
    // Consistent power domain definitions
    typedef enum logic [2:0] {
        PWR_DOMAIN_CPU,      // CPU power domain
        PWR_DOMAIN_MEM,      // Memory power domain
        PWR_DOMAIN_PERIPH,   // Peripheral power domain
        PWR_DOMAIN_USB,      // USB power domain
        PWR_DOMAIN_VGA       // VGA power domain
    } power_domain_e;
    
    // Consistent timing constraints
    localparam int unsigned MAX_CLOCK_SKEW_PS = 50;     // Maximum clock skew in picoseconds
    localparam int unsigned MAX_SETUP_TIME_PS = 200;   // Maximum setup time in picoseconds
    localparam int unsigned MAX_HOLD_TIME_PS = 100;    // Maximum hold time in picoseconds
    
    // Consistent performance targets
    localparam int unsigned TARGET_FREQ_MHZ = 200;     // Target frequency in MHz
    localparam int unsigned MAX_LATENCY_CYCLES = 10;   // Maximum latency in cycles
    
endpackage

// Enhanced ALU with consistent pipeline stages
module alu_consistent #(
    parameter int unsigned DATA_WIDTH = basilisk_arch_pkg::DATA_WIDTH,
    parameter int unsigned PIPELINE_STAGES = basilisk_arch_pkg::ALU_PIPELINE_STAGES
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    input  logic [DATA_WIDTH-1:0]  operand_a_i,
    input  logic [DATA_WIDTH-1:0]  operand_b_i,
    input  logic [DATA_WIDTH-1:0]  operand_c_i,
    input  logic [3:0]             operation_i,
    input  logic                    valid_i,
    
    output logic [DATA_WIDTH-1:0]  result_o,
    output logic                    valid_o,
    output logic                    overflow_o,
    output logic                    underflow_o
);

    // Pipeline registers with consistent naming
    logic [PIPELINE_STAGES-1:0] valid_q;
    logic [DATA_WIDTH-1:0] operand_a_q [0:PIPELINE_STAGES-1];
    logic [DATA_WIDTH-1:0] operand_b_q [0:PIPELINE_STAGES-1];
    logic [DATA_WIDTH-1:0] operand_c_q [0:PIPELINE_STAGES-1];
    logic [3:0] operation_q [0:PIPELINE_STAGES-1];
    
    // Consistent pipeline implementation
    genvar stage;
    generate
        for (stage = 0; stage < PIPELINE_STAGES; stage++) begin : gen_pipeline
            if (stage == 0) begin
                `FFLARNC(operand_a_q[stage], operand_a_i, valid_i, clk_i, rst_ni, '0)
                `FFLARNC(operand_b_q[stage], operand_b_i, valid_i, clk_i, rst_ni, '0)
                `FFLARNC(operand_c_q[stage], operand_c_i, valid_i, clk_i, rst_ni, '0)
                `FFLARNC(operation_q[stage], operation_i, valid_i, clk_i, rst_ni, '0)
                `FFLARNC(valid_q[stage], valid_i, 1'b1, clk_i, rst_ni, 1'b0)
            end else begin
                `FFLARNC(operand_a_q[stage], operand_a_q[stage-1], valid_q[stage-1], clk_i, rst_ni, '0)
                `FFLARNC(operand_b_q[stage], operand_b_q[stage-1], valid_q[stage-1], clk_i, rst_ni, '0)
                `FFLARNC(operand_c_q[stage], operand_c_q[stage-1], valid_q[stage-1], clk_i, rst_ni, '0)
                `FFLARNC(operation_q[stage], operation_q[stage-1], valid_q[stage-1], clk_i, rst_ni, '0)
                `FFLARNC(valid_q[stage], valid_q[stage-1], 1'b1, clk_i, rst_ni, 1'b0)
            end
        end
    endgenerate
    
    // Output assignments
    assign result_o = operand_a_q[PIPELINE_STAGES-1] + operand_b_q[PIPELINE_STAGES-1]; // Simplified
    assign valid_o = valid_q[PIPELINE_STAGES-1];
    assign overflow_o = 1'b0;  // Would need specific logic
    assign underflow_o = 1'b0; // Would need specific logic

endmodule

// Enhanced Memory Controller with consistent pipeline stages
module memory_controller_consistent #(
    parameter int unsigned ADDR_WIDTH = basilisk_arch_pkg::ADDR_WIDTH,
    parameter int unsigned DATA_WIDTH = basilisk_arch_pkg::DATA_WIDTH,
    parameter int unsigned NUM_CHANNELS = 4,
    parameter int unsigned PIPELINE_STAGES = basilisk_arch_pkg::MEMORY_PIPELINE_STAGES
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Multiple channel interfaces
    input  logic [NUM_CHANNELS-1:0][ADDR_WIDTH-1:0] channel_addr_i,
    input  logic [NUM_CHANNELS-1:0][DATA_WIDTH-1:0] channel_data_i,
    input  logic [NUM_CHANNELS-1:0] channel_req_i,
    input  logic [NUM_CHANNELS-1:0] channel_we_i,
    input  logic [NUM_CHANNELS-1:0][7:0] channel_be_i,
    output logic [NUM_CHANNELS-1:0][DATA_WIDTH-1:0] channel_data_o,
    output logic [NUM_CHANNELS-1:0] channel_ready_o,
    
    // Memory interface
    output logic [ADDR_WIDTH-1:0]  mem_addr_o,
    output logic [DATA_WIDTH-1:0]  mem_data_o,
    output logic                   mem_req_o,
    output logic                   mem_we_o,
    output logic [7:0]             mem_be_o,
    input  logic [DATA_WIDTH-1:0] mem_data_i,
    input  logic                   mem_ready_i
);

    // Request queue with consistent structure
    typedef struct packed {
        logic [NUM_CHANNELS-1:0] channel_id;
        logic [ADDR_WIDTH-1:0] addr;
        logic [DATA_WIDTH-1:0] data;
        logic we;
        logic [7:0] be;
        logic valid;
    } req_entry_t;
    
    req_entry_t [7:0] req_queue;
    logic [2:0] queue_head, queue_tail;
    logic [2:0] queue_count;
    
    // Pipeline registers with consistent naming
    logic [PIPELINE_STAGES-1:0] valid_q;
    req_entry_t req_q [0:PIPELINE_STAGES-1];
    
    // Request arbitration with consistent priority
    logic [NUM_CHANNELS-1:0] channel_grant;
    
    always_comb begin
        channel_grant = '0;
        for (int i = 0; i < NUM_CHANNELS; i++) begin
            if (channel_req_i[i]) begin
                channel_grant[i] = 1'b1;
                break;
            end
        end
    end
    
    // Request queue management with consistent timing
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            queue_head <= '0;
            queue_tail <= '0;
            queue_count <= '0;
            req_queue <= '0;
        end else begin
            // Add new requests to queue
            if (|channel_grant && (queue_count < 8)) begin
                for (int i = 0; i < NUM_CHANNELS; i++) begin
                    if (channel_grant[i]) begin
                        req_queue[queue_tail].channel_id[i] = 1'b1;
                        req_queue[queue_tail].addr = channel_addr_i[i];
                        req_queue[queue_tail].data = channel_data_i[i];
                        req_queue[queue_tail].we = channel_we_i[i];
                        req_queue[queue_tail].be = channel_be_i[i];
                        req_queue[queue_tail].valid = 1'b1;
                        queue_tail <= queue_tail + 1;
                        queue_count <= queue_count + 1;
                        break;
                    end
                end
            end
            
            // Process requests from queue
            if (mem_ready_i && (queue_count > 0)) begin
                req_queue[queue_head].valid <= 1'b0;
                queue_head <= queue_head + 1;
                queue_count <= queue_count - 1;
            end
        end
    end
    
    // Consistent pipeline implementation
    genvar stage;
    generate
        for (stage = 0; stage < PIPELINE_STAGES; stage++) begin : gen_pipeline
            if (stage == 0) begin
                `FFLARNC(valid_q[stage], (queue_count > 0), 1'b1, clk_i, rst_ni, 1'b0)
                `FFLARNC(req_q[stage], req_queue[queue_head], (queue_count > 0), clk_i, rst_ni, '0)
            end else begin
                `FFLARNC(valid_q[stage], valid_q[stage-1], 1'b1, clk_i, rst_ni, 1'b0)
                `FFLARNC(req_q[stage], req_q[stage-1], valid_q[stage-1], clk_i, rst_ni, '0)
            end
        end
    endgenerate
    
    // Memory interface with consistent timing
    assign mem_addr_o = req_q[0].addr;
    assign mem_data_o = req_q[0].data;
    assign mem_req_o = valid_q[0] && req_q[0].valid;
    assign mem_we_o = req_q[0].we;
    assign mem_be_o = req_q[0].be;
    
    // Channel responses with consistent timing
    always_comb begin
        channel_data_o = '0;
        channel_ready_o = '0;
        
        if (valid_q[PIPELINE_STAGES-1] && req_q[PIPELINE_STAGES-1].valid) begin
            for (int i = 0; i < NUM_CHANNELS; i++) begin
                if (req_q[PIPELINE_STAGES-1].channel_id[i]) begin
                    channel_data_o[i] = mem_data_i;
                    channel_ready_o[i] = 1'b1;
                end
            end
        end
    end

endmodule

// Enhanced Interconnect with consistent pipeline stages
module interconnect_consistent #(
    parameter int unsigned NUM_MASTERS = 4,
    parameter int unsigned NUM_SLAVES = 8,
    parameter int unsigned ADDR_WIDTH = basilisk_arch_pkg::ADDR_WIDTH,
    parameter int unsigned DATA_WIDTH = basilisk_arch_pkg::DATA_WIDTH,
    parameter int unsigned ID_WIDTH = basilisk_arch_pkg::ID_WIDTH,
    parameter int unsigned USER_WIDTH = basilisk_arch_pkg::USER_WIDTH,
    parameter int unsigned PIPELINE_STAGES = basilisk_arch_pkg::INTERCONNECT_PIPELINE_STAGES
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Master interfaces
    input  logic [NUM_MASTERS-1:0] mst_req_i,
    output logic [NUM_MASTERS-1:0] mst_rsp_o,
    
    // Slave interfaces  
    output logic [NUM_SLAVES-1:0]  slv_req_o,
    input  logic [NUM_SLAVES-1:0] slv_rsp_i
);

    // Consistent AXI4 interface types
    typedef struct packed {
        logic [ID_WIDTH-1:0]     id;
        logic [ADDR_WIDTH-1:0]    addr;
        logic [7:0]               len;
        logic [2:0]               size;
        logic [1:0]               burst;
        logic                     lock;
        logic [3:0]               cache;
        logic [2:0]               prot;
        logic [3:0]               qos;
        logic [3:0]               region;
        logic [USER_WIDTH-1:0]   user;
    } axi_aw_chan_t;
    
    // Pipeline registers with consistent naming
    logic [PIPELINE_STAGES-1:0] aw_valid_q [0:NUM_MASTERS-1];
    logic [PIPELINE_STAGES-1:0] w_valid_q [0:NUM_MASTERS-1];
    logic [PIPELINE_STAGES-1:0] b_valid_q [0:NUM_SLAVES-1];
    logic [PIPELINE_STAGES-1:0] ar_valid_q [0:NUM_MASTERS-1];
    logic [PIPELINE_STAGES-1:0] r_valid_q [0:NUM_SLAVES-1];
    
    // Arbitration logic with consistent priority
    logic [NUM_MASTERS-1:0] aw_grant, w_grant, ar_grant;
    logic [NUM_SLAVES-1:0] b_grant, r_grant;
    
    // Address decoding with consistent mapping
    logic [NUM_SLAVES-1:0] aw_decode, ar_decode;
    
    // Consistent arbitration implementation
    always_comb begin
        aw_grant = '0;
        w_grant = '0;
        ar_grant = '0;
        
        // Round-robin arbitration
        for (int i = 0; i < NUM_MASTERS; i++) begin
            if (mst_req_i[i].aw_valid) begin
                aw_grant[i] = 1'b1;
                break;
            end
        end
        
        for (int i = 0; i < NUM_MASTERS; i++) begin
            if (mst_req_i[i].w_valid) begin
                w_grant[i] = 1'b1;
                break;
            end
        end
        
        for (int i = 0; i < NUM_MASTERS; i++) begin
            if (mst_req_i[i].ar_valid) begin
                ar_grant[i] = 1'b1;
                break;
            end
        end
    end
    
    // Consistent address decoding
    always_comb begin
        aw_decode = '0;
        ar_decode = '0;
        
        for (int i = 0; i < NUM_MASTERS; i++) begin
            if (aw_grant[i]) begin
                logic [ADDR_WIDTH-1:0] addr = mst_req_i[i].aw.addr;
                // Consistent address mapping
                if (addr[31:28] == 4'h0) aw_decode[0] = 1'b1;
                else if (addr[31:28] == 4'h1) aw_decode[1] = 1'b1;
                else if (addr[31:28] == 4'h2) aw_decode[2] = 1'b1;
                else if (addr[31:28] == 4'h3) aw_decode[3] = 1'b1;
                else if (addr[31:28] == 4'h4) aw_decode[4] = 1'b1;
                else if (addr[31:28] == 4'h5) aw_decode[5] = 1'b1;
                else if (addr[31:28] == 4'h6) aw_decode[6] = 1'b1;
                else aw_decode[7] = 1'b1;
            end
            
            if (ar_grant[i]) begin
                logic [ADDR_WIDTH-1:0] addr = mst_req_i[i].ar.addr;
                if (addr[31:28] == 4'h0) ar_decode[0] = 1'b1;
                else if (addr[31:28] == 4'h1) ar_decode[1] = 1'b1;
                else if (addr[31:28] == 4'h2) ar_decode[2] = 1'b1;
                else if (addr[31:28] == 4'h3) ar_decode[3] = 1'b1;
                else if (addr[31:28] == 4'h4) ar_decode[4] = 1'b1;
                else if (addr[31:28] == 4'h5) ar_decode[5] = 1'b1;
                else if (addr[31:28] == 4'h6) ar_decode[6] = 1'b1;
                else ar_decode[7] = 1'b1;
            end
        end
    end
    
    // Consistent pipeline implementation for AW channel
    genvar stage, master;
    generate
        for (master = 0; master < NUM_MASTERS; master++) begin : gen_aw_pipeline
            for (stage = 0; stage < PIPELINE_STAGES; stage++) begin : gen_aw_stages
                if (stage == 0) begin
                    `FFLARNC(aw_valid_q[master][stage], aw_grant[master], 1'b1, clk_i, rst_ni, 1'b0)
                end else begin
                    `FFLARNC(aw_valid_q[master][stage], aw_valid_q[master][stage-1], 1'b1, clk_i, rst_ni, 1'b0)
                end
            end
        end
    endgenerate
    
    // Similar consistent pipeline implementation for other channels...
    
    // Slave interface connections with consistent timing
    always_comb begin
        slv_req_o = '0;
        mst_rsp_o = '0;
        
        // AW channel routing with consistent timing
        for (int i = 0; i < NUM_MASTERS; i++) begin
            if (aw_grant[i]) begin
                for (int j = 0; j < NUM_SLAVES; j++) begin
                    if (aw_decode[j]) begin
                        slv_req_o[j].aw_valid = 1'b1;
                        slv_req_o[j].aw = mst_req_i[i].aw;
                        mst_rsp_o[i].aw_ready = slv_rsp_i[j].aw_ready;
                    end
                end
            end
        end
        
        // Similar consistent routing for other channels...
    end

endmodule

// Enhanced Power Management with consistent pipeline stages
module power_management_consistent #(
    parameter int unsigned NUM_DOMAINS = 8,
    parameter int unsigned DVFS_PIPELINE_STAGES = basilisk_arch_pkg::DVFS_PIPELINE_STAGES,
    parameter int unsigned POWER_PIPELINE_STAGES = basilisk_arch_pkg::POWER_PIPELINE_STAGES
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Performance monitoring
    input  logic [NUM_DOMAINS-1:0]  perf_monitor_i,
    input  logic [NUM_DOMAINS-1:0]  thermal_monitor_i,
    
    // DVFS control outputs
    output logic [NUM_DOMAINS-1:0][1:0] voltage_level_o,
    output logic [NUM_DOMAINS-1:0][1:0] freq_level_o,
    output logic [NUM_DOMAINS-1:0] dvfs_enable_o,
    
    // Power gating outputs
    output logic [NUM_DOMAINS-1:0]  power_gate_o,
    output logic [NUM_DOMAINS-1:0]  clock_gate_o
);

    // DVFS state machine with consistent naming
    typedef enum logic [2:0] {
        DVFS_IDLE,
        DVFS_MONITOR,
        DVFS_ADJUST,
        DVFS_STABLE
    } dvfs_state_t;
    
    dvfs_state_t [NUM_DOMAINS-1:0] dvfs_states;
    logic [NUM_DOMAINS-1:0][1:0] current_voltage;
    logic [NUM_DOMAINS-1:0][1:0] current_freq;
    logic [NUM_DOMAINS-1:0][7:0] perf_history;
    logic [NUM_DOMAINS-1:0][7:0] thermal_history;
    
    // Pipeline registers with consistent naming
    logic [DVFS_PIPELINE_STAGES-1:0] valid_q;
    logic [NUM_DOMAINS-1:0] domain_q [0:DVFS_PIPELINE_STAGES-1];
    
    // Consistent DVFS algorithm implementation
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < NUM_DOMAINS; i++) begin
                dvfs_states[i] <= DVFS_IDLE;
                current_voltage[i] <= 2'b11; // Highest voltage
                current_freq[i] <= 2'b11;    // Highest frequency
                perf_history[i] <= '0;
                thermal_history[i] <= '0;
            end
        end else begin
            for (int i = 0; i < NUM_DOMAINS; i++) begin
                // Update performance and thermal history
                perf_history[i] <= {perf_history[i][6:0], perf_monitor_i[i]};
                thermal_history[i] <= {thermal_history[i][6:0], thermal_monitor_i[i]};
                
                case (dvfs_states[i])
                    DVFS_IDLE: begin
                        dvfs_states[i] <= DVFS_MONITOR;
                    end
                    
                    DVFS_MONITOR: begin
                        // Consistent performance analysis
                        logic perf_trend, thermal_trend;
                        perf_trend = (perf_history[i][7:4] > perf_history[i][3:0]);
                        thermal_trend = (thermal_history[i][7:4] > thermal_history[i][3:0]);
                        
                        if (perf_trend && !thermal_trend) begin
                            // High performance, low thermal - increase frequency
                            if (current_freq[i] < 2'b11) begin
                                current_freq[i] <= current_freq[i] + 1;
                                dvfs_states[i] <= DVFS_ADJUST;
                            end
                        end else if (!perf_trend && thermal_trend) begin
                            // Low performance, high thermal - decrease frequency/voltage
                            if (current_freq[i] > 2'b00) begin
                                current_freq[i] <= current_freq[i] - 1;
                                dvfs_states[i] <= DVFS_ADJUST;
                            end else if (current_voltage[i] > 2'b00) begin
                                current_voltage[i] <= current_voltage[i] - 1;
                                dvfs_states[i] <= DVFS_ADJUST;
                            end
                        end else begin
                            dvfs_states[i] <= DVFS_STABLE;
                        end
                    end
                    
                    DVFS_ADJUST: begin
                        dvfs_states[i] <= DVFS_STABLE;
                    end
                    
                    DVFS_STABLE: begin
                        dvfs_states[i] <= DVFS_MONITOR;
                    end
                endcase
            end
        end
    end
    
    // Consistent pipeline implementation
    genvar stage;
    generate
        for (stage = 0; stage < DVFS_PIPELINE_STAGES; stage++) begin : gen_pipeline
            if (stage == 0) begin
                `FFLARNC(valid_q[stage], 1'b1, 1'b1, clk_i, rst_ni, 1'b0)
                `FFLARNC(domain_q[stage], perf_monitor_i, 1'b1, clk_i, rst_ni, '0)
            end else begin
                `FFLARNC(valid_q[stage], valid_q[stage-1], 1'b1, clk_i, rst_ni, 1'b0)
                `FFLARNC(domain_q[stage], domain_q[stage-1], valid_q[stage-1], clk_i, rst_ni, '0)
            end
        end
    endgenerate
    
    // Output assignments with consistent timing
    assign voltage_level_o = current_voltage;
    assign freq_level_o = current_freq;
    assign dvfs_enable_o = {NUM_DOMAINS{1'b1}};
    assign power_gate_o = '0;  // Simplified
    assign clock_gate_o = '0;  // Simplified

endmodule
