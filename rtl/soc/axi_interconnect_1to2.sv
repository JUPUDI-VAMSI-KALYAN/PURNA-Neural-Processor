//-----------------------------------------------------------------------------
// File: axi_interconnect_1to2.sv
// Description: Simple AXI4 1-to-2 Interconnect (Address Decoder)
//              - Port 0: TCM (Base 0x0000_0000)
//              - Port 1: NPU (Base 0x1000_0000)
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module axi_interconnect_1to2 #(
    parameter int AXI_DATA_WIDTH = 64,
    parameter int AXI_ADDR_WIDTH = 32,
    parameter int AXI_ID_WIDTH   = 4
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Slave Interface (From CPU)
    //-------------------------------------------------------------------------
    input  logic [AXI_ID_WIDTH-1:0]     s_axi_awid,
    input  logic [AXI_ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  logic [7:0]                  s_axi_awlen,
    input  logic [2:0]                  s_axi_awsize,
    input  logic [1:0]                  s_axi_awburst,
    input  logic                        s_axi_awvalid,
    output logic                        s_axi_awready,
    
    input  logic [AXI_DATA_WIDTH-1:0]   s_axi_wdata,
    input  logic [AXI_DATA_WIDTH/8-1:0] s_axi_wstrb,
    input  logic                        s_axi_wlast,
    input  logic                        s_axi_wvalid,
    output logic                        s_axi_wready,

    output logic [AXI_ID_WIDTH-1:0]     s_axi_bid,
    output logic [1:0]                  s_axi_bresp,
    output logic                        s_axi_bvalid,
    input  logic                        s_axi_bready,

    input  logic [AXI_ID_WIDTH-1:0]     s_axi_arid,
    input  logic [AXI_ADDR_WIDTH-1:0]   s_axi_araddr,
    input  logic [7:0]                  s_axi_arlen,
    input  logic [2:0]                  s_axi_arsize,
    input  logic [1:0]                  s_axi_arburst,
    input  logic                        s_axi_arvalid,
    output logic                        s_axi_arready,

    output logic [AXI_ID_WIDTH-1:0]     s_axi_rid,
    output logic [AXI_DATA_WIDTH-1:0]   s_axi_rdata,
    output logic [1:0]                  s_axi_rresp,
    output logic                        s_axi_rlast,
    output logic                        s_axi_rvalid,
    input  logic                        s_axi_rready,

    //-------------------------------------------------------------------------
    // Master Interface 0 (To TCM - Base 0x0)
    //-------------------------------------------------------------------------
    output logic [AXI_ID_WIDTH-1:0]     m0_axi_awid,
    output logic [AXI_ADDR_WIDTH-1:0]   m0_axi_awaddr,
    output logic [7:0]                  m0_axi_awlen,
    output logic [2:0]                  m0_axi_awsize,
    output logic [1:0]                  m0_axi_awburst,
    output logic                        m0_axi_awvalid,
    input  logic                        m0_axi_awready,
    
    output logic [AXI_DATA_WIDTH-1:0]   m0_axi_wdata,
    output logic [AXI_DATA_WIDTH/8-1:0] m0_axi_wstrb,
    output logic                        m0_axi_wlast,
    output logic                        m0_axi_wvalid,
    input  logic                        m0_axi_wready,

    input  logic [AXI_ID_WIDTH-1:0]     m0_axi_bid,
    input  logic [1:0]                  m0_axi_bresp,
    input  logic                        m0_axi_bvalid,
    output logic                        m0_axi_bready,

    output logic [AXI_ID_WIDTH-1:0]     m0_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m0_axi_araddr,
    output logic [7:0]                  m0_axi_arlen,
    output logic [2:0]                  m0_axi_arsize,
    output logic [1:0]                  m0_axi_arburst,
    output logic                        m0_axi_arvalid,
    input  logic                        m0_axi_arready,

    input  logic [AXI_ID_WIDTH-1:0]     m0_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m0_axi_rdata,
    input  logic [1:0]                  m0_axi_rresp,
    input  logic                        m0_axi_rlast,
    input  logic                        m0_axi_rvalid,
    output logic                        m0_axi_rready,

    //-------------------------------------------------------------------------
    // Master Interface 1 (To NPU - Base 0x1)
    //-------------------------------------------------------------------------
    output logic [AXI_ID_WIDTH-1:0]     m1_axi_awid,
    output logic [AXI_ADDR_WIDTH-1:0]   m1_axi_awaddr,
    output logic [7:0]                  m1_axi_awlen,
    output logic [2:0]                  m1_axi_awsize,
    output logic [1:0]                  m1_axi_awburst,
    output logic                        m1_axi_awvalid,
    input  logic                        m1_axi_awready,
    
    output logic [AXI_DATA_WIDTH-1:0]   m1_axi_wdata,
    output logic [AXI_DATA_WIDTH/8-1:0] m1_axi_wstrb,
    output logic                        m1_axi_wlast,
    output logic                        m1_axi_wvalid,
    input  logic                        m1_axi_wready,

    input  logic [AXI_ID_WIDTH-1:0]     m1_axi_bid,
    input  logic [1:0]                  m1_axi_bresp,
    input  logic                        m1_axi_bvalid,
    output logic                        m1_axi_bready,

    output logic [AXI_ID_WIDTH-1:0]     m1_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m1_axi_araddr,
    output logic [7:0]                  m1_axi_arlen,
    output logic [2:0]                  m1_axi_arsize,
    output logic [1:0]                  m1_axi_arburst,
    output logic                        m1_axi_arvalid,
    input  logic                        m1_axi_arready,

    input  logic [AXI_ID_WIDTH-1:0]     m1_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m1_axi_rdata,
    input  logic [1:0]                  m1_axi_rresp,
    input  logic                        m1_axi_rlast,
    input  logic                        m1_axi_rvalid,
    output logic                        m1_axi_rready
);

    //=========================================================================
    // Address Decoding (Simplified)
    // 0x0... = Port 0 (TCM)
    // 0x1... = Port 1 (NPU)
    //=========================================================================
    logic sel_port1_aw;
    logic sel_port1_ar;

    // Use MSB hex digit 1 (0x1000_0000) for selection
    assign sel_port1_aw = (s_axi_awaddr[31:28] == 4'h1);
    assign sel_port1_ar = (s_axi_araddr[31:28] == 4'h1);

    //=========================================================================
    // Write Channel Muxing
    //=========================================================================
    // AW Channel
    assign m0_axi_awvalid = s_axi_awvalid && !sel_port1_aw;
    assign m1_axi_awvalid = s_axi_awvalid &&  sel_port1_aw;
    assign s_axi_awready  = sel_port1_aw ? m1_axi_awready : m0_axi_awready;
    
    // Pass through Address Signals
    assign m0_axi_awaddr = s_axi_awaddr; 
    assign m1_axi_awaddr = s_axi_awaddr;
    assign m0_axi_awid   = s_axi_awid;   
    assign m1_axi_awid   = s_axi_awid;
    assign m0_axi_awlen  = s_axi_awlen;  
    assign m1_axi_awlen  = s_axi_awlen;
    assign m0_axi_awsize = s_axi_awsize; 
    assign m1_axi_awsize = s_axi_awsize;
    assign m0_axi_awburst= s_axi_awburst;
    assign m1_axi_awburst= s_axi_awburst;

    // W Channel (Simplified: Assuming atomic AW->W, or same selection)
    // NOTE: Real interconnects need state to remember selection from AW to W phase.
    // For V0, we assume transactions are ordered and W follows AW immediately.
    assign m0_axi_wvalid = s_axi_wvalid && !sel_port1_aw;
    assign m1_axi_wvalid = s_axi_wvalid &&  sel_port1_aw;
    assign s_axi_wready  = sel_port1_aw ? m1_axi_wready : m0_axi_wready;

    assign m0_axi_wdata = s_axi_wdata; 
    assign m1_axi_wdata = s_axi_wdata;
    assign m0_axi_wstrb = s_axi_wstrb; 
    assign m1_axi_wstrb = s_axi_wstrb;
    assign m0_axi_wlast = s_axi_wlast; 
    assign m1_axi_wlast = s_axi_wlast;

    // B Channel (Response)
    // Needs arbitration or strict ordering. Simplified Mux using same selection logic? 
    // No, B channel comes BACK. We need to track which port was active.
    // Hack for V0: Just OR them? No, validity determines.
    assign s_axi_bvalid = m0_axi_bvalid | m1_axi_bvalid;
    assign s_axi_bid    = m1_axi_bvalid ? m1_axi_bid : m0_axi_bid;
    assign s_axi_bresp  = m1_axi_bvalid ? m1_axi_bresp : m0_axi_bresp; // Priority to NPU if conflict?
    
    assign m0_axi_bready = s_axi_bready;
    assign m1_axi_bready = s_axi_bready;

    //=========================================================================
    // Read Channel Muxing
    //=========================================================================
    // AR Channel
    assign m0_axi_arvalid = s_axi_arvalid && !sel_port1_ar;
    assign m1_axi_arvalid = s_axi_arvalid &&  sel_port1_ar;
    assign s_axi_arready  = sel_port1_ar ? m1_axi_arready : m0_axi_arready;

    assign m0_axi_araddr = s_axi_araddr; 
    assign m1_axi_araddr = s_axi_araddr;
    assign m0_axi_arid   = s_axi_arid;   
    assign m1_axi_arid   = s_axi_arid;
    assign m0_axi_arlen  = s_axi_arlen;  
    assign m1_axi_arlen  = s_axi_arlen;
    assign m0_axi_arsize = s_axi_arsize; 
    assign m1_axi_arsize = s_axi_arsize;
    assign m0_axi_arburst= s_axi_arburst;
    assign m1_axi_arburst= s_axi_arburst;

    // R Channel
    assign s_axi_rvalid = m0_axi_rvalid | m1_axi_rvalid;
    assign s_axi_rid    = m1_axi_rvalid ? m1_axi_rid : m0_axi_rid;
    assign s_axi_rdata  = m1_axi_rvalid ? m1_axi_rdata : m0_axi_rdata;
    assign s_axi_rresp  = m1_axi_rvalid ? m1_axi_rresp : m0_axi_rresp;
    assign s_axi_rlast  = m1_axi_rvalid ? m1_axi_rlast : m0_axi_rlast;

    assign m0_axi_rready = s_axi_rready;
    assign m1_axi_rready = s_axi_rready;

endmodule
