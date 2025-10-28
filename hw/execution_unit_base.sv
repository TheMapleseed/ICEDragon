// ICEDRAGON - Modular Execution Unit Base Class
// Provides standardized interface for all execution units
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module execution_unit_base #(
    parameter int unsigned UNIT_ID = 0,
    parameter int unsigned LATENCY_CYCLES = 1,
    parameter int unsigned THROUGHPUT_OPS_PER_CYCLE = 1,
    parameter int unsigned MAX_INFLIGHT_OPS = 4,
    parameter module_config_t UNIT_CONFIG = '0
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Standardized instruction interface
    input  instruction_if_t         instr_i,
    output execution_unit_if_t      result_o,
    
    // Module control
    input  logic                    enable_i,
    input  logic                    reset_unit_i,
    output module_status_t         status_o,
    
    // Performance monitoring
    output performance_monitor_if_t perf_o
);

    // Internal state
    typedef enum logic [2:0] {
        UNIT_IDLE,
        UNIT_EXECUTING,
        UNIT_COMPLETING,
        UNIT_ERROR
    } unit_state_t;
    
    unit_state_t unit_state_q, unit_state_d;
    
    // Instruction queue for pipelining
    instruction_if_t instr_queue [MAX_INFLIGHT_OPS-1:0];
    logic [$clog2(MAX_INFLIGHT_OPS)-1:0] queue_head_q, queue_head_d;
    logic [$clog2(MAX_INFLIGHT_OPS)-1:0] queue_tail_q, queue_tail_d;
    logic queue_full, queue_empty;
    
    // Execution pipeline
    logic [LATENCY_CYCLES-1:0] pipeline_valid;
    instruction_if_t pipeline_instr [LATENCY_CYCLES-1:0];
    logic [63:0] pipeline_result [LATENCY_CYCLES-1:0];
    
    // Performance counters
    logic [31:0] cycle_counter_q, cycle_counter_d;
    logic [31:0] instruction_counter_q, instruction_counter_d;
    logic [31:0] utilization_counter_q, utilization_counter_d;
    
    // Queue management
    assign queue_full = ((queue_tail_q + 1) % MAX_INFLIGHT_OPS) == queue_head_q;
    assign queue_empty = queue_head_q == queue_tail_q;
    
    // State machine
    always_comb begin
        unit_state_d = unit_state_q;
        
        case (unit_state_q)
            UNIT_IDLE: begin
                if (instr_i.valid && !queue_full && enable_i) begin
                    unit_state_d = UNIT_EXECUTING;
                end
            end
            
            UNIT_EXECUTING: begin
                if (pipeline_valid[LATENCY_CYCLES-1]) begin
                    unit_state_d = UNIT_COMPLETING;
                end else if (!enable_i) begin
                    unit_state_d = UNIT_IDLE;
                end
            end
            
            UNIT_COMPLETING: begin
                unit_state_d = UNIT_IDLE;
            end
            
            UNIT_ERROR: begin
                if (reset_unit_i) begin
                    unit_state_d = UNIT_IDLE;
                end
            end
        endcase
    end
    
    // Queue operations
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            queue_head_q <= '0;
            queue_tail_q <= '0;
            unit_state_q <= UNIT_IDLE;
            cycle_counter_q <= '0;
            instruction_counter_q <= '0;
            utilization_counter_q <= '0;
        end else begin
            queue_head_q <= queue_head_d;
            queue_tail_q <= queue_tail_d;
            unit_state_q <= unit_state_d;
            cycle_counter_q <= cycle_counter_d;
            instruction_counter_q <= instruction_counter_d;
            utilization_counter_q <= utilization_counter_d;
            
            // Enqueue instruction
            if (instr_i.valid && !queue_full && enable_i) begin
                instr_queue[queue_tail_q] <= instr_i;
                queue_tail_d = (queue_tail_q + 1) % MAX_INFLIGHT_OPS;
            end
            
            // Dequeue instruction
            if (!queue_empty && unit_state_q == UNIT_EXECUTING) begin
                queue_head_d = (queue_head_q + 1) % MAX_INFLIGHT_OPS;
            end
        end
    end
    
    // Pipeline management
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            pipeline_valid <= '0;
            for (int i = 0; i < LATENCY_CYCLES; i++) begin
                pipeline_instr[i] <= '0;
                pipeline_result[i] <= '0;
            end
        end else begin
            // Shift pipeline
            for (int i = LATENCY_CYCLES-1; i > 0; i--) begin
                pipeline_valid[i] <= pipeline_valid[i-1];
                pipeline_instr[i] <= pipeline_instr[i-1];
                pipeline_result[i] <= pipeline_result[i-1];
            end
            
            // Input stage
            if (!queue_empty && unit_state_q == UNIT_EXECUTING) begin
                pipeline_valid[0] <= 1'b1;
                pipeline_instr[0] <= instr_queue[queue_head_q];
                // Execute instruction (to be overridden by specific units)
                pipeline_result[0] <= execute_instruction(instr_queue[queue_head_q]);
            end else begin
                pipeline_valid[0] <= 1'b0;
                pipeline_instr[0] <= '0;
                pipeline_result[0] <= '0;
            end
        end
    end
    
    // Performance counter updates
    always_comb begin
        cycle_counter_d = cycle_counter_q + 1;
        
        if (pipeline_valid[LATENCY_CYCLES-1]) begin
            instruction_counter_d = instruction_counter_d + 1;
        end else begin
            instruction_counter_d = instruction_counter_q;
        end
        
        if (unit_state_q == UNIT_EXECUTING) begin
            utilization_counter_d = utilization_counter_q + 1;
        end else begin
            utilization_counter_d = utilization_counter_q;
        end
    end
    
    // Output assignments
    assign result_o.instr = pipeline_instr[LATENCY_CYCLES-1];
    assign result_o.result = pipeline_result[LATENCY_CYCLES-1];
    assign result_o.result_valid = pipeline_valid[LATENCY_CYCLES-1];
    assign result_o.ready = !queue_full && enable_i;
    assign result_o.latency_cycles = LATENCY_CYCLES;
    assign result_o.throughput_ops_per_cycle = THROUGHPUT_OPS_PER_CYCLE;
    
    // Status outputs
    assign status_o.active = (unit_state_q == UNIT_EXECUTING);
    assign status_o.ready = !queue_full && enable_i;
    assign status_o.error = (unit_state_q == UNIT_ERROR);
    assign status_o.error_code = '0;
    assign status_o.status_flags = {29'h0, unit_state_q};
    assign status_o.performance_counters = instruction_counter_q;
    
    // Performance monitoring
    assign perf_o.cycle_count = cycle_counter_q;
    assign perf_o.instruction_count = instruction_counter_q;
    assign perf_o.utilization_percent = (utilization_counter_q * 100) / cycle_counter_q;
    assign perf_o.efficiency_percent = (instruction_counter_q * 100) / cycle_counter_q;
    
    // Abstract function to be implemented by specific execution units
    function automatic logic [63:0] execute_instruction(input instruction_if_t instr);
        // Default implementation - to be overridden
        execute_instruction = instr.rs1_data + instr.rs2_data;
    endfunction

endmodule

