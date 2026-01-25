//-----------------------------------------------------------------------------
// File: weight_buffer.sv
// Description: Weight Buffer (12MB)
//              Banked SRAM structure for weight storage and streaming
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module weight_buffer
    import npu_pkg::*;
#(
    parameter int BUFFER_SIZE  = WEIGHT_BUF_SIZE,           // 12MB default
    parameter int DATA_WIDTH   = NOC_DATA_WIDTH,            // 256-bit access
    parameter int NUM_BANKS    = 16,                        // Number of banks
    parameter int BANK_SIZE    = BUFFER_SIZE / NUM_BANKS,   // Size per bank
    parameter int ADDR_WIDTH   = $clog2(BUFFER_SIZE)
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // DMA Write Interface (loading weights from external memory)
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       dma_addr,           // DMA address
    input  logic [DATA_WIDTH-1:0]       dma_wdata,          // DMA write data
    input  logic                        dma_we,             // DMA write enable
    input  logic                        dma_valid,
    output logic                        dma_ready,

    //-------------------------------------------------------------------------
    // Systolic Array Read Interface (streaming to array)
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       sa_addr,            // Systolic array address
    output logic [DATA_WIDTH-1:0]       sa_rdata,           // Read data to array
    input  logic                        sa_re,              // Read enable
    output logic                        sa_valid,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        busy,               // Buffer busy
    output logic [ADDR_WIDTH-1:0]       fill_level          // Current fill level
);

    //=========================================================================
    // Internal Signals
    //=========================================================================
    
    // Bank selection and addressing
    localparam int BANK_ADDR_WIDTH = $clog2(BANK_SIZE);
    localparam int BANK_SEL_WIDTH = $clog2(NUM_BANKS);
    
    logic [BANK_SEL_WIDTH-1:0] dma_bank_sel, sa_bank_sel;
    logic [BANK_ADDR_WIDTH-1:0] dma_bank_addr, sa_bank_addr;
    
    // Bank interface signals
    logic [NUM_BANKS-1:0] bank_dma_we;
    logic [NUM_BANKS-1:0] bank_sa_re;
    logic [NUM_BANKS-1:0][DATA_WIDTH-1:0] bank_dma_wdata;
    logic [NUM_BANKS-1:0][DATA_WIDTH-1:0] bank_sa_rdata;
    logic [NUM_BANKS-1:0] bank_sa_valid;
    
    // Address decoding
    assign dma_bank_sel = dma_addr[ADDR_WIDTH-1:BANK_ADDR_WIDTH];
    assign dma_bank_addr = dma_addr[BANK_ADDR_WIDTH-1:0];
    assign sa_bank_sel = sa_addr[ADDR_WIDTH-1:BANK_ADDR_WIDTH];
    assign sa_bank_addr = sa_addr[BANK_ADDR_WIDTH-1:0];
    
    // Bank write enable generation
    always_comb begin
        bank_dma_we = '0;
        bank_dma_wdata = '0;
        if (dma_valid && dma_we) begin
            bank_dma_we[dma_bank_sel] = 1'b1;
            bank_dma_wdata[dma_bank_sel] = dma_wdata;
        end
    end
    
    // Bank read enable generation
    always_comb begin
        bank_sa_re = '0;
        if (sa_re) begin
            bank_sa_re[sa_bank_sel] = 1'b1;
        end
    end
    
    // Output muxing
    assign sa_rdata = bank_sa_rdata[sa_bank_sel];
    assign sa_valid = bank_sa_valid[sa_bank_sel];
    assign dma_ready = 1'b1; // Always ready for writes
    
    // Status
    assign busy = |bank_dma_we || |bank_sa_re;
    assign fill_level = '0; // TODO: Implement fill level tracking

    //=========================================================================
    // Bank Instantiation
    //=========================================================================
    
    localparam int BYTE_OFFSET = $clog2(DATA_WIDTH/8);
    localparam int SRAM_DEPTH = BANK_SIZE / (DATA_WIDTH/8);
    localparam int SRAM_ADDR_WIDTH = $clog2(SRAM_DEPTH);

    genvar bank_i;
    generate
        for (bank_i = 0; bank_i < NUM_BANKS; bank_i++) begin : gen_banks
            sram_sp #(
                .DEPTH(SRAM_DEPTH),
                .DATA_WIDTH(DATA_WIDTH)
            ) u_bank (
                .clk(clk),
                .rst_n(rst_n),
                .ce(bank_dma_we[bank_i] || bank_sa_re[bank_i]),
                .addr(bank_dma_we[bank_i] ? dma_bank_addr[SRAM_ADDR_WIDTH+BYTE_OFFSET-1:BYTE_OFFSET] : 
                                            sa_bank_addr[SRAM_ADDR_WIDTH+BYTE_OFFSET-1:BYTE_OFFSET]),
                .we(bank_dma_we[bank_i]),
                .din(bank_dma_wdata[bank_i]),
                .dout(bank_sa_rdata[bank_i])
            );
            
            // Generate valid signal (1 cycle delay for read)
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    bank_sa_valid[bank_i] <= 1'b0;
                end else begin
                    bank_sa_valid[bank_i] <= bank_sa_re[bank_i];
                end
            end
        end
    endgenerate

endmodule
