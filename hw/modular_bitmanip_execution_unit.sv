// ICEDRAGON - Modular Bit-Manipulation Execution Unit
// Implements bit manipulation operations with standardized interface
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

`include "icedragon_interfaces_pkg.sv"

module modular_bitmanip_execution_unit #(
    parameter int unsigned XLEN = 64,
    parameter int unsigned MAX_INFLIGHT_OPS = 2,
    parameter module_config_t UNIT_CONFIG = '{module_id: 32'h0004, version: 32'h0001, capabilities: 32'h003F, max_throughput: 32'd4, max_latency: 32'd2, power_consumption: 32'd30, area_estimate: 32'd150}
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
        .THROUGHPUT_OPS_PER_CYCLE(4),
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
    
    // Bit manipulation operation execution
    function automatic logic [63:0] execute_bitmanip_instruction(input instruction_if_t instr);
        logic [63:0] result = 0;
        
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
        
        // Execute bit manipulation operation based on funct7 and funct3
        case ({instr.funct7, instr.funct3})
            // Count Leading Zeros (CLZ)
            {7'b0110000, 3'b001}: begin  // CLZ.W / CLZW
                if (XLEN == 32)
                    result = {32'b0, clz64({32'b0, instr.rs1_data[31:0]})};
                else
                    result = {56'b0, clz64(instr.rs1_data)};
            end
            
            // Count Trailing Zeros (CTZ)
            {7'b0110000, 3'b010}: begin  // CTZ.W / CTZW
                if (XLEN == 32)
                    result = {32'b0, ctz64({32'b0, instr.rs1_data[31:0]})};
                else
                    result = {56'b0, ctz64(instr.rs1_data)};
            end
            
            // Popcount
            {7'b0110000, 3'b011}: begin  // PCNT.W / PCNTW
                if (XLEN == 32)
                    result = {32'b0, popcount64({32'b0, instr.rs1_data[31:0]})};
                else
                    result = {56'b0, popcount64(instr.rs1_data)};
            end
            
            // Rotate Right (ROR)
            {7'b0110000, 3'b101}: begin  // ROR.W / RORW
                result = (instr.rs1_data >> instr.rs2_data[5:0]) | (instr.rs1_data << (XLEN - instr.rs2_data[5:0]));
            end
            
            // Rotate Left (ROL)
            {7'b0110000, 3'b100}: begin  // ROL.W / ROLW
                result = (instr.rs1_data << instr.rs2_data[5:0]) | (instr.rs1_data >> (XLEN - instr.rs2_data[5:0]));
            end
            
            // Byte Reverse
            {7'b01101000, 3'b101}: begin  // REV8
                result = {
                    instr.rs1_data[7:0], instr.rs1_data[15:8], instr.rs1_data[23:16], instr.rs1_data[31:24],
                    instr.rs1_data[39:32], instr.rs1_data[47:40], instr.rs1_data[55:48], instr.rs1_data[63:56]
                };
            end
            
            // Bit Extract (BEXT)
            {7'b0100000, 3'b110}: begin
                logic [63:0] extract_mask = (64'h1 << instr.rs2_data[5:0]);
                result = (instr.rs1_data & extract_mask) >> instr.rs2_data[5:0];
            end
            
            // Bit Field Place (BFP)
            {7'b0100100, 3'b111}: begin
                logic [5:0] pos = instr.rs2_data[5:0];
                logic [5:0] len = instr.rs2_data[11:6];
                logic [63:0] mask = ((64'h1 << len) - 1) << pos;
                result = (instr.rs1_data & ~mask) | (instr.rs2_data[63:0] & mask);
            end
            
            // Carry-less multiply (for crypto)
            {7'b0000001, 3'b100}: begin  // CLMUL
                result = instr.rs1_data ^ (instr.rs1_data << 1) ^ (instr.rs1_data << 2) ^ (instr.rs1_data << 7);
            end
            
            default: result = 0;
        endcase
        
        execute_bitmanip_instruction = result;
    endfunction
    
    // Override the base execution function
    assign base_result.result = execute_bitmanip_instruction(base_result.instr);
    
    // Output assignments
    assign result_o = base_result;

endmodule

