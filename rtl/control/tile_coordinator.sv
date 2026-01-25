//-----------------------------------------------------------------------------
// File: tile_coordinator.sv
// Description: Central Controller for the 4-Tile NPU Cluster.
//              - Acts as AXI4-Lite Slave for CPU Commands (Registers).
//              - Acts as AXI4 Master to fetch Matrix Data from TCM/DRAM (DMA).
//              - Acts as NoC Driver to push data/commands to Tiles.
//              - Collects status (Done/IRQ).
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tile_coordinator import npu_pkg::*; #(
    parameter int AXI_ADDR_WIDTH = 32,
    parameter int AXI_DATA_WIDTH = 64
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // AXI4-Lite Slave Interface (Control Registers)
    //-------------------------------------------------------------------------
    input  logic [AXI_ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  logic                        s_axi_awvalid,
    output logic                        s_axi_awready,
    input  logic [AXI_DATA_WIDTH-1:0]   s_axi_wdata,
    input  logic [7:0]                  s_axi_wstrb,
    input  logic                        s_axi_wvalid,
    output logic                        s_axi_wready,
    output logic [1:0]                  s_axi_bresp,
    output logic                        s_axi_bvalid,
    input  logic                        s_axi_bready,
    input  logic [AXI_ADDR_WIDTH-1:0]   s_axi_araddr,
    input  logic                        s_axi_arvalid,
    output logic                        s_axi_arready,
    output logic [AXI_DATA_WIDTH-1:0]   s_axi_rdata,
    output logic [1:0]                  s_axi_rresp,
    output logic                        s_axi_rvalid,
    input  logic                        s_axi_rready,

    //-------------------------------------------------------------------------
    // AXI4 Master Interface (DMA Read)
    //-------------------------------------------------------------------------
    output logic [3:0]                  m_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m_axi_araddr,
    output logic [7:0]                  m_axi_arlen,
    output logic [2:0]                  m_axi_arsize,
    output logic [1:0]                  m_axi_arburst,
    output logic                        m_axi_arvalid,
    input  logic                        m_axi_arready,
    
    input  logic [3:0]                  m_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m_axi_rdata,
    input  logic [1:0]                  m_axi_rresp,
    input  logic                        m_axi_rlast,
    input  logic                        m_axi_rvalid,
    output logic                        m_axi_rready,

    // Unused Write Ports for Master (Tied off in interconnect or here)
    // (Omitted for brevity as DMA is Read-Only, but we should drive them 0)
    output logic [3:0]                  m_axi_awid,
    output logic [AXI_ADDR_WIDTH-1:0]   m_axi_awaddr,
    output logic [7:0]                  m_axi_awlen,
    output logic [2:0]                  m_axi_awsize,
    output logic [1:0]                  m_axi_awburst,
    output logic                        m_axi_awvalid,
    input  logic                        m_axi_awready,
    output logic [AXI_DATA_WIDTH-1:0]   m_axi_wdata,
    output logic [AXI_DATA_WIDTH/8-1:0] m_axi_wstrb,
    output logic                        m_axi_wlast,
    output logic                        m_axi_wvalid,
    input  logic                        m_axi_wready,
    input  logic [3:0]                  m_axi_bid,
    input  logic [1:0]                  m_axi_bresp,
    input  logic                        m_axi_bvalid,
    output logic                        m_axi_bready,


    //-------------------------------------------------------------------------
    // NoC Interface (Injects into Mesh)
    //-------------------------------------------------------------------------
    output logic                        noc_out_valid,
    output noc_flit_t                   noc_out_flit,
    input  logic                        noc_out_ready,

    input  logic                        noc_in_valid,
    input  noc_flit_t                   noc_in_flit,
    output logic                        noc_in_ready,

    //-------------------------------------------------------------------------
    // Interrupt Output
    //-------------------------------------------------------------------------
    output logic                        irq_done
);

    // Tie-off Writer ports
    assign m_axi_awid = 0; assign m_axi_awaddr = 0; assign m_axi_awlen = 0;
    assign m_axi_awsize = 0; assign m_axi_awburst = 0; assign m_axi_awvalid = 0;
    assign m_axi_wdata = 0; assign m_axi_wstrb = 0; assign m_axi_wlast = 0;
    assign m_axi_wvalid = 0; assign m_axi_bready = 1; // Always accept write responses (though none sent)

    //=========================================================================
    // Register Map
    //=========================================================================
    // 0x00: Control (Bit 0: Start, Bit 1: Clear IRQ, Bit 2: Start DMA)
    // 0x08: Status  (Bit 0: Busy, Bit 1: Done, Bit 2: DMA Busy, Bit 4-7: Tile Status)
    // 0x10: Matrix A Base Address
    // 0x18: Matrix B Base Address
    // 0x20: Matrix C Base Address
    // 0x28: Matrix Dimensions (M, K, N packed)
    // 0x30: DMA Src Addr
    // 0x38: DMA Length
    // 0x40: DMA Dst X
    // 0x48: DMA Dst Y

    logic [63:0] reg_ctrl;
    logic [63:0] reg_status;
    logic [63:0] reg_addr_a;
    logic [63:0] reg_addr_b;
    logic [63:0] reg_addr_c;
    logic [63:0] reg_dims;
    
    // DMA Registers
    logic [63:0] reg_dma_src;
    logic [31:0] reg_dma_len;
    logic [3:0]  reg_dma_dst_x;
    logic [3:0]  reg_dma_dst_y;

    logic start_cmd;
    logic start_dma;
    logic clear_irq;
    logic busy;
    logic done_flag;
    logic [3:0] tile_done_mask;

    // Handshake logic for AXI Slave
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_ctrl <= '0;
            reg_addr_a <= '0;
            reg_addr_b <= '0;
            reg_addr_c <= '0;
            reg_dims <= '0;
            reg_dma_src <= '0;
            reg_dma_len <= '0;
            reg_dma_dst_x <= '0;
            reg_dma_dst_y <= '0;
            start_cmd <= 0;
            start_dma <= 0;
            clear_irq <= 0;
            s_axi_bvalid <= 0;
            s_axi_wready <= 0;
            s_axi_awready <= 0;
        end else begin
            start_cmd <= 0;
            start_dma <= 0;
            clear_irq <= 0;
            
            if (!s_axi_awready && s_axi_awvalid && s_axi_wvalid) begin
                s_axi_awready <= 1;
                s_axi_wready <= 1;
                case (s_axi_awaddr[7:0])
                    8'h00: begin
                        reg_ctrl <= s_axi_wdata;
                        if (s_axi_wdata[0]) start_cmd <= 1;
                        if (s_axi_wdata[1]) clear_irq <= 1;
                        if (s_axi_wdata[2]) start_dma <= 1;
                    end
                    8'h10: reg_addr_a <= s_axi_wdata;
                    8'h18: reg_addr_b <= s_axi_wdata;
                    8'h20: reg_addr_c <= s_axi_wdata;
                    8'h28: reg_dims   <= s_axi_wdata;
                    8'h30: reg_dma_src <= s_axi_wdata;
                    8'h38: reg_dma_len <= s_axi_wdata[31:0];
                    8'h40: reg_dma_dst_x <= s_axi_wdata[3:0];
                    8'h48: reg_dma_dst_y <= s_axi_wdata[3:0];
                endcase
                s_axi_bvalid <= 1;
            end else begin
                s_axi_awready <= 0;
                s_axi_wready <= 0;
                if (s_axi_bready && s_axi_bvalid) begin
                    s_axi_bvalid <= 0;
                end
            end
        end
    end
    assign s_axi_bresp = 2'b00;

    // DMA Status
    logic dma_busy, dma_done;

    // Read Logic
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axi_rvalid <= 0;
            s_axi_arready <= 0;
        end else begin
            if (!s_axi_arready && s_axi_arvalid) begin
                s_axi_arready <= 1;
                s_axi_rvalid <= 1;
                case (s_axi_araddr[7:0])
                    8'h00: s_axi_rdata <= reg_ctrl;
                    8'h08: s_axi_rdata <= {57'd0, dma_busy, tile_done_mask, done_flag, busy};
                    8'h10: s_axi_rdata <= reg_addr_a;
                    8'h18: s_axi_rdata <= reg_addr_b;
                    8'h20: s_axi_rdata <= reg_addr_c;
                    8'h28: s_axi_rdata <= reg_dims;
                    8'h30: s_axi_rdata <= reg_dma_src;
                    8'h38: s_axi_rdata <= {32'd0, reg_dma_len};
                    8'h40: s_axi_rdata <= {60'd0, reg_dma_dst_x};
                    8'h48: s_axi_rdata <= {60'd0, reg_dma_dst_y};
                    default: s_axi_rdata <= 64'hDEADBEEF;
                endcase
            end else begin
                s_axi_arready <= 0;
                if (s_axi_rready && s_axi_rvalid) begin
                    s_axi_rvalid <= 0;
                end
            end
        end
    end
    assign s_axi_rresp = 2'b00;

    //=========================================================================
    // DMA Engine Instance
    //=========================================================================
    logic dma_noc_valid;
    noc_flit_t dma_noc_flit;
    logic dma_noc_ready;

    noc_dma_engine #(.AXI_ADDR_WIDTH(AXI_ADDR_WIDTH), .AXI_DATA_WIDTH(AXI_DATA_WIDTH)) u_dma (
        .clk(clk), .rst_n(rst_n),
        .start(start_dma),
        .src_addr(reg_dma_src[AXI_ADDR_WIDTH-1:0]),
        .length_bytes(reg_dma_len),
        .dst_x(reg_dma_dst_x), .dst_y(reg_dma_dst_y),
        .done(dma_done), .busy(dma_busy),
        // AXI Master
        .m_axi_arid(m_axi_arid), .m_axi_araddr(m_axi_araddr), .m_axi_arlen(m_axi_arlen),
        .m_axi_arsize(m_axi_arsize), .m_axi_arburst(m_axi_arburst), .m_axi_arvalid(m_axi_arvalid),
        .m_axi_arready(m_axi_arready), .m_axi_rid(m_axi_rid), .m_axi_rdata(m_axi_rdata),
        .m_axi_rresp(m_axi_rresp), .m_axi_rlast(m_axi_rlast), .m_axi_rvalid(m_axi_rvalid),
        .m_axi_rready(m_axi_rready),
        // NoC TX
        .noc_out_valid(dma_noc_valid), .noc_out_flit(dma_noc_flit), .noc_out_ready(dma_noc_ready)
    );

    //=========================================================================
    // Coordinator FSM (Cmd/Config)
    //=========================================================================
    typedef enum logic [2:0] { IDLE, SEND_CONFIG, START_TILES, WAIT_DONE } state_t;
    state_t state;
    
    noc_flit_t cmd_flit;
    logic cmd_valid;
    logic cmd_ready;
    logic [3:0] target_tile_idx;
    logic [3:0] tx_dst_x, tx_dst_y;

    always_comb begin
        case (target_tile_idx)
            0: begin tx_dst_x = 0; tx_dst_y = 0; end
            1: begin tx_dst_x = 1; tx_dst_y = 0; end
            2: begin tx_dst_x = 0; tx_dst_y = 1; end
            3: begin tx_dst_x = 1; tx_dst_y = 1; end
            default: begin tx_dst_x = 0; tx_dst_y = 0; end
        endcase
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            busy <= 0;
            done_flag <= 0;
            tile_done_mask <= 0;
            target_tile_idx <= 0;
            cmd_valid <= 0;
            irq_done <= 0;
        end else begin
            if (clear_irq) begin
                done_flag <= 0;
                irq_done <= 0;
                tile_done_mask <= 0;
            end
            
            case (state)
                IDLE: begin
                    if (start_cmd) begin
                        state <= SEND_CONFIG;
                        busy <= 1;
                        target_tile_idx <= 0;
                    end
                end
                
                SEND_CONFIG: begin
                    if (cmd_ready) begin
                         if (target_tile_idx == 3) begin
                             state <= START_TILES;
                             target_tile_idx <= 0;
                         end else begin
                             target_tile_idx <= target_tile_idx + 1;
                         end
                    end
                end
                
                START_TILES: begin
                    if (cmd_ready) begin
                        if (target_tile_idx == 3) begin
                             state <= WAIT_DONE;
                        end else begin
                             target_tile_idx <= target_tile_idx + 1;
                        end
                    end
                end
                
                WAIT_DONE: begin
                    if (noc_in_valid) begin
                        if (noc_in_flit.src_x == 0 && noc_in_flit.src_y == 0) tile_done_mask[0] <= 1;
                        if (noc_in_flit.src_x == 1 && noc_in_flit.src_y == 0) tile_done_mask[1] <= 1;
                        if (noc_in_flit.src_x == 0 && noc_in_flit.src_y == 1) tile_done_mask[2] <= 1;
                        if (noc_in_flit.src_x == 1 && noc_in_flit.src_y == 1) tile_done_mask[3] <= 1;
                    end
                    
                    if (tile_done_mask == 4'b1111) begin
                        state <= IDLE;
                        busy <= 0;
                        done_flag <= 1;
                        irq_done <= 1;
                    end
                end
            endcase
            
            if (state == SEND_CONFIG || state == START_TILES) cmd_valid <= 1;
            else cmd_valid <= 0;
        end
    end

    always_comb begin
        cmd_flit = '0;
        cmd_flit.dst_x = tx_dst_x;
        cmd_flit.dst_y = tx_dst_y;
        cmd_flit.src_x = 0; 
        cmd_flit.src_y = 2;
        cmd_flit.pkt_type = NOC_CTRL; 
        if (state == SEND_CONFIG) cmd_flit.payload = {206'd0, 32'hC0_0F_16};
        else if (state == START_TILES) cmd_flit.payload = {206'd0, 32'h57_41_52_54};
    end
    assign noc_in_ready = 1;

    //=========================================================================
    // NoC TX Mux (CMD vs DMA)
    //=========================================================================
    // Fixed Priority: CMD > DMA (Assuming CMD is rare)
    // or DMA > CMD?
    // Control plane should likely preempt.
    
    always_comb begin
        if (cmd_valid) begin
            noc_out_valid = cmd_valid;
            noc_out_flit  = cmd_flit;
            cmd_ready     = noc_out_ready; // Pass ready to CMD
            dma_noc_ready = 0;             // Block DMA
        end else begin
            noc_out_valid = dma_noc_valid;
            noc_out_flit  = dma_noc_flit;
            cmd_ready     = 0;
            dma_noc_ready = noc_out_ready; // Pass ready to DMA
        end
    end

endmodule
