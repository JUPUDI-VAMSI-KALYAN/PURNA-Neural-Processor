//-----------------------------------------------------------------------------
// File: axi_interface.sv
// Description: AXI4-Lite Interface for NPU Host Communication
//              Register-based control and status access
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module axi_interface
    import npu_pkg::*;
#(
    parameter int ADDR_WIDTH = 12,
    parameter int DATA_WIDTH = 32
)(
    input  logic                      clk,
    input  logic                      rst_n,

    // =========================================================================
    // AXI4-Lite Slave
    // =========================================================================
    input  logic                      s_axil_awvalid,
    input  logic [ADDR_WIDTH-1:0]     s_axil_awaddr,
    output logic                      s_axil_awready,

    input  logic                      s_axil_wvalid,
    input  logic [DATA_WIDTH-1:0]     s_axil_wdata,
    input  logic [DATA_WIDTH/8-1:0]   s_axil_wstrb,
    output logic                      s_axil_wready,

    output logic                      s_axil_bvalid,
    output logic [1:0]                s_axil_bresp,
    input  logic                      s_axil_bready,

    input  logic                      s_axil_arvalid,
    input  logic [ADDR_WIDTH-1:0]     s_axil_araddr,
    output logic                      s_axil_arready,

    output logic                      s_axil_rvalid,
    output logic [DATA_WIDTH-1:0]     s_axil_rdata,
    output logic [1:0]                s_axil_rresp,
    input  logic                      s_axil_rready,

    // =========================================================================
    // NPU Control outputs
    // =========================================================================
    output logic                      npu_start,
    output logic                      npu_reset,
    output logic [15:0]               cfg_seq_len,
    output logic [15:0]               cfg_head_dim,
    output logic [31:0]               cfg_scale,
    output logic [7:0]                cfg_zero_point,

    // =========================================================================
    // DMA Control outputs
    // =========================================================================
    output logic                      dma_start,
    output logic                      dma_direction,
    output logic [39:0]               dma_src_addr,
    output logic [39:0]               dma_dst_addr,
    output logic [23:0]               dma_length,

    // =========================================================================
    // Firmware Load outputs
    // =========================================================================
    output logic                      fw_we,
    output logic [15:0]               fw_addr,
    output logic [31:0]               fw_wdata,

    // =========================================================================
    // Status inputs
    // =========================================================================
    input  logic [3:0]                tile_active,
    input  logic                      npu_busy,
    input  logic                      npu_done,
    input  logic                      dma_done,

    // =========================================================================
    // Interrupt output
    // =========================================================================
    output logic                      irq
);

    //=========================================================================
    // Register Addresses (Word-aligned)
    //=========================================================================
    localparam logic [9:0] ADDR_VERSION      = 10'h000;
    localparam logic [9:0] ADDR_STATUS       = 10'h001;
    localparam logic [9:0] ADDR_CONTROL      = 10'h002;
    localparam logic [9:0] ADDR_IRQ_STATUS   = 10'h003;
    localparam logic [9:0] ADDR_IRQ_MASK     = 10'h004;
    localparam logic [9:0] ADDR_CFG_SEQ_LEN  = 10'h008;
    localparam logic [9:0] ADDR_CFG_HEAD_DIM = 10'h009;
    localparam logic [9:0] ADDR_CFG_SCALE    = 10'h00A;
    localparam logic [9:0] ADDR_CFG_ZERO_PT  = 10'h00B;
    localparam logic [9:0] ADDR_DMA_SRC_LO   = 10'h010;
    localparam logic [9:0] ADDR_DMA_SRC_HI   = 10'h011;
    localparam logic [9:0] ADDR_DMA_DST_LO   = 10'h012;
    localparam logic [9:0] ADDR_DMA_DST_HI   = 10'h013;
    localparam logic [9:0] ADDR_DMA_LENGTH   = 10'h014;
    localparam logic [9:0] ADDR_DMA_CONTROL  = 10'h015;
    localparam logic [9:0] ADDR_PERF_CYCLES  = 10'h020;
    localparam logic [9:0] ADDR_PERF_TILE    = 10'h021;
    localparam logic [9:0] ADDR_PERF_DMA     = 10'h022;
    localparam logic [9:0] ADDR_FW_ADDR      = 10'h040;
    localparam logic [9:0] ADDR_FW_DATA      = 10'h041;
    localparam logic [9:0] ADDR_FW_CONTROL   = 10'h042;

    //=========================================================================
    // Register Storage
    //=========================================================================
    logic [31:0] reg_control;
    logic [31:0] reg_irq_mask;
    logic [31:0] reg_irq_status;
    logic [31:0] reg_cfg_seq_len;
    logic [31:0] reg_cfg_head_dim;
    logic [31:0] reg_cfg_scale;
    logic [31:0] reg_cfg_zero_pt;
    logic [31:0] reg_dma_src_lo;
    logic [31:0] reg_dma_src_hi;
    logic [31:0] reg_dma_dst_lo;
    logic [31:0] reg_dma_dst_hi;
    logic [31:0] reg_dma_length;
    logic [31:0] reg_dma_control;
    logic [31:0] reg_fw_addr;
    logic [31:0] reg_fw_control;

    // Performance counters
    logic [31:0] perf_cycles;
    logic [31:0] perf_tile_active;
    logic [31:0] perf_dma_active;

    //=========================================================================
    // AXI Write Channel
    //=========================================================================
    logic [ADDR_WIDTH-1:0] write_addr;
    logic write_addr_valid;

    // Write address handshake
    assign s_axil_awready = !write_addr_valid || (s_axil_wvalid && s_axil_wready);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            write_addr_valid <= 1'b0;
            write_addr <= '0;
        end else begin
            if (s_axil_awvalid && s_axil_awready) begin
                write_addr <= s_axil_awaddr;
                write_addr_valid <= 1'b1;
            end else if (s_axil_wvalid && s_axil_wready) begin
                write_addr_valid <= 1'b0;
            end
        end
    end

    // Write data handshake
    assign s_axil_wready = write_addr_valid;

    // Write response
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axil_bvalid <= 1'b0;
        end else begin
            if (s_axil_wvalid && s_axil_wready) begin
                s_axil_bvalid <= 1'b1;
            end else if (s_axil_bvalid && s_axil_bready) begin
                s_axil_bvalid <= 1'b0;
            end
        end
    end

    assign s_axil_bresp = 2'b00;  // OKAY

    // Register writes
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_control <= '0;
            reg_irq_mask <= '0;
            reg_cfg_seq_len <= 32'd128;     // Default sequence length
            reg_cfg_head_dim <= 32'd64;     // Default head dimension
            reg_cfg_scale <= 32'h3F800000;  // 1.0 in float32
            reg_cfg_zero_pt <= '0;
            reg_dma_src_lo <= '0;
            reg_dma_src_hi <= '0;
            reg_dma_dst_lo <= '0;
            reg_dma_dst_hi <= '0;
            reg_dma_length <= '0;
            reg_dma_control <= '0;
            reg_fw_addr <= '0;
            reg_fw_control <= '0;
            fw_we <= 1'b0;
        end else begin
            // Clear one-shot signals
            fw_we <= 1'b0;

            // Auto-clear start bits
            if (reg_control[0]) reg_control[0] <= 1'b0;
            if (reg_dma_control[0]) reg_dma_control[0] <= 1'b0;

            // Process write
            if (s_axil_wvalid && s_axil_wready) begin
                case (write_addr[11:2])
                    ADDR_CONTROL: begin
                        reg_control <= s_axil_wdata;
                    end
                    ADDR_IRQ_MASK: begin
                        reg_irq_mask <= s_axil_wdata;
                    end
                    ADDR_CFG_SEQ_LEN: begin
                        reg_cfg_seq_len <= s_axil_wdata;
                    end
                    ADDR_CFG_HEAD_DIM: begin
                        reg_cfg_head_dim <= s_axil_wdata;
                    end
                    ADDR_CFG_SCALE: begin
                        reg_cfg_scale <= s_axil_wdata;
                    end
                    ADDR_CFG_ZERO_PT: begin
                        reg_cfg_zero_pt <= s_axil_wdata;
                    end
                    ADDR_DMA_SRC_LO: begin
                        reg_dma_src_lo <= s_axil_wdata;
                    end
                    ADDR_DMA_SRC_HI: begin
                        reg_dma_src_hi <= s_axil_wdata;
                    end
                    ADDR_DMA_DST_LO: begin
                        reg_dma_dst_lo <= s_axil_wdata;
                    end
                    ADDR_DMA_DST_HI: begin
                        reg_dma_dst_hi <= s_axil_wdata;
                    end
                    ADDR_DMA_LENGTH: begin
                        reg_dma_length <= s_axil_wdata;
                    end
                    ADDR_DMA_CONTROL: begin
                        reg_dma_control <= s_axil_wdata;
                    end
                    ADDR_FW_ADDR: begin
                        reg_fw_addr <= s_axil_wdata;
                    end
                    ADDR_FW_DATA: begin
                        // Auto-increment firmware address
                        fw_we <= 1'b1;
                        reg_fw_addr <= reg_fw_addr + 1;
                    end
                    ADDR_FW_CONTROL: begin
                        reg_fw_control <= s_axil_wdata;
                    end
                endcase
            end
        end
    end

    assign fw_wdata = s_axil_wdata;

    //=========================================================================
    // AXI Read Channel
    //=========================================================================
    assign s_axil_arready = !s_axil_rvalid || s_axil_rready;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axil_rvalid <= 1'b0;
            s_axil_rdata <= '0;
        end else begin
            if (s_axil_arvalid && s_axil_arready) begin
                s_axil_rvalid <= 1'b1;
                case (s_axil_araddr[11:2])
                    ADDR_VERSION: begin
                        s_axil_rdata <= 32'h0001_0000;  // Version 1.0
                    end
                    ADDR_STATUS: begin
                        s_axil_rdata <= {28'b0, tile_active};
                    end
                    ADDR_CONTROL: begin
                        s_axil_rdata <= reg_control;
                    end
                    ADDR_IRQ_STATUS: begin
                        s_axil_rdata <= reg_irq_status;
                    end
                    ADDR_IRQ_MASK: begin
                        s_axil_rdata <= reg_irq_mask;
                    end
                    ADDR_CFG_SEQ_LEN: begin
                        s_axil_rdata <= reg_cfg_seq_len;
                    end
                    ADDR_CFG_HEAD_DIM: begin
                        s_axil_rdata <= reg_cfg_head_dim;
                    end
                    ADDR_CFG_SCALE: begin
                        s_axil_rdata <= reg_cfg_scale;
                    end
                    ADDR_CFG_ZERO_PT: begin
                        s_axil_rdata <= reg_cfg_zero_pt;
                    end
                    ADDR_DMA_SRC_LO: begin
                        s_axil_rdata <= reg_dma_src_lo;
                    end
                    ADDR_DMA_SRC_HI: begin
                        s_axil_rdata <= reg_dma_src_hi;
                    end
                    ADDR_DMA_DST_LO: begin
                        s_axil_rdata <= reg_dma_dst_lo;
                    end
                    ADDR_DMA_DST_HI: begin
                        s_axil_rdata <= reg_dma_dst_hi;
                    end
                    ADDR_DMA_LENGTH: begin
                        s_axil_rdata <= reg_dma_length;
                    end
                    ADDR_DMA_CONTROL: begin
                        s_axil_rdata <= reg_dma_control;
                    end
                    ADDR_PERF_CYCLES: begin
                        s_axil_rdata <= perf_cycles;
                    end
                    ADDR_PERF_TILE: begin
                        s_axil_rdata <= perf_tile_active;
                    end
                    ADDR_PERF_DMA: begin
                        s_axil_rdata <= perf_dma_active;
                    end
                    ADDR_FW_ADDR: begin
                        s_axil_rdata <= reg_fw_addr;
                    end
                    ADDR_FW_CONTROL: begin
                        s_axil_rdata <= reg_fw_control;
                    end
                    default: begin
                        s_axil_rdata <= 32'hDEAD_BEEF;
                    end
                endcase
            end else if (s_axil_rvalid && s_axil_rready) begin
                s_axil_rvalid <= 1'b0;
            end
        end
    end

    assign s_axil_rresp = 2'b00;  // OKAY

    //=========================================================================
    // Interrupt Status (Read-Clear)
    //=========================================================================
    logic npu_done_prev;
    logic dma_done_prev;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            reg_irq_status <= '0;
            npu_done_prev <= 1'b0;
            dma_done_prev <= 1'b0;
        end else begin
            // Track previous values for edge detection
            npu_done_prev <= npu_done;
            dma_done_prev <= dma_done;

            // Set status bits on rising edges
            if (npu_done && !npu_done_prev) begin
                reg_irq_status[0] <= 1'b1;
            end
            if (dma_done && !dma_done_prev) begin
                reg_irq_status[1] <= 1'b1;
            end

            // Clear on read
            if (s_axil_arvalid && s_axil_arready && (s_axil_araddr[11:2] == ADDR_IRQ_STATUS)) begin
                reg_irq_status <= '0;
            end
        end
    end

    // Generate interrupt
    assign irq = |(reg_irq_status & reg_irq_mask);

    //=========================================================================
    // Performance Counters
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            perf_cycles <= '0;
            perf_tile_active <= '0;
            perf_dma_active <= '0;
        end else begin
            if (npu_busy) begin
                perf_cycles <= perf_cycles + 1;
            end
            if (|tile_active) begin
                perf_tile_active <= perf_tile_active + 1;
            end
            if (!dma_done) begin
                perf_dma_active <= perf_dma_active + 1;
            end
        end
    end

    //=========================================================================
    // Output Assignments
    //=========================================================================
    assign npu_start = reg_control[0];
    assign npu_reset = reg_control[1];

    assign cfg_seq_len = reg_cfg_seq_len[15:0];
    assign cfg_head_dim = reg_cfg_head_dim[15:0];
    assign cfg_scale = reg_cfg_scale;
    assign cfg_zero_point = reg_cfg_zero_pt[7:0];

    assign dma_start = reg_dma_control[0];
    assign dma_direction = reg_dma_control[1];
    assign dma_src_addr = {reg_dma_src_hi[7:0], reg_dma_src_lo};
    assign dma_dst_addr = {reg_dma_dst_hi[7:0], reg_dma_dst_lo};
    assign dma_length = reg_dma_length[23:0];

    assign fw_addr = reg_fw_addr[15:0];

endmodule
