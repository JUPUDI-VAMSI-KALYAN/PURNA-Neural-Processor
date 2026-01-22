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
    // Double Buffer Structure
    //=========================================================================

    // TODO: Instantiate two buffer halves (ping/pong)
    // TODO: Implement buffer swap logic

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Ping-pong buffer management
    // - One buffer for current layer computation
    // - Other buffer for loading next layer / storing results

    // TODO: DMA write to inactive buffer
    // TODO: SA read from active buffer
    // TODO: SA write intermediate results

    // TODO: Bank arbitration and access scheduling

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign dma_ready    = 1'b1;
    assign sa_rdata     = '0;
    assign sa_rd_valid  = 1'b0;
    assign sa_wr_ready  = 1'b1;
    assign busy         = 1'b0;
    assign ping_active  = 1'b0;

endmodule
