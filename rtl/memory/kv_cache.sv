//-----------------------------------------------------------------------------
// File: kv_cache.sv
// Description: KV Cache Buffer (12MB)
//              Specialized cache for transformer key-value storage
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module kv_cache
    import npu_pkg::*;
#(
    parameter int CACHE_SIZE   = KV_CACHE_SIZE,             // 12MB default
    parameter int DATA_WIDTH   = NOC_DATA_WIDTH,            // 256-bit access
    parameter int NUM_HEADS    = 32,                        // Number of attention heads
    parameter int HEAD_DIM     = 128,                       // Dimension per head
    parameter int MAX_SEQ_LEN  = 2048,                      // Maximum sequence length
    parameter int ADDR_WIDTH   = $clog2(CACHE_SIZE)
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  logic [$clog2(MAX_SEQ_LEN)-1:0] seq_pos,         // Current sequence position
    input  logic                        new_sequence,       // Start new sequence
    input  logic                        append_kv,          // Append new KV pair

    //-------------------------------------------------------------------------
    // Key Write Interface
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       key_wr_addr,
    input  logic [DATA_WIDTH-1:0]       key_wdata,
    input  logic                        key_we,
    output logic                        key_wr_ready,

    //-------------------------------------------------------------------------
    // Value Write Interface
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       val_wr_addr,
    input  logic [DATA_WIDTH-1:0]       val_wdata,
    input  logic                        val_we,
    output logic                        val_wr_ready,

    //-------------------------------------------------------------------------
    // Key Read Interface (for attention score computation)
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       key_rd_addr,
    output logic [DATA_WIDTH-1:0]       key_rdata,
    input  logic                        key_re,
    output logic                        key_rd_valid,

    //-------------------------------------------------------------------------
    // Value Read Interface (for attention output computation)
    //-------------------------------------------------------------------------
    input  logic [ADDR_WIDTH-1:0]       val_rd_addr,
    output logic [DATA_WIDTH-1:0]       val_rdata,
    input  logic                        val_re,
    output logic                        val_rd_valid,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        full,               // Cache full
    output logic [$clog2(MAX_SEQ_LEN)-1:0] current_len      // Current sequence length
);

    //=========================================================================
    // Cache Organization
    //=========================================================================
    // Layout: [head_idx][seq_pos][head_dim]
    // Key and Value stored in separate regions

    // TODO: Instantiate separate K and V SRAMs
    // TODO: Implement head-based banking for parallel access

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Sequence position management
    // - Track current sequence length
    // - Handle sequence reset

    // TODO: KV append logic
    // - Write new K and V at current position
    // - Increment sequence pointer

    // TODO: Read access patterns
    // - Support reading all K's for attention score computation
    // - Support reading V's based on attention weights

    // TODO: Circular buffer mode for long sequences (optional)

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign key_wr_ready = 1'b1;
    assign val_wr_ready = 1'b1;
    assign key_rdata    = '0;
    assign key_rd_valid = 1'b0;
    assign val_rdata    = '0;
    assign val_rd_valid = 1'b0;
    assign full         = 1'b0;
    assign current_len  = '0;

endmodule
