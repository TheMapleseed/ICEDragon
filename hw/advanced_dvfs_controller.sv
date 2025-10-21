// Copyright 2024 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Advanced DVFS Controller for 1.5+ GHz Operation
// Implements 8-level voltage/frequency scaling with thermal management
//
// Authors: AI Assistant
// Based on original work by ETH Zurich and University of Bologna

`include "common_cells/registers.svh"

module advanced_dvfs_controller #(
    parameter int unsigned NUM_DOMAINS = 4,         // Number of power domains
    parameter int unsigned VOLTAGE_LEVELS = 8,      // Number of voltage levels
    parameter int unsigned FREQ_LEVELS = 8,         // Number of frequency levels
    parameter int unsigned THERMAL_THRESHOLDS = 4,  // Number of thermal thresholds
    parameter int unsigned HISTORY_DEPTH = 16       // Performance history depth
) (
    input  logic                    clk_i,
    input  logic                    rst_ni,
    
    // Performance monitoring
    input  logic [NUM_DOMAINS-1:0]  perf_monitor_i,
    input  logic [NUM_DOMAINS-1:0]  thermal_monitor_i,
    input  logic [NUM_DOMAINS-1:0]  power_monitor_i,
    
    // Configuration
    input  logic [7:0]              performance_target_i,
    input  logic [7:0]              thermal_limit_i,
    input  logic [7:0]              power_limit_i,
    input  logic                    dvfs_enable_i,
    
    // DVFS control outputs
    output logic [NUM_DOMAINS-1:0][2:0] voltage_level_o,
    output logic [NUM_DOMAINS-1:0][2:0] freq_level_o,
    output logic [NUM_DOMAINS-1:0] dvfs_enable_o,
    
    // Power gating outputs
    output logic [NUM_DOMAINS-1:0]  power_gate_o,
    output logic [NUM_DOMAINS-1:0]  clock_gate_o,
    
    // Status outputs
    output logic [7:0]              current_performance_o,
    output logic [7:0]              current_thermal_o,
    output logic [7:0]              current_power_o,
    output logic                    thermal_throttle_o,
    output logic                    power_throttle_o
);

    // DVFS state machine
    typedef enum logic [2:0] {
        DVFS_IDLE,
        DVFS_MONITOR,
        DVFS_ADJUST,
        DVFS_STABLE,
        DVFS_THROTTLE
    } dvfs_state_t;
    
    // Power domain states
    dvfs_state_t [NUM_DOMAINS-1:0] dvfs_states_q, dvfs_states_d;
    
    // Voltage and frequency levels
    logic [NUM_DOMAINS-1:0][2:0] voltage_level_q, voltage_level_d;
    logic [NUM_DOMAINS-1:0][2:0] freq_level_q, freq_level_d;
    
    // Performance history
    logic [NUM_DOMAINS-1:0][7:0] perf_history [0:HISTORY_DEPTH-1];
    logic [NUM_DOMAINS-1:0][7:0] thermal_history [0:HISTORY_DEPTH-1];
    logic [NUM_DOMAINS-1:0][7:0] power_history [0:HISTORY_DEPTH-1];
    logic [NUM_DOMAINS-1:0][3:0] history_ptr_q, history_ptr_d;
    
    // Performance metrics
    logic [NUM_DOMAINS-1:0][7:0] avg_performance;
    logic [NUM_DOMAINS-1:0][7:0] avg_thermal;
    logic [NUM_DOMAINS-1:0][7:0] avg_power;
    
    // Thermal and power thresholds
    logic [7:0] thermal_thresholds [0:THERMAL_THRESHOLDS-1];
    logic [7:0] power_thresholds [0:THERMAL_THRESHOLDS-1];
    
    // Control signals
    logic [NUM_DOMAINS-1:0] domain_enable_q, domain_enable_d;
    logic [NUM_DOMAINS-1:0] thermal_throttle_q, thermal_throttle_d;
    logic [NUM_DOMAINS-1:0] power_throttle_q, power_throttle_d;
    
    // Initialize thresholds
    initial begin
        thermal_thresholds[0] = 8'd50;   // 50% thermal
        thermal_thresholds[1] = 8'd70;   // 70% thermal
        thermal_thresholds[2] = 8'd85;   // 85% thermal
        thermal_thresholds[3] = 8'd95;   // 95% thermal
        
        power_thresholds[0] = 8'd60;     // 60% power
        power_thresholds[1] = 8'd80;     // 80% power
        power_thresholds[2] = 8'd90;     // 90% power
        power_thresholds[3] = 8'd98;     // 98% power
    end
    
    // Performance history management
    genvar domain_idx;
    generate
        for (domain_idx = 0; domain_idx < NUM_DOMAINS; domain_idx++) begin : gen_performance_history
            always_ff @(posedge clk_i or negedge rst_ni) begin
                if (!rst_ni) begin
                    history_ptr_q[domain_idx] <= '0;
                    for (int i = 0; i < HISTORY_DEPTH; i++) begin
                        perf_history[domain_idx][i] <= '0;
                        thermal_history[domain_idx][i] <= '0;
                        power_history[domain_idx][i] <= '0;
                    end
                end else begin
                    // Update performance history
                    perf_history[domain_idx][history_ptr_q[domain_idx]] <= perf_monitor_i[domain_idx];
                    thermal_history[domain_idx][history_ptr_q[domain_idx]] <= thermal_monitor_i[domain_idx];
                    power_history[domain_idx][history_ptr_q[domain_idx]] <= power_monitor_i[domain_idx];
                    
                    history_ptr_q[domain_idx] <= (history_ptr_q[domain_idx] + 1) % HISTORY_DEPTH;
                end
            end
        end
    endgenerate
    
    // Calculate average performance metrics
    genvar calc_idx;
    generate
        for (calc_idx = 0; calc_idx < NUM_DOMAINS; calc_idx++) begin : gen_avg_calc
            always_comb begin
                logic [11:0] perf_sum, thermal_sum, power_sum;
                perf_sum = '0;
                thermal_sum = '0;
                power_sum = '0;
                
                for (int i = 0; i < HISTORY_DEPTH; i++) begin
                    perf_sum = perf_sum + perf_history[calc_idx][i];
                    thermal_sum = thermal_sum + thermal_history[calc_idx][i];
                    power_sum = power_sum + power_history[calc_idx][i];
                end
                
                avg_performance[calc_idx] = perf_sum[11:4];  // Divide by 16
                avg_thermal[calc_idx] = thermal_sum[11:4];
                avg_power[calc_idx] = power_sum[11:4];
            end
        end
    endgenerate
    
    // DVFS state machine
    genvar state_idx;
    generate
        for (state_idx = 0; state_idx < NUM_DOMAINS; state_idx++) begin : gen_dvfs_states
            always_comb begin
                dvfs_states_d[state_idx] = dvfs_states_q[state_idx];
                voltage_level_d[state_idx] = voltage_level_q[state_idx];
                freq_level_d[state_idx] = freq_level_q[state_idx];
                domain_enable_d[state_idx] = domain_enable_q[state_idx];
                thermal_throttle_d[state_idx] = thermal_throttle_q[state_idx];
                power_throttle_d[state_idx] = power_throttle_q[state_idx];
                
                case (dvfs_states_q[state_idx])
                    DVFS_IDLE: begin
                        if (dvfs_enable_i) begin
                            dvfs_states_d[state_idx] = DVFS_MONITOR;
                        end
                    end
                    
                    DVFS_MONITOR: begin
                        // Check for thermal throttling
                        if (avg_thermal[state_idx] > thermal_thresholds[2]) begin
                            dvfs_states_d[state_idx] = DVFS_THROTTLE;
                            thermal_throttle_d[state_idx] = 1'b1;
                        end
                        // Check for power throttling
                        else if (avg_power[state_idx] > power_thresholds[2]) begin
                            dvfs_states_d[state_idx] = DVFS_THROTTLE;
                            power_throttle_d[state_idx] = 1'b1;
                        end
                        // Check if performance adjustment needed
                        else if (avg_performance[state_idx] < performance_target_i) begin
                            dvfs_states_d[state_idx] = DVFS_ADJUST;
                        end
                        else begin
                            dvfs_states_d[state_idx] = DVFS_STABLE;
                        end
                    end
                    
                    DVFS_ADJUST: begin
                        // Increase frequency/voltage if performance is low
                        if (avg_performance[state_idx] < performance_target_i) begin
                            if (freq_level_q[state_idx] < (FREQ_LEVELS - 1)) begin
                                freq_level_d[state_idx] = freq_level_q[state_idx] + 1;
                            end
                            if (voltage_level_q[state_idx] < (VOLTAGE_LEVELS - 1)) begin
                                voltage_level_d[state_idx] = voltage_level_q[state_idx] + 1;
                            end
                        end
                        // Decrease frequency/voltage if performance is high
                        else if (avg_performance[state_idx] > (performance_target_i + 8'd20)) begin
                            if (freq_level_q[state_idx] > 0) begin
                                freq_level_d[state_idx] = freq_level_q[state_idx] - 1;
                            end
                            if (voltage_level_q[state_idx] > 0) begin
                                voltage_level_d[state_idx] = voltage_level_q[state_idx] - 1;
                            end
                        end
                        
                        dvfs_states_d[state_idx] = DVFS_MONITOR;
                    end
                    
                    DVFS_STABLE: begin
                        // Stay stable if performance is within target
                        if (avg_performance[state_idx] < (performance_target_i - 8'd10) || 
                            avg_performance[state_idx] > (performance_target_i + 8'd10)) begin
                            dvfs_states_d[state_idx] = DVFS_MONITOR;
                        end
                    end
                    
                    DVFS_THROTTLE: begin
                        // Reduce frequency/voltage for thermal/power management
                        if (thermal_throttle_q[state_idx]) begin
                            if (freq_level_q[state_idx] > 0) begin
                                freq_level_d[state_idx] = freq_level_q[state_idx] - 1;
                            end
                            if (voltage_level_q[state_idx] > 0) begin
                                voltage_level_d[state_idx] = voltage_level_q[state_idx] - 1;
                            end
                            
                            // Check if thermal condition improved
                            if (avg_thermal[state_idx] < thermal_thresholds[1]) begin
                                thermal_throttle_d[state_idx] = 1'b0;
                                dvfs_states_d[state_idx] = DVFS_MONITOR;
                            end
                        end
                        
                        if (power_throttle_q[state_idx]) begin
                            if (freq_level_q[state_idx] > 0) begin
                                freq_level_d[state_idx] = freq_level_q[state_idx] - 1;
                            end
                            if (voltage_level_q[state_idx] > 0) begin
                                voltage_level_d[state_idx] = voltage_level_q[state_idx] - 1;
                            end
                            
                            // Check if power condition improved
                            if (avg_power[state_idx] < power_thresholds[1]) begin
                                power_throttle_d[state_idx] = 1'b0;
                                dvfs_states_d[state_idx] = DVFS_MONITOR;
                            end
                        end
                    end
                endcase
            end
        end
    endgenerate
    
    // Register updates
    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            for (int i = 0; i < NUM_DOMAINS; i++) begin
                dvfs_states_q[i] <= DVFS_IDLE;
                voltage_level_q[i] <= 3'b111;  // Start at highest voltage
                freq_level_q[i] <= 3'b111;     // Start at highest frequency
                domain_enable_q[i] <= 1'b1;
                thermal_throttle_q[i] <= 1'b0;
                power_throttle_q[i] <= 1'b0;
            end
        end else begin
            dvfs_states_q <= dvfs_states_d;
            voltage_level_q <= voltage_level_d;
            freq_level_q <= freq_level_d;
            domain_enable_q <= domain_enable_d;
            thermal_throttle_q <= thermal_throttle_d;
            power_throttle_q <= power_throttle_d;
        end
    end
    
    // Output assignments
    assign voltage_level_o = voltage_level_q;
    assign freq_level_o = freq_level_q;
    assign dvfs_enable_o = domain_enable_q;
    assign power_gate_o = ~domain_enable_q;
    assign clock_gate_o = ~domain_enable_q;
    
    // Status outputs
    assign current_performance_o = avg_performance[0];  // Use first domain as reference
    assign current_thermal_o = avg_thermal[0];
    assign current_power_o = avg_power[0];
    assign thermal_throttle_o = |thermal_throttle_q;
    assign power_throttle_o = |power_throttle_q;

endmodule
