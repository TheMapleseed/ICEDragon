// ICEDRAGON - Advanced Load Balancer for 32-Core System
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

module advanced_load_balancer #(
    parameter int unsigned NUM_CORES = 32,
    parameter int unsigned NUM_NODES = 8,
    parameter int unsigned HISTORY_DEPTH = 32
) (
    input  logic                                    clk_i,
    input  logic                                    rst_ni,
    
    // Load monitoring
    input  logic [NUM_CORES-1:0][31:0]               core_load_i,
    input  logic [NUM_NODES-1:0][31:0]               node_load_i,
    
    // Control outputs
    output logic [NUM_CORES-1:0]                    core_active_o,
    output logic [NUM_NODES-1:0]                    node_enable_o,
    output logic [NUM_CORES-1:0][7:0]               core_freq_target_o,
    
    // Scheduling decisions
    output logic [31:0]                             scheduling_decisions_o
);

    // Load history for each core and node
    logic [NUM_CORES-1:0][31:0] core_load_history [0:HISTORY_DEPTH-1];
    logic [NUM_NODES-1:0][31:0] node_load_history [0:HISTORY_DEPTH-1];
    logic [4:0] history_ptr;
    
    // Average load calculation
    logic [NUM_CORES-1:0][31:0] avg_core_load;
    logic [NUM_NODES-1:0][31:0] avg_node_load;
    logic [31:0] total_system_load;
    logic [7:0] system_load_percent;
    
    // Scheduling algorithm state
    typedef enum logic [2:0] {
        BALANCER_IDLE,
        BALANCER_MONITOR,
        BALANCER_REDISTRIBUTE,
        BALANCER_OPTIMIZE,
        BALANCER_STABLE
    } balancer_state_t;
    
    balancer_state_t balancer_state;
    
    // Calculate averages
    always_comb begin
        for (int i = 0; i < NUM_CORES; i++) begin
            avg_core_load[i] = 0;
            for (int j = 0; j < HISTORY_DEPTH; j++) begin
                avg_core_load[i] += core_load_history[i][j];
            end
            avg_core_load[i] = avg_core_load[i] / HISTORY_DEPTH;
        end
        
        for (int i = 0; i < NUM_NODES; i++) begin
            avg_node_load[i] = 0;
            for (int j = 0; j < HISTORY_DEPTH; j++) begin
                avg_node_load[i] += node_load_history[i][j];
            end
            avg_node_load[i] = avg_node_load[i] / HISTORY_DEPTH;
        end
        
        total_system_load = 0;
        for (int i = 0; i < NUM_CORES; i++) begin
            total_system_load += avg_core_load[i];
        end
        
        system_load_percent = (total_system_load * 100) / (NUM_CORES * 100);
    end
    
    // Load balancing algorithm for 32 cores
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            history_ptr <= '0;
            balancer_state <= BALANCER_IDLE;
            core_active_o <= {NUM_CORES{1'b1}};
            node_enable_o <= {NUM_NODES{1'b1}};
            core_freq_target_o <= {NUM_CORES{8'hFF}};
            scheduling_decisions_o <= '0;
        end else begin
            // Update history
            core_load_history[history_ptr] <= core_load_i;
            node_load_history[history_ptr] <= node_load_i;
            history_ptr <= history_ptr + 1;
            
            // Scheduling algorithm
            case (balancer_state)
                BALANCER_IDLE: begin
                    if (system_load_percent > 80) begin
                        balancer_state <= BALANCER_MONITOR;
                    end else begin
                        balancer_state <= BALANCER_STABLE;
                    end
                end
                
                BALANCER_MONITOR: begin
                    // Find cores/nodes with imbalanced load
                    logic [4:0] max_load_core;
                    logic [4:0] min_load_core;
                    logic [31:0] max_load = 0;
                    logic [31:0] min_load = 32'hFFFFFFFF;
                    
                    for (int i = 0; i < NUM_CORES; i++) begin
                        if (avg_core_load[i] > max_load) begin
                            max_load = avg_core_load[i];
                            max_load_core = i;
                        end
                        if (avg_core_load[i] < min_load) begin
                            min_load = avg_core_load[i];
                            min_load_core = i;
                        end
                    end
                    
                    // If imbalance > 25%, redistribute
                    if ((max_load - min_load) * 100 / max_load > 25) begin
                        balancer_state <= BALANCER_REDISTRIBUTE;
                    end else begin
                        balancer_state <= BALANCER_OPTIMIZE;
                    end
                end
                
                BALANCER_REDISTRIBUTE: begin
                    // Enable all cores but adjust frequencies
                    core_active_o <= {NUM_CORES{1'b1}};
                    node_enable_o <= {NUM_NODES{1'b1}};
                    
                    // Dynamic frequency scaling based on load
                    for (int i = 0; i < NUM_CORES; i++) begin
                        if (avg_core_load[i] > 90) begin
                            core_freq_target_o[i] <= 8'hFF;  // Max frequency
                        end else if (avg_core_load[i] > 60) begin
                            core_freq_target_o[i] <= 8'hAA;  // Medium frequency
                        end else if (avg_core_load[i] > 30) begin
                            core_freq_target_o[i] <= 8'h55;  // Low frequency
                        end else begin
                            core_freq_target_o[i] <= 8'h20;  // Minimal frequency
                        end
                    end
                    
                    balancer_state <= BALANCER_STABLE;
                end
                
                BALANCER_OPTIMIZE: begin
                    // Fine-tuning for optimal performance
                    scheduling_decisions_o <= system_load_percent;
                    balancer_state <= BALANCER_STABLE;
                end
                
                BALANCER_STABLE: begin
                    // Monitor for changes
                    if (system_load_percent > 80 || system_load_percent < 20) begin
                        balancer_state <= BALANCER_MONITOR;
                    end
                end
            endcase
        end
    end

endmodule

