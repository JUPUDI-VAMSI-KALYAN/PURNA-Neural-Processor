//-----------------------------------------------------------------------------
// File: axi_interconnect_2x2.sv
// Description: AXI4 2x2 Interconnect/Crossbar
//              - Masters:
//                  0. CPU (Shakti) - Accesses TCM & NPU
//                  1. DMA (NPU)    - Accesses TCM only
//              - Slaves:
//                  0. TCM (Memory) - Base 0x0000_0000
//                  1. NPU (Regs)   - Base 0x1000_0000
//              - Features:
//                  - Fixed Priority Arbitration (DMA > CPU for bandwidth)
//                  - ID Extension (prepends Master ID bit)
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module axi_interconnect_2x2 #(
    parameter int AXI_DATA_WIDTH = 64,
    parameter int AXI_ADDR_WIDTH = 32,
    parameter int S_ID_WIDTH     = 4,
    parameter int M_ID_WIDTH     = 5 // S_ID_WIDTH + 1
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Slave Interface 0 (CPU)
    //-------------------------------------------------------------------------
    input  logic [S_ID_WIDTH-1:0]       s0_axi_awid,
    input  logic [AXI_ADDR_WIDTH-1:0]   s0_axi_awaddr,
    input  logic [7:0]                  s0_axi_awlen,
    input  logic [2:0]                  s0_axi_awsize,
    input  logic [1:0]                  s0_axi_awburst,
    input  logic                        s0_axi_awvalid,
    output logic                        s0_axi_awready,
    input  logic [AXI_DATA_WIDTH-1:0]   s0_axi_wdata,
    input  logic [AXI_DATA_WIDTH/8-1:0] s0_axi_wstrb,
    input  logic                        s0_axi_wlast,
    input  logic                        s0_axi_wvalid,
    output logic                        s0_axi_wready,
    output logic [S_ID_WIDTH-1:0]       s0_axi_bid,
    output logic [1:0]                  s0_axi_bresp,
    output logic                        s0_axi_bvalid,
    input  logic                        s0_axi_bready,
    input  logic [S_ID_WIDTH-1:0]       s0_axi_arid,
    input  logic [AXI_ADDR_WIDTH-1:0]   s0_axi_araddr,
    input  logic [7:0]                  s0_axi_arlen,
    input  logic [2:0]                  s0_axi_arsize,
    input  logic [1:0]                  s0_axi_arburst,
    input  logic                        s0_axi_arvalid,
    output logic                        s0_axi_arready,
    output logic [S_ID_WIDTH-1:0]       s0_axi_rid,
    output logic [AXI_DATA_WIDTH-1:0]   s0_axi_rdata,
    output logic [1:0]                  s0_axi_rresp,
    output logic                        s0_axi_rlast,
    output logic                        s0_axi_rvalid,
    input  logic                        s0_axi_rready,

    //-------------------------------------------------------------------------
    // Slave Interface 1 (DMA)
    //-------------------------------------------------------------------------
    input  logic [S_ID_WIDTH-1:0]       s1_axi_awid,
    input  logic [AXI_ADDR_WIDTH-1:0]   s1_axi_awaddr,
    input  logic [7:0]                  s1_axi_awlen,
    input  logic [2:0]                  s1_axi_awsize,
    input  logic [1:0]                  s1_axi_awburst,
    input  logic                        s1_axi_awvalid,
    output logic                        s1_axi_awready,
    input  logic [AXI_DATA_WIDTH-1:0]   s1_axi_wdata,
    input  logic [AXI_DATA_WIDTH/8-1:0] s1_axi_wstrb,
    input  logic                        s1_axi_wlast,
    input  logic                        s1_axi_wvalid,
    output logic                        s1_axi_wready,
    output logic [S_ID_WIDTH-1:0]       s1_axi_bid,
    output logic [1:0]                  s1_axi_bresp,
    output logic                        s1_axi_bvalid,
    input  logic                        s1_axi_bready,
    input  logic [S_ID_WIDTH-1:0]       s1_axi_arid,
    input  logic [AXI_ADDR_WIDTH-1:0]   s1_axi_araddr,
    input  logic [7:0]                  s1_axi_arlen,
    input  logic [2:0]                  s1_axi_arsize,
    input  logic [1:0]                  s1_axi_arburst,
    input  logic                        s1_axi_arvalid,
    output logic                        s1_axi_arready,
    output logic [S_ID_WIDTH-1:0]       s1_axi_rid,
    output logic [AXI_DATA_WIDTH-1:0]   s1_axi_rdata,
    output logic [1:0]                  s1_axi_rresp,
    output logic                        s1_axi_rlast,
    output logic                        s1_axi_rvalid,
    input  logic                        s1_axi_rready,

    //-------------------------------------------------------------------------
    // Master Interface 0 (TCM - Shared)
    //-------------------------------------------------------------------------
    output logic [M_ID_WIDTH-1:0]       m0_axi_awid,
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
    input  logic [M_ID_WIDTH-1:0]       m0_axi_bid,
    input  logic [1:0]                  m0_axi_bresp,
    input  logic                        m0_axi_bvalid,
    output logic                        m0_axi_bready,
    output logic [M_ID_WIDTH-1:0]       m0_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m0_axi_araddr,
    output logic [7:0]                  m0_axi_arlen,
    output logic [2:0]                  m0_axi_arsize,
    output logic [1:0]                  m0_axi_arburst,
    output logic                        m0_axi_arvalid,
    input  logic                        m0_axi_arready,
    input  logic [M_ID_WIDTH-1:0]       m0_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m0_axi_rdata,
    input  logic [1:0]                  m0_axi_rresp,
    input  logic                        m0_axi_rlast,
    input  logic                        m0_axi_rvalid,
    output logic                        m0_axi_rready,

    //-------------------------------------------------------------------------
    // Master Interface 1 (NPU - CPU Only)
    //-------------------------------------------------------------------------
    // Note: DMA does not access NPU registers. Only CPU (S0) does.
    // So this is effectively a pass-through from S0.
    output logic [M_ID_WIDTH-1:0]       m1_axi_awid,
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
    input  logic [M_ID_WIDTH-1:0]       m1_axi_bid,
    input  logic [1:0]                  m1_axi_bresp,
    input  logic                        m1_axi_bvalid,
    output logic                        m1_axi_bready,
    output logic [M_ID_WIDTH-1:0]       m1_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m1_axi_araddr,
    output logic [7:0]                  m1_axi_arlen,
    output logic [2:0]                  m1_axi_arsize,
    output logic [1:0]                  m1_axi_arburst,
    output logic                        m1_axi_arvalid,
    input  logic                        m1_axi_arready,
    input  logic [M_ID_WIDTH-1:0]       m1_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m1_axi_rdata,
    input  logic [1:0]                  m1_axi_rresp,
    input  logic                        m1_axi_rlast,
    input  logic                        m1_axi_rvalid,
    output logic                        m1_axi_rready
);

    //=========================================================================
    // Request Arbitration Logic (For Master 0 - TCM)
    //=========================================================================
    // We only need to arbitrate for M0. M1 is dedicated to S0.
    
    // Address Decoding for S0 (CPU)
    logic s0_is_npu;
    assign s0_is_npu = (s0_axi_awaddr[31:28] == 4'h1) || (s0_axi_araddr[31:28] == 4'h1);
    
    // S0 request for M0 (TCM)
    logic s0_req_m0_aw, s0_req_m0_ar;
    assign s0_req_m0_aw = s0_axi_awvalid && !s0_is_npu;
    assign s0_req_m0_ar = s0_axi_arvalid && !s0_is_npu;
    
    // S1 request for M0 (TCM) - Always
    logic s1_req_m0_aw, s1_req_m0_ar;
    assign s1_req_m0_aw = s1_axi_awvalid;
    assign s1_req_m0_ar = s1_axi_arvalid;

    // Arbitration State (Simple Grant)
    // 0 = S0 (CPU), 1 = S1 (DMA)
    logic aw_grant; // 0=S0, 1=S1
    logic ar_grant; // 0=S0, 1=S1

    // Write Arbitration
    always_comb begin
        if (s1_axi_awvalid) aw_grant = 1;      // Priority to DMA
        else                aw_grant = 0;
    end

    // Read Arbitration
    always_comb begin
        if (s1_axi_arvalid) ar_grant = 1;      // Priority to DMA
        else                ar_grant = 0;
    end

    //=========================================================================
    // Multiplexing for Master 0 (TCM)
    //=========================================================================
    
    // AW Channel
    assign m0_axi_awvalid = aw_grant ? s1_axi_awvalid : s0_req_m0_aw;
    assign m0_axi_awaddr  = aw_grant ? s1_axi_awaddr  : s0_axi_awaddr;
    assign m0_axi_awlen   = aw_grant ? s1_axi_awlen   : s0_axi_awlen;
    assign m0_axi_awsize  = aw_grant ? s1_axi_awsize  : s0_axi_awsize;
    assign m0_axi_awburst = aw_grant ? s1_axi_awburst : s0_axi_awburst;
    
    // ID Expansion: Bit [M_ID_WIDTH-1] = Grant (0=CPU, 1=DMA)
    assign m0_axi_awid    = aw_grant ? {1'b1, s1_axi_awid} : {1'b0, s0_axi_awid};

    // W Channel (Follows AW Grant assumed - Simplified)
    // NOTE: In strict AXI, W can arrive decoupled.
    // Assuming lock-step for V0 simplicity (as per s0_axi_wvalid logic in 1to2).
    assign m0_axi_wvalid  = aw_grant ? s1_axi_wvalid : (s0_axi_wvalid && !s0_is_npu);
    assign m0_axi_wdata   = aw_grant ? s1_axi_wdata  : s0_axi_wdata;
    assign m0_axi_wstrb   = aw_grant ? s1_axi_wstrb  : s0_axi_wstrb;
    assign m0_axi_wlast   = aw_grant ? s1_axi_wlast  : s0_axi_wlast;

    // AR Channel
    assign m0_axi_arvalid = ar_grant ? s1_axi_arvalid : s0_req_m0_ar;
    assign m0_axi_araddr  = ar_grant ? s1_axi_araddr  : s0_axi_araddr;
    assign m0_axi_arlen   = ar_grant ? s1_axi_arlen   : s0_axi_arlen;
    assign m0_axi_arsize  = ar_grant ? s1_axi_arsize  : s0_axi_arsize;
    assign m0_axi_arburst = ar_grant ? s1_axi_arburst : s0_axi_arburst;
    assign m0_axi_arid    = ar_grant ? {1'b1, s1_axi_arid} : {1'b0, s0_axi_arid};

    //=========================================================================
    // Response Routing for Master 0 (TCM)
    //=========================================================================
    // Inspect ID MSB to route back to S0 or S1
    logic m0_bid_dest; // 0=S0, 1=S1
    assign m0_bid_dest = m0_axi_bid[M_ID_WIDTH-1];
    
    logic m0_rid_dest; // 0=S0, 1=S1
    assign m0_rid_dest = m0_axi_rid[M_ID_WIDTH-1];

    assign m0_axi_bready = m0_bid_dest ? s1_axi_bready : s0_axi_bready;
    assign m0_axi_rready = m0_rid_dest ? s1_axi_rready : s0_axi_rready;

    //=========================================================================
    // Master 1 (NPU) - Dedicated to S0 (CPU)
    //=========================================================================
    // No ID expansion needed, just pad with 0
    assign m1_axi_awvalid = s0_axi_awvalid && s0_is_npu;
    assign m1_axi_awaddr  = s0_axi_awaddr;
    assign m1_axi_awlen   = s0_axi_awlen;
    assign m1_axi_awsize  = s0_axi_awsize;
    assign m1_axi_awburst = s0_axi_awburst;
    assign m1_axi_awid    = {1'b0, s0_axi_awid};

    assign m1_axi_wvalid  = s0_axi_wvalid && s0_is_npu;
    assign m1_axi_wdata   = s0_axi_wdata;
    assign m1_axi_wstrb   = s0_axi_wstrb;
    assign m1_axi_wlast   = s0_axi_wlast;

    assign m1_axi_arvalid = s0_axi_arvalid && s0_is_npu;
    assign m1_axi_araddr  = s0_axi_araddr;
    assign m1_axi_arlen   = s0_axi_arlen;
    assign m1_axi_arsize  = s0_axi_arsize;
    assign m1_axi_arburst = s0_axi_arburst;
    assign m1_axi_arid    = {1'b0, s0_axi_arid};
    
    assign m1_axi_bready  = s0_axi_bready;
    assign m1_axi_rready  = s0_axi_rready;

    //=========================================================================
    // Slave Outputs (Ready)
    //=========================================================================
    // S0 Ready depends on where it's pointing
    assign s0_axi_awready = s0_is_npu ? m1_axi_awready : (aw_grant == 0 ? m0_axi_awready : 0);
    assign s0_axi_wready  = s0_is_npu ? m1_axi_wready  : (aw_grant == 0 ? m0_axi_wready  : 0);
    assign s0_axi_arready = s0_is_npu ? m1_axi_arready : (ar_grant == 0 ? m0_axi_arready : 0);
    
    // S1 Ready (DMA) - Only interacts with M0
    assign s1_axi_awready = (aw_grant == 1) ? m0_axi_awready : 0;
    assign s1_axi_wready  = (aw_grant == 1) ? m0_axi_wready  : 0;
    assign s1_axi_arready = (ar_grant == 1) ? m0_axi_arready : 0;

    // Slave Outputs (Response)
    // S0 sees response from M1 OR (M0 if M0.ID indicates S0)
    assign s0_axi_bvalid = m1_axi_bvalid || (m0_axi_bvalid && m0_bid_dest == 0);
    assign s0_axi_bid    = m1_axi_bvalid ? m1_axi_bid[S_ID_WIDTH-1:0] : m0_axi_bid[S_ID_WIDTH-1:0];
    assign s0_axi_bresp  = m1_axi_bvalid ? m1_axi_bresp : m0_axi_bresp;

    assign s0_axi_rvalid = m1_axi_rvalid || (m0_axi_rvalid && m0_rid_dest == 0);
    assign s0_axi_rid    = m1_axi_rvalid ? m1_axi_rid[S_ID_WIDTH-1:0] : m0_axi_rid[S_ID_WIDTH-1:0];
    assign s0_axi_rdata  = m1_axi_rvalid ? m1_axi_rdata : m0_axi_rdata;
    assign s0_axi_rresp  = m1_axi_rvalid ? m1_axi_rresp : m0_axi_rresp;
    assign s0_axi_rlast  = m1_axi_rvalid ? m1_axi_rlast : m0_axi_rlast;

    // S1 sees response from M0 only (if M0.ID indicates S1)
    assign s1_axi_bvalid = (m0_axi_bvalid && m0_bid_dest == 1);
    assign s1_axi_bid    = m0_axi_bid[S_ID_WIDTH-1:0];
    assign s1_axi_bresp  = m0_axi_bresp;

    assign s1_axi_rvalid = (m0_axi_rvalid && m0_rid_dest == 1);
    assign s1_axi_rid    = m0_axi_rid[S_ID_WIDTH-1:0];
    assign s1_axi_rdata  = m0_axi_rdata;
    assign s1_axi_rresp  = m0_axi_rresp;
    assign s1_axi_rlast  = m0_axi_rlast;

endmodule
