//-----------------------------------------------------------------------------
// File: online_softmax.sv
// Description: Online Softmax Unit
//              Implements Flash Attention style online softmax computation
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module online_softmax
    import npu_pkg::*;
#(
    parameter int INPUT_WIDTH  = ACC_WIDTH,                 // Input precision
    parameter int OUTPUT_WIDTH = DATA_WIDTH_INT8,           // Output precision
    parameter int SEQ_LEN_MAX  = 2048                       // Maximum sequence length
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  logic                        start,              // Start softmax computation
    input  logic                        new_row,            // Start new row
    input  logic [$clog2(SEQ_LEN_MAX)-1:0] seq_len,         // Sequence length

    //-------------------------------------------------------------------------
    // Input Interface (attention scores)
    //-------------------------------------------------------------------------
    input  logic [INPUT_WIDTH-1:0]      score_in,           // Attention score input
    input  logic                        score_valid,
    output logic                        score_ready,

    //-------------------------------------------------------------------------
    // Output Interface (softmax probabilities)
    //-------------------------------------------------------------------------
    output logic [OUTPUT_WIDTH-1:0]     prob_out,           // Softmax probability
    output logic                        prob_valid,
    input  logic                        prob_ready,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        busy,
    output logic                        done
);

    //=========================================================================
    // Online Softmax State
    //=========================================================================
    // Running maximum: m = max(m, x_i)
    // Running sum: l = l * exp(m_old - m_new) + exp(x_i - m_new)
    // Online normalization avoids storing all values

    logic [INPUT_WIDTH-1:0]  running_max;
    logic [INPUT_WIDTH-1:0]  running_sum;
    logic [INPUT_WIDTH-1:0]  prev_max;

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Implement online max tracking
    // - Update running_max when new value exceeds current max

    // TODO: Implement exp approximation (polynomial or LUT-based)
    // - exp(x) approximation for fixed-point arithmetic

    // TODO: Implement running sum with rescaling
    // - l_new = l_old * exp(m_old - m_new) + exp(x_i - m_new)

    // TODO: Second pass for output generation
    // - prob_out = exp(x_i - m_final) / l_final

    // TODO: Quantization to output precision

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign score_ready = 1'b1;
    assign prob_out    = '0;
    assign prob_valid  = 1'b0;
    assign busy        = 1'b0;
    assign done        = 1'b0;

endmodule
