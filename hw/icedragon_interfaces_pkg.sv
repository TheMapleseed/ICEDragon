// ICEDRAGON - Standardized Module Interfaces
// Defines clear boundaries and standardized communication protocols
// Copyright 2024 TheMapleseed Inc. All rights reserved.
// SPDX-License-Identifier: Proprietary

package icedragon_interfaces_pkg;

    // Standardized instruction interface
    typedef struct packed {
        logic [31:0] instruction;
        logic [63:0] pc;
        logic [4:0]  rs1_addr;
        logic [4:0]  rs2_addr;
        logic [4:0]  rd_addr;
        logic [63:0] rs1_data;
        logic [63:0] rs2_data;
        logic [63:0] immediate;
        logic [2:0]  funct3;
        logic [6:0]  funct7;
        logic [6:0]  opcode;
        logic        valid;
        logic        ready;
    } instruction_if_t;

    // Standardized execution unit interface
    typedef struct packed {
        instruction_if_t instr;
        logic [63:0]     result;
        logic            result_valid;
        logic            ready;
        logic [31:0]     latency_cycles;
        logic [31:0]     throughput_ops_per_cycle;
    } execution_unit_if_t;

    // Standardized vector execution interface
    typedef struct packed {
        instruction_if_t instr;
        logic [511:0]    vector_result;
        logic            result_valid;
        logic            ready;
        logic [7:0]      elements_per_vector;
        logic [2:0]      element_width;  // 0=8bit, 1=16bit, 2=32bit, 3=64bit
    } vector_execution_if_t;

    // Standardized matrix execution interface
    typedef struct packed {
        instruction_if_t instr;
        logic [255:0]    matrix_result;  // 64 nibbles * 4 bits
        logic            result_valid;
        logic            ready;
        logic [2:0]      matrix_size;     // 0=4x4, 1=8x8, 2=16x16
        logic [1:0]      precision;      // 0=FP4, 1=FP8, 2=FP16
    } matrix_execution_if_t;

    // Standardized cache interface
    typedef struct packed {
        logic [39:0]  addr;
        logic [511:0] data;
        logic [63:0]  strb;
        logic         req;
        logic         we;
        logic [7:0]   id;
        logic [7:0]   user;
        logic         ready;
        logic         valid;
        logic [2:0]   resp;
    } cache_if_t;

    // Standardized memory controller interface
    typedef struct packed {
        logic [39:0]  addr;
        logic [511:0] data;
        logic [63:0]  strb;
        logic         req;
        logic         we;
        logic [7:0]   id;
        logic [7:0]   user;
        logic         ready;
        logic         valid;
        logic [2:0]   resp;
        logic [31:0]  bandwidth_utilization;
        logic [31:0]  latency_cycles;
    } memory_controller_if_t;

    // Standardized interconnect interface
    typedef struct packed {
        logic [39:0]  addr;
        logic [511:0] data;
        logic [63:0]  strb;
        logic         req;
        logic         we;
        logic [7:0]   id;
        logic [7:0]   user;
        logic         ready;
        logic         valid;
        logic [2:0]   resp;
        logic [3:0]   qos;
        logic [2:0]   priority;
        logic [7:0]   source_id;
        logic [7:0]   dest_id;
    } interconnect_if_t;

    // Standardized power management interface
    typedef struct packed {
        logic [7:0]   performance_level;  // 0-255 performance target
        logic [7:0]   thermal_level;      // 0-255 thermal state
        logic [7:0]   power_level;        // 0-255 power consumption
        logic [2:0]   voltage_level;      // 0-7 voltage levels
        logic [2:0]   frequency_level;   // 0-7 frequency levels
        logic         dvfs_enable;
        logic         power_gate_enable;
        logic         clock_gate_enable;
        logic         thermal_throttle;
        logic         power_throttle;
    } power_management_if_t;

    // Standardized performance monitoring interface
    typedef struct packed {
        logic [31:0] cycle_count;
        logic [31:0] instruction_count;
        logic [31:0] cache_hit_count;
        logic [31:0] cache_miss_count;
        logic [31:0] branch_mispredict_count;
        logic [31:0] memory_access_count;
        logic [31:0] vector_operation_count;
        logic [31:0] matrix_operation_count;
        logic [7:0]  utilization_percent;
        logic [7:0]  efficiency_percent;
    } performance_monitor_if_t;

    // Module configuration parameters
    typedef struct packed {
        logic [31:0] module_id;
        logic [31:0] version;
        logic [31:0] capabilities;
        logic [31:0] max_throughput;
        logic [31:0] max_latency;
        logic [31:0] power_consumption;
        logic [31:0] area_estimate;
    } module_config_t;

    // Standardized module status
    typedef struct packed {
        logic        active;
        logic        ready;
        logic        error;
        logic [7:0]  error_code;
        logic [31:0] status_flags;
        logic [31:0] performance_counters;
    } module_status_t;

endpackage

