// ICEDRAGON - Modular FP4 Matrix Execution Unit
// Implements FP4 matrix operations with standardized interface
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module modular_fp4_matrix_execution_unit #(
    parameter int unsigned TILE_ROWS = 8,        // Matrix tile rows
    parameter int unsigned TILE_COLS = 8,        // Matrix tile columns
    parameter int unsigned FP4_BITS = 4,         // 4-bit floating-point
    parameter int unsigned TILE_SIZE = TILE_ROWS * TILE_COLS,
    parameter int unsigned MATRIX_REGS = 8,      // Number of matrix registers
    parameter int unsigned MAX_INFLIGHT_OPS = 1,
    parameter module_config_t UNIT_CONFIG = '{module_id: 32'h0002, version: 32'h0001, capabilities: 32'h003F, max_throughput: 32'd64, max_latency: 32'd5, power_consumption: 32'd200, area_estimate: 32'd1000}
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Standardized instruction interface
    input  instruction_if_t         instr_i,
    output matrix_execution_if_t    result_o,
    
    // Module control
    input  logic                    enable_i,
    input  logic                    reset_unit_i,
    output module_status_t         status_o,
    
    // Performance monitoring
    output performance_monitor_if_t perf_o
);

    // Matrix register file (nibble-packed)
    logic [MATRIX_REGS-1:0][TILE_SIZE*FP4_BITS-1:0] matrix_regs;
    
    // Internal execution unit using base class
    execution_unit_if_t base_result;
    
    execution_unit_base #(
        .UNIT_ID(UNIT_CONFIG.module_id),
        .LATENCY_CYCLES(5),
        .THROUGHPUT_OPS_PER_CYCLE(64),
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
    
    // FP4 matrix operation execution
    function automatic logic [63:0] execute_matrix_instruction(input instruction_if_t instr);
        logic [TILE_SIZE*FP4_BITS-1:0] tile1, tile2, tile_result;
        logic [TILE_ROWS-1:0][TILE_COLS-1:0][FP4_BITS-1:0] tile1_unpacked, tile2_unpacked, tile_result_unpacked;
        
        // Get matrix operands
        tile1 = matrix_regs[instr.rs1_addr[2:0]];
        tile2 = matrix_regs[instr.rs2_addr[2:0]];
        
        // Unpack tiles
        for (int i = 0; i < TILE_ROWS; i++) begin
            for (int j = 0; j < TILE_COLS; j++) begin
                tile1_unpacked[i][j] = tile1[(i*TILE_COLS+j)*FP4_BITS +: FP4_BITS];
                tile2_unpacked[i][j] = tile2[(i*TILE_COLS+j)*FP4_BITS +: FP4_BITS];
            end
        end
        
        // Execute matrix operation based on funct7
        case (instr.funct7)
            // Matrix multiply: C = A × B
            7'b1000000: begin  // MMUL8 (8x8 matrix multiply)
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        logic [3:0] acc = 0;
                        for (int k = 0; k < TILE_COLS; k++) begin
                            // FP4 multiply (nibble-based)
                            logic [3:0] prod = tile1_unpacked[i][k] * tile2_unpacked[k][j];
                            acc = acc + prod;
                        end
                        tile_result_unpacked[i][j] = acc[3:0];  // Take only 4 bits
                    end
                end
            end
            
            // Matrix add: C = A + B
            7'b0000000: begin  // MADD8
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        tile_result_unpacked[i][j] = tile1_unpacked[i][j] + tile2_unpacked[i][j];
                    end
                end
            end
            
            // Matrix subtract: C = A - B
            7'b0000100: begin  // MSUB8
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        tile_result_unpacked[i][j] = tile1_unpacked[i][j] - tile2_unpacked[i][j];
                    end
                end
            end
            
            // Transpose: C = A'
            7'b1010000: begin  // MTRANS8
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        tile_result_unpacked[i][j] = tile1_unpacked[j][i];
                    end
                end
            end
            
            default: begin
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        tile_result_unpacked[i][j] = 0;
                    end
                end
            end
        endcase
        
        // Pack result back into vector
        for (int i = 0; i < TILE_ROWS; i++) begin
            for (int j = 0; j < TILE_COLS; j++) begin
                tile_result[(i*TILE_COLS+j)*FP4_BITS +: FP4_BITS] = tile_result_unpacked[i][j];
            end
        end
        
        // Store result in matrix register
        matrix_regs[instr.rd_addr[2:0]] = tile_result;
        
        // Return scalar result (first element)
        execute_matrix_instruction = {60'h0, tile_result_unpacked[0][0]};
    endfunction
    
    // Override the base execution function
    assign base_result.result = execute_matrix_instruction(base_result.instr);
    
    // Matrix-specific outputs
    assign result_o.instr = base_result.instr;
    assign result_o.matrix_result = matrix_regs[base_result.instr.rd_addr[2:0]];
    assign result_o.result_valid = base_result.result_valid;
    assign result_o.ready = base_result.ready;
    assign result_o.matrix_size = 3'b001;  // 8x8
    assign result_o.precision = 2'b00;     // FP4

endmodule

