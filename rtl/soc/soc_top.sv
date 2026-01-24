//-----------------------------------------------------------------------------
// File: soc_top.sv
// Description: NPU V0 SoC Top Level
//              - Integrates:
//                1. AXI Interconnect (1-to-2)
//                2. TCM Wrapper (Memory)
//                3. NPU Wrapper (Accelerator Interface)
//                4. Compute Tile (Systolic Array)
//              - External Interface: AXI4 Slave (The "CPU connection point")
//-----------------------------------------------------------------------------

module soc_top import npu_pkg::*; #(
    parameter int CPU_AXI_WIDTH = 64,   // Shakti Bus Width
    parameter int CPU_ADDR_WIDTH = 32
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // CPU Interface (AXI4 Slave)
    // Connect your Shakti Core or Testbench Driver here
    //-------------------------------------------------------------------------
    input  logic [3:0]                  s_axi_awid,
    input  logic [CPU_ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  logic [7:0]                  s_axi_awlen,
    input  logic [2:0]                  s_axi_awsize,
    input  logic [1:0]                  s_axi_awburst,
    input  logic                        s_axi_awvalid,
    output logic                        s_axi_awready,
    
    input  logic [CPU_AXI_WIDTH-1:0]    s_axi_wdata,
    input  logic [CPU_AXI_WIDTH/8-1:0]  s_axi_wstrb,
    input  logic                        s_axi_wlast,
    input  logic                        s_axi_wvalid,
    output logic                        s_axi_wready,

    output logic [3:0]                  s_axi_bid,
    output logic [1:0]                  s_axi_bresp,
    output logic                        s_axi_bvalid,
    input  logic                        s_axi_bready,

    input  logic [3:0]                  s_axi_arid,
    input  logic [CPU_ADDR_WIDTH-1:0]   s_axi_araddr,
    input  logic [7:0]                  s_axi_arlen,
    input  logic [2:0]                  s_axi_arsize,
    input  logic [1:0]                  s_axi_arburst,
    input  logic                        s_axi_arvalid,
    output logic                        s_axi_arready,

    output logic [3:0]                  s_axi_rid,
    output logic [CPU_AXI_WIDTH-1:0]    s_axi_rdata,
    output logic [1:0]                  s_axi_rresp,
    output logic                        s_axi_rlast,
    output logic                        s_axi_rvalid,
    input  logic                        s_axi_rready,

    //-------------------------------------------------------------------------
    // External Status
    //-------------------------------------------------------------------------
    output logic                        npu_interrupt
);

    //=========================================================================
    // Interconnect Signals
    //=========================================================================
    // Port 0: TCM
    logic [3:0]                  m0_awid;
    logic [CPU_ADDR_WIDTH-1:0]   m0_awaddr;
    logic [7:0]                  m0_awlen;
    logic [2:0]                  m0_awsize;
    logic [1:0]                  m0_awburst;
    logic                        m0_awvalid;
    logic                        m0_awready;
    logic [CPU_AXI_WIDTH-1:0]    m0_wdata;
    logic [CPU_AXI_WIDTH/8-1:0]  m0_wstrb;
    logic                        m0_wlast;
    logic                        m0_wvalid;
    logic                        m0_wready;
    logic [3:0]                  m0_bid;
    logic [1:0]                  m0_bresp;
    logic                        m0_bvalid;
    logic                        m0_bready;
    logic [3:0]                  m0_arid;
    logic [CPU_ADDR_WIDTH-1:0]   m0_araddr;
    logic [7:0]                  m0_arlen;
    logic [2:0]                  m0_arsize;
    logic [1:0]                  m0_arburst;
    logic                        m0_arvalid;
    logic                        m0_arready;
    logic [3:0]                  m0_rid;
    logic [CPU_AXI_WIDTH-1:0]    m0_rdata;
    logic [1:0]                  m0_rresp;
    logic                        m0_rlast;
    logic                        m0_rvalid;
    logic                        m0_rready;

    // Port 1: NPU Wrapper
    logic [3:0]                  m1_awid;
    logic [CPU_ADDR_WIDTH-1:0]   m1_awaddr;
    logic [7:0]                  m1_awlen;
    logic [2:0]                  m1_awsize;
    logic [1:0]                  m1_awburst;
    logic                        m1_awvalid;
    logic                        m1_awready;
    logic [CPU_AXI_WIDTH-1:0]    m1_wdata;
    logic [CPU_AXI_WIDTH/8-1:0]  m1_wstrb;
    logic                        m1_wlast;
    logic                        m1_wvalid;
    logic                        m1_wready;
    logic [3:0]                  m1_bid;
    logic [1:0]                  m1_bresp;
    logic                        m1_bvalid;
    logic                        m1_bready;
    logic [3:0]                  m1_arid;
    logic [CPU_ADDR_WIDTH-1:0]   m1_araddr;
    logic [7:0]                  m1_arlen;
    logic [2:0]                  m1_arsize;
    logic [1:0]                  m1_arburst;
    logic                        m1_arvalid;
    logic                        m1_arready;
    logic [3:0]                  m1_rid;
    logic [CPU_AXI_WIDTH-1:0]    m1_rdata;
    logic [1:0]                  m1_rresp;
    logic                        m1_rlast;
    logic                        m1_rvalid;
    logic                        m1_rready;

    // NPU Internal Signals
    logic                       npu_start;
    logic                       npu_busy;
    logic                       npu_done;
    
    // Width-Converted Buffer Interface
    localparam int NPU_BUF_WIDTH = TILE_SIZE * 8; // 512
    
    logic                       weight_wr_en;
    logic [WEIGHT_ADDR_WIDTH-1:0] weight_wr_addr;
    logic [NPU_BUF_WIDTH-1:0]   weight_wr_data;
    
    logic                       act_wr_en;
    logic [ACT_ADDR_WIDTH-1:0]  act_wr_addr;
    logic [NPU_BUF_WIDTH-1:0]   act_wr_data;

    //=========================================================================
    // Instance: AXI Interconnect
    //=========================================================================
    axi_interconnect_1to2 #(
        .AXI_DATA_WIDTH(CPU_AXI_WIDTH),
        .AXI_ADDR_WIDTH(CPU_ADDR_WIDTH),
        .AXI_ID_WIDTH(4)
    ) u_interconnect (
        .clk(clk),
        .rst_n(rst_n),
        // Slave (CPU)
        .s_axi_awid(s_axi_awid), .s_axi_awaddr(s_axi_awaddr),
        .s_axi_awlen(s_axi_awlen), .s_axi_awsize(s_axi_awsize),
        .s_axi_awburst(s_axi_awburst), .s_axi_awvalid(s_axi_awvalid),
        .s_axi_awready(s_axi_awready),
        .s_axi_wdata(s_axi_wdata), .s_axi_wstrb(s_axi_wstrb),
        .s_axi_wlast(s_axi_wlast), .s_axi_wvalid(s_axi_wvalid),
        .s_axi_wready(s_axi_wready),
        .s_axi_bid(s_axi_bid), .s_axi_bresp(s_axi_bresp),
        .s_axi_bvalid(s_axi_bvalid), .s_axi_bready(s_axi_bready),
        .s_axi_arid(s_axi_arid), .s_axi_araddr(s_axi_araddr),
        .s_axi_arlen(s_axi_arlen), .s_axi_arsize(s_axi_arsize),
        .s_axi_arburst(s_axi_arburst), .s_axi_arvalid(s_axi_arvalid),
        .s_axi_arready(s_axi_arready),
        .s_axi_rid(s_axi_rid), .s_axi_rdata(s_axi_rdata),
        .s_axi_rresp(s_axi_rresp), .s_axi_rlast(s_axi_rlast),
        .s_axi_rvalid(s_axi_rvalid), .s_axi_rready(s_axi_rready),
        
        // Master 0 (TCM)
        .m0_axi_awid(m0_awid), .m0_axi_awaddr(m0_awaddr),
        .m0_axi_awlen(m0_awlen), .m0_axi_awsize(m0_awsize),
        .m0_axi_awburst(m0_awburst), .m0_axi_awvalid(m0_awvalid),
        .m0_axi_awready(m0_awready),
        .m0_axi_wdata(m0_wdata), .m0_axi_wstrb(m0_wstrb),
        .m0_axi_wlast(m0_wlast), .m0_axi_wvalid(m0_wvalid),
        .m0_axi_wready(m0_wready),
        .m0_axi_bid(m0_bid), .m0_axi_bresp(m0_bresp),
        .m0_axi_bvalid(m0_bvalid), .m0_axi_bready(m0_bready),
        .m0_axi_arid(m0_arid), .m0_axi_araddr(m0_araddr),
        .m0_axi_arlen(m0_arlen), .m0_axi_arsize(m0_arsize),
        .m0_axi_arburst(m0_arburst), .m0_axi_arvalid(m0_arvalid),
        .m0_axi_arready(m0_arready),
        .m0_axi_rid(m0_rid), .m0_axi_rdata(m0_rdata),
        .m0_axi_rresp(m0_rresp), .m0_axi_rlast(m0_rlast),
        .m0_axi_rvalid(m0_rvalid), .m0_axi_rready(m0_rready),
        
        // Master 1 (NPU)
        .m1_axi_awid(m1_awid), .m1_axi_awaddr(m1_awaddr),
        .m1_axi_awlen(m1_awlen), .m1_axi_awsize(m1_awsize),
        .m1_axi_awburst(m1_awburst), .m1_axi_awvalid(m1_awvalid),
        .m1_axi_awready(m1_awready),
        .m1_axi_wdata(m1_wdata), .m1_axi_wstrb(m1_wstrb),
        .m1_axi_wlast(m1_wlast), .m1_axi_wvalid(m1_wvalid),
        .m1_axi_wready(m1_wready),
        .m1_axi_bid(m1_bid), .m1_axi_bresp(m1_bresp),
        .m1_axi_bvalid(m1_bvalid), .m1_axi_bready(m1_bready),
        .m1_axi_arid(m1_arid), .m1_axi_araddr(m1_araddr),
        .m1_axi_arlen(m1_arlen), .m1_axi_arsize(m1_arsize),
        .m1_axi_arburst(m1_arburst), .m1_axi_arvalid(m1_arvalid),
        .m1_axi_arready(m1_arready),
        .m1_axi_rid(m1_rid), .m1_axi_rdata(m1_rdata),
        .m1_axi_rresp(m1_rresp), .m1_axi_rlast(m1_rlast),
        .m1_axi_rvalid(m1_rvalid), .m1_axi_rready(m1_rready)
    );

    //=========================================================================
    // Instance: TCM (Port 0)
    //=========================================================================
    tcm_wrapper #(
        .MEM_SIZE_BYTES(32*1024),
        .AXI_DATA_WIDTH(CPU_AXI_WIDTH),
        .AXI_ADDR_WIDTH(CPU_ADDR_WIDTH),
        .AXI_ID_WIDTH(4)
    ) u_tcm (
        .clk(clk),
        .rst_n(rst_n),
        .s_axi_awid(m0_awid), .s_axi_awaddr(m0_awaddr),
        .s_axi_awlen(m0_awlen), .s_axi_awsize(m0_awsize),
        .s_axi_awburst(m0_awburst), .s_axi_awvalid(m0_awvalid),
        .s_axi_awready(m0_awready),
        .s_axi_wdata(m0_wdata), .s_axi_wstrb(m0_wstrb),
        .s_axi_wlast(m0_wlast), .s_axi_wvalid(m0_wvalid),
        .s_axi_wready(m0_wready),
        .s_axi_bid(m0_bid), .s_axi_bresp(m0_bresp),
        .s_axi_bvalid(m0_bvalid), .s_axi_bready(m0_bready),
        .s_axi_arid(m0_arid), .s_axi_araddr(m0_araddr),
        .s_axi_arlen(m0_arlen), .s_axi_arsize(m0_arsize),
        .s_axi_arburst(m0_arburst), .s_axi_arvalid(m0_arvalid),
        .s_axi_arready(m0_arready),
        .s_axi_rid(m0_rid), .s_axi_rdata(m0_rdata),
        .s_axi_rresp(m0_rresp), .s_axi_rlast(m0_rlast),
        .s_axi_rvalid(m0_rvalid), .s_axi_rready(m0_rready)
    );

    //=========================================================================
    // Instance: NPU Wrapper (Port 1)
    //=========================================================================
    npu_axi_wrapper #(
        .C_S_AXI_DATA_WIDTH(CPU_AXI_WIDTH),
        .C_S_AXI_ADDR_WIDTH(CPU_ADDR_WIDTH),
        .NPU_DATA_WIDTH(NPU_BUF_WIDTH)
    ) u_npu_wrapper (
        .clk(clk),
        .rst_n(rst_n),
        .s_axi_awaddr(m1_awaddr), .s_axi_awvalid(m1_awvalid),
        .s_axi_awready(m1_awready),
        .s_axi_wdata(m1_wdata), .s_axi_wstrb(m1_wstrb),
        .s_axi_wvalid(m1_wvalid), .s_axi_wready(m1_wready),
        .s_axi_bresp(m1_bresp), .s_axi_bvalid(m1_bvalid),
        .s_axi_bready(m1_bready),
        .s_axi_araddr(m1_araddr), .s_axi_arvalid(m1_arvalid),
        .s_axi_arready(m1_arready),
        .s_axi_rdata(m1_rdata), .s_axi_rresp(m1_rresp),
        .s_axi_rvalid(m1_rvalid), .s_axi_rready(m1_rready),
        
        .npu_start(npu_start),
        .npu_busy(npu_busy),
        .npu_done(npu_done),
        .weight_wr_en(weight_wr_en), .weight_wr_addr(weight_wr_addr),
        .weight_wr_data(weight_wr_data),
        .act_wr_en(act_wr_en), .act_wr_addr(act_wr_addr),
        .act_wr_data(act_wr_data)
    );

    //=========================================================================
    // Instance: Compute Tile (The NPU Core)
    //=========================================================================
    compute_tile #(
        .TILE_ID(0),
        .ARRAY_SIZE(TILE_SIZE)
    ) u_compute_tile (
        .clk(clk),
        .rst_n(rst_n),
        .start(npu_start),
        .precision_mode(PREC_INT8),
        .matrix_m('0), .matrix_k('0), .matrix_n('0), // unused V0
        .busy(npu_busy),
        .done(npu_done),
        
        .weight_wr_en(weight_wr_en), .weight_wr_addr(weight_wr_addr),
        .weight_wr_data(weight_wr_data),
        
        .act_wr_en(act_wr_en), .act_wr_addr(act_wr_addr),
        .act_wr_data(act_wr_data),
        
        // Psum chaining unused in V0 Top
        .psum_in('0), .psum_in_valid(1'b0),
        .psum_out(), .psum_out_valid()
    );

    assign npu_interrupt = npu_done;

endmodule
