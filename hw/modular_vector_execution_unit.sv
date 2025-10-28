// ICEDRAGON - Modular Vector Execution Unit
// Implements vector operations with standardized interface
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module modular_vector_execution_unit #(
    parameter int unsigned VLEN = 512,       // Vector length in bits
    parameter int unsigned ELEN = 64,        // Element length: 8, 16, 32, 64
    parameter int unsigned VL = 8,           // Vector length: 8 elements default
    parameter int unsigned MAX_INFLIGHT_OPS = 2,
    parameter module_config_t UNIT_CONFIG = '{module_id: 32'h0001, version: 32'h0001, capabilities: 32'h000F, max_throughput: 32'd8, max_latency: 32'd3, power_consumption: 32'd100, area_estimate: 32'd500}
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Standardized instruction interface
    input  instruction_if_t         instr_i,
    output vector_execution_if_t    result_o,
    
    // Module control
    input  logic                    enable_i,
    input  logic                    reset_unit_i,
    output module_status_t         status_o,
    
    // Performance monitoring
    output performance_monitor_if_t perf_o
);

    // Vector register file (simplified for modularity)
    logic [VLEN-1:0] vector_regs [31:0];
    
    // Internal execution unit using base class
    execution_unit_if_t base_result;
    
    execution_unit_base #(
        .UNIT_ID(UNIT_CONFIG.module_id),
        .LATENCY_CYCLES(3),
        .THROUGHPUT_OPS_PER_CYCLE(8),
        .MAX_INFLIGHT_OPS(MAX_INFLIGHT_OPS),
        .UNIT_CONFIG(UNIT_CONFIG)
    ) i_base_unit (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .instr_i(instr_i),
        .result_o(base_result),
        .enable_i(enable_i),
        .reset_unit_i(reset_unit_i),
        .status_o(status_o),
        .perf_o(perf_o)
    );
    
    // Vector operation execution
    function automatic logic [63:0] execute_vector_instruction(input instruction_if_t instr);
        logic [VLEN-1:0] vrs1, vrs2, vrd;
        logic [VL-1:0][ELEN-1:0] elem1, elem2, elem_result;
        
        // Get vector operands (simplified - using scalar registers as vector addresses)
        vrs1 = vector_regs[instr.rs1_addr];
        vrs2 = vector_regs[instr.rs2_addr];
        
        // Unpack vectors into elements
        for (int i = 0; i < VL; i++) begin
            elem1[i] = vrs1[i*ELEN +: ELEN];
            elem2[i] = vrs2[i*ELEN +: ELEN];
        end
        
        // Execute vector operation based on funct7
        case (instr.funct7)
            // Vector addition
            7'b0000000: begin  // vadd.vv
                for (int i = 0; i < VL; i++) begin
                    elem_result[i] = elem1[i] + elem2[i];
                end
            end
            // Vector subtraction
            7'b0000100: begin  // vsub.vv
                for (int i = 0; i < VL; i++) begin
                    elem_result[i] = elem1[i] - elem2[i];
                end
            end
            // Vector multiplication
            7'b1001011: begin  // vmul.vv
                for (int i = 0; i < VL; i++) begin
                    elem_result[i] = elem1[i] * elem2[i];
                end
            end
            // Vector dot product
            7'b1011010: begin  // vdot.vv
                logic [ELEN*2-1:0] temp_sum = 0;
                for (int i = 0; i < VL; i++) begin
                    temp_sum = temp_sum + (elem1[i] * elem2[i]);
                end
                elem_result[0] = temp_sum;
                for (int i = 1; i < VL; i++) begin
                    elem_result[i] = 0;
                end
            end
            // Vector max
            7'b0001101: begin  // vmax.vv
                for (int i = 0; i < VL; i++) begin
                    elem_result[i] = (elem1[i] > elem2[i]) ? elem1[i] : elem2[i];
                end
            end
            // Vector min
            7'b0001100: begin  // vmin.vv
                for (int i = 0; i < VL; i++) begin
                    elem_result[i] = (elem1[i] < elem2[i]) ? elem1[i] : elem2[i];
                end
            end
            default: begin
                for (int i = 0; i < VL; i++) begin
                    elem_result[i] = 0;
                end
            end
        endcase
        
        // Pack result back into vector
        for (int i = 0; i < VL; i++) begin
            vrd[i*ELEN +: ELEN] = elem_result[i];
        end
        
        // Store result in vector register
        vector_regs[instr.rd_addr] = vrd;
        
        // Return scalar result (first element)
        execute_vector_instruction = elem_result[0];
    endfunction
    
    // Override the base execution function
    assign base_result.result = execute_vector_instruction(base_result.instr);
    
    // Vector-specific outputs
    assign result_o.instr = base_result.instr;
    assign result_o.vector_result = vector_regs[base_result.instr.rd_addr];
    assign result_o.result_valid = base_result.result_valid;
    assign result_o.ready = base_result.ready;
    assign result_o.elements_per_vector = VL;
    assign result_o.element_width = (ELEN == 8) ? 3'b000 : 
                                   (ELEN == 16) ? 3'b001 : 
                                   (ELEN == 32) ? 3'b010 : 3'b011;

endmodule

