//-----------------------------------------------------------------------------
// File: sram_controller.sv
// Description: SRAM Controller for 32 MB on-chip memory
//              Manages multi-bank SRAM with arbitration between tile and DMA
//
//              Memory Organization:
//              - Bank 0-7:   Weight SRAM (8 MB, double-buffered)
//              - Bank 8-15:  Activation SRAM (8 MB, double-buffered)
//              - Bank 16-23: KV Cache SRAM (8 MB)
//              - Bank 24-31: Output/Scratch SRAM (8 MB)
//
//              Each bank: 256 KB = 4K entries × 64 bytes (512 bits)
//              Total: 32 banks × 256 KB = 32 MB
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module sram_controller
    import npu_pkg::*;
#(
    parameter int TOTAL_SIZE_KB = 32768,            // 32 MB
    parameter int BANK_COUNT    = 32,               // 32 banks
    parameter int BANK_WIDTH    = 512,              // 64 bytes per access
    parameter int BANK_DEPTH    = 4096,             // 4K entries per bank
    parameter int ADDR_WIDTH    = 20,               // Total address width
    parameter int BANK_ADDR_W   = $clog2(BANK_DEPTH),  // 12 bits
    parameter int BANK_SEL_W    = $clog2(BANK_COUNT)   // 5 bits
)(
    input  logic                         clk,
    input  logic                         rst_n,

    //=========================================================================
    // Tile Port 0: Weight Read (Read-only)
    //=========================================================================
    input  logic                         t0_req,
    input  logic [ADDR_WIDTH-1:0]        t0_addr,
    output logic [BANK_WIDTH-1:0]        t0_rdata,
    output logic                         t0_valid,

    //=========================================================================
    // Tile Port 1: Activation Read/Write
    //=========================================================================
    input  logic                         t1_req,
    input  logic                         t1_wen,
    input  logic [ADDR_WIDTH-1:0]        t1_addr,
    input  logic [BANK_WIDTH-1:0]        t1_wdata,
    output logic [BANK_WIDTH-1:0]        t1_rdata,
    output logic                         t1_valid,

    //=========================================================================
    // DMA Port: External Memory Transfers
    //=========================================================================
    input  logic                         dma_req,
    input  logic                         dma_wen,
    input  logic [ADDR_WIDTH-1:0]        dma_addr,
    input  logic [BANK_WIDTH-1:0]        dma_wdata,
    output logic [BANK_WIDTH-1:0]        dma_rdata,
    output logic                         dma_valid,

    //=========================================================================
    // Status
    //=========================================================================
    output logic [BANK_COUNT-1:0]        bank_busy
);

    //=========================================================================
    // Address Decode
    //=========================================================================
    // Address format: [bank_sel:5][bank_addr:12][byte_offset:3]
    // Total: 20 bits = log2(32MB)

    logic [BANK_SEL_W-1:0]  t0_bank_sel;
    logic [BANK_ADDR_W-1:0] t0_bank_addr;
    logic [BANK_SEL_W-1:0]  t1_bank_sel;
    logic [BANK_ADDR_W-1:0] t1_bank_addr;
    logic [BANK_SEL_W-1:0]  dma_bank_sel;
    logic [BANK_ADDR_W-1:0] dma_bank_addr;

    // Decode addresses (ignore byte offset [2:0])
    assign t0_bank_sel   = t0_addr[ADDR_WIDTH-1:BANK_ADDR_W+3];
    assign t0_bank_addr  = t0_addr[BANK_ADDR_W+2:3];
    assign t1_bank_sel   = t1_addr[ADDR_WIDTH-1:BANK_ADDR_W+3];
    assign t1_bank_addr  = t1_addr[BANK_ADDR_W+2:3];
    assign dma_bank_sel  = dma_addr[ADDR_WIDTH-1:BANK_ADDR_W+3];
    assign dma_bank_addr = dma_addr[BANK_ADDR_W+2:3];

    //=========================================================================
    // Bank Arbitration Logic
    //=========================================================================
    // Round-robin arbitration per bank when multiple ports access same bank
    // Priority: T0 > T1 > DMA (can be overridden with round-robin counter)

    typedef enum logic [1:0] {
        PORT_NONE = 2'b00,
        PORT_T0   = 2'b01,
        PORT_T1   = 2'b10,
        PORT_DMA  = 2'b11
    } port_select_t;

    port_select_t [BANK_COUNT-1:0] bank_grant;
    logic [BANK_COUNT-1:0] bank_t0_req, bank_t1_req, bank_dma_req;
    logic [BANK_COUNT-1:0] bank_wen;
    logic [BANK_ADDR_W-1:0] bank_addr [BANK_COUNT-1:0];
    logic [BANK_WIDTH-1:0]  bank_wdata [BANK_COUNT-1:0];

    // Decode which bank each port is requesting
    always_comb begin
        bank_t0_req = '0;
        bank_t1_req = '0;
        bank_dma_req = '0;

        if (t0_req) begin
            bank_t0_req[t0_bank_sel] = 1'b1;
        end
        if (t1_req) begin
            bank_t1_req[t1_bank_sel] = 1'b1;
        end
        if (dma_req) begin
            bank_dma_req[dma_bank_sel] = 1'b1;
        end
    end

    // Arbitrate per bank (simple fixed priority: T0 > T1 > DMA)
    always_comb begin
        for (int i = 0; i < BANK_COUNT; i++) begin
            bank_grant[i] = PORT_NONE;
            bank_wen[i] = 1'b0;
            bank_addr[i] = '0;
            bank_wdata[i] = '0;

            if (bank_t0_req[i]) begin
                // T0 is read-only
                bank_grant[i] = PORT_T0;
                bank_addr[i] = t0_bank_addr;
            end
            else if (bank_t1_req[i]) begin
                bank_grant[i] = PORT_T1;
                bank_wen[i] = t1_wen;
                bank_addr[i] = t1_bank_addr;
                bank_wdata[i] = t1_wdata;
            end
            else if (bank_dma_req[i]) begin
                bank_grant[i] = PORT_DMA;
                bank_wen[i] = dma_wen;
                bank_addr[i] = dma_bank_addr;
                bank_wdata[i] = dma_wdata;
            end
        end
    end

    // Bank busy status
    assign bank_busy = bank_t0_req | bank_t1_req | bank_dma_req;

    //=========================================================================
    // SRAM Bank Instantiation
    //=========================================================================
    logic [BANK_WIDTH-1:0] bank_rdata [BANK_COUNT-1:0];

    genvar b;
    generate
        for (b = 0; b < BANK_COUNT; b++) begin : gen_banks
            sram_sp #(
                .DATA_WIDTH(BANK_WIDTH),
                .DEPTH(BANK_DEPTH)
            ) u_bank (
                .clk(clk),
                .rst_n(rst_n),
                .ce(bank_grant[b] != PORT_NONE),
                .we(bank_wen[b]),
                .addr(bank_addr[b]),
                .din(bank_wdata[b]),
                .dout(bank_rdata[b])
            );
        end
    endgenerate

    //=========================================================================
    // Response Routing
    //=========================================================================
    // Register the granted port to route read data back
    port_select_t [BANK_COUNT-1:0] bank_grant_r;
    logic [BANK_SEL_W-1:0] t0_bank_sel_r, t1_bank_sel_r, dma_bank_sel_r;

    // Register to track if the previous cycle's request was a write
    logic t1_wen_r, dma_wen_r;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bank_grant_r <= '{default: PORT_NONE};
            t0_bank_sel_r <= '0;
            t1_bank_sel_r <= '0;
            dma_bank_sel_r <= '0;
            t1_wen_r <= 1'b0;
            dma_wen_r <= 1'b0;
            t0_valid <= 1'b0;
            t1_valid <= 1'b0;
            dma_valid <= 1'b0;
        end else begin
            // Pipeline grant info for response routing
            bank_grant_r <= bank_grant;
            t0_bank_sel_r <= t0_bank_sel;
            t1_bank_sel_r <= t1_bank_sel;
            dma_bank_sel_r <= dma_bank_sel;
            t1_wen_r <= t1_wen;
            dma_wen_r <= dma_wen;

            // Valid signals asserted ONE cycle after grant for reads (SRAM latency)
            // T0 is always read-only
            t0_valid <= (bank_grant_r[t0_bank_sel_r] == PORT_T0);
            // T1 and DMA valid only if it was a read operation
            t1_valid <= (bank_grant_r[t1_bank_sel_r] == PORT_T1) && !t1_wen_r;
            dma_valid <= (bank_grant_r[dma_bank_sel_r] == PORT_DMA) && !dma_wen_r;
        end
    end

    // Route read data to the requesting port
    always_comb begin
        t0_rdata = bank_rdata[t0_bank_sel_r];
        t1_rdata = bank_rdata[t1_bank_sel_r];
        dma_rdata = bank_rdata[dma_bank_sel_r];
    end

    //=========================================================================
    // Assertions for Debugging
    //=========================================================================
    // synthesis translate_off
    // Check for bank conflicts (multiple ports accessing same bank)
    always_ff @(posedge clk) begin
        if (rst_n) begin
            for (int i = 0; i < BANK_COUNT; i++) begin
                automatic int req_count = 0;
                if (bank_t0_req[i]) req_count++;
                if (bank_t1_req[i]) req_count++;
                if (bank_dma_req[i]) req_count++;

                if (req_count > 1) begin
                    $display("WARNING: Bank %0d conflict - %0d ports requesting", i, req_count);
                end
            end
        end
    end
    // synthesis translate_on

endmodule
