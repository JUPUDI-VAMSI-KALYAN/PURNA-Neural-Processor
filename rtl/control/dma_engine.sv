//-----------------------------------------------------------------------------
// File: dma_engine.sv
// Description: DMA Controller for external memory transfers
//              Supports burst transfers, scatter-gather, and strided access
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module dma_engine
    import npu_pkg::*;
#(
    parameter int NUM_CHANNELS = 4,                         // Number of DMA channels
    parameter int MAX_BURST    = 256                        // Maximum burst length
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Descriptor Interface (from software/sequencer)
    //-------------------------------------------------------------------------
    input  dma_desc_t                   desc_in,            // DMA descriptor
    input  logic                        desc_valid,
    output logic                        desc_ready,

    //-------------------------------------------------------------------------
    // External Memory Interface (to memory controller)
    //-------------------------------------------------------------------------
    output logic [DMA_ADDR_WIDTH-1:0]   mem_addr,
    output logic [DMA_DATA_WIDTH-1:0]   mem_wdata,
    input  logic [DMA_DATA_WIDTH-1:0]   mem_rdata,
    output logic                        mem_we,
    output logic                        mem_re,
    output logic [7:0]                  mem_burst_len,
    input  logic                        mem_ready,
    input  logic                        mem_rvalid,

    //-------------------------------------------------------------------------
    // Internal Buffer Interface (to weight/activation buffers)
    //-------------------------------------------------------------------------
    output logic [DMA_ADDR_WIDTH-1:0]   buf_addr,
    output logic [DMA_DATA_WIDTH-1:0]   buf_wdata,
    input  logic [DMA_DATA_WIDTH-1:0]   buf_rdata,
    output logic                        buf_we,
    output logic                        buf_re,
    input  logic                        buf_ready,
    input  logic                        buf_rvalid,

    //-------------------------------------------------------------------------
    // Status and Interrupts
    //-------------------------------------------------------------------------
    output logic                        busy,               // DMA active
    output logic                        done,               // Transfer complete
    output logic                        error,              // Error occurred
    output logic [NUM_CHANNELS-1:0]     channel_done        // Per-channel done
);

    //=========================================================================
    // Channel State
    //=========================================================================
    typedef enum logic [2:0] {
        CH_IDLE,
        CH_FETCH_DESC,
        CH_READ,
        CH_WRITE,
        CH_DONE,
        CH_ERROR
    } channel_state_t;

    channel_state_t ch_state [NUM_CHANNELS];

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Descriptor queue management
    // - Accept descriptors from sequencer
    // - Dispatch to available channels

    // TODO: Channel FSM
    // - Fetch descriptor parameters
    // - Execute read phase (external -> internal buffer)
    // - Execute write phase (internal buffer -> external)

    // TODO: Address generation
    // - Linear addressing
    // - Strided access patterns for tensor reshape

    // TODO: Burst management
    // - Split large transfers into max burst chunks
    // - Handle unaligned addresses

    // TODO: Arbitration between channels
    // TODO: Error handling (timeout, bus errors)

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign desc_ready    = 1'b1;
    assign mem_addr      = '0;
    assign mem_wdata     = '0;
    assign mem_we        = 1'b0;
    assign mem_re        = 1'b0;
    assign mem_burst_len = '0;
    assign buf_addr      = '0;
    assign buf_wdata     = '0;
    assign buf_we        = 1'b0;
    assign buf_re        = 1'b0;
    assign busy          = 1'b0;
    assign done          = 1'b0;
    assign error         = 1'b0;
    assign channel_done  = '0;

endmodule
