// ICEDRAGON - FP4 Quantization and Dequantization
// Optimized for 4-bit floating-point operations
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module fp4_quantizer (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Quantize: FP32 → FP4
    input  logic [31:0]            fp32_i,
    input  logic                   quantize_en_i,
    output logic [3:0]             fp4_o,
    output logic                   quantize_ready_o,
    
    // Dequantize: FP4 → FP32
    input  logic [3:0]              fp4_i,
    input  logic                   dequantize_en_i,
    output logic [31:0]            fp32_o,
    output logic                   dequantize_ready_o
);

    // FP4 format: [sign:1][exp:2][mant:1] or [sign:1][exp:1][mant:2]
    // Using simpler format: [sign:1][exp:1][mant:2]
    
    // Quantize FP32 to FP4
    always_comb begin
        if (quantize_en_i) begin
            logic sign = fp32_i[31];
            logic [7:0] exp32 = fp32_i[30:23];
            logic [22:0] mant32 = fp32_i[22:0];
            
            // Zero case
            if (exp32 == 0 && mant32 == 0) begin
                fp4_o = {sign, 3'b000};
            end
            // Subnormal case → map to minimum FP4 value
            else if (exp32 == 0) begin
                fp4_o = {sign, 3'b001};
            end
            // Normal case
            else begin
                // Map 8-bit exponent to 1-bit exponent
                logic [2:0] exp4 = (exp32 >= 127) ? 3'b010 : 3'b001;
                
                // Take top 2 bits of mantissa
                logic [1:0] mant4 = mant32[22:21];
                
                fp4_o = {sign, exp4, mant4};
            end
        end else begin
            fp4_o = '0;
        end
    end
    
    // Dequantize FP4 to FP32
    always_comb begin
        if (dequantize_en_i) begin
            logic sign = fp4_i[3];
            logic [2:0] exp_mant = fp4_i[2:0];
            
            fp32_o[31] = sign;
            
            // Map FP4 to FP32
            if (exp_mant == 3'b000) begin
                // Zero
                fp32_o[30:0] = 31'b0;
            end else begin
                // Map 1-bit exponent + 2-bit mantissa
                logic [7:0] exp32 = 8'd126 + exp_mant[2];
                logic [22:0] mant32 = {exp_mant[1:0], 21'b0};
                
                fp32_o[30:23] = exp32;
                fp32_o[22:0] = mant32;
            end
        end else begin
            fp32_o = '0;
        end
    end
    
    assign quantize_ready_o = quantize_en_i;
    assign dequantize_ready_o = dequantize_en_i;

endmodule

