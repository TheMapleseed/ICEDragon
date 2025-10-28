// ICEDRAGON - Matrix Register File for FP4 Tiles
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module matrix_register_file #(
    parameter int unsigned NUM_MATRIX_REGS = 8,    // Number of matrix registers
    parameter int unsigned TILE_SIZE = 64,          // 8x8 tiles = 64 nibbles
    parameter int unsigned FP4_BITS = 4            // 4-bit FP4 format
) (
    input  logic                                    clk_i,
    input  logic                                    rst_ni,
    
    // Read ports
    input  logic [2:0]                             rd_addr_i [NUM_MATRIX_REGS-1:0],
    output logic [TILE_SIZE*FP4_BITS-1:0]          rd_data_o [NUM_MATRIX_REGS-1:0],
    
    // Write port
    input  logic [2:0]                             wr_addr_i,
    input  logic [TILE_SIZE*FP4_BITS-1:0]          wr_data_i,
    input  logic                                    wr_en_i,
    
    // Load from regular registers (FP32 -> FP4 packing)
    input  logic [63:0]                             scalar_data_i [8-1:0],  // 8 FP32 values
    input  logic                                    load_en_i,
    input  logic [2:0]                             load_reg_i
);

    // Matrix register storage (nibble-packed)
    logic [NUM_MATRIX_REGS-1:0][TILE_SIZE*FP4_BITS-1:0] matrix_regs;
    
    // Read operation
    always_comb begin
        for (int i = 0; i < NUM_MATRIX_REGS; i++) begin
            rd_data_o[i] = matrix_regs[rd_addr_i[i]];
        end
    end
    
    // Write operation
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < NUM_MATRIX_REGS; i++) begin
                matrix_regs[i] <= '0;
            end
        end else begin
            if (wr_en_i) begin
                matrix_regs[wr_addr_i] <= wr_data_i;
            end
            
            // Load from scalar registers (quantize FP32 to FP4)
            if (load_en_i) begin
                for (int i = 0; i < 8; i++) begin  // 8 FP32 values → 64 nibbles
                    // Quantize: FP32 → FP4 (simple quantization)
                    logic [31:0] fp32 = scalar_data_i[i];
                    logic [FP4_BITS-1:0] fp4_nibble;
                    
                    // Sign bit
                    fp4_nibble[3] = fp32[31];
                    
                    // Exponent (1 bit from 8-bit FP32 exp)
                    fp4_nibble[2:1] = {fp32[30], fp32[29]};
                    
                    // Mantissa (1 bit from 23-bit FP32 mant)
                    fp4_nibble[0] = fp32[23];
                    
                    matrix_regs[load_reg_i][i*FP4_BITS +: FP4_BITS] <= fp4_nibble;
                end
            end
        end
    end

endmodule

