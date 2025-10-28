// ICEDRAGON - Dynamic Load Balancer for Scalable Multi-Core
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module dynamic_load_balancer #(
    parameter int unsigned NUM_CORES = 4,
    parameter int unsigned HISTORY_DEPTH = 16,
    parameter int unsigned THRESHOLD_ACTIVE = 75,    // 75% active cores
    parameter int unsigned THRESHOLD_IDLE = 25       // 25% active cores
) (
    input  logic                                    clk_i,
    input  logic                                    rst_ni,
    
    // Core status inputs
    input  logic [NUM_CORES-1:0][31:0]              core_load_i,
    input  logic [NUM_CORES-1:0]                   core_active_i,
    input  logic [NUM_CORES-1:0][7:0]              core_freq_target_i,
    
    // Load balancing decisions
    output logic [NUM_CORES-1:0]                   core_enable_o,
    output logic [NUM_CORES-1:0][7:0]              core_freq_adj_o,
    output logic [31:0]                            load_balance_stats_o
);

    // Load history tracking
    logic [NUM_CORES-1:0][31:0] load_history [0:HISTORY_DEPTH-1];
    logic [3:0] history_ptr;
    
    // Average load calculation
    logic [NUM_CORES-1:0][31:0] avg_load;
    logic [31:0] total_avg_load;
    logic [7:0] system_load_percent;
    
    // Load balancing state
    typedef enum logic [1:0] {
        LB_IDLE,
        LB_BALANCING,
        LB_STABLE
    } lb_state_t;
    
    lb_state_t lb_state;
    
    // Calculate average load per core
    always_comb begin
        for (int i = 0; i < NUM_CORES; i++) begin
            avg_load[i] = 0;
            for (int j = 0; j < HISTORY_DEPTH; j++) begin
                avg_load[i] += load_history[i][j];
            end
            avg_load[i] = avg_load[i] / HISTORY_DEPTH;
        end
        
        total_avg_load = 0;
        for (int i = 0; i < NUM_CORES; i++) begin
            total_avg_load += avg_load[i];
        end
        
        system_load_percent = (total_avg_load * 100) / (NUM_CORES * 100);
    end
    
    // Load balancing algorithm
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            history_ptr <= '0;
            lb_state <= LB_STABLE;
            core_enable_o <= {NUM_CORES{1'b1}};  // All cores enabled initially
            core_freq_adj_o <= {NUM_CORES{8'hFF}};  // Max frequency
            load_balance_stats_o <= '0;
        end else begin
            // Update history
            load_history[0][history_ptr] = core_load_i;
            history_ptr <= history_ptr + 1;
            
            // Shift history
            for (int i = 1; i < HISTORY_DEPTH; i++) begin
                load_history[i] <= load_history[i-1];
            end
            
            // Load balancing decision logic
            case (lb_state)
                LB_IDLE: begin
                    if (system_load_percent > THRESHOLD_ACTIVE) begin
                        lb_state <= LB_BALANCING;
                    end else if (system_load_percent < THRESHOLD_IDLE) begin
                        // Disable some cores for power saving
                        for (int i = 0; i < NUM_CORES; i++) begin
                            if (i < NUM_CORES / 2) begin
                                core_enable_o[i] <= 1'b1;
                            end else begin
                                core_enable_o[i] <= 1'b0;
                            end
                        end
                        lb_state <= LB_STABLE;
                    end else begin
                        lb_state <= LB_STABLE;
                    end
                end
                
                LB_BALANCING: begin
                    // Enable all cores and adjust frequencies based on load
                    core_enable_o <= {NUM_CORES{1'b1}};
                    
                    // Adjust frequency based on individual core load
                    for (int i = 0; i < NUM_CORES; i++) begin
                        if (avg_load[i] > 80) begin
                            core_freq_adj_o[i] <= 8'hFF;  // Max frequency
                        end else if (avg_load[i] > 50) begin
                            core_freq_adj_o[i] <= 8'hAA;  // Mid frequency
                        end else begin
                            core_freq_adj_o[i] <= 8'h55;  // Low frequency
                        end
                    end
                    
                    lb_state <= LB_STABLE;
                end
                
                LB_STABLE: begin
                    // Monitor for changes
                    if (system_load_percent > THRESHOLD_ACTIVE || system_load_percent < THRESHOLD_IDLE) begin
                        lb_state <= LB_BALANCING;
                    end
                end
            endcase
            
            // Update statistics
            load_balance_stats_o <= {system_load_percent, lb_state};
        end
    end

endmodule

