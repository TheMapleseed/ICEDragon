// ICEDRAGON - Modular Controller Base Class
// Provides standardized interface for all controllers
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module controller_base #(
    parameter int unsigned CONTROLLER_ID = 0,
    parameter int unsigned MAX_PENDING_REQS = 16,
    parameter int unsigned LATENCY_CYCLES = 2,
    parameter module_config_t CONTROLLER_CONFIG = '0
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Standardized interfaces
    input  interconnect_if_t        req_i,
    output interconnect_if_t        resp_o,
    
    // Controller-specific interface (to be defined by subclasses)
    output logic [39:0]            ctrl_addr_o,
    output logic [511:0]           ctrl_data_o,
    output logic [63:0]            ctrl_strb_o,
    output logic                   ctrl_req_o,
    output logic                   ctrl_we_o,
    output logic [7:0]             ctrl_id_o,
    output logic [7:0]             ctrl_user_o,
    input  logic                   ctrl_ready_i,
    input  logic                   ctrl_valid_i,
    input  logic [511:0]           ctrl_data_i,
    input  logic [2:0]             ctrl_resp_i,
    
    // Module control
    input  logic                   enable_i,
    input  logic                   reset_controller_i,
    output module_status_t         status_o,
    
    // Performance monitoring
    output performance_monitor_if_t perf_o
);

    // Internal state
    typedef enum logic [2:0] {
        CTRL_IDLE,
        CTRL_PROCESSING,
        CTRL_RESPONDING,
        CTRL_ERROR
    } controller_state_t;
    
    controller_state_t ctrl_state_q, ctrl_state_d;
    
    // Request queue
    interconnect_if_t req_queue [MAX_PENDING_REQS-1:0];
    logic [$clog2(MAX_PENDING_REQS)-1:0] queue_head_q, queue_head_d;
    logic [$clog2(MAX_PENDING_REQS)-1:0] queue_tail_q, queue_tail_d;
    logic queue_full, queue_empty;
    
    // Response pipeline
    logic [LATENCY_CYCLES-1:0] resp_pipeline_valid;
    interconnect_if_t resp_pipeline [LATENCY_CYCLES-1:0];
    
    // Performance counters
    logic [31:0] cycle_counter_q, cycle_counter_d;
    logic [31:0] request_counter_q, request_counter_d;
    logic [31:0] utilization_counter_q, utilization_counter_d;
    
    // Queue management
    assign queue_full = ((queue_tail_q + 1) % MAX_PENDING_REQS) == queue_head_q;
    assign queue_empty = queue_head_q == queue_tail_q;
    
    // State machine
    always_comb begin
        ctrl_state_d = ctrl_state_q;
        
        case (ctrl_state_q)
            CTRL_IDLE: begin
                if (req_i.req && !queue_full && enable_i) begin
                    ctrl_state_d = CTRL_PROCESSING;
                end
            end
            
            CTRL_PROCESSING: begin
                if (ctrl_ready_i && ctrl_valid_i) begin
                    ctrl_state_d = CTRL_RESPONDING;
                end else if (!enable_i) begin
                    ctrl_state_d = CTRL_IDLE;
                end
            end
            
            CTRL_RESPONDING: begin
                ctrl_state_d = CTRL_IDLE;
            end
            
            CTRL_ERROR: begin
                if (reset_controller_i) begin
                    ctrl_state_d = CTRL_IDLE;
                end
            end
        endcase
    end
    
    // Queue operations
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            queue_head_q <= '0;
            queue_tail_q <= '0;
            ctrl_state_q <= CTRL_IDLE;
            cycle_counter_q <= '0;
            request_counter_q <= '0;
            utilization_counter_q <= '0;
        end else begin
            queue_head_q <= queue_head_d;
            queue_tail_q <= queue_tail_d;
            ctrl_state_q <= ctrl_state_d;
            cycle_counter_q <= cycle_counter_d;
            request_counter_q <= request_counter_d;
            utilization_counter_q <= utilization_counter_d;
            
            // Enqueue request
            if (req_i.req && !queue_full && enable_i) begin
                req_queue[queue_tail_q] <= req_i;
                queue_tail_d = (queue_tail_q + 1) % MAX_PENDING_REQS;
            end
            
            // Dequeue request
            if (!queue_empty && ctrl_state_q == CTRL_PROCESSING) begin
                queue_head_d = (queue_head_q + 1) % MAX_PENDING_REQS;
            end
        end
    end
    
    // Response pipeline
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            resp_pipeline_valid <= '0;
            for (int i = 0; i < LATENCY_CYCLES; i++) begin
                resp_pipeline[i] <= '0;
            end
        end else begin
            // Shift pipeline
            for (int i = LATENCY_CYCLES-1; i > 0; i--) begin
                resp_pipeline_valid[i] <= resp_pipeline_valid[i-1];
                resp_pipeline[i] <= resp_pipeline[i-1];
            end
            
            // Input stage
            if (ctrl_state_q == CTRL_RESPONDING) begin
                resp_pipeline_valid[0] <= 1'b1;
                resp_pipeline[0] <= generate_response(req_queue[queue_head_q], ctrl_data_i, ctrl_resp_i);
            end else begin
                resp_pipeline_valid[0] <= 1'b0;
                resp_pipeline[0] <= '0;
            end
        end
    end
    
    // Performance counter updates
    always_comb begin
        cycle_counter_d = cycle_counter_q + 1;
        
        if (req_i.req && !queue_full && enable_i) begin
            request_counter_d = request_counter_d + 1;
        end else begin
            request_counter_d = request_counter_q;
        end
        
        if (ctrl_state_q == CTRL_PROCESSING) begin
            utilization_counter_d = utilization_counter_q + 1;
        end else begin
            utilization_counter_d = utilization_counter_q;
        end
    end
    
    // Controller-specific interface assignments
    assign ctrl_addr_o = req_queue[queue_head_q].addr;
    assign ctrl_data_o = req_queue[queue_head_q].data;
    assign ctrl_strb_o = req_queue[queue_head_q].strb;
    assign ctrl_req_o = (ctrl_state_q == CTRL_PROCESSING) && !queue_empty;
    assign ctrl_we_o = req_queue[queue_head_q].we;
    assign ctrl_id_o = req_queue[queue_head_q].id;
    assign ctrl_user_o = req_queue[queue_head_q].user;
    
    // Response output
    assign resp_o = resp_pipeline[LATENCY_CYCLES-1];
    assign resp_o.ready = resp_pipeline_valid[LATENCY_CYCLES-1];
    assign resp_o.valid = resp_pipeline_valid[LATENCY_CYCLES-1];
    
    // Status outputs
    assign status_o.active = (ctrl_state_q == CTRL_PROCESSING);
    assign status_o.ready = !queue_full && enable_i;
    assign status_o.error = (ctrl_state_q == CTRL_ERROR);
    assign status_o.error_code = '0;
    assign status_o.status_flags = {29'h0, ctrl_state_q};
    assign status_o.performance_counters = request_counter_q;
    
    // Performance monitoring
    assign perf_o.cycle_count = cycle_counter_q;
    assign perf_o.instruction_count = request_counter_q;
    assign perf_o.utilization_percent = (utilization_counter_q * 100) / cycle_counter_q;
    assign perf_o.efficiency_percent = (request_counter_q * 100) / cycle_counter_q;
    
    // Abstract function to be implemented by specific controllers
    function automatic interconnect_if_t generate_response(
        input interconnect_if_t req,
        input logic [511:0] data,
        input logic [2:0] resp
    );
        generate_response = req;
        generate_response.data = data;
        generate_response.resp = resp;
        generate_response.we = 1'b0;  // Response is always read
    endfunction

endmodule

