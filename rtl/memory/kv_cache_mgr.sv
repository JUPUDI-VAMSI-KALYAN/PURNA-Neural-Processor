//-----------------------------------------------------------------------------
// File: kv_cache_mgr.sv
// Description: KV Cache Manager for NPU V0
//              Manages address generation and cache eviction for LLM inference
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module kv_cache_mgr
    import npu_pkg::*;
#(
    parameter int MAX_SEQ_LEN   = 512,           // Max context length
    parameter int NUM_HEADS     = 8,             // Attention heads
    parameter int HEAD_DIM      = 64,            // Dimension per head
    parameter int SRAM_ADDR_W   = 20,
    parameter int CACHE_BASE    = 32'h00040000      // KV cache starts at bank 16
)(
    input  logic                      clk,
    input  logic                      rst_n,

    // Control
    input  logic                      new_sequence,    // Reset for new prompt
    input  logic                      new_token,       // Advance to next token
    input  logic [$clog2(NUM_HEADS)-1:0] head_id,     // Current head

    // Sequence info
    input  logic [$clog2(MAX_SEQ_LEN)-1:0] query_pos, // Current query position
    output logic [$clog2(MAX_SEQ_LEN)-1:0] cache_len, // Valid cache length

    // Address outputs (for current head)
    output logic [SRAM_ADDR_W-1:0]    k_write_addr,   // Where to write new K
    output logic [SRAM_ADDR_W-1:0]    v_write_addr,   // Where to write new V
    output logic [SRAM_ADDR_W-1:0]    k_read_base,    // Base addr for K reads
    output logic [SRAM_ADDR_W-1:0]    v_read_base,    // Base addr for V reads

    // Eviction
    output logic                      evict_valid,
    output logic [$clog2(MAX_SEQ_LEN)-1:0] evict_pos
);

    //=========================================================================
    // Constants
    //=========================================================================
    localparam int TOKENS_PER_HEAD = MAX_SEQ_LEN;
    localparam int BYTES_PER_TOKEN = HEAD_DIM;         // 64 bytes per token per head
    localparam int HEAD_STRIDE = TOKENS_PER_HEAD * BYTES_PER_TOKEN * 2;  // K + V

    //=========================================================================
    // Sequence Length Tracking
    //=========================================================================
    logic [$clog2(MAX_SEQ_LEN)-1:0] seq_length;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            seq_length <= '0;
        end else if (new_sequence) begin
            seq_length <= '0;
        end else if (new_token && {23'b0, seq_length} < (MAX_SEQ_LEN - 1)) begin
            seq_length <= seq_length + 1;
        end
    end

    assign cache_len = seq_length;

    //=========================================================================
    // Address Calculation
    //=========================================================================
    // Each head has dedicated K and V regions
    logic [SRAM_ADDR_W-1:0] head_base;

    assign head_base = CACHE_BASE[SRAM_ADDR_W-1:0] + SRAM_ADDR_W'(head_id * HEAD_STRIDE);

    // K region: first half of head's allocation
    assign k_read_base  = head_base;
    assign k_write_addr = head_base + SRAM_ADDR_W'(seq_length * BYTES_PER_TOKEN);

    // V region: second half of head's allocation
    assign v_read_base  = head_base + SRAM_ADDR_W'(TOKENS_PER_HEAD * BYTES_PER_TOKEN);
    assign v_write_addr = v_read_base + SRAM_ADDR_W'(seq_length * BYTES_PER_TOKEN);

    //=========================================================================
    // Sliding Window Eviction (for long sequences)
    //=========================================================================
    // When cache is full, oldest token is evicted
    logic cache_full;

    assign cache_full = ({23'b0, seq_length} == (MAX_SEQ_LEN - 1));

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            evict_valid <= 1'b0;
            evict_pos <= '0;
        end else if (new_token && cache_full) begin
            evict_valid <= 1'b1;
            evict_pos <= 9'({23'b0, seq_length} - MAX_SEQ_LEN + 1);  // Oldest position
        end else begin
            evict_valid <= 1'b0;
        end
    end

endmodule
