//-----------------------------------------------------------------------------
// File: soc_top.sv
// Description: NPU V0 SoC Top Level (Revised)
//              - Integrates:
//                1. NPU Top (Optimized)
//                2. Traffic Gen (Virtual CPU)
//                3. AXI Arbiter (DRAM Sharing)
//-----------------------------------------------------------------------------

module soc_top (
    input  logic                        clk,
    input  logic                        rst_n,
    
    // External DRAM Interface (Shared System Memory)
    output logic [4:0]                  m_axi_awid,
    output logic [39:0]                 m_axi_awaddr,
    output logic [7:0]                  m_axi_awlen,
    output logic [2:0]                  m_axi_awsize,
    output logic [1:0]                  m_axi_awburst,
    output logic                        m_axi_awvalid,
    input  logic                        m_axi_awready,
    output logic [511:0]                m_axi_wdata,
    output logic [63:0]                 m_axi_wstrb,
    output logic                        m_axi_wlast,
    output logic                        m_axi_wvalid,
    input  logic                        m_axi_wready,
    input  logic [4:0]                  m_axi_bid,
    input  logic [1:0]                  m_axi_bresp,
    input  logic                        m_axi_bvalid,
    output logic                        m_axi_bready,
    output logic [4:0]                  m_axi_arid,
    output logic [39:0]                 m_axi_araddr,
    output logic [7:0]                  m_axi_arlen,
    output logic [2:0]                  m_axi_arsize,
    output logic [1:0]                  m_axi_arburst,
    output logic                        m_axi_arvalid,
    input  logic                        m_axi_arready,
    input  logic [4:0]                  m_axi_rid,
    input  logic [511:0]                m_axi_rdata,
    input  logic [1:0]                  m_axi_rresp,
    input  logic                        m_axi_rlast,
    input  logic                        m_axi_rvalid,
    output logic                        m_axi_rready,

    // Test Control
    input  logic                        test_enable_noise,
    output logic                        test_passed
);

    //=========================================================================
    // Internal Signals
    //=========================================================================
    
    // CPU AXI-Lite (Control) -> NPU
    logic [31:0] cpu_axil_awaddr;
    logic        cpu_axil_awvalid;
    logic        cpu_axil_awready;
    logic [31:0] cpu_axil_wdata;
    logic        cpu_axil_wvalid;
    logic        cpu_axil_wready;
    logic [1:0]  cpu_axil_bresp;
    logic        cpu_axil_bvalid;
    logic        cpu_axil_bready;
    
    // CPU (Traffic Gen) AXI4 Master
    logic [3:0]  cpu_m_awid;
    logic [39:0] cpu_m_awaddr;
    logic [7:0]  cpu_m_awlen;
    logic [2:0]  cpu_m_awsize;
    logic [1:0]  cpu_m_awburst;
    logic        cpu_m_awvalid;
    logic        cpu_m_awready;
    logic [511:0] cpu_m_wdata;
    logic        cpu_m_wlast;
    logic        cpu_m_wvalid;
    logic        cpu_m_wready;
    logic [3:0]  cpu_m_bid;
    logic        cpu_m_bvalid;
    logic        cpu_m_bready;
    
    // NPU AXI4 Master
    logic        npu_m_awvalid;
    logic [39:0] npu_m_awaddr;
    logic [7:0]  npu_m_awlen;
    logic        npu_m_awready;
    logic        npu_m_wvalid;
    logic [511:0] npu_m_wdata;
    logic        npu_m_wlast;
    logic        npu_m_wready;
    logic        npu_m_bvalid;
    logic        npu_m_bready;
    logic        npu_m_arvalid;
    logic [39:0] npu_m_araddr;
    logic [7:0]  npu_m_arlen;
    logic        npu_m_arready;
    logic        npu_m_rvalid;
    logic [511:0] npu_m_rdata;
    logic        npu_m_rlast;
    logic        npu_m_rready;

    //=========================================================================
    // Traffic Generator (Virtual CPU)
    //=========================================================================
    traffic_gen_cpu #(
        .AXIL_DATA_W(32), .AXIL_ADDR_W(32),
        .AXI_DATA_W(512), .AXI_ADDR_W(40)
    ) u_cpu (
        .clk(clk), .rst_n(rst_n),
        
        // Control Plane
        .m_axil_awaddr(cpu_axil_awaddr), .m_axil_awvalid(cpu_axil_awvalid), .m_axil_awready(cpu_axil_awready),
        .m_axil_wdata(cpu_axil_wdata),   .m_axil_wvalid(cpu_axil_wvalid),   .m_axil_wready(cpu_axil_wready),
        .m_axil_bresp(cpu_axil_bresp),   .m_axil_bvalid(cpu_axil_bvalid),   .m_axil_bready(cpu_axil_bready),
        // Read channels omitted for brevity in traffic gen stub
        
        // Memory Plane (Noise)
        .m_axi_awid(cpu_m_awid), .m_axi_awaddr(cpu_m_awaddr), .m_axi_awlen(cpu_m_awlen), .m_axi_awsize(cpu_m_awsize),
        .m_axi_awburst(cpu_m_awburst), .m_axi_awvalid(cpu_m_awvalid), .m_axi_awready(cpu_m_awready),
        .m_axi_wdata(cpu_m_wdata), .m_axi_wlast(cpu_m_wlast), .m_axi_wvalid(cpu_m_wvalid), .m_axi_wready(cpu_m_wready),
        .m_axi_bid(cpu_m_bid), .m_axi_bvalid(cpu_m_bvalid), .m_axi_bready(cpu_m_bready),
        
        .enable_noise(test_enable_noise),
        .test_done(test_passed)
    );

    //=========================================================================
    // NPU Top
    //=========================================================================
    npu_top u_npu (
        .clk(clk), .rst_n(rst_n),
        
        // Slave AXI-Lite
        .s_axil_awaddr(cpu_axil_awaddr), .s_axil_awvalid(cpu_axil_awvalid), .s_axil_awready(cpu_axil_awready),
        .s_axil_wdata(cpu_axil_wdata),   .s_axil_wvalid(cpu_axil_wvalid),   .s_axil_wready(cpu_axil_wready),
        .s_axil_bresp(cpu_axil_bresp),   .s_axil_bvalid(cpu_axil_bvalid),   .s_axil_bready(cpu_axil_bready),
        // AR/R dummy tie-offs
        .s_axil_arvalid(1'b0), .s_axil_arready(), .s_axil_rready(1'b1),
        
        // Master AXI4 (DMA)
        .m_axi_awvalid(npu_m_awvalid), .m_axi_awaddr(npu_m_awaddr), .m_axi_awlen(npu_m_awlen), .m_axi_awready(npu_m_awready),
        .m_axi_wvalid(npu_m_wvalid), .m_axi_wdata(npu_m_wdata), .m_axi_wlast(npu_m_wlast), .m_axi_wready(npu_m_wready),
        .m_axi_bvalid(npu_m_bvalid), .m_axi_bready(npu_m_bready),
        .m_axi_arvalid(npu_m_arvalid), .m_axi_araddr(npu_m_araddr), .m_axi_arlen(npu_m_arlen), .m_axi_arready(npu_m_arready),
        .m_axi_rvalid(npu_m_rvalid), .m_axi_rdata(npu_m_rdata), .m_axi_rlast(npu_m_rlast), .m_axi_rready(npu_m_rready),
        
        // Tie-offs
        .fw_we(1'b0), .fw_addr('0), .fw_wdata('0)
    );

    //=========================================================================
    // AXI Arbiter (2:1)
    //=========================================================================
    axi_arbiter_2to1 #(
        .DATA_WIDTH(512), .ADDR_WIDTH(40), .ID_WIDTH(4)
    ) u_arbiter (
        .clk(clk), .rst_n(rst_n),
        
        // S0: CPU (Noise)
        .s0_awid(cpu_m_awid), .s0_awaddr(cpu_m_awaddr), .s0_awlen(cpu_m_awlen), .s0_awsize(cpu_m_awsize), .s0_awburst(cpu_m_awburst), .s0_awvalid(cpu_m_awvalid), .s0_awready(cpu_m_awready),
        .s0_wdata(cpu_m_wdata), .s0_wstrb('1), .s0_wlast(cpu_m_wlast), .s0_wvalid(cpu_m_wvalid), .s0_wready(cpu_m_wready),
        .s0_bid(cpu_m_bid), .s0_bvalid(cpu_m_bvalid), .s0_bready(cpu_m_bready),
        // s0 read unused
        
        // S1: NPU
        .s1_awid(4'h1), .s1_awaddr(npu_m_awaddr), .s1_awlen(npu_m_awlen), .s1_awsize(3'b110), .s1_awburst(2'b01), .s1_awvalid(npu_m_awvalid), .s1_awready(npu_m_awready),
        .s1_wdata(npu_m_wdata), .s1_wstrb('1), .s1_wlast(npu_m_wlast), .s1_wvalid(npu_m_wvalid), .s1_wready(npu_m_wready),
        .s1_bvalid(npu_m_bvalid), .s1_bready(npu_m_bready),
        .s1_arid(4'h1), .s1_araddr(npu_m_araddr), .s1_arlen(npu_m_arlen), .s1_arsize(3'b110), .s1_arburst(2'b01), .s1_arvalid(npu_m_arvalid), .s1_arready(npu_m_arready),
        .s1_rid(), .s1_rdata(npu_m_rdata), .s1_rresp(), .s1_rlast(npu_m_rlast), .s1_rvalid(npu_m_rvalid), .s1_rready(npu_m_rready),
        
        // Master Output
        .m_awid(m_axi_awid), .m_awaddr(m_axi_awaddr), .m_awlen(m_axi_awlen), .m_awsize(m_axi_awsize), .m_awburst(m_axi_awburst), .m_awvalid(m_axi_awvalid), .m_awready(m_axi_awready),
        .m_wdata(m_axi_wdata), .m_wstrb(m_axi_wstrb), .m_wlast(m_axi_wlast), .m_wvalid(m_axi_wvalid), .m_wready(m_axi_wready),
        .m_bid(m_axi_bid), .m_bresp(m_axi_bresp), .m_bvalid(m_axi_bvalid), .m_bready(m_axi_bready),
        .m_arid(m_axi_arid), .m_araddr(m_axi_araddr), .m_arlen(m_axi_arlen), .m_arsize(m_axi_arsize), .m_arburst(m_axi_arburst), .m_arvalid(m_axi_arvalid), .m_arready(m_axi_arready),
        .m_rid(m_axi_rid), .m_rdata(m_axi_rdata), .m_rresp(m_axi_rresp), .m_rlast(m_axi_rlast), .m_rvalid(m_axi_rvalid), .m_rready(m_axi_rready)
    );

endmodule
