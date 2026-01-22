//-----------------------------------------------------------------------------
// File: online_softmax.sv
// Description: Online Softmax Unit for Flash Attention
//              Implements streaming softmax computation:
//              - First pass: accumulate scores, track running max and sum
//              - Second pass: output normalized probabilities
//
//              Algorithm:
//              For each score S[i]:
//                m_new = max(m, S[i])
//                d = d * exp(m - m_new) + exp(S[i] - m_new)
//                m = m_new
//              Output: P[i] = exp(S[i] - m) / d
//
//              Phase 1: Fixed sequence length, 8-bit LUT
//              Phase 2 TODOs: Variable length, higher precision LUT
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module online_softmax
    import npu_pkg::*;
#(
    parameter int SCORE_WIDTH = 16,                             // Input score width (signed)
    parameter int PROB_WIDTH = 16,                              // Output probability width
    parameter int EXP_LUT_DEPTH = 256,                          // exp() LUT entries
    parameter int MAX_SEQ_LEN = 64,                             // Maximum sequence length
    parameter int FRAC_BITS = 12                                // Fractional bits for fixed-point
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  logic                        start,                  // Start new sequence
    input  logic                        score_valid,            // Input score valid
    input  logic                        seq_done,               // Last score in sequence

    //-------------------------------------------------------------------------
    // Input Interface (attention scores from Q×K^T)
    //-------------------------------------------------------------------------
    input  logic signed [SCORE_WIDTH-1:0] score_in,

    //-------------------------------------------------------------------------
    // Output Interface (softmax probabilities)
    //-------------------------------------------------------------------------
    output logic                        prob_valid,
    output logic [PROB_WIDTH-1:0]       prob_out,               // Fixed-point [0,1)

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        busy,
    output logic                        ready                   // Ready for new sequence
);

    //=========================================================================
    // Local Parameters
    //=========================================================================
    localparam int SEQ_ADDR_W = $clog2(MAX_SEQ_LEN);

    // Exp LUT covers range [-8, 0] with 256 entries
    // Index 0 = exp(0) = 1.0, Index 255 = exp(-8) ≈ 0
    localparam int EXP_SCALE_SHIFT = 5;  // Scale factor: input >> 5 for LUT index

    // Fixed-point 1.0 representation
    localparam logic [PROB_WIDTH-1:0] FIXED_ONE = (1 << FRAC_BITS);

    //=========================================================================
    // FSM States
    //=========================================================================
    typedef enum logic [1:0] {
        IDLE,
        ACCUMULATE,     // First pass: find max, compute denominator
        OUTPUT,         // Second pass: output normalized probabilities
        DONE_STATE
    } softmax_state_t;

    softmax_state_t state, next_state;

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Running statistics
    logic signed [SCORE_WIDTH-1:0] running_max;
    logic [PROB_WIDTH+8-1:0] running_denom;  // Extra bits for accumulation

    // Score buffer for second pass
    logic signed [SCORE_WIDTH-1:0] score_buffer [MAX_SEQ_LEN-1:0];
    logic [SEQ_ADDR_W-1:0] write_ptr;
    logic [SEQ_ADDR_W-1:0] read_ptr;
    logic [SEQ_ADDR_W-1:0] score_count;

    // Exp LUT
    logic [PROB_WIDTH-1:0] exp_lut [EXP_LUT_DEPTH-1:0];

    // Computation signals
    logic signed [SCORE_WIDTH-1:0] score_diff;
    logic [PROB_WIDTH-1:0] exp_value;
    logic [PROB_WIDTH-1:0] rescale_factor;
    logic [PROB_WIDTH+8-1:0] rescaled_denom_comb;  // Combinational for rescaling

    // Output computation
    logic signed [SCORE_WIDTH-1:0] output_score;
    logic signed [SCORE_WIDTH-1:0] output_diff;
    logic [PROB_WIDTH-1:0] exp_output;
    logic [PROB_WIDTH+PROB_WIDTH-1:0] prob_product;

    // Reciprocal of denominator (approximation)
    logic [PROB_WIDTH-1:0] recip_denom;

    // Output control
    logic output_done;
    logic [PROB_WIDTH-1:0] prob_out_reg;  // Registered output
    logic prob_valid_reg;                  // Registered valid

    // Debug signals (can be removed later)
    logic [PROB_WIDTH-1:0] debug_exp_lut_0;
    assign debug_exp_lut_0 = exp_lut[0];

    //=========================================================================
    // Exp LUT Initialization
    // exp_lut[i] = exp(-i) in fixed-point with FRAC_BITS fractional bits
    // Index 0 = exp(0) = 1.0 = 4096 (for FRAC_BITS=12)
    // Index i maps to exp(-i) where i is the integer part of the unscaled diff
    // Since scores are scaled (32 = 1.0), idx = neg_diff >> 5 gives unscaled index
    //=========================================================================
    initial begin
        // Pre-computed exp(-i) values scaled by 2^FRAC_BITS
        // exp(0) = 4096, exp(-1) = 1507, exp(-2) = 554, ...
        exp_lut[0]   = 16'd4096;   // exp(0) = 1.0
        exp_lut[1]   = 16'd1507;   // exp(-1) ≈ 0.368
        exp_lut[2]   = 16'd554;    // exp(-2) ≈ 0.135
        exp_lut[3]   = 16'd204;    // exp(-3) ≈ 0.050
        exp_lut[4]   = 16'd75;     // exp(-4) ≈ 0.018
        exp_lut[5]   = 16'd28;     // exp(-5) ≈ 0.007
        exp_lut[6]   = 16'd10;     // exp(-6) ≈ 0.0025
        exp_lut[7]   = 16'd4;      // exp(-7) ≈ 0.0009
        exp_lut[8]   = 16'd1;      // exp(-8) ≈ 0.0003

        // Fill rest with minimum value (effectively zero)
        for (int i = 9; i < EXP_LUT_DEPTH; i++) begin
            exp_lut[i] = 16'd1;    // exp(-9+) ≈ 0
        end
    end

    //=========================================================================
    // Exp Lookup Function
    // Input: difference from max (should be <= 0), scaled by 32 (i.e., 32 = 1.0)
    // Output: exp(diff/32) in fixed-point
    // Example: diff = -320 represents -10.0, returns exp(-10) ≈ 0
    //=========================================================================
    function automatic logic [PROB_WIDTH-1:0] exp_lookup(
        input logic signed [SCORE_WIDTH-1:0] diff
    );
        logic [7:0] idx;
        logic signed [SCORE_WIDTH-1:0] neg_diff;
        // diff is negative or zero, negate and convert to unscaled index
        // Scores are scaled by 32, so divide by 32 (shift right by 5) to get actual value
        if (diff >= 0) begin
            return FIXED_ONE;  // exp(0) = 1.0
        end else begin
            neg_diff = -diff;
            // Convert scaled diff to unscaled index: idx = neg_diff / 32
            // If idx >= 8, exp is effectively 0 (returns 1 as minimum)
            idx = neg_diff[12:5];  // bits [12:5] gives us the LUT index (neg_diff >> 5)
            return exp_lut[idx];
        end
    endfunction

    //=========================================================================
    // Score Buffer Write (during accumulate phase)
    //=========================================================================
    always_ff @(posedge clk) begin
        if (state == ACCUMULATE && score_valid) begin
            score_buffer[write_ptr] <= score_in;
        end
    end

    //=========================================================================
    // Running Max Tracker
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            running_max <= {1'b1, {(SCORE_WIDTH-1){1'b0}}};  // Most negative value
        end else if (start) begin
            running_max <= {1'b1, {(SCORE_WIDTH-1){1'b0}}};
        end else if (state == ACCUMULATE && score_valid) begin
            if (score_in > running_max) begin
                running_max <= score_in;
            end
        end
    end

    //=========================================================================
    // Compute exp values for accumulation (combinational)
    //=========================================================================
    always_comb begin
        // Difference of current score from running max
        score_diff = score_in - running_max;

        // Exp lookup for current score
        exp_value = exp_lookup(score_diff);

        // Rescale factor when max changes: exp(old_max - new_max)
        if (score_in > running_max) begin
            rescale_factor = exp_lookup(running_max - score_in);
        end else begin
            rescale_factor = FIXED_ONE;
        end

        // Combinational rescaled denominator calculation
        rescaled_denom_comb = (running_denom * {{8{1'b0}}, rescale_factor}) >> FRAC_BITS;
    end

    //=========================================================================
    // Running Denominator (sum of exp values)
    // Algorithm: d = d * exp(m_old - m_new) + exp(S[i] - m_new)
    // When score_in > running_max: m_new = score_in, rescale old sum
    // Otherwise: m_new = running_max, just add exp(score - max)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            running_denom <= '0;
        end else if (start) begin
            running_denom <= '0;
        end else if (state == ACCUMULATE && score_valid) begin
            if (score_in > running_max) begin
                // New max found: rescale previous sum and add new exp (which is 1.0)
                // d_new = d_old * exp(m_old - m_new) + exp(0) = d_old * exp(m_old - S[i]) + 1.0
                running_denom <= rescaled_denom_comb + {{8{1'b0}}, FIXED_ONE};
            end else begin
                // No new max: just add exp(score - max)
                running_denom <= running_denom + {{8{1'b0}}, exp_value};
            end
        end
    end

    //=========================================================================
    // Write/Read Pointer Management
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            write_ptr <= '0;
            read_ptr <= '0;
            score_count <= '0;
        end else if (start) begin
            write_ptr <= '0;
            read_ptr <= '0;
            score_count <= '0;
        end else begin
            // Write pointer during accumulate
            if (state == ACCUMULATE && score_valid) begin
                write_ptr <= write_ptr + 1;
                score_count <= score_count + 1;
            end

            // Read pointer during output
            if (state == OUTPUT) begin
                if (read_ptr < score_count) begin
                    read_ptr <= read_ptr + 1;
                end
            end
        end
    end

    //=========================================================================
    // Reciprocal Approximation for Division
    // recip = 1/denom ≈ 2^(2*FRAC_BITS) / denom
    // Using shift-based approximation for Phase 1
    //=========================================================================
    logic [31:0] fixed_one_squared;
    logic [31:0] denom_for_div;
    logic [31:0] recip_result;

    always_comb begin
        // Pre-compute values with explicit widths to avoid truncation
        fixed_one_squared = 32'(FIXED_ONE) * 32'(FIXED_ONE);
        denom_for_div = {16'd0, running_denom[PROB_WIDTH-1:0]};
        recip_result = '0;  // Default assignment to avoid latch

        // Simple reciprocal: find leading one position and shift
        // This is a crude approximation; Phase 2 should use Newton-Raphson
        if (running_denom == 0) begin
            recip_denom = FIXED_ONE;
        end else if (running_denom <= {{8{1'b0}}, FIXED_ONE}) begin
            recip_denom = FIXED_ONE;
        end else begin
            // Approximate: recip ≈ FIXED_ONE^2 / denom
            // Use explicit 32-bit arithmetic to avoid truncation issues
            recip_result = fixed_one_squared / denom_for_div;
            recip_denom = recip_result[PROB_WIDTH-1:0];
        end
    end

    //=========================================================================
    // Output Computation (second pass)
    //=========================================================================
    always_comb begin
        // Read stored score
        output_score = score_buffer[read_ptr];

        // Compute exp(score - final_max)
        output_diff = output_score - running_max;
        exp_output = exp_lookup(output_diff);

        // Probability = exp(score - max) / denom
        // In fixed-point: prob = exp_output * recip_denom >> FRAC_BITS
        prob_product = {{16{1'b0}}, exp_output} * {{16{1'b0}}, recip_denom};
    end

    //=========================================================================
    // Output done tracking
    //=========================================================================
    always_comb begin
        // Check if we've output all scores
        // read_ptr increments each cycle in OUTPUT, so when read_ptr reaches score_count
        // we're done (since we started at 0 and need to output score_count values)
        output_done = (read_ptr >= score_count) && (score_count > 0);
    end

    //=========================================================================
    // FSM State Register
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else begin
            state <= next_state;
        end
    end

    //=========================================================================
    // FSM Next State Logic
    //=========================================================================
    always_comb begin
        next_state = state;

        case (state)
            IDLE: begin
                if (start) begin
                    next_state = ACCUMULATE;
                end
            end

            ACCUMULATE: begin
                // Stay in accumulate until seq_done
                if (seq_done && score_valid) begin
                    next_state = OUTPUT;
                end
            end

            OUTPUT: begin
                // Output all stored scores
                // read_ptr increments each cycle; when it reaches score_count, we're done
                if (output_done) begin
                    next_state = DONE_STATE;
                end
            end

            DONE_STATE: begin
                next_state = IDLE;
            end

            default: begin
                next_state = IDLE;
            end
        endcase
    end

    //=========================================================================
    // Registered Output Pipeline
    // Register the output so it's stable for one full cycle
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            prob_out_reg <= '0;
            prob_valid_reg <= 1'b0;
        end else begin
            // Pipeline the output computation
            prob_out_reg <= prob_product[FRAC_BITS +: PROB_WIDTH];
            // Valid one cycle after entering OUTPUT state with valid read_ptr
            prob_valid_reg <= (state == OUTPUT) && (read_ptr < score_count);
        end
    end

    //=========================================================================
    // Output Assignments
    //=========================================================================

    // Use registered outputs for clean timing
    assign prob_out = prob_out_reg;
    assign prob_valid = prob_valid_reg;

    // Busy when not idle
    assign busy = (state != IDLE);

    // Ready when idle
    assign ready = (state == IDLE);

endmodule
