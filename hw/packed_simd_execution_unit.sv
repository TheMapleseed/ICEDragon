// ICEDRAGON - Packed SIMD Execution Unit (Custom Extension)
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module packed_simd_execution_unit #(
    parameter int unsigned XLEN = 64
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Packed SIMD instruction inputs
    input  logic [31:0]             instr_i,
    input  logic [XLEN-1:0]        rs1_i,
    input  logic [XLEN-1:0]        rs2_i,
    input  logic [2:0]             funct3_o,
    
    // Result
    output logic [XLEN-1:0]        rd_o,
    
    // Control
    input  logic                    valid_i,
    output logic                    ready_o
);

    // Unpack 64-bit into 8-bit, 16-bit, or 32-bit elements
    logic [7:0][7:0]   packed8_1, packed8_2, packed8_result;
    logic [3:0][15:0]  packed16_1, packed16_2, packed16_result;
    logic [1:0][31:0]  packed32_1, packed32_2, packed32_result;
    
    // Unpack
    always_comb begin
        for (int i = 0; i < 8; i++) begin
            packed8_1[i] = rs1_i[i*8 +: 8];
            packed8_2[i] = rs2_i[i*8 +: 8];
        end
        for (int i = 0; i < 4; i++) begin
            packed16_1[i] = rs1_i[i*16 +: 16];
            packed16_2[i] = rs2_i[i*16 +: 16];
        end
        for (int i = 0; i < 2; i++) begin
            packed32_1[i] = rs1_i[i*32 +: 32];
            packed32_2[i] = rs2_i[i*32 +: 32];
        end
    end
    
    // Packed operations based on instruction type
    always_comb begin
        case (instr_i[14:12])  // funct3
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
    end
    
    // Pack result
    always_comb begin
        for (int i = 0; i < 8; i++) begin
            rd_o[i*8 +: 8] = packed8_result[i];
            if (i < 4) rd_o[i*16 +: 16] = packed16_result[i];
            if (i < 2) rd_o[i*32 +: 32] = packed32_result[i];
        end
    end
    
    assign ready_o = 1'b1;

endmodule

