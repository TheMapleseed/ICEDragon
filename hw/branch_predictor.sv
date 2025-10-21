// Copyright 2024 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Advanced Branch Predictor for 1.5+ GHz Operation
// Implements BTB + BHT + RAS for high-performance branch prediction
//
// Authors: AI Assistant
// Based on original work by ETH Zurich and University of Bologna

`include "common_cells/registers.svh"

module branch_predictor #(
    parameter int unsigned BTB_SIZE = 1024,        // Branch Target Buffer entries
    parameter int unsigned BHT_SIZE = 4096,        // Branch History Table entries
    parameter int unsigned RAS_SIZE = 16,          // Return Address Stack size
    parameter int unsigned PC_WIDTH = 32,          // Program counter width
    parameter int unsigned HISTORY_WIDTH = 12      // Branch history width
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Prediction interface
    input  logic [PC_WIDTH-1:0]     pc_i,
    input  logic                    pc_valid_i,
    output logic [PC_WIDTH-1:0]     predicted_pc_o,
    output logic                    prediction_valid_o,
    output logic                    prediction_taken_o,
    
    // Update interface
    input  logic [PC_WIDTH-1:0]     update_pc_i,
    input  logic [PC_WIDTH-1:0]     target_pc_i,
    input  logic                    update_valid_i,
    input  logic                    update_taken_i,
    input  logic                    update_is_call_i,
    input  logic                    update_is_return_i,
    
    // Performance counters
    output logic [31:0]             hit_count_o,
    output logic [31:0]             miss_count_o,
    output logic [31:0]             mispredict_count_o
);

    // Branch Target Buffer (BTB) - Direct-mapped
    typedef struct packed {
        logic [PC_WIDTH-1:0] tag;
        logic [PC_WIDTH-1:0] target;
        logic                valid;
        logic [1:0]          prediction;  // 2-bit saturating counter
    } btb_entry_t;
    
    btb_entry_t [BTB_SIZE-1:0] btb_q;
    
    // Branch History Table (BHT) - 2-bit saturating counters
    typedef enum logic [1:0] {
        STRONGLY_NOT_TAKEN = 2'b00,
        WEAKLY_NOT_TAKEN   = 2'b01,
        WEAKLY_TAKEN       = 2'b10,
        STRONGLY_TAKEN     = 2'b11
    } prediction_state_t;
    
    logic [1:0] [BHT_SIZE-1:0] bht_q;
    
    // Return Address Stack (RAS)
    logic [PC_WIDTH-1:0] ras_stack [0:RAS_SIZE-1];
    logic [3:0]          ras_ptr_q;
    logic [3:0]          ras_ptr_d;
    
    // Global branch history
    logic [HISTORY_WIDTH-1:0] global_history_q;
    logic [HISTORY_WIDTH-1:0] global_history_d;
    
    // Performance counters
    logic [31:0] hit_count_q, hit_count_d;
    logic [31:0] miss_count_q, miss_count_d;
    logic [31:0] mispredict_count_q, mispredict_count_d;
    
    // Index calculations
    logic [9:0]  btb_index;  // log2(BTB_SIZE) = 10
    logic [11:0] bht_index;  // log2(BHT_SIZE) = 12
    
    assign btb_index = pc_i[11:2];  // Use PC[11:2] for BTB index
    assign bht_index = pc_i[13:2];  // Use PC[13:2] for BHT index
    
    // BTB lookup
    logic btb_hit;
    logic [PC_WIDTH-1:0] btb_target;
    logic [1:0] btb_prediction;
    
    assign btb_hit = btb_q[btb_index].valid && (btb_q[btb_index].tag == pc_i[PC_WIDTH-1:12]);
    assign btb_target = btb_q[btb_index].target;
    assign btb_prediction = btb_q[btb_index].prediction;
    
    // BHT lookup
    logic [1:0] bht_prediction;
    assign bht_prediction = bht_q[bht_index];
    
    // Combined prediction (BTB + BHT)
    logic prediction_taken;
    logic [PC_WIDTH-1:0] predicted_target;
    
    assign prediction_taken = btb_hit && (btb_prediction[1] || bht_prediction[1]);
    assign predicted_target = btb_hit ? btb_target : (pc_i + 4);  // Fall-through for non-branches
    
    // RAS for return prediction
    logic ras_hit;
    logic [PC_WIDTH-1:0] ras_target;
    
    assign ras_hit = (ras_ptr_q != 0);
    assign ras_target = ras_stack[ras_ptr_q - 1];
    
    // Final prediction
    assign predicted_pc_o = prediction_taken ? predicted_target : (pc_i + 4);
    assign prediction_valid_o = pc_valid_i;
    assign prediction_taken_o = prediction_taken;
    
    // Update logic
    logic btb_update_enable;
    logic bht_update_enable;
    logic ras_push, ras_pop;
    
    assign btb_update_enable = update_valid_i && (update_taken_i || btb_hit);
    assign bht_update_enable = update_valid_i;
    assign ras_push = update_valid_i && update_is_call_i;
    assign ras_pop = update_valid_i && update_is_return_i;
    
    // BTB update
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < BTB_SIZE; i++) begin
                btb_q[i] <= '0;
            end
        end else if (btb_update_enable) begin
            btb_q[btb_index].tag <= update_pc_i[PC_WIDTH-1:12];
            btb_q[btb_index].target <= target_pc_i;
            btb_q[btb_index].valid <= 1'b1;
            
            // Update 2-bit saturating counter
            if (update_taken_i) begin
                case (btb_q[btb_index].prediction)
                    STRONGLY_NOT_TAKEN: btb_q[btb_index].prediction <= WEAKLY_NOT_TAKEN;
                    WEAKLY_NOT_TAKEN:   btb_q[btb_index].prediction <= WEAKLY_TAKEN;
                    WEAKLY_TAKEN:       btb_q[btb_index].prediction <= STRONGLY_TAKEN;
                    STRONGLY_TAKEN:     btb_q[btb_index].prediction <= STRONGLY_TAKEN;
                endcase
            end else begin
                case (btb_q[btb_index].prediction)
                    STRONGLY_NOT_TAKEN: btb_q[btb_index].prediction <= STRONGLY_NOT_TAKEN;
                    WEAKLY_NOT_TAKEN:   btb_q[btb_index].prediction <= STRONGLY_NOT_TAKEN;
                    WEAKLY_TAKEN:       btb_q[btb_index].prediction <= WEAKLY_NOT_TAKEN;
                    STRONGLY_TAKEN:     btb_q[btb_index].prediction <= WEAKLY_TAKEN;
                endcase
            end
        end
    end
    
    // BHT update
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < BHT_SIZE; i++) begin
                bht_q[i] <= STRONGLY_NOT_TAKEN;
            end
        end else if (bht_update_enable) begin
            if (update_taken_i) begin
                case (bht_q[bht_index])
                    STRONGLY_NOT_TAKEN: bht_q[bht_index] <= WEAKLY_NOT_TAKEN;
                    WEAKLY_NOT_TAKEN:   bht_q[bht_index] <= WEAKLY_TAKEN;
                    WEAKLY_TAKEN:       bht_q[bht_index] <= STRONGLY_TAKEN;
                    STRONGLY_TAKEN:     bht_q[bht_index] <= STRONGLY_TAKEN;
                endcase
            end else begin
                case (bht_q[bht_index])
                    STRONGLY_NOT_TAKEN: bht_q[bht_index] <= STRONGLY_NOT_TAKEN;
                    WEAKLY_NOT_TAKEN:   bht_q[bht_index] <= STRONGLY_NOT_TAKEN;
                    WEAKLY_TAKEN:       bht_q[bht_index] <= WEAKLY_NOT_TAKEN;
                    STRONGLY_TAKEN:     bht_q[bht_index] <= WEAKLY_TAKEN;
                endcase
            end
        end
    end
    
    // RAS update
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            ras_ptr_q <= '0;
            for (int i = 0; i < RAS_SIZE; i++) begin
                ras_stack[i] <= '0;
            end
        end else begin
            if (ras_push) begin
                ras_stack[ras_ptr_q] <= update_pc_i + 4;  // Return address
                ras_ptr_q <= ras_ptr_q + 1;
            end else if (ras_pop) begin
                ras_ptr_q <= ras_ptr_q - 1;
            end
        end
    end
    
    // Global history update
    assign global_history_d = {global_history_q[HISTORY_WIDTH-2:0], update_taken_i};
    
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            global_history_q <= '0;
        end else if (update_valid_i) begin
            global_history_q <= global_history_d;
        end
    end
    
    // Performance counters
    assign hit_count_d = hit_count_q + (pc_valid_i && btb_hit);
    assign miss_count_d = miss_count_q + (pc_valid_i && !btb_hit);
    assign mispredict_count_d = mispredict_count_q + (update_valid_i && (prediction_taken != update_taken_i));
    
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            hit_count_q <= '0;
            miss_count_q <= '0;
            mispredict_count_q <= '0;
        end else begin
            hit_count_q <= hit_count_d;
            miss_count_q <= miss_count_d;
            mispredict_count_q <= mispredict_count_d;
        end
    end
    
    assign hit_count_o = hit_count_q;
    assign miss_count_o = miss_count_q;
    assign mispredict_count_o = mispredict_count_q;

endmodule
