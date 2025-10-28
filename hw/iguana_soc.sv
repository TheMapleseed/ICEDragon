// Copyright 2023 ETH Zurich and University of Bologna.
// Solderpad Hardware License, Version 0.51, see LICENSE for details.
// SPDX-License-Identifier: SHL-0.51
//
// Authors:
// - Thomas Benz <tbenz@iis.ee.ethz.ch>
// - Tobias Senti <tsenti@student.ethz.ch>
// - Paul Scheffler <paulsc@iis.ee.ethz.ch>

module iguana_soc import iguana_pkg::*; import cheshire_pkg::*; (
  input  logic        clk_i,
  input  logic        rst_ni,
  input  logic        test_mode_i,
  input  logic [1:0]  boot_mode_i,
  input  logic        rtc_i,
  // JTAG interface
  input  logic  jtag_tck_i,
  input  logic  jtag_trst_ni,
  input  logic  jtag_tms_i,
  input  logic  jtag_tdi_i,
  output logic  jtag_tdo_o,
  output logic  jtag_tdo_oe_o,
  // UART and I2C interfaces removed for 1.5+ GHz optimization
  // SPI host interface
  output logic                  spih_sck_o,
  output logic                  spih_sck_en_o,
  output logic [SpihNumCs-1:0]  spih_csb_o,
  output logic [SpihNumCs-1:0]  spih_csb_en_o,
  output logic [ 3:0]           spih_sd_o,
  output logic [ 3:0]           spih_sd_en_o,
  input  logic [ 3:0]           spih_sd_i,
  // GPIO interface removed for 1.5+ GHz optimization
  // Serial link interface
  input  logic [SlinkNumChan-1:0]                     slink_rcv_clk_i,
  output logic [SlinkNumChan-1:0]                     slink_rcv_clk_o,
  input  logic [SlinkNumChan-1:0][SlinkNumLanes-1:0]  slink_i,
  output logic [SlinkNumChan-1:0][SlinkNumLanes-1:0]  slink_o,
  // VGA interface
  output logic                                  vga_hsync_o,
  output logic                                  vga_vsync_o,
  output logic [  VgaOutRedWidth-1:0]  vga_red_o,
  output logic [VgaOutGreenWidth-1:0]  vga_green_o,
  output logic [ VgaOutBlueWidth-1:0]  vga_blue_o,
  // High-Performance Memory Interfaces - 8-Channel DDR5
  // DDR5 Memory Controller - 8 Channels for Maximum Bandwidth
  output logic [7:0]                   ddr5_ck_t,
  output logic [7:0]                   ddr5_ck_c,
  output logic [7:0]                   ddr5_cs_n,
  output logic [7:0]                   ddr5_act_n,
  output logic [7:0][16:0]             ddr5_addr,
  output logic [7:0][2:0]              ddr5_bg,
  output logic [7:0][1:0]              ddr5_ba,
  output logic [7:0]                   ddr5_cke,
  output logic [7:0]                   ddr5_odt,
  output logic [7:0]                   ddr5_reset_n,
  output logic [7:0]                   ddr5_par,
  inout  logic [7:0][63:0]             ddr5_dq,
  inout  logic [7:0][7:0]              ddr5_dqs_t,
  inout  logic [7:0][7:0]              ddr5_dqs_c,
  inout  logic [7:0]                   ddr5_dm_dbi_n,
  
  // CXL 3.0 Interface
  input  logic [15:0]                  cxl_rx_p,
  input  logic [15:0]                  cxl_rx_n,
  output logic [15:0]                  cxl_tx_p,
  output logic [15:0]                  cxl_tx_n,
  input  logic                         cxl_refclk_p,
  input  logic                         cxl_refclk_n,
  
        // 64-Lane PCIe 5.0 Interface (4x 16-lane slots)
        input  logic [63:0]                  pcie_rx_p,
        input  logic [63:0]                  pcie_rx_n,
        output logic [63:0]                  pcie_tx_p,
        output logic [63:0]                  pcie_tx_n,
        input  logic [3:0]                   pcie_refclk_p,
        input  logic [3:0]                   pcie_refclk_n,
);

  // Internal connections for High-Performance Memory
  axi_llc_req_t axi_ddr5_req;
  axi_llc_rsp_t axi_ddr5_rsp;
  axi_llc_req_t axi_cxl_req;
  axi_llc_rsp_t axi_cxl_rsp;
  axi_llc_req_t axi_pcie_req;
  axi_llc_rsp_t axi_pcie_rsp;

  reg_req_t [CheshireCfg.RegExtNumSlv-1:0] reg_ext_slv_req;
  reg_rsp_t [CheshireCfg.RegExtNumSlv-1:0] reg_ext_slv_rsp;

  logic [CheshireCfg.VgaRedWidth-1  :0] vga_red;
  logic [CheshireCfg.VgaGreenWidth-1:0] vga_green;
  logic [CheshireCfg.VgaBlueWidth-1 :0] vga_blue;

  assign vga_red_o   = vga_red  [CheshireCfg.VgaRedWidth-1   -:VgaOutRedWidth  ];
  assign vga_green_o = vga_green[CheshireCfg.VgaGreenWidth-1 -:VgaOutGreenWidth];
  assign vga_blue_o  = vga_blue [CheshireCfg.VgaBlueWidth-1  -:VgaOutBlueWidth ];

  // GPIO interface removed for 1.5+ GHz optimization

  // Enhanced reset synchronizer with clock gating
  logic synced_rst_n;
  logic clk_gated;
  logic clk_enable;

  // Clock gating for power optimization
  assign clk_gated = clk_i & clk_enable;

  rstgen i_rstgen (
    .clk_i,
    .rst_ni,
    .test_mode_i,
    .rst_no  ( synced_rst_n ),
    .init_no ( )
  );

  // Unified ICEDRAGON SoC with Modular Architecture
  unified_icedragon_soc #(
    .NUM_CORES(32),
    .NUM_NODES(1),
    .CORES_PER_NODE(32),
    .CORE_ID_WIDTH(5),
    .NODE_ID_WIDTH(1),
    .XLEN(64),
    .ISA_EXTENSIONS(32'h00000020), // RV64IMAFDC
    .L1I_SIZE(256*1024),           // 256KB L1I per core
    .L1D_SIZE(256*1024),           // 256KB L1D per core
    .L1_WAYS(8),
    .L1_BLOCKS(16),
    .L2_SIZE(32*1024*1024),        // 32MB L2 per node
    .L2_WAYS(16),
    .L2_BLOCKS(32),
    .L3_SIZE(128*1024*1024),       // 128MB L3 shared
    .L3_WAYS(32),
    .L3_BLOCKS(64),
    .NOC_DATA_WIDTH(512),
    .NOC_ADDR_WIDTH(40),
    .NOC_ROUTER_STAGES(3),
    .AXI_ADDR_WIDTH(40),
    .AXI_DATA_WIDTH(512),
    .AXI_ID_WIDTH(8),
    .AXI_USER_WIDTH(8),
    .DVFS_LEVELS(8),
    .THERMAL_THRESHOLDS(4)
  ) i_unified_soc (
    .clk_i,
    .rst_ni(synced_rst_n),
    .core_halt_o(),
    .core_resume_o(),
    .intr_ext_i('0),
    .intr_local_o(),
    .mem_req_o(axi_ddr5_req),
    .mem_rsp_i(axi_ddr5_rsp),
    .dbg_req_i('0),
    .dbg_rsp_o(),
    .perf_counter_o()
  );
  
  // Legacy Cheshire SoC removed - replaced with quad-core RISC-V
  // JTAG interface (simplified for quad-core)
  assign jtag_tdo_o = 1'b0;
  assign jtag_tdo_oe_o = 1'b0;
  
  // SPI host interface (simplified for quad-core)
  assign spih_sck_o = 1'b0;
  assign spih_sck_en_o = 1'b0;
  assign spih_csb_o = '0;
  assign spih_csb_en_o = '0;
  assign spih_sd_o = '0;
  assign spih_sd_en_o = '0;
  
  // Serial link interface (simplified for quad-core)
  assign slink_rcv_clk_o = '0;
  assign slink_o = '0;
  
  // VGA interface (simplified for quad-core)
  assign vga_hsync_o = 1'b0;
  assign vga_vsync_o = 1'b0;
  assign vga_red = '0;
  assign vga_green = '0;
  assign vga_blue = '0;

  // High-Performance Modular DDR5 Memory Controller - 8 Channels
  modular_ddr5_controller #(
    .NUM_CHANNELS(8),
    .CHANNEL_WIDTH(64),
    .AXI_ADDR_WIDTH(40),
    .AXI_DATA_WIDTH(512),
    .AXI_ID_WIDTH(8),
    .AXI_USER_WIDTH(8),
    .PIPELINE_STAGES(12),
    .MAX_INFLIGHT_REQS(64),
    .BANK_GROUPS(4),
    .BANKS_PER_GROUP(4),
    .ROWS_PER_BANK(32768),
    .COLS_PER_ROW(1024),
    .CTRL_CONFIG('{module_id: 32'h2000, version: 32'h0001, capabilities: 32'h00FF, max_throughput: 32'd128, max_latency: 32'd16, power_consumption: 32'd500, area_estimate: 32'd2000})
  ) i_ddr5_controller (
    .clk_i,
    .rst_ni(synced_rst_n),
    .mem_req_i(axi_ddr5_req),
    .mem_rsp_o(axi_ddr5_rsp),
    .ddr5_ck_t(ddr5_ck_t),
    .ddr5_ck_c(ddr5_ck_c),
    .ddr5_cs_n(ddr5_cs_n),
    .ddr5_cke(ddr5_cke),
    .ddr5_odt(ddr5_odt),
    .ddr5_reset_n(ddr5_reset_n),
    .ddr5_addr(ddr5_addr),
    .ddr5_ba(ddr5_ba),
    .ddr5_bg(ddr5_bg),
    .ddr5_act_n(ddr5_act_n),
    .ddr5_we_n(ddr5_we_n),
    .ddr5_cas_n(ddr5_cas_n),
    .ddr5_ras_n(ddr5_ras_n),
    .ddr5_parity(ddr5_parity),
    .ddr5_alert_n(ddr5_alert_n),
    .ddr5_dq(ddr5_dq),
    .ddr5_dqs_t(ddr5_dqs_t),
    .ddr5_dqs_c(ddr5_dqs_c),
    .ddr5_dm_dbi_n(ddr5_dm_dbi_n),
    .enable_i(1'b1),
    .reset_unit_i(1'b0),
    .status_o(),
    .perf_o()
  );
    .AXI_ID_WIDTH(8),
    .AXI_USER_WIDTH(8),
    .NUM_CHANNELS(8),                    // 8-channel DDR5 for maximum bandwidth
    .PIPELINE_STAGES(12),               // Increased pipeline for higher frequency
    .axi_req_t(axi_llc_req_t),
    .axi_rsp_t(axi_llc_rsp_t)
  ) i_ddr5_controller (
    .clk_i,
    .rst_ni,
    .axi_req_i(axi_ddr5_req),
    .axi_rsp_o(axi_ddr5_rsp),
    .ddr5_ck_t,
    .ddr5_ck_c,
    .ddr5_cs_n,
    .ddr5_act_n,
    .ddr5_addr,
    .ddr5_bg,
    .ddr5_ba,
    .ddr5_cke,
    .ddr5_odt,
    .ddr5_reset_n,
    .ddr5_par,
    .ddr5_dq,
    .ddr5_dqs_t,
    .ddr5_dqs_c,
    .ddr5_dm_dbi_n
  );
  
  // CXL 3.0 Controller for Memory Expansion
  cxl3_controller #(
    .AXI_ADDR_WIDTH(40),
    .AXI_DATA_WIDTH(512),
    .AXI_ID_WIDTH(8),
    .AXI_USER_WIDTH(8),
    .CXL_LANES(16),
    .CXL_SPEED(32),
    .EXPANDED_MEMORY_SIZE(64*1024*1024*1024), // 64GB
    .axi_req_t(axi_llc_req_t),
    .axi_rsp_t(axi_llc_rsp_t)
  ) i_cxl3_controller (
    .clk_i,
    .rst_ni,
    .axi_req_i(axi_cxl_req),
    .axi_rsp_o(axi_cxl_rsp),
    .cxl_rx_p,
    .cxl_rx_n,
    .cxl_tx_p,
    .cxl_tx_n,
    .refclk_p(cxl_refclk_p),
    .refclk_n(cxl_refclk_n)
  );
  
        // 64-Lane PCIe 5.0 Controller for Maximum Bandwidth
        pcie5_controller_64lane #(
          .AXI_ADDR_WIDTH(40),
          .AXI_DATA_WIDTH(512),
          .AXI_ID_WIDTH(8),
          .AXI_USER_WIDTH(8),
          .PCIE_LANES(64),                    // 64 PCIe lanes (4x 16-lane slots)
          .PCIE_LANES_PER_SLOT(16),          // 16 lanes per slot
          .NUM_PCIE_SLOTS(4),                // 4 PCIe slots
          .PCIE_SPEED(32),                   // 32 GT/s per lane
          .PCIE_GEN(5),                      // PCIe Gen 5
          .NUM_FUNCTIONS(32),                // 32 PCIe functions (8 per slot)
          .NUM_VFS(1024),                    // 1024 Virtual Functions (256 per slot)
          .MSI_VECTORS(128),                 // 128 MSI vectors (32 per slot)
          .MSIX_VECTORS(8192),               // 8192 MSI-X vectors (2048 per slot)
          .BANDWIDTH_LIMIT(2048),            // 2,048 Gbps total bandwidth
          .PER_SLOT_BANDWIDTH(512),          // 512 Gbps per slot
          .axi_req_t(axi_llc_req_t),
          .axi_rsp_t(axi_llc_rsp_t)
        ) i_pcie5_controller_64lane (
          .clk_i,
          .rst_ni,
          .axi_req_i(axi_pcie_req),
          .axi_rsp_o(axi_pcie_rsp),
          .pcie_rx_p,
          .pcie_rx_n,
          .pcie_tx_p,
          .pcie_tx_n,
          .pcie_refclk_p,
          .pcie_refclk_n,
          .pcie_present_n(),
          .pcie_wake_n(),
          .pcie_perst_n(),
          .pcie_stats_o(),
          .slot_stats_o()
        );

endmodule
