// ICEDRAGON - Bit Manipulation Execution Unit (RISC-V B Extension)
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module bitmanip_execution_unit #(
    parameter int unsigned XLEN = 64
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Bit manipulation instruction inputs
    input  logic [31:0]             instr_i,
    input  logic [XLEN-1:0]        rs1_i,
    input  logic [XLEN-1:0]        rs2_i,
    input  logic [2:0]             funct3_o,
    input  logic [6:0]             funct7_o,
    
    // Result
    output logic [XLEN-1:0]        rd_o,
    
    // Control
    input  logic                    valid_i,
    output logic                    ready_o
);

    // Count leading zeros (CLZ)
    function automatic logic [6:0] clz64(input logic [63:0] x);
        int i;
        clz64 = 64;
        for (i = 63; i >= 0; i--) begin
            if (x[i]) begin
                clz64 = 63 - i;
                break;
            end
        end
    endfunction
    
    // Count trailing zeros (CTZ)
    function automatic logic [6:0] ctz64(input logic [63:0] x);
        int i;
        ctz64 = 64;
        for (i = 0; i < 64; i++) begin
            if (x[i]) begin
                ctz64 = i;
                break;
            end
        end
    endfunction
    
    // Popcount (count set bits)
    function automatic logic [7:0] popcount64(input logic [63:0] x);
        popcount64 = 0;
        for (int i = 0; i < 64; i++) begin
            if (x[i]) popcount64 = popcount64 + 1;
        end
    endfunction
    
    // Bit manipulation operations
    always_comb begin
        rd_o = 0;
        
        case ({funct7_o, funct3_o})
            // Count Leading Zeros (CLZ)
            {7'b0110000, 3'b001}: begin  // CLZ.W / CLZW
                if (XLEN == 32)
                    rd_o = {32'b0, clz64({32'b0, rs1_i[31:0]})};
                else
                    rd_o = {56'b0, clz64(rs1_i)};
            end
            
            // Count Trailing Zeros (CTZ)
            {7'b0110000, 3'b010}: begin  // CTZ.W / CTZW
                if (XLEN == 32)
                    rd_o = {32'b0, ctz64({32'b0, rs1_i[31:0]})};
                else
                    rd_o = {56'b0, ctz64(rs1_i)};
            end
            
            // Popcount
            {7'b0110000, 3'b011}: begin  // PCNT.W / PCNTW
                if (XLEN == 32)
                    rd_o = {32'b0, popcount64({32'b0, rs1_i[31:0]})};
                else
                    rd_o = {56'b0, popcount64(rs1_i)};
            end
            
            // Rotate Right (ROR)
            {7'b0110000, 3'b101}: begin  // ROR.W / RORW
                rd_o = (rs1_i >> rs2_i[5:0]) | (rs1_i << (XLEN - rs2_i[5:0]));
            end
            
            // Rotate Left (ROL)
            {7'b0110000, 3'b100}: begin  // ROL.W / ROLW
                rd_o = (rs1_i << rs2_i[5:0]) | (rs1_i >> (XLEN - rs2_i[5:0]));
            end
            
            // Byte Reverse
            {7'b01101000, 3'b101}: begin  // REV8
                rd_o = {
                    rs1_i[7:0], rs1_i[15:8], rs1_i[23:16], rs1_i[31:24],
                    rs1_i[39:32], rs1_i[47:40], rs1_i[55:48], rs1_i[63:56]
                };
            end
            
            // Bit Extract (BEXT)
            {7'b0100000, 3'b110}: begin
                logic [63:0] extract_mask = (64'h1 << rs2_i[5:0]);
                rd_o = (rs1_i & extract_mask) >> rs2_i[5:0];
            end
            
            // Bit Field Place (BFP)
            {7'b0100100, 3'b111}: begin
                logic [5:0] pos = rs2_i[5:0];
                logic [5:0] len = rs2_i[11:6];
                logic [63:0] mask = ((64'h1 << len) - 1) << pos;
                rd_o = (rs1_i & ~mask) | (rs2_i[63:0] & mask);
            end
            
            // Carry-less multiply (for crypto)
            {7'b0000001, 3'b100}: begin  // CLMUL
                rd_o = rs1_i ^ (rs1_i << 1) ^ (rs1_i << 2) ^ (rs1_i << 7);
            end
            
            default: rd_o = 0;
        endcase
    end
    
    assign ready_o = 1'b1;

endmodule

