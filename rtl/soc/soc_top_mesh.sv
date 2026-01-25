//-----------------------------------------------------------------------------
// File: soc_top_mesh.sv
// Description: NPU V0 SoC Top Level with 2x2 NoC Mesh.
//              - Integrates:
//                1. AXI Interconnect (1-to-2)
//                2. TCM Wrapper (Memory)
//                3. Tile Coordinator (Control Plane)
//                4. NoC Mesh 2x2 (Data Plane)
//                5. 4x Tile Wrappers (Compute Nodes)
//-----------------------------------------------------------------------------

module soc_top_mesh import npu_pkg::*; #(
    parameter int CPU_AXI_WIDTH = 64,
    parameter int CPU_ADDR_WIDTH = 32,
    parameter int CPU_ID_WIDTH   = 4  // Default to 4 (Shakti C-Class), configurable
)(
    input  logic                        clk,
    input  logic                        rst_n,

    // CPU Interface (AXI4 Slave)
    input  logic [CPU_ID_WIDTH-1:0]     s_axi_awid,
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

    output logic [CPU_ID_WIDTH-1:0]     s_axi_bid,
    output logic [1:0]                  s_axi_bresp,
    output logic                        s_axi_bvalid,
    input  logic                        s_axi_bready,

    input  logic [CPU_ID_WIDTH-1:0]     s_axi_arid,
    input  logic [CPU_ADDR_WIDTH-1:0]   s_axi_araddr,
    input  logic [7:0]                  s_axi_arlen,
    input  logic [2:0]                  s_axi_arsize,
    input  logic [1:0]                  s_axi_arburst,
    input  logic                        s_axi_arvalid,
    output logic                        s_axi_arready,

    output logic [CPU_ID_WIDTH-1:0]     s_axi_rid,
    output logic [CPU_AXI_WIDTH-1:0]    s_axi_rdata,
    output logic [1:0]                  s_axi_rresp,
    output logic                        s_axi_rlast,
    output logic                        s_axi_rvalid,
    input  logic                        s_axi_rready,

    // External Status
    output logic                        npu_interrupt
);

    //=========================================================================
    // Interconnect Signals
    //=========================================================================
    // Port 0: TCM
    logic [CPU_ID_WIDTH+1-1:0]   m0_awid, m0_bid, m0_arid, m0_rid; // M_ID_WIDTH = S_ID + 1
    logic [CPU_ADDR_WIDTH-1:0]   m0_awaddr, m0_araddr;
    logic [7:0]                  m0_awlen, m0_arlen;
    logic [2:0]                  m0_awsize, m0_arsize;
    logic [1:0]                  m0_awburst, m0_arburst;
    logic                        m0_awvalid, m0_wvalid, m0_bvalid, m0_arvalid, m0_rvalid;
    logic                        m0_awready, m0_wready, m0_bready, m0_arready, m0_rready;
    logic [CPU_AXI_WIDTH-1:0]    m0_wdata, m0_rdata;
    logic [CPU_AXI_WIDTH/8-1:0]  m0_wstrb;
    logic                        m0_wlast, m0_rlast;
    logic [1:0]                  m0_bresp, m0_rresp;

    // Port 1: Tile Coordinator
    logic [3:0]                  m1_awid, m1_bid, m1_arid, m1_rid;
    logic [CPU_ADDR_WIDTH-1:0]   m1_awaddr, m1_araddr;
    logic [7:0]                  m1_awlen, m1_arlen;
    logic [2:0]                  m1_awsize, m1_arsize;
    logic [1:0]                  m1_awburst, m1_arburst;
    logic                        m1_awvalid, m1_wvalid, m1_bvalid, m1_arvalid, m1_rvalid;
    logic                        m1_awready, m1_wready, m1_bready, m1_arready, m1_rready;
    logic [CPU_AXI_WIDTH-1:0]    m1_wdata, m1_rdata;
    logic [CPU_AXI_WIDTH/8-1:0]  m1_wstrb;
    logic                        m1_wlast, m1_rlast;
    logic [1:0]                  m1_bresp, m1_rresp;

    //=========================================================================
    // Instance: AXI Interconnect 2x2
    //=========================================================================
    // S0: CPU
    // S1: DMA (Coordinator)
    // M0: TCM
    // M1: NPU Regs (Coordinator Slave)

    axi_interconnect_2x2 #(
        .AXI_DATA_WIDTH(CPU_AXI_WIDTH),
        .AXI_ADDR_WIDTH(CPU_ADDR_WIDTH),
        .S_ID_WIDTH(CPU_ID_WIDTH),
        .M_ID_WIDTH(CPU_ID_WIDTH + 1)
    ) u_interconnect (
        .clk(clk), .rst_n(rst_n),
        
        // Slave 0 (CPU)
        .s0_axi_awid(s_axi_awid), .s0_axi_awaddr(s_axi_awaddr), .s0_axi_awlen(s_axi_awlen), .s0_axi_awsize(s_axi_awsize), .s0_axi_awburst(s_axi_awburst), .s0_axi_awvalid(s_axi_awvalid), .s0_axi_awready(s_axi_awready),
        .s0_axi_wdata(s_axi_wdata), .s0_axi_wstrb(s_axi_wstrb), .s0_axi_wlast(s_axi_wlast), .s0_axi_wvalid(s_axi_wvalid), .s0_axi_wready(s_axi_wready),
        .s0_axi_bid(s_axi_bid), .s0_axi_bresp(s_axi_bresp), .s0_axi_bvalid(s_axi_bvalid), .s0_axi_bready(s_axi_bready),
        .s0_axi_arid(s_axi_arid), .s0_axi_araddr(s_axi_araddr), .s0_axi_arlen(s_axi_arlen), .s0_axi_arsize(s_axi_arsize), .s0_axi_arburst(s_axi_arburst), .s0_axi_arvalid(s_axi_arvalid), .s0_axi_arready(s_axi_arready),
        .s0_axi_rid(s_axi_rid), .s0_axi_rdata(s_axi_rdata), .s0_axi_rresp(s_axi_rresp), .s0_axi_rlast(s_axi_rlast), .s0_axi_rvalid(s_axi_rvalid), .s0_axi_rready(s_axi_rready),
        
        // Slave 1 (DMA - Coordinator Master)
        .s1_axi_awid(4'd0), .s1_axi_awaddr('0), .s1_axi_awlen('0), .s1_axi_awsize('0), .s1_axi_awburst('0), .s1_axi_awvalid(1'b0), .s1_axi_awready(), // Write unused
        .s1_axi_wdata('0), .s1_axi_wstrb('0), .s1_axi_wlast('0), .s1_axi_wvalid(1'b0), .s1_axi_wready(),
        .s1_axi_bid(), .s1_axi_bresp(), .s1_axi_bvalid(), .s1_axi_bready(1'b1),
        .s1_axi_arid(dma_arid), .s1_axi_araddr(dma_araddr), .s1_axi_arlen(dma_arlen), .s1_axi_arsize(dma_arsize), .s1_axi_arburst(dma_arburst), .s1_axi_arvalid(dma_arvalid), .s1_axi_arready(dma_arready),
        .s1_axi_rid(dma_rid), .s1_axi_rdata(dma_rdata), .s1_axi_rresp(dma_rresp), .s1_axi_rlast(dma_rlast), .s1_axi_rvalid(dma_rvalid), .s1_axi_rready(dma_rready),
        
        // Master 0 (TCM)
        .m0_axi_awid(m0_awid), .m0_axi_awaddr(m0_awaddr), .m0_axi_awlen(m0_awlen), .m0_axi_awsize(m0_awsize), .m0_axi_awburst(m0_awburst), .m0_axi_awvalid(m0_awvalid), .m0_axi_awready(m0_awready),
        .m0_axi_wdata(m0_wdata), .m0_axi_wstrb(m0_wstrb), .m0_axi_wlast(m0_wlast), .m0_axi_wvalid(m0_wvalid), .m0_axi_wready(m0_wready),
        .m0_axi_bid(m0_bid), .m0_axi_bresp(m0_bresp), .m0_axi_bvalid(m0_bvalid), .m0_axi_bready(m0_bready),
        .m0_axi_arid(m0_arid), .m0_axi_araddr(m0_araddr), .m0_axi_arlen(m0_arlen), .m0_axi_arsize(m0_arsize), .m0_axi_arburst(m0_arburst), .m0_axi_arvalid(m0_arvalid), .m0_axi_arready(m0_arready),
        .m0_axi_rid(m0_rid), .m0_axi_rdata(m0_rdata), .m0_axi_rresp(m0_rresp), .m0_axi_rlast(m0_rlast), .m0_axi_rvalid(m0_rvalid), .m0_axi_rready(m0_rready),
        
        // Master 1 (Tile Coordinator Slave)
        .m1_axi_awid(m1_awid), .m1_axi_awaddr(m1_awaddr), .m1_axi_awlen(m1_awlen), .m1_axi_awsize(m1_awsize), .m1_axi_awburst(m1_awburst), .m1_axi_awvalid(m1_awvalid), .m1_axi_awready(m1_awready),
        .m1_axi_wdata(m1_wdata), .m1_axi_wstrb(m1_wstrb), .m1_axi_wlast(m1_wlast), .m1_axi_wvalid(m1_wvalid), .m1_axi_wready(m1_wready),
        .m1_axi_bid(m1_bid), .m1_axi_bresp(m1_bresp), .m1_axi_bvalid(m1_bvalid), .m1_axi_bready(m1_bready),
        .m1_axi_arid(m1_arid), .m1_axi_araddr(m1_araddr), .m1_axi_arlen(m1_arlen), .m1_axi_arsize(m1_arsize), .m1_axi_arburst(m1_arburst), .m1_axi_arvalid(m1_arvalid), .m1_axi_arready(m1_arready),
        .m1_axi_rid(m1_rid), .m1_axi_rdata(m1_rdata), .m1_axi_rresp(m1_rresp), .m1_axi_rlast(m1_rlast), .m1_axi_rvalid(m1_rvalid), .m1_axi_rready(m1_rready)
    );

    //=========================================================================
    // Instance: TCM (Memory)
    //=========================================================================
    // IMPORTANT: ID Width increased to 5
    tcm_wrapper #( .MEM_SIZE_BYTES(128*1024), .AXI_DATA_WIDTH(CPU_AXI_WIDTH), .AXI_ADDR_WIDTH(CPU_ADDR_WIDTH), .AXI_ID_WIDTH(CPU_ID_WIDTH + 1)
    ) u_tcm (
        .clk(clk), .rst_n(rst_n),
        .s_axi_awid(m0_awid), .s_axi_awaddr(m0_awaddr), .s_axi_awlen(m0_awlen), .s_axi_awsize(m0_awsize), .s_axi_awburst(m0_awburst), .s_axi_awvalid(m0_awvalid), .s_axi_awready(m0_awready),
        .s_axi_wdata(m0_wdata), .s_axi_wstrb(m0_wstrb), .s_axi_wlast(m0_wlast), .s_axi_wvalid(m0_wvalid), .s_axi_wready(m0_wready),
        .s_axi_bid(m0_bid), .s_axi_bresp(m0_bresp), .s_axi_bvalid(m0_bvalid), .s_axi_bready(m0_bready),
        .s_axi_arid(m0_arid), .s_axi_araddr(m0_araddr), .s_axi_arlen(m0_arlen), .s_axi_arsize(m0_arsize), .s_axi_arburst(m0_arburst), .s_axi_arvalid(m0_arvalid), .s_axi_arready(m0_arready),
        .s_axi_rid(m0_rid), .s_axi_rdata(m0_rdata), .s_axi_rresp(m0_rresp), .s_axi_rlast(m0_rlast), .s_axi_rvalid(m0_rvalid), .s_axi_rready(m0_rready)
    );

    //=========================================================================
    // NoC & Coordinator Logic
    //=========================================================================
    logic coord_tx_valid, coord_rx_valid;
    noc_flit_t coord_tx_flit, coord_rx_flit;
    logic coord_tx_ready, coord_rx_ready;
    logic irq_done;
    
    // DMA Signals
    logic [3:0]                  dma_arid, dma_rid;
    logic [CPU_ADDR_WIDTH-1:0]   dma_araddr;
    logic [7:0]                  dma_arlen;
    logic [2:0]                  dma_arsize;
    logic [1:0]                  dma_arburst;
    logic                        dma_arvalid, dma_arready;
    logic [CPU_AXI_WIDTH-1:0]    dma_rdata;
    logic [1:0]                  dma_rresp;
    logic                        dma_rlast, dma_rvalid, dma_rready;

    // Coordinator (AXI Slave + AXI Master DMA + NoC)
    tile_coordinator #( .AXI_ADDR_WIDTH(CPU_ADDR_WIDTH), .AXI_DATA_WIDTH(CPU_AXI_WIDTH)
    ) u_coordinator (
        .clk(clk), .rst_n(rst_n),
        // AXI Slave (Regs)
        .s_axi_awaddr(m1_awaddr), .s_axi_awvalid(m1_awvalid), .s_axi_awready(m1_awready),
        .s_axi_wdata(m1_wdata), .s_axi_wstrb(m1_wstrb), .s_axi_wvalid(m1_wvalid), .s_axi_wready(m1_wready),
        .s_axi_bresp(m1_bresp), .s_axi_bvalid(m1_bvalid), .s_axi_bready(m1_bready),
        .s_axi_araddr(m1_araddr), .s_axi_arvalid(m1_arvalid), .s_axi_arready(m1_arready),
        .s_axi_rdata(m1_rdata), .s_axi_rresp(m1_rresp), .s_axi_rvalid(m1_rvalid), .s_axi_rready(m1_rready),
        // AXI Master (DMA)
        .m_axi_arid(dma_arid), .m_axi_araddr(dma_araddr), .m_axi_arlen(dma_arlen),
        .m_axi_arsize(dma_arsize), .m_axi_arburst(dma_arburst), .m_axi_arvalid(dma_arvalid),
        .m_axi_arready(dma_arready), .m_axi_rid(dma_rid), .m_axi_rdata(dma_rdata),
        .m_axi_rresp(dma_rresp), .m_axi_rlast(dma_rlast), .m_axi_rvalid(dma_rvalid),
        .m_axi_rready(dma_rready),
        
        // Unused Write Channel (Explicit Tie-off)
        .m_axi_awid(), .m_axi_awaddr(), .m_axi_awlen(), .m_axi_awsize(), .m_axi_awburst(), .m_axi_awvalid(), .m_axi_awready(1'b0),
        .m_axi_wdata(), .m_axi_wstrb(), .m_axi_wlast(), .m_axi_wvalid(), .m_axi_wready(1'b0),
        .m_axi_bid(4'd0), .m_axi_bresp(2'b00), .m_axi_bvalid(1'b0), .m_axi_bready(),
        
        // NoC (Reversed from Mesh POV)
        .noc_out_valid(coord_rx_valid), .noc_out_flit(coord_rx_flit), .noc_out_ready(coord_rx_ready), // Coord TX -> Mesh RX
        .noc_in_valid(coord_tx_valid), .noc_in_flit(coord_tx_flit), .noc_in_ready(coord_tx_ready), // Mesh TX -> Coord RX
        .irq_done(irq_done)
    );

    assign npu_interrupt = irq_done;

    // NoC Mesh
    logic [3:0] tile_rx_valid, tile_tx_valid, tile_rx_ready, tile_tx_ready;
    noc_flit_t  tile_rx_flit [4];
    noc_flit_t  tile_tx_flit [4];
    
    noc_mesh_2x2 u_mesh (
        .clk(clk), .rst_n(rst_n),
        .tile_rx_valid(tile_rx_valid), .tile_rx_flit(tile_rx_flit), .tile_rx_ready(tile_rx_ready),
        .tile_tx_valid(tile_tx_valid), .tile_tx_flit(tile_tx_flit), .tile_tx_ready(tile_tx_ready),
        // Coordinator
        .coord_rx_valid(coord_rx_valid), .coord_rx_flit(coord_rx_flit), .coord_rx_ready(coord_rx_ready),
        .coord_tx_valid(coord_tx_valid), .coord_tx_flit(coord_tx_flit), .coord_tx_ready(coord_tx_ready)
    );

    // 4 Tile Wrappers
    // Mapping: 0=(0,0), 1=(1,0), 2=(0,1), 3=(1,1)
    genvar i;
    generate
        for (i=0; i<4; i++) begin : tile_gen
            // Coords
            localparam int X = (i % 2);
            localparam int Y = (i / 2);
            
            tile_wrapper #(.TILE_ID(i), .X_COORD(X), .Y_COORD(Y)) u_tile (
                .clk(clk), .rst_n(rst_n),
                // Tile -> Mesh (Mesh RX port)
                .tx_valid(tile_rx_valid[i]), .tx_flit(tile_rx_flit[i]), .tx_ready(tile_rx_ready[i]), 
                // Mesh -> Tile (Mesh TX port)
                .rx_valid(tile_tx_valid[i]), .rx_flit(tile_tx_flit[i]), .rx_ready(tile_tx_ready[i]) 
            );
        end
    endgenerate

endmodule
