// ICEDRAGON - Vector/SIMD Execution Unit (RISC-V V Extension)
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module vector_execution_unit #(
    parameter int unsigned VLEN = 512,       // Vector length in bits
    parameter int unsigned ELEN = 64,        // Element length: 8, 16, 32, 64
    parameter int unsigned SLEN = VLEN,      // SEW: Standard element width
    parameter int unsigned VL = 8            // Vector length: 8 elements default
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Vector instruction inputs
    input  logic [31:0]             instr_i,
    input  logic [4:0]              rs1_o,
    input  logic [4:0]              rs2_o,
    input  logic [4:0]              rd_o,
    input  logic [2:0]              funct3_o,
    input  logic [6:0]              funct7_o,
    
    // Vector register file interface
    input  logic [VLEN-1:0]         vrs1_i,
    input  logic [VLEN-1:0]         vrs2_i,
    input  logic [VLEN-1:0]         vrs3_i,
    output logic [VLEN-1:0]         vrd_o,
    
    // Control
    input  logic                    valid_i,
    output logic                    ready_o,
    output logic                    result_valid_o
);

    // Internal pipeline registers
    logic [VLEN-1:0] vrs1_q, vrs2_q, vrs3_q;
    logic [4:0] rd_q;
    logic [6:0] funct7_q;
    
    // Result and ready signals
    logic [VLEN-1:0] result;
    logic ready;
    
    // Vector element arrays
    logic [VL-1:0][ELEN-1:0] elem1, elem2, elem3, elem_result;
    
    // Unpack vectors into elements
    always_comb begin
        for (int i = 0; i < VL; i++) begin
            elem1[i] = vrs1_q[i*ELEN +: ELEN];
            elem2[i] = vrs2_q[i*ELEN +: ELEN];
            elem3[i] = vrs3_q[i*ELEN +: ELEN];
        end
    end
    
    // Vector operation based on funct7
    always_comb begin
        case (funct7_q)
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
    end
    
    // Pack result back into vector
    always_comb begin
        for (int i = 0; i < VL; i++) begin
            result[i*ELEN +: ELEN] = elem_result[i];
        end
        // Zero-extend if necessary
        for (int i = VL; i < VLEN/ELEN; i++) begin
            result[i*ELEN +: ELEN] = 0;
        end
    end
    
    // Pipeline stage
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            vrs1_q <= '0;
            vrs2_q <= '0;
            vrs3_q <= '0;
            rd_q <= '0;
            funct7_q <= '0;
            result_valid_o <= 1'b0;
        end else begin
            if (valid_i) begin
                vrs1_q <= vrs1_i;
                vrs2_q <= vrs2_i;
                vrs3_q <= vrs3_i;
                rd_q <= rd_o;
                funct7_q <= funct7_o;
                result_valid_o <= 1'b1;
            end else begin
                result_valid_o <= 1'b0;
            end
        end
    end
    
    assign vrd_o = result;
    assign ready_o = ready;

endmodule

