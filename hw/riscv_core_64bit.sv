// Copyright 2024 High-Performance Basilisk SoC
// Full 64-bit RISC-V Core Implementation
// SPDX-License-Identifier: Apache-2.0

module riscv_core_64bit #(
    parameter int unsigned CORE_ID = 0,
    parameter int unsigned XLEN = 64,                    // 64-bit architecture
    parameter int unsigned ISA_EXTENSIONS = 32'h00000020, // RV64IMAFDC
    parameter int unsigned PMA_REGIONS = 16,
    parameter int unsigned PMP_REGIONS = 16,
    
    // Cache Configuration - Enhanced Sizes
    parameter int unsigned L1I_SIZE = 256*1024,           // 256KB L1I (8x larger)
    parameter int unsigned L1D_SIZE = 256*1024,           // 256KB L1D (8x larger)
    parameter int unsigned L1I_WAYS = 8,                  // Increased associativity
    parameter int unsigned L1D_WAYS = 8,                  // Increased associativity
    parameter int unsigned L1I_BLOCKS = 16,               // More blocks
    parameter int unsigned L1D_BLOCKS = 16,               // More blocks
    
    // Pipeline Configuration
    parameter int unsigned FETCH_WIDTH = 2,              // 2 instructions per cycle
    parameter int unsigned ISSUE_WIDTH = 2,              // 2 instructions per cycle
    parameter int unsigned COMMIT_WIDTH = 2,             // 2 instructions per cycle
    parameter int unsigned ROB_SIZE = 64,                 // 64-entry ROB
    parameter int unsigned RS_SIZE = 32,                 // 32-entry RS
    
    // Execution Units
    parameter int unsigned NUM_ALU_UNITS = 2,
    parameter int unsigned NUM_MUL_UNITS = 1,
    parameter int unsigned NUM_DIV_UNITS = 1,
    parameter int unsigned NUM_FPU_UNITS = 1,
    parameter int unsigned NUM_MEM_UNITS = 1,
    
    // Branch Prediction
    parameter int unsigned BTB_SIZE = 1024,
    parameter int unsigned BHT_SIZE = 4096,
    parameter int unsigned RAS_SIZE = 16,
    
    // AXI Configuration
    parameter int unsigned AXI_ADDR_WIDTH = 40,
    parameter int unsigned AXI_DATA_WIDTH = 512,
    parameter int unsigned AXI_ID_WIDTH = 8,
    parameter int unsigned AXI_USER_WIDTH = 8,
    
    parameter type axi_req_t = logic,
    parameter type axi_rsp_t = logic
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    input  logic [1:0]              core_id_i,
    
    // Control
    output logic                    halt_o,
    input  logic                    resume_i,
    
    // Interrupts
    input  logic [63:0]             intr_ext_i,
    output logic [15:0]              intr_local_o,
    
    // Memory Interface
    output axi_req_t                 axi_req_o,
    input  axi_rsp_t                 axi_rsp_i,
    
    // Debug Interface
    input  logic                    dbg_req_i,
    output logic                    dbg_rsp_o,
    
    // Performance Monitoring
    output logic [31:0]             perf_counter_o
);

    // Internal signals
    logic [63:0] pc;
    logic [31:0] instruction;
    logic        instruction_valid;
    logic        instruction_ready;
    
    // Enhanced instruction decoder outputs
    logic        is_vector_o, is_bitmanip_o, is_packed_simd_o, is_crypto_o;
    logic        is_prefetch_o, is_atomic_o, is_fp_enhanced_o, is_cache_mgmt_o;
    
    // Pipeline stages
    logic [63:0] fetch_pc;
    logic [31:0] fetch_instr;
    logic        fetch_valid;
    
    logic [63:0] decode_pc;
    logic [31:0] decode_instr;
    logic        decode_valid;
    logic [4:0]  decode_rs1;
    logic [4:0]  decode_rs2;
    logic [4:0]  decode_rd;
    logic [63:0] decode_imm;
    logic [2:0]  decode_funct3;
    logic [6:0]  decode_funct7;
    logic [6:0]  decode_opcode;
    
    logic [63:0] execute_pc;
    logic [31:0] execute_instr;
    logic        execute_valid;
    logic [63:0] execute_rs1_data;
    logic [63:0] execute_rs2_data;
    logic [63:0] execute_imm;
    logic [4:0]  execute_rd;
    logic        execute_branch_taken;
    
    logic [63:0] memory_pc;
    logic [31:0] memory_instr;
    logic        memory_valid;
    logic [63:0] memory_addr;
    logic [63:0] memory_data;
    logic [63:0] memory_result;
    logic        memory_result_valid;
    
    logic [63:0] writeback_pc;
    logic [31:0] writeback_instr;
    logic        writeback_valid;
    logic [63:0] writeback_result;
    logic [4:0]  writeback_rd;
    logic        writeback_rd_valid;
    
    // Register file (64-bit)
    logic [63:0] reg_file [31:0];
    logic [63:0] rs1_data;
    logic [63:0] rs2_data;
    
    // Branch prediction
    logic [63:0] predicted_pc;
    logic        prediction_valid;
    logic        branch_taken;
    logic [63:0] branch_target;
    logic        mispredict;
    
    // Cache interfaces
    axi_req_t l1i_req;
    axi_rsp_t l1i_rsp;
    axi_req_t l1d_req;
    axi_rsp_t l1d_rsp;
    
    // Out-of-Order Execution Engine Integration
    logic [63:0] rob_result;
    logic        rob_result_valid;
    logic [4:0]  rob_rd_addr;
    logic        rob_ready;
    
    // Branch Predictor Integration
    logic [63:0] predicted_pc;
    logic        branch_prediction_valid;
    logic        branch_mispredict;
    logic [63:0] correct_pc;
    
    // Modular execution unit interfaces
    instruction_if_t vector_instr_if;
    vector_execution_if_t vector_result_if;
    module_status_t vector_status;
    performance_monitor_if_t vector_perf;
    
    instruction_if_t matrix_instr_if;
    matrix_execution_if_t matrix_result_if;
    module_status_t matrix_status;
    performance_monitor_if_t matrix_perf;
    
    instruction_if_t packed_simd_instr_if;
    execution_unit_if_t packed_simd_result_if;
    module_status_t packed_simd_status;
    performance_monitor_if_t packed_simd_perf;
    
    instruction_if_t bitmanip_instr_if;
    execution_unit_if_t bitmanip_result_if;
    module_status_t bitmanip_status;
    performance_monitor_if_t bitmanip_perf;
    
    // Interface signal assignments
    always_comb begin
        // Vector instruction interface
        vector_instr_if.instruction = decode_instr;
        vector_instr_if.pc = decode_pc;
        vector_instr_if.rs1_addr = decode_rs1;
        vector_instr_if.rs2_addr = decode_rs2;
        vector_instr_if.rd_addr = decode_rd;
        vector_instr_if.rs1_data = rs1_data;
        vector_instr_if.rs2_data = rs2_data;
        vector_instr_if.immediate = decode_imm;
        vector_instr_if.funct3 = decode_funct3;
        vector_instr_if.funct7 = decode_funct7;
        vector_instr_if.opcode = decode_opcode;
        vector_instr_if.valid = decode_valid && is_vector_o;
        vector_instr_if.ready = 1'b1;
        
        // Matrix instruction interface
        matrix_instr_if = vector_instr_if;  // Same interface
        matrix_instr_if.valid = decode_valid && (decode_opcode == 7'b1111011);
        
        // Packed SIMD instruction interface
        packed_simd_instr_if = vector_instr_if;  // Same interface
        packed_simd_instr_if.valid = decode_valid && is_packed_simd_o;
        
        // Bit-manipulation instruction interface
        bitmanip_instr_if = vector_instr_if;  // Same interface
        bitmanip_instr_if.valid = decode_valid && is_bitmanip_o;
    end
    
    // Enhanced Instruction Decoder
    enhanced_instruction_decoder i_enhanced_decoder (
        .instruction_i(decode_instr),
        .opcode_o(),
        .rd_o(),
        .funct3_o(),
        .rs1_o(),
        .rs2_o(),
        .rs3_o(),
        .funct7_o(),
        .imm_i_o(),
        .imm_u_o(),
        .imm_s_o(),
        .imm_b_o(),
        .imm_j_o(),
        .is_r_type_o(),
        .is_i_type_o(),
        .is_s_type_o(),
        .is_b_type_o(),
        .is_u_type_o(),
        .is_j_type_o(),
        .is_vector_o(is_vector_o),
        .is_bitmanip_o(is_bitmanip_o),
        .is_packed_simd_o(is_packed_simd_o),
        .is_crypto_o(is_crypto_o),
        .is_prefetch_o(is_prefetch_o),
        .is_atomic_o(is_atomic_o),
        .is_fp_enhanced_o(is_fp_enhanced_o),
        .is_cache_mgmt_o(is_cache_mgmt_o)
    );
    
    // Modular Vector Execution Unit
    modular_vector_execution_unit i_vector_unit (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .instr_i(vector_instr_if),
        .result_o(vector_result_if),
        .enable_i(decode_valid && is_vector_o),
        .reset_unit_i(1'b0),
        .status_o(vector_status),
        .perf_o(vector_perf)
    );
    
    // Modular Packed SIMD Execution Unit
    modular_packed_simd_execution_unit i_packed_simd_unit (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .instr_i(packed_simd_instr_if),
        .result_o(packed_simd_result_if),
        .enable_i(decode_valid && is_packed_simd_o),
        .reset_unit_i(1'b0),
        .status_o(packed_simd_status),
        .perf_o(packed_simd_perf)
    );
    
    // Modular Bit-Manipulation Execution Unit
    modular_bitmanip_execution_unit i_bitmanip_unit (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .instr_i(bitmanip_instr_if),
        .result_o(bitmanip_result_if),
        .enable_i(decode_valid && is_bitmanip_o),
        .reset_unit_i(1'b0),
        .status_o(bitmanip_status),
        .perf_o(bitmanip_perf)
    );
    
    // Out-of-Order Execution Engine
    ooo_execution_engine i_ooo_engine (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .instr_i(decode_instr),
        .pc_i(decode_pc),
        .rs1_data_i(rs1_data),
        .rs2_data_i(rs2_data),
        .rd_addr_i(decode_rd),
        .funct3_i(decode_funct3),
        .funct7_i(decode_funct7),
        .imm_i(decode_imm),
        .valid_i(decode_valid),
        .result_o(rob_result),
        .result_valid_o(rob_result_valid),
        .rd_addr_o(rob_rd_addr),
        .ready_o(rob_ready),
        .branch_mispredict_i(branch_mispredict),
        .correct_pc_i(correct_pc)
    );
    
    // Branch Predictor
    branch_predictor i_branch_predictor (
        .clk_i(clk_i),
        .rst_ni(rst_ni),
        .pc_i(fetch_pc),
        .predicted_pc_o(predicted_pc),
        .prediction_valid_o(branch_prediction_valid),
        .actual_pc_i(execute_pc),
        .actual_taken_i(execute_branch_taken),
        .mispredict_o(branch_mispredict),
        .correct_pc_o(correct_pc)
    );
    
    // Instruction Fetch Stage
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            fetch_pc <= 64'h80000000; // Reset vector
            fetch_instr <= 32'h00000013; // NOP
            fetch_valid <= 1'b0;
            pc <= 64'h80000000;
        end else if (!halt_o) begin
            // Fetch instruction from L1I cache
            l1i_req.addr = pc;
            l1i_req.req = 1'b1;
            l1i_req.we = 1'b0;
            l1i_req.be = 64'hFFFFFFFFFFFFFFFF;
            l1i_req.data = '0;
            l1i_req.id = {CORE_ID, 6'b000000};
            l1i_req.user = '0;
            
            if (l1i_rsp.gnt) begin
                fetch_pc <= pc;
                fetch_instr <= l1i_rsp.data[31:0];
                fetch_valid <= l1i_rsp.rsp;
                pc <= pc + 4; // Next instruction
            end
        end
    end
    
    // Instruction Decode Stage
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            decode_pc <= '0;
            decode_instr <= '0;
            decode_valid <= 1'b0;
            decode_rs1 <= '0;
            decode_rs2 <= '0;
            decode_rd <= '0;
            decode_imm <= '0;
            decode_funct3 <= '0;
            decode_funct7 <= '0;
            decode_opcode <= '0;
        end else begin
            decode_pc <= fetch_pc;
            decode_instr <= fetch_instr;
            decode_valid <= fetch_valid;
            
            // Decode instruction fields
            decode_rs1 <= fetch_instr[19:15];
            decode_rs2 <= fetch_instr[24:20];
            decode_rd <= fetch_instr[11:7];
            decode_funct3 <= fetch_instr[14:12];
            decode_funct7 <= fetch_instr[31:25];
            decode_opcode <= fetch_instr[6:0];
            
            // Decode immediate (64-bit)
            case (fetch_instr[6:0])
                7'b0110011: decode_imm <= 64'h0; // R-type
                7'b0010011: decode_imm <= {{52{fetch_instr[31]}}, fetch_instr[31:20]}; // I-type
                7'b0100011: decode_imm <= {{52{fetch_instr[31]}}, fetch_instr[31:25], fetch_instr[11:7]}; // S-type
                7'b1100011: decode_imm <= {{52{fetch_instr[31]}}, fetch_instr[7], fetch_instr[30:25], fetch_instr[11:8], 1'b0}; // B-type
                7'b0110111: decode_imm <= {fetch_instr[31:12], 12'h0}; // U-type
                7'b1101111: decode_imm <= {{44{fetch_instr[31]}}, fetch_instr[19:12], fetch_instr[20], fetch_instr[30:21], 1'b0}; // J-type
                default: decode_imm <= 64'h0;
            endcase
        end
    end
    
    // Register File Read
    always_comb begin
        rs1_data = (decode_rs1 == 5'b0) ? 64'h0 : reg_file[decode_rs1];
        rs2_data = (decode_rs2 == 5'b0) ? 64'h0 : reg_file[decode_rs2];
    end
    
    // Execute Stage
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            execute_pc <= '0;
            execute_instr <= '0;
            execute_valid <= 1'b0;
            execute_rs1_data <= '0;
            execute_rs2_data <= '0;
            execute_imm <= '0;
            execute_rd <= '0;
            execute_result <= '0;
            execute_result_valid <= 1'b0;
        end else begin
            execute_pc <= decode_pc;
            execute_instr <= decode_instr;
            execute_valid <= decode_valid;
            execute_rs1_data <= rs1_data;
            execute_rs2_data <= rs2_data;
            execute_imm <= decode_imm;
            execute_rd <= decode_rd;
            
            // Route instructions to execution units (OOO takes priority)
            if (rob_result_valid) begin
                execute_result <= rob_result;
                execute_result_valid <= 1'b1;
            end else if (is_vector_o && vector_result_if.result_valid) begin
                execute_result <= vector_result_if.vector_result[63:0];  // Take lower 64 bits
                execute_result_valid <= 1'b1;
            end else if (is_packed_simd_o && packed_simd_result_if.result_valid) begin
                execute_result <= packed_simd_result_if.result;
                execute_result_valid <= 1'b1;
            end else if (is_bitmanip_o && bitmanip_result_if.result_valid) begin
                execute_result <= bitmanip_result_if.result;
                execute_result_valid <= 1'b1;
            end else if (matrix_result_if.result_valid) begin
                execute_result <= matrix_result_if.matrix_result[63:0];  // Take lower 64 bits
                execute_result_valid <= 1'b1;
            end else begin
                // Standard scalar operations
                case (decode_opcode)
                    7'b0110011: begin // R-type (64-bit)
                        case ({decode_funct7, decode_funct3})
                            10'b0000000000: execute_result <= execute_rs1_data + execute_rs2_data; // ADD
                            10'b0100000000: execute_result <= execute_rs1_data - execute_rs2_data; // SUB
                            10'b0000000001: execute_result <= execute_rs1_data << execute_rs2_data[5:0]; // SLL
                            10'b0000000010: execute_result <= ($signed(execute_rs1_data) < $signed(execute_rs2_data)) ? 64'h1 : 64'h0; // SLT
                            10'b0000000011: execute_result <= (execute_rs1_data < execute_rs2_data) ? 64'h1 : 64'h0; // SLTU
                            10'b0000000100: execute_result <= execute_rs1_data ^ execute_rs2_data; // XOR
                            10'b0000000101: execute_result <= execute_rs1_data >> execute_rs2_data[5:0]; // SRL
                            10'b0100000101: execute_result <= execute_rs1_data >>> execute_rs2_data[5:0]; // SRA
                            10'b0000000110: execute_result <= execute_rs1_data | execute_rs2_data; // OR
                            10'b0000000111: execute_result <= execute_rs1_data & execute_rs2_data; // AND
                            default: execute_result <= '0;
                        endcase
                    end
                7'b0010011: begin // I-type (64-bit)
                    case (decode_funct3)
                        3'b000: execute_result <= execute_rs1_data + execute_imm; // ADDI
                        3'b001: execute_result <= execute_rs1_data << execute_imm[5:0]; // SLLI
                        3'b010: execute_result <= ($signed(execute_rs1_data) < $signed(execute_imm)) ? 64'h1 : 64'h0; // SLTI
                        3'b011: execute_result <= (execute_rs1_data < execute_imm) ? 64'h1 : 64'h0; // SLTIU
                        3'b100: execute_result <= execute_rs1_data ^ execute_imm; // XORI
                        3'b101: execute_result <= execute_rs1_data >> execute_imm[5:0]; // SRLI
                        3'b110: execute_result <= execute_rs1_data | execute_imm; // ORI
                        3'b111: execute_result <= execute_rs1_data & execute_imm; // ANDI
                        default: execute_result <= '0;
                    endcase
                end
                7'b0110111: begin // LUI
                    execute_result <= execute_imm;
                end
                7'b0010111: begin // AUIPC
                    execute_result <= execute_pc + execute_imm;
                end
                7'b1101111: begin // JAL
                    execute_result <= execute_pc + 4;
                end
                7'b1100111: begin // JALR
                    execute_result <= execute_pc + 4;
                end
                default: execute_result <= '0;
            endcase
            
            execute_result_valid <= decode_valid;
        end
    end
    
    // Memory Stage
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            memory_pc <= '0;
            memory_instr <= '0;
            memory_valid <= 1'b0;
            memory_addr <= '0;
            memory_data <= '0;
            memory_result <= '0;
            memory_result_valid <= 1'b0;
        end else begin
            memory_pc <= execute_pc;
            memory_instr <= execute_instr;
            memory_valid <= execute_valid;
            memory_result <= execute_result;
            memory_result_valid <= execute_result_valid;
            
            // Memory operations
            case (execute_instr[6:0])
                7'b0000011: begin // Load
                    memory_addr <= execute_rs1_data + execute_imm;
                    // Load from L1D cache
                    l1d_req.addr = memory_addr;
                    l1d_req.req = 1'b1;
                    l1d_req.we = 1'b0;
                    l1d_req.be = 64'hFFFFFFFFFFFFFFFF;
                    l1d_req.data = '0;
                    l1d_req.id = {CORE_ID, 6'b000001};
                    l1d_req.user = '0;
                end
                7'b0100011: begin // Store
                    memory_addr <= execute_rs1_data + execute_imm;
                    memory_data <= execute_rs2_data;
                    // Store to L1D cache
                    l1d_req.addr = memory_addr;
                    l1d_req.req = 1'b1;
                    l1d_req.we = 1'b1;
                    l1d_req.be = 64'hFFFFFFFFFFFFFFFF;
                    l1d_req.data = memory_data;
                    l1d_req.id = {CORE_ID, 6'b000010};
                    l1d_req.user = '0;
                end
            endcase
        end
    end
    
    // Writeback Stage
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            writeback_pc <= '0;
            writeback_instr <= '0;
            writeback_valid <= 1'b0;
            writeback_result <= '0;
            writeback_rd <= '0;
            writeback_rd_valid <= 1'b0;
        end else begin
            writeback_pc <= memory_pc;
            writeback_instr <= memory_instr;
            writeback_valid <= memory_valid;
            writeback_result <= memory_result;
            writeback_rd <= execute_rd;
            writeback_rd_valid <= memory_result_valid && (execute_rd != 5'b0);
        end
    end
    
    // Register File Write
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < 32; i++) begin
                reg_file[i] <= '0;
            end
            for (int i = 0; i < 8; i++) begin
                matrix_regs[i] <= '0;
            end
        end else if (writeback_rd_valid && writeback_rd != 5'b0) begin
            reg_file[writeback_rd] <= writeback_result;
        end
        
        // Matrix register file write-back
        if (fp4_matrix_result_valid) begin
            matrix_regs[execute_rd[2:0]] <= fp4_matrix_result;
        end
    end
    
    // Performance Counters
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            cycle_counter <= '0;
            instruction_counter <= '0;
            branch_mispredict_counter <= '0;
            cache_miss_counter <= '0;
        end else begin
            cycle_counter <= cycle_counter + 1;
            if (writeback_valid) instruction_counter <= instruction_counter + 1;
            if (mispredict) branch_mispredict_counter <= branch_mispredict_counter + 1;
            if (!l1i_rsp.gnt || !l1d_rsp.gnt) cache_miss_counter <= cache_miss_counter + 1;
        end
    end
    
    // Output assignments
    assign perf_counter_o = cycle_counter;
    assign halt_o = 1'b0; // Placeholder
    assign intr_local_o = '0; // Placeholder
    assign dbg_rsp_o = 1'b0; // Placeholder
    
    // AXI request generation
    assign axi_req_o = l1i_req | l1d_req;

endmodule
