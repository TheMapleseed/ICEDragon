// ICEDRAGON - Modular Packed SIMD Execution Unit
// Implements packed SIMD operations with standardized interface
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module modular_packed_simd_execution_unit #(
    parameter int unsigned XLEN = 64,
    parameter int unsigned MAX_INFLIGHT_OPS = 2,
    parameter module_config_t UNIT_CONFIG = '{module_id: 32'h0003, version: 32'h0001, capabilities: 32'h000F, max_throughput: 32'd8, max_latency: 32'd2, power_consumption: 32'd50, area_estimate: 32'd200}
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

    // Internal execution unit using base class
    execution_unit_if_t base_result;
    
    execution_unit_base #(
        .UNIT_ID(UNIT_CONFIG.module_id),
        .LATENCY_CYCLES(2),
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
    
    // Packed SIMD operation execution
    function automatic logic [63:0] execute_packed_simd_instruction(input instruction_if_t instr);
        // Unpack 64-bit into 8-bit, 16-bit, or 32-bit elements
        logic [7:0][7:0]   packed8_1, packed8_2, packed8_result;
        logic [3:0][15:0]  packed16_1, packed16_2, packed16_result;
        logic [1:0][31:0]  packed32_1, packed32_2, packed32_result;
        logic [63:0]       result;
        
        // Unpack operands
        for (int i = 0; i < 8; i++) begin
            packed8_1[i] = instr.rs1_data[i*8 +: 8];
            packed8_2[i] = instr.rs2_data[i*8 +: 8];
        end
        for (int i = 0; i < 4; i++) begin
            packed16_1[i] = instr.rs1_data[i*16 +: 16];
            packed16_2[i] = instr.rs2_data[i*16 +: 16];
        end
        for (int i = 0; i < 2; i++) begin
            packed32_1[i] = instr.rs1_data[i*32 +: 32];
            packed32_2[i] = instr.rs2_data[i*32 +: 32];
        end
        
        // Execute packed operation based on funct3
        case (instr.funct3)
            // Packed 8-bit operations
            3'b000: begin  // PADD8
                for (int i = 0; i < 8; i++) begin
                    packed8_result[i] = packed8_1[i] + packed8_2[i];
                end
            end
            3'b001: begin  // PSUB8
                for (int i = 0; i < 8; i++) begin
                    packed8_result[i] = packed8_1[i] - packed8_2[i];
                end
            end
            3'b010: begin  // PMAX8
                for (int i = 0; i < 8; i++) begin
                    packed8_result[i] = (packed8_1[i] > packed8_2[i]) ? packed8_1[i] : packed8_2[i];
                end
            end
            3'b011: begin  // PMIN8
                for (int i = 0; i < 8; i++) begin
                    packed8_result[i] = (packed8_1[i] < packed8_2[i]) ? packed8_1[i] : packed8_2[i];
                end
            end
            
            // Packed 16-bit operations
            3'b100: begin  // PADD16
                for (int i = 0; i < 4; i++) begin
                    packed16_result[i] = packed16_1[i] + packed16_2[i];
                end
            end
            3'b101: begin  // PSUB16
                for (int i = 0; i < 4; i++) begin
                    packed16_result[i] = packed16_1[i] - packed16_2[i];
                end
            end
            3'b110: begin  // PMUL16
                for (int i = 0; i < 4; i++) begin
                    packed16_result[i] = packed16_1[i] * packed16_2[i];
                end
            end
            3'b111: begin  // PDOT16 (dot product)
                logic [31:0] dot_sum = 0;
                for (int i = 0; i < 4; i++) begin
                    dot_sum = dot_sum + (packed16_1[i] * packed16_2[i]);
                end
                packed16_result[0] = dot_sum[15:0];
                packed16_result[1] = 0;
                packed16_result[2] = 0;
                packed16_result[3] = 0;
            end
        endcase
        
        // Pack result back into 64-bit
        for (int i = 0; i < 8; i++) begin
            result[i*8 +: 8] = packed8_result[i];
            if (i < 4) result[i*16 +: 16] = packed16_result[i];
            if (i < 2) result[i*32 +: 32] = packed32_result[i];
        end
        
        execute_packed_simd_instruction = result;
    endfunction
    
    // Override the base execution function
    assign base_result.result = execute_packed_simd_instruction(base_result.instr);
    
    // Output assignments
    assign result_o = base_result;

endmodule

