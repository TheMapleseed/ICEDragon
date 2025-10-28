// ICEDRAGON - FP4 Nibble-Based Matrix Execution Unit
// Optimized for 4-bit floating-point matrix operations
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module fp4_matrix_execution_unit #(
    parameter int unsigned TILE_ROWS = 8,        // Matrix tile rows
    parameter int unsigned TILE_COLS = 8,        // Matrix tile columns
    parameter int unsigned FP4_BITS = 4,         // 4-bit floating-point
    parameter int unsigned TILE_SIZE = TILE_ROWS * TILE_COLS,
    parameter int unsigned MATRIX_REGS = 4       // Number of matrix registers
) (
    input  logic                                    clk_i,
    input  logic                                    rst_ni,
    
    // Matrix instruction inputs
    input  logic [31:0]                             instr_i,
    input  logic [2:0]                             funct3_o,
    input  logic [6:0]                             funct7_o,
    input  logic [4:0]                             rs1_o,    // Matrix register 1
    input  logic [4:0]                             rs2_o,    // Matrix register 2
    input  logic [4:0]                             rd_o,     // Matrix destination register
    
    // Matrix register file (packed nibbles)
    input  logic [MATRIX_REGS-1:0][TILE_SIZE*FP4_BITS-1:0] matrix_reg_i,
    output logic [TILE_SIZE*FP4_BITS-1:0]                 matrix_rd_o,
    
    // Control
    input  logic                                       valid_i,
    output logic                                       ready_o,
    output logic                                       result_valid_o
);

    // FP4 format: 1 sign bit, 1 exp bit, 2 mantissa bits
    typedef struct packed {
        logic sign;
        logic [1:0] exp;
        logic [1:0] mant;
    } fp4_t;
    
    // Matrix tiles (unpacked from nibbles)
    fp4_t [TILE_ROWS-1:0][TILE_COLS-1:0] tile1, tile2, tile_result;
    logic [TILE_ROWS-1:0][TILE_COLS-1:0][FP4_BITS-1:0] tile1_raw, tile2_raw, tile_result_raw;
    
    // Unpack nibbles into FP4 format
    always_comb begin
        for (int i = 0; i < TILE_ROWS; i++) begin
            for (int j = 0; j < TILE_COLS; j++) begin
                logic [FP4_BITS-1:0] nibble = matrix_reg_i[rs1_o][(i*TILE_COLS+j)*FP4_BITS +: FP4_BITS];
                tile1[i][j] = fp4_t'{
                    sign: nibble[3],
                    exp: nibble[2:1],
                    mant: nibble[0:0],  // 2-bit mantissa
                    .mant: 2'b00  // Actually 1-bit mantissa with sign-magnitude
                };
                tile1_raw[i][j] = nibble;
                
                nibble = matrix_reg_i[rs2_o][(i*TILE_COLS+j)*FP4_BITS +: FP4_BITS];
                tile2[i][j] = fp4_t'{
                    sign: nibble[3],
                    exp: nibble[2:1],
                    mant: nibble[0:0]
                };
                tile2_raw[i][j] = nibble;
            end
        end
    end
    
    // FP4 quantize/dequantize functions
    function fp4_t quantize_fp32_to_fp4(input logic [31:0] fp32);
        logic sign = fp32[31];
        logic [7:0] exp = fp32[30:23];
        logic [22:0] mant = fp32[22:0];
        
        // Clip to FP4 range (4-bit)
        fp4_t result;
        result.sign = sign;
        
        // Map FP32 exponent to FP4 (1-bit exp)
        if (exp >= 127) result.exp = 2'b10;  // >0
        else if (exp >= 126) result.exp = 2'b01; // ~0
        else result.exp = 2'b00;  // <0
        
        // Take top mantissa bits for FP4
        result.mant = mant[22:21];  // 2-bit mantissa
        
        quantize_fp32_to_fp4 = result;
    endfunction
    
    function logic [31:0] dequantize_fp4_to_fp32(input fp4_t fp4);
        logic [31:0] result;
        logic [7:0] exp;
        logic [22:0] mant;
        
        result[31] = fp4.sign;
        
        // Map FP4 exponent to FP32
        case (fp4.exp)
            2'b10: exp = 8'd127;  // ~1.0
            2'b01: exp = 8'd126;  // ~0.5
            2'b00: exp = 8'd125;  // ~0.25
            default: exp = 8'd126;
        endcase
        
        result[30:23] = exp;
        result[22:0] = {fp4.mant, 21'b0};  // Expand 2-bit to 23-bit
        
        dequantize_fp4_to_fp32 = result;
    endfunction
    
    // FP4 matrix multiplication (naive, optimized for nibbles)
    always_comb begin
        case (funct7_o)
            // Matrix multiply: C = A × B
            7'b1000000: begin  // MMUL8 (8x8 matrix multiply)
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        logic [3:0] acc = 0;
                        for (int k = 0; k < TILE_COLS; k++) begin
                            // FP4 multiply (nibble-based)
                            logic [3:0] prod = tile1_raw[i][k] * tile2_raw[k][j];
                            acc = acc + prod;
                        end
                        tile_result_raw[i][j] = acc[3:0];  // Take only 4 bits
                    end
                end
            end
            
            // Matrix add: C = A + B
            7'b0000000: begin  // MADD8
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        tile_result_raw[i][j] = tile1_raw[i][j] + tile2_raw[i][j];
                    end
                end
            end
            
            // Matrix subtract: C = A - B
            7'b0000100: begin  // MSUB8
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        tile_result_raw[i][j] = tile1_raw[i][j] - tile2_raw[i][j];
                    end
                end
            end
            
            // Transpose: C = A'
            7'b1010000: begin  // MTRANS8
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        tile_result_raw[i][j] = tile1_raw[j][i];
                    end
                end
            end
            
            default: begin
                for (int i = 0; i < TILE_ROWS; i++) begin
                    for (int j = 0; j < TILE_COLS; j++) begin
                        tile_result_raw[i][j] = 0;
                    end
                end
            end
        endcase
    end
    
    // Pack result back into vector
    always_comb begin
        for (int i = 0; i < TILE_ROWS; i++) begin
            for (int j = 0; j < TILE_COLS; j++) begin
                matrix_rd_o[(i*TILE_COLS+j)*FP4_BITS +: FP4_BITS] = tile_result_raw[i][j];
            end
        end
    end
    
    // Pipeline stage
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            result_valid_o <= 1'b0;
        end else begin
            result_valid_o <= valid_i;
        end
    end
    
    assign ready_o = 1'b1;

endmodule

