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
    // Bank Instantiation
    //=========================================================================

    // TODO: Instantiate NUM_BANKS SRAM banks
    // TODO: Implement address decoding to select bank
    // TODO: Implement bank interleaving for bandwidth

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: DMA write path
    // - Accept DMA writes and route to appropriate bank
    // - Handle burst writes efficiently

    // TODO: Systolic array read path
    // - Stream weights to array with proper timing
    // - Support sequential and strided access patterns

    // TODO: Arbitration between DMA and SA access
    // TODO: Fill level tracking

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign dma_ready   = 1'b1;
    assign sa_rdata    = '0;
    assign sa_valid    = 1'b0;
    assign busy        = 1'b0;
    assign fill_level  = '0;

endmodule
