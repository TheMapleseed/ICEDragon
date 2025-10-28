// ICEDRAGON - Enhanced Instruction Decoder with Advanced Extensions
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module enhanced_instruction_decoder (
    input  logic [31:0]              instruction_i,
    
    // Decoded instruction fields
    output logic [6:0]               opcode_o,
    output logic [4:0]               rd_o,
    output logic [2:0]               funct3_o,
    output logic [4:0]               rs1_o,
    output logic [4:0]               rs2_o,
    output logic [4:0]               rs3_o,
    output logic [6:0]               funct7_o,
    output logic [11:0]             imm_i_o,
    output logic [19:0]             imm_u_o,
    output logic [19:0]             imm_s_o,
    output logic [19:0]             imm_b_o,
    output logic [19:0]             imm_j_o,
    
    // Instruction type detection
    output logic                     is_r_type_o,
    output logic                     is_i_type_o,
    output logic                     is_s_type_o,
    output logic                     is_b_type_o,
    output logic                     is_u_type_o,
    output logic                     is_j_type_o,
    
    // Extension detection
    output logic                     is_vector_o,      // V extension
    output logic                     is_bitmanip_o,    // B extension
    output logic                     is_packed_simd_o, // Custom packed SIMD
    output logic                     is_crypto_o,     // K extension
    output logic                     is_prefetch_o,   // Memory prefetch
    output logic                     is_atomic_o,    // A extension enhanced
    output logic                     is_fp_enhanced_o, // F/D extensions enhanced
    output logic                     is_cache_mgmt_o  // Cache management
);

    // Extract instruction fields
    assign opcode_o = instruction_i[6:0];
    assign rd_o = instruction_i[11:7];
    assign funct3_o = instruction_i[14:12];
    assign rs1_o = instruction_i[19:15];
    assign rs2_o = instruction_i[24:20];
    assign rs3_o = instruction_i[31:27];
    assign funct7_o = instruction_i[31:25];
    
    // Extract immediate fields
    assign imm_i_o = instruction_i[31:20];
    assign imm_u_o = instruction_i[31:12];
    assign imm_s_o = {instruction_i[31:25], instruction_i[11:7]};
    assign imm_b_o = {instruction_i[31], instruction_i[7], instruction_i[30:25], instruction_i[11:8], 1'b0};
    assign imm_j_o = {instruction_i[31], instruction_i[19:12], instruction_i[20], instruction_i[30:21], 1'b0};
    
    // Instruction type detection
    assign is_r_type_o = (opcode_o == 7'b0110011) || // R-type ALU
                         (opcode_o == 7'b1010011);   // R-type FP
    assign is_i_type_o = (opcode_o == 7'b0000011) || // Load
                         (opcode_o == 7'b0010011) || // I-type ALU
                         (opcode_o == 7'b1100111) || // JALR
                         (opcode_o == 7'b1110011) || // SYSTEM
                         (opcode_o == 7'b0000111);   // Custom I-type
    assign is_s_type_o = (opcode_o == 7'b0100011);   // Store
    assign is_b_type_o = (opcode_o == 7'b1100011);   // Branch
    assign is_u_type_o = (opcode_o == 7'b0110111) || // LUI
                         (opcode_o == 7'b0010111);   // AUIPC
    assign is_j_type_o = (opcode_o == 7'b1101111);   // JAL
    
    // Vector extension (RISC-V V) detection
    // Opcode: 101xxxx (vector instructions)
    assign is_vector_o = (opcode_o[6:4] == 3'b101) ||
                         (opcode_o == 7'b0100111);  // Vector load/store
    
    // Bit-manipulation extension (RISC-V B) detection
    // Custom opcode: 0110111 with funct3 = 101 (CLZ, CTZ, etc.)
    assign is_bitmanip_o = (opcode_o == 7'b0110011 && 
                            (funct3_o == 3'b101 || funct3_o == 3'b110 || funct3_o == 3'b111)) ||
                           (opcode_o == 7'b0010011 && funct7_o[6:3] == 4'b0110); // BEXT, BCLR, etc.
    
    // Packed SIMD detection (Custom extension)
    // Opcode: 1111011 (custom opcode for packed SIMD)
    assign is_packed_simd_o = (opcode_o == 7'b1111011);
    
    // Cryptographic extension (RISC-V K) detection
    // Opcode: 0011011 (custom for crypto)
    assign is_crypto_o = (opcode_o == 7'b0011011);
    
    // Memory prefetch detection (Custom)
    // Opcode: 0000111 (custom prefetch instructions)
    assign is_prefetch_o = (opcode_o == 7'b0000111 && 
                           (funct3_o >= 3'b100 && funct3_o <= 3'b111));
    
    // Atomic extension enhanced detection
    assign is_atomic_o = (opcode_o == 7'b0101111); // AMO instructions
    
    // Floating-point enhanced detection
    assign is_fp_enhanced_o = (opcode_o == 7'b1000011) || // FMA
                              (opcode_o == 7'b1010011);  // FP arithmetic
    
    // Cache management detection (Custom)
    // Opcode: 0001111 with custom funct3
    assign is_cache_mgmt_o = (opcode_o == 7'b0001111 && funct3_o == 3'b101);

endmodule

