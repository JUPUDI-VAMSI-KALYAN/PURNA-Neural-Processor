//-----------------------------------------------------------------------------
// File: npu_top.sv
// Description: Full NPU Chip Top Level (Phase 2)
//              4 tiles + NoC mesh + global control
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module npu_top
    import npu_pkg::*;
(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Host Interface (AXI4-Lite for configuration)
    //-------------------------------------------------------------------------
    // AXI4-Lite Write Address Channel
    input  logic [31:0]                 s_axi_awaddr,
    input  logic                        s_axi_awvalid,
    output logic                        s_axi_awready,

    // AXI4-Lite Write Data Channel
    input  logic [31:0]                 s_axi_wdata,
    input  logic [3:0]                  s_axi_wstrb,
    input  logic                        s_axi_wvalid,
    output logic                        s_axi_wready,

    // AXI4-Lite Write Response Channel
    output logic [1:0]                  s_axi_bresp,
    output logic                        s_axi_bvalid,
    input  logic                        s_axi_bready,

    // AXI4-Lite Read Address Channel
    input  logic [31:0]                 s_axi_araddr,
    input  logic                        s_axi_arvalid,
    output logic                        s_axi_arready,

    // AXI4-Lite Read Data Channel
    output logic [31:0]                 s_axi_rdata,
    output logic [1:0]                  s_axi_rresp,
    output logic                        s_axi_rvalid,
    input  logic                        s_axi_rready,

    //-------------------------------------------------------------------------
    // External Memory Interface (AXI4 to LPDDR5X)
    //-------------------------------------------------------------------------
    // AXI4 Write Address Channel
    output logic [39:0]                 m_axi_awaddr,
    output logic [7:0]                  m_axi_awlen,
    output logic [2:0]                  m_axi_awsize,
    output logic [1:0]                  m_axi_awburst,
    output logic                        m_axi_awvalid,
    input  logic                        m_axi_awready,

    // AXI4 Write Data Channel
    output logic [255:0]                m_axi_wdata,
    output logic [31:0]                 m_axi_wstrb,
    output logic                        m_axi_wlast,
    output logic                        m_axi_wvalid,
    input  logic                        m_axi_wready,

    // AXI4 Write Response Channel
    input  logic [1:0]                  m_axi_bresp,
    input  logic                        m_axi_bvalid,
    output logic                        m_axi_bready,

    // AXI4 Read Address Channel
    output logic [39:0]                 m_axi_araddr,
    output logic [7:0]                  m_axi_arlen,
    output logic [2:0]                  m_axi_arsize,
    output logic [1:0]                  m_axi_arburst,
    output logic                        m_axi_arvalid,
    input  logic                        m_axi_arready,

    // AXI4 Read Data Channel
    input  logic [255:0]                m_axi_rdata,
    input  logic [1:0]                  m_axi_rresp,
    input  logic                        m_axi_rlast,
    input  logic                        m_axi_rvalid,
    output logic                        m_axi_rready,

    //-------------------------------------------------------------------------
    // Interrupt
    //-------------------------------------------------------------------------
    output logic                        irq,

    //-------------------------------------------------------------------------
    // JTAG Debug (optional)
    //-------------------------------------------------------------------------
    input  logic                        jtag_tck,
    input  logic                        jtag_tms,
    input  logic                        jtag_tdi,
    output logic                        jtag_tdo
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Per-tile signals
    logic [NUM_TILES-1:0] tile_irq_done;
    logic [NUM_TILES-1:0] tile_irq_error;

    // NoC signals
    noc_flit_t tile_noc_in  [NUM_TILES];
    noc_flit_t tile_noc_out [NUM_TILES];
    logic [NUM_TILES-1:0] tile_noc_in_valid;
    logic [NUM_TILES-1:0] tile_noc_out_valid;
    logic [NUM_TILES-1:0] tile_noc_in_ready;
    logic [NUM_TILES-1:0] tile_noc_out_ready;

    // Coordinator signals
    logic global_start, global_done;

    //=========================================================================
    // Tile Instances
    //=========================================================================

    // TODO: Instantiate 4 NPU tiles
    // genvar i;
    // generate
    //     for (i = 0; i < NUM_TILES; i++) begin : gen_tiles
    //         npu_tile #(.TILE_ID(i)) u_tile (...);
    //     end
    // endgenerate

    //=========================================================================
    // NoC Mesh Instance
    //=========================================================================

    // TODO: Instantiate 2x2 NoC mesh
    // noc_mesh_2x2 u_noc_mesh (...);

    //=========================================================================
    // Tile Coordinator Instance
    //=========================================================================

    // TODO: Instantiate tile coordinator
    // tile_coordinator u_coordinator (...);

    //=========================================================================
    // AXI Interface Instances
    //=========================================================================

    // TODO: AXI4-Lite slave for configuration
    // TODO: AXI4 master for external memory access
    // TODO: Arbiter for multiple tile memory requests

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Global configuration register decode
    // TODO: Interrupt aggregation
    // TODO: Power management hooks
    // TODO: Debug/JTAG interface

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign s_axi_awready = 1'b1;
    assign s_axi_wready  = 1'b1;
    assign s_axi_bresp   = 2'b00;
    assign s_axi_bvalid  = 1'b0;
    assign s_axi_arready = 1'b1;
    assign s_axi_rdata   = '0;
    assign s_axi_rresp   = 2'b00;
    assign s_axi_rvalid  = 1'b0;

    assign m_axi_awaddr  = '0;
    assign m_axi_awlen   = '0;
    assign m_axi_awsize  = 3'b101;
    assign m_axi_awburst = 2'b01;
    assign m_axi_awvalid = 1'b0;
    assign m_axi_wdata   = '0;
    assign m_axi_wstrb   = '1;
    assign m_axi_wlast   = 1'b0;
    assign m_axi_wvalid  = 1'b0;
    assign m_axi_bready  = 1'b1;
    assign m_axi_araddr  = '0;
    assign m_axi_arlen   = '0;
    assign m_axi_arsize  = 3'b101;
    assign m_axi_arburst = 2'b01;
    assign m_axi_arvalid = 1'b0;
    assign m_axi_rready  = 1'b1;

    assign irq = |tile_irq_done | |tile_irq_error;
    assign jtag_tdo = 1'b0;

endmodule
