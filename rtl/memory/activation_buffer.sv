//-----------------------------------------------------------------------------
// File: activation_buffer.sv
// Description: Activation Buffer (8MB)
//              Double-buffered structure for ping-pong operation
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module activation_buffer
    import npu_pkg::*;
#(
    parameter int BUFFER_SIZE  = ACT_BUF_SIZE,              // 8MB default
    parameter int DATA_WIDTH   = NOC_DATA_WIDTH,            // 256-bit access
    parameter int NUM_BANKS    = 8,                         // Number of banks
    parameter int ADDR_WIDTH   = $clog2(BUFFER_SIZE)
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  logic                        swap_buffers,       // Swap ping/pong buffers

    //-------------------------------------------------------------------------
    // DMA Write Interface (loading from external memory)
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       dma_addr,
    input  logic [DATA_WIDTH-1:0]       dma_wdata,
    input  logic                        dma_we,
    input  logic                        dma_valid,
    output logic                        dma_ready,

    //-------------------------------------------------------------------------
    // Systolic Array Read Interface
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       sa_rd_addr,
    output logic [DATA_WIDTH-1:0]       sa_rdata,
    input  logic                        sa_re,
    output logic                        sa_rd_valid,

    //-------------------------------------------------------------------------
    // Systolic Array Write Interface (storing intermediate results)
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       sa_wr_addr,
    input  logic [DATA_WIDTH-1:0]       sa_wdata,
    input  logic                        sa_we,
    output logic                        sa_wr_ready,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        busy,
    output logic                        ping_active         // Which buffer is active
);

    //=========================================================================
    // Internal Signals
    //=========================================================================
    
    // Ping-pong buffer control
    logic ping_active_reg;
    
    // Bank selection and addressing
    localparam int BANK_ADDR_WIDTH = $clog2(BUFFER_SIZE / NUM_BANKS);
    localparam int BANK_SEL_WIDTH = $clog2(NUM_BANKS);
    
    logic [BANK_SEL_WIDTH-1:0] dma_bank_sel, sa_rd_bank_sel, sa_wr_bank_sel;
    logic [BANK_ADDR_WIDTH-1:0] dma_bank_addr, sa_rd_bank_addr, sa_wr_bank_addr;
    
    // Bank interface signals for ping buffer
    logic [NUM_BANKS-1:0] ping_dma_we, ping_sa_re, ping_sa_we;
    logic [NUM_BANKS-1:0][DATA_WIDTH-1:0] ping_dma_wdata, ping_sa_wdata;
    logic [NUM_BANKS-1:0][DATA_WIDTH-1:0] ping_sa_rdata;
    logic [NUM_BANKS-1:0] ping_sa_rd_valid;
    
    // Bank interface signals for pong buffer
    logic [NUM_BANKS-1:0] pong_dma_we, pong_sa_re, pong_sa_we;
    logic [NUM_BANKS-1:0][DATA_WIDTH-1:0] pong_dma_wdata, pong_sa_wdata;
    logic [NUM_BANKS-1:0][DATA_WIDTH-1:0] pong_sa_rdata;
    logic [NUM_BANKS-1:0] pong_sa_rd_valid;
    
    // Buffer swap control
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ping_active_reg <= 1'b1; // Start with ping active
        end else if (swap_buffers) begin
            ping_active_reg <= ~ping_active_reg;
        end
    end
    
    assign ping_active = ping_active_reg;
    
    // Address decoding
    assign dma_bank_sel = dma_addr[ADDR_WIDTH-1:BANK_ADDR_WIDTH];
    assign dma_bank_addr = dma_addr[BANK_ADDR_WIDTH-1:0];
    assign sa_rd_bank_sel = sa_rd_addr[ADDR_WIDTH-1:BANK_ADDR_WIDTH];
    assign sa_rd_bank_addr = sa_rd_addr[BANK_ADDR_WIDTH-1:0];
    assign sa_wr_bank_sel = sa_wr_addr[ADDR_WIDTH-1:BANK_ADDR_WIDTH];
    assign sa_wr_bank_addr = sa_wr_addr[BANK_ADDR_WIDTH-1:0];
    
    // Bank control logic - route to active/inactive buffers
    always_comb begin
        // Initialize all signals
        ping_dma_we = '0;
        pong_dma_we = '0;
        ping_sa_re = '0;
        pong_sa_re = '0;
        ping_sa_we = '0;
        pong_sa_we = '0;
        ping_dma_wdata = '0;
        pong_dma_wdata = '0;
        ping_sa_wdata = '0;
        pong_sa_wdata = '0;
        
        // DMA writes to inactive buffer
        if (dma_valid && dma_we) begin
            if (ping_active_reg) begin
                // Ping active, write to pong
                pong_dma_we[dma_bank_sel] = 1'b1;
                pong_dma_wdata[dma_bank_sel] = dma_wdata;
            end else begin
                // Pong active, write to ping
                ping_dma_we[dma_bank_sel] = 1'b1;
                ping_dma_wdata[dma_bank_sel] = dma_wdata;
            end
        end
        
        // SA reads from active buffer
        if (sa_re) begin
            if (ping_active_reg) begin
                ping_sa_re[sa_rd_bank_sel] = 1'b1;
            end else begin
                pong_sa_re[sa_rd_bank_sel] = 1'b1;
            end
        end
        
        // SA writes to active buffer
        if (sa_we) begin
            if (ping_active_reg) begin
                ping_sa_we[sa_wr_bank_sel] = 1'b1;
                ping_sa_wdata[sa_wr_bank_sel] = sa_wdata;
            end else begin
                pong_sa_we[sa_wr_bank_sel] = 1'b1;
                pong_sa_wdata[sa_wr_bank_sel] = sa_wdata;
            end
        end
    end
    
    // Output muxing
    assign sa_rdata = ping_active_reg ? ping_sa_rdata[sa_rd_bank_sel] : pong_sa_rdata[sa_rd_bank_sel];
    assign sa_rd_valid = ping_active_reg ? ping_sa_rd_valid[sa_rd_bank_sel] : pong_sa_rd_valid[sa_rd_bank_sel];
    assign dma_ready = 1'b1; // Always ready for writes
    assign sa_wr_ready = 1'b1; // Always ready for writes
    
    // Status
    assign busy = |ping_dma_we || |pong_dma_we || |ping_sa_re || |pong_sa_re || |ping_sa_we || |pong_sa_we;

    //=========================================================================
    // Double Buffer Structure - Ping Buffer
    //=========================================================================
    
    localparam int BYTE_OFFSET = $clog2(DATA_WIDTH/8);
    localparam int SRAM_DEPTH = (BUFFER_SIZE/2) / NUM_BANKS / (DATA_WIDTH/8);
    localparam int SRAM_ADDR_WIDTH = $clog2(SRAM_DEPTH);

    genvar ping_i;
    generate
        for (ping_i = 0; ping_i < NUM_BANKS; ping_i++) begin : gen_ping_banks
            sram_sp #(
                .DEPTH(SRAM_DEPTH),
                .DATA_WIDTH(DATA_WIDTH)
            ) u_ping_bank (
                .clk(clk),
                .rst_n(rst_n),
                .ce(ping_dma_we[ping_i] || ping_sa_we[ping_i] || ping_sa_re[ping_i]),
                .addr(ping_dma_we[ping_i] ? dma_bank_addr[SRAM_ADDR_WIDTH+BYTE_OFFSET-1:BYTE_OFFSET] : 
                      ping_sa_we[ping_i] ? sa_wr_bank_addr[SRAM_ADDR_WIDTH+BYTE_OFFSET-1:BYTE_OFFSET] : 
                                           sa_rd_bank_addr[SRAM_ADDR_WIDTH+BYTE_OFFSET-1:BYTE_OFFSET]),
                .we(ping_dma_we[ping_i] || ping_sa_we[ping_i]),
                .din(ping_dma_we[ping_i] ? ping_dma_wdata[ping_i] : ping_sa_wdata[ping_i]),
                .dout(ping_sa_rdata[ping_i])
            );
            
            // Generate valid signal (1 cycle delay for read)
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    ping_sa_rd_valid[ping_i] <= 1'b0;
                end else begin
                    ping_sa_rd_valid[ping_i] <= ping_sa_re[ping_i];
                end
            end
        end
    endgenerate
    
    //=========================================================================
    // Double Buffer Structure - Pong Buffer
    //=========================================================================
    
    genvar pong_i;
    generate
        for (pong_i = 0; pong_i < NUM_BANKS; pong_i++) begin : gen_pong_banks
            sram_sp #(
                .DEPTH(SRAM_DEPTH),
                .DATA_WIDTH(DATA_WIDTH)
            ) u_pong_bank (
                .clk(clk),
                .rst_n(rst_n),
                .ce(pong_dma_we[pong_i] || pong_sa_we[pong_i] || pong_sa_re[pong_i]),
                .addr(pong_dma_we[pong_i] ? dma_bank_addr[SRAM_ADDR_WIDTH+BYTE_OFFSET-1:BYTE_OFFSET] : 
                      pong_sa_we[pong_i] ? sa_wr_bank_addr[SRAM_ADDR_WIDTH+BYTE_OFFSET-1:BYTE_OFFSET] : 
                                           sa_rd_bank_addr[SRAM_ADDR_WIDTH+BYTE_OFFSET-1:BYTE_OFFSET]),
                .we(pong_dma_we[pong_i] || pong_sa_we[pong_i]),
                .din(pong_dma_we[pong_i] ? pong_dma_wdata[pong_i] : pong_sa_wdata[pong_i]),
                .dout(pong_sa_rdata[pong_i])
            );
            
            // Generate valid signal (1 cycle delay for read)
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    pong_sa_rd_valid[pong_i] <= 1'b0;
                end else begin
                    pong_sa_rd_valid[pong_i] <= pong_sa_re[pong_i];
                end
            end
        end
    endgenerate

endmodule
