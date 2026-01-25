//-----------------------------------------------------------------------------
// File: rmsnorm.sv
// Description: RMSNorm Unit with LOD-based rsqrt
//              y[i] = x[i] * rsqrt(mean(x^2)) * gamma[i]
//              Used after attention and FFN blocks in LLaMA, Gemma, etc.
//
//              Algorithm:
//              1. First pass: buffer inputs, compute sum(x^2)
//              2. Compute rsqrt(sum/n) using LOD decomposition
//              3. Second pass: output y[i] = x[i] * rsqrt * gamma[i]
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module rmsnorm
    import npu_pkg::*;
#(
    parameter int INPUT_WIDTH    = 16,                // Input precision (Q4.12)
    parameter int OUTPUT_WIDTH   = 16,                // Output precision
    parameter int GAMMA_WIDTH    = 16,                // Gamma scale width
    parameter int ACC_WIDTH_INT  = 32,                // Internal accumulator
    parameter int RSQRT_LUT_DEPTH = 256,              // rsqrt LUT entries
    parameter int HIDDEN_DIM     = 64,                // Max hidden dimension
    parameter int FRAC_BITS      = 12                 // Fractional bits for fixed-point
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  logic                        start,              // Start normalization
    input  logic [$clog2(HIDDEN_DIM)-1:0] dim_size,         // Actual dimension size

    //-------------------------------------------------------------------------
    // Input Interface
    //-------------------------------------------------------------------------
    input  logic signed [INPUT_WIDTH-1:0] x_in,             // Input value
    input  logic                        x_valid,
    input  logic                        x_last,             // Last input in sequence
    output logic                        x_ready,

    //-------------------------------------------------------------------------
    // Gamma (scale) Interface - Pre-load before start
    //-------------------------------------------------------------------------
    input  logic                        gamma_wr_en,
    input  logic [$clog2(HIDDEN_DIM)-1:0] gamma_wr_addr,
    input  logic signed [GAMMA_WIDTH-1:0] gamma_wr_data,

    //-------------------------------------------------------------------------
    // Output Interface
    //-------------------------------------------------------------------------
    output logic signed [OUTPUT_WIDTH-1:0] y_out,           // Normalized output
    output logic                        y_valid,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        busy,
    output logic                        ready,
    output logic                        done
);

    //=========================================================================
    // Local Parameters
    //=========================================================================
    localparam int DIM_ADDR_W = $clog2(HIDDEN_DIM);
    localparam logic signed [INPUT_WIDTH-1:0] FIXED_ONE = (1 << FRAC_BITS);

    // Epsilon for numerical stability (small value in fixed-point)
    localparam logic [ACC_WIDTH_INT-1:0] EPSILON = 1;

    //=========================================================================
    // FSM States
    //=========================================================================
    typedef enum logic [1:0] {
        IDLE,
        ACCUMULATE,     // First pass: buffer input, compute sum(x^2)
        COMPUTE_RSQRT,  // Compute rsqrt(mean)
        OUTPUT          // Second pass: output normalized values
    } rmsnorm_state_t;

    rmsnorm_state_t state, next_state;

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Input buffer for second pass
    logic signed [INPUT_WIDTH-1:0] x_buffer [HIDDEN_DIM-1:0];
    logic [DIM_ADDR_W-1:0] write_ptr;
    logic [DIM_ADDR_W-1:0] read_ptr;
    logic [DIM_ADDR_W-1:0] input_count;

    // Gamma buffer
    logic signed [GAMMA_WIDTH-1:0] gamma_buffer [HIDDEN_DIM-1:0];

    // Sum of squares accumulator
    logic [ACC_WIDTH_INT-1:0] sum_sq;
    logic signed [2*INPUT_WIDTH-1:0] x_squared;

    // Mean of squares
    logic [ACC_WIDTH_INT-1:0] mean_sq;
    logic [ACC_WIDTH_INT-1:0] mean_sq_eps;

    // rsqrt computation
    logic [INPUT_WIDTH-1:0] rsqrt_result;

    // LOD signals
    logic [$clog2(ACC_WIDTH_INT)-1:0] lod_pos;
    logic lod_valid;

    // rsqrt LUT
    logic [INPUT_WIDTH-1:0] rsqrt_lut [RSQRT_LUT_DEPTH-1:0];

    // Output computation
    logic signed [INPUT_WIDTH-1:0] x_buffered;
    logic signed [GAMMA_WIDTH-1:0] gamma_value;
    logic signed [2*INPUT_WIDTH-1:0] x_scaled;
    logic signed [2*INPUT_WIDTH-1:0] y_prescale;

    // Registered outputs
    logic signed [OUTPUT_WIDTH-1:0] y_out_reg;
    logic y_valid_reg;

    // Compute done flag
    logic compute_done;

    // Stored rsqrt for output phase
    logic [INPUT_WIDTH-1:0] rsqrt_stored;

    //=========================================================================
    // rsqrt LUT Initialization
    // rsqrt_lut[i] = rsqrt(i/256 + 0.5) in fixed-point
    // Covers normalized mantissa range [0.5, 1.0)
    // rsqrt(0.5) = 1.414, rsqrt(1.0) = 1.0
    //=========================================================================
    initial begin
        // Pre-computed rsqrt values for normalized mantissa [0.5, 1.0)
        // Index i maps to mantissa = 0.5 + i/512
        // rsqrt_lut[i] = rsqrt(0.5 + i/512) * 4096

        // rsqrt(0.5) = 1.414 * 4096 = 5793
        // rsqrt(1.0) = 1.0 * 4096 = 4096

        // Generate LUT entries
        rsqrt_lut[0]   = 16'd5793;   // rsqrt(0.5) = 1.414
        rsqrt_lut[1]   = 16'd5771;   // rsqrt(0.502)
        rsqrt_lut[2]   = 16'd5749;
        rsqrt_lut[3]   = 16'd5727;
        rsqrt_lut[4]   = 16'd5705;
        rsqrt_lut[5]   = 16'd5684;
        rsqrt_lut[6]   = 16'd5663;
        rsqrt_lut[7]   = 16'd5642;
        rsqrt_lut[8]   = 16'd5621;   // rsqrt(0.516)
        rsqrt_lut[9]   = 16'd5601;
        rsqrt_lut[10]  = 16'd5581;
        rsqrt_lut[11]  = 16'd5561;
        rsqrt_lut[12]  = 16'd5541;
        rsqrt_lut[13]  = 16'd5522;
        rsqrt_lut[14]  = 16'd5503;
        rsqrt_lut[15]  = 16'd5484;
        rsqrt_lut[16]  = 16'd5465;   // rsqrt(0.531)
        rsqrt_lut[17]  = 16'd5446;
        rsqrt_lut[18]  = 16'd5428;
        rsqrt_lut[19]  = 16'd5410;
        rsqrt_lut[20]  = 16'd5392;
        rsqrt_lut[21]  = 16'd5374;
        rsqrt_lut[22]  = 16'd5356;
        rsqrt_lut[23]  = 16'd5339;
        rsqrt_lut[24]  = 16'd5322;
        rsqrt_lut[25]  = 16'd5305;
        rsqrt_lut[26]  = 16'd5288;
        rsqrt_lut[27]  = 16'd5271;
        rsqrt_lut[28]  = 16'd5255;
        rsqrt_lut[29]  = 16'd5238;
        rsqrt_lut[30]  = 16'd5222;
        rsqrt_lut[31]  = 16'd5206;
        rsqrt_lut[32]  = 16'd5190;   // rsqrt(0.563)

        // Fill rest with linear interpolation approximation
        // rsqrt decreases as input increases
        for (int i = 33; i < RSQRT_LUT_DEPTH; i++) begin
            // Approximate: each step decreases by ~7 (linear approx)
            if (rsqrt_lut[i-1] > 16'd7) begin
                rsqrt_lut[i] = rsqrt_lut[i-1] - 16'd7;
            end else begin
                rsqrt_lut[i] = 16'd4096;  // rsqrt(1.0) = 1.0
            end
        end

        // Ensure last entries converge to rsqrt(1.0) = 1.0
        rsqrt_lut[255] = 16'd4096;
    end

    //=========================================================================
    // LOD Instance
    //=========================================================================
    lod #(
        .WIDTH(ACC_WIDTH_INT)
    ) u_lod (
        .in    (mean_sq_eps),
        .pos   (lod_pos),
        .valid (lod_valid)
    );

    //=========================================================================
    // Gamma Buffer - Write Port
    //=========================================================================
    always_ff @(posedge clk) begin
        if (gamma_wr_en) begin
            gamma_buffer[gamma_wr_addr] <= gamma_wr_data;
        end
    end

    //=========================================================================
    // Input Buffer - Write Port (during accumulate phase)
    //=========================================================================
    always_ff @(posedge clk) begin
        if (state == ACCUMULATE && x_valid) begin
            x_buffer[write_ptr] <= x_in;
        end
    end

    //=========================================================================
    // Pointer and Counter Logic
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            write_ptr <= '0;
            read_ptr <= '0;
            input_count <= '0;
        end else if (start) begin
            write_ptr <= '0;
            read_ptr <= '0;
            input_count <= '0;
        end else begin
            case (state)
                ACCUMULATE: begin
                    if (x_valid) begin
                        write_ptr <= write_ptr + 1;
                        input_count <= input_count + 1;
                    end
                end

                OUTPUT: begin
                    if (read_ptr < input_count) begin
                        read_ptr <= read_ptr + 1;
                    end
                end

                default: begin
                    // Keep values
                end
            endcase
        end
    end

    //=========================================================================
    // Sum of Squares Accumulator
    //=========================================================================
    assign x_squared = x_in * x_in;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sum_sq <= '0;
        end else if (start) begin
            sum_sq <= '0;
        end else if (state == ACCUMULATE && x_valid) begin
            // Auto-extend x_squared to accumulator width
            sum_sq <= sum_sq + x_squared;
        end
    end

    //=========================================================================
    // Mean Computation
    // mean_sq = sum_sq / input_count
    //=========================================================================
    always_comb begin
        if (input_count == 0) begin
            mean_sq = '0;
        end else begin
            // Use input_count directly for division
            mean_sq = sum_sq / {{(ACC_WIDTH_INT-DIM_ADDR_W){1'b0}}, input_count};
        end
        mean_sq_eps = mean_sq + EPSILON;
    end

    //=========================================================================
    // rsqrt Computation using LOD
    // rsqrt(x) = rsqrt(mantissa) * 2^(-exponent/2)
    //
    // Fixed-point format: mean_sq is in Q8.24 (because x^2 doubles fractional bits)
    // We want rsqrt output in Q4.12
    //
    // Algorithm:
    // 1. Use LOD to find leading one position (exponent)
    // 2. Extract mantissa (8 bits normalized to [0.5, 1.0))
    // 3. Look up rsqrt of mantissa from LUT
    // 4. Adjust exponent accounting for Q8.24 → Q4.12 conversion
    //=========================================================================
    logic [7:0] mantissa;
    logic [INPUT_WIDTH-1:0] rsqrt_mantissa;
    logic signed [6:0] exp_adjust;  // Signed to handle both shifts
    localparam int DOUBLE_FRAC_BITS = 2 * FRAC_BITS;  // 24 for mean_sq format

    always_comb begin
        // Default values
        mantissa = 8'd128;  // 0.5 in normalized form
        rsqrt_mantissa = 16'd5793;  // rsqrt(0.5)
        exp_adjust = '0;
        rsqrt_result = FIXED_ONE;

        if (lod_valid) begin
            // Extract 8-bit mantissa from mean_sq_eps
            // Mantissa is the 8 bits starting from (lod_pos - 7) to lod_pos
            if (lod_pos >= 7) begin
                mantissa = mean_sq_eps[lod_pos -: 8];
            end else begin
                // For small values, shift up
                mantissa = mean_sq_eps[7:0];
            end

            // Look up rsqrt of mantissa (gives Q4.12 result for normalized input)
            rsqrt_mantissa = rsqrt_lut[mantissa];

            // Exponent adjustment for Q8.24 → Q4.12:
            // mean_sq has 24 fractional bits, rsqrt output should have 12
            // If lod_pos = p, mean_sq ≈ 2^(p-24) in actual value
            // rsqrt(2^(p-24)) = 2^((24-p)/2)
            // In Q4.12, this is 2^((24-p)/2 + 12) = 2^((48-p)/2)
            //
            // rsqrt_mantissa is in Q4.12, so we need to adjust by:
            // shift = (48 - p) / 2 - 12 = (24 - p) / 2

            if (lod_pos <= 5'(DOUBLE_FRAC_BITS)) begin
                // Need to shift left (result is larger)
                exp_adjust = 7'(5'(DOUBLE_FRAC_BITS) - lod_pos) >> 1;
                rsqrt_result = rsqrt_mantissa << exp_adjust[5:0];
            end else begin
                // Need to shift right (result is smaller)
                exp_adjust = 7'(lod_pos - 5'(DOUBLE_FRAC_BITS)) >> 1;
                rsqrt_result = rsqrt_mantissa >> exp_adjust[5:0];
            end

            // Clamp to valid range
            if (rsqrt_result == 0) rsqrt_result = 16'd1;
        end
    end

    //=========================================================================
    // Store rsqrt result for output phase
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rsqrt_stored <= FIXED_ONE;
        end else if (state == COMPUTE_RSQRT) begin
            rsqrt_stored <= rsqrt_result;
        end
    end

    //=========================================================================
    // Output Computation (second pass)
    // y[i] = x[i] * rsqrt * gamma[i]
    //=========================================================================
    always_comb begin
        // Read buffered x value
        x_buffered = x_buffer[read_ptr];

        // Read gamma value
        gamma_value = gamma_buffer[read_ptr];

        // Compute x * rsqrt (signed multiplication, then shift)
        x_scaled = x_buffered * $signed({1'b0, rsqrt_stored});

        // Compute (x * rsqrt) * gamma
        y_prescale = (x_scaled >>> FRAC_BITS) * gamma_value;
    end

    //=========================================================================
    // FSM
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else begin
            state <= next_state;
        end
    end

    always_comb begin
        next_state = state;
        compute_done = 1'b0;

        case (state)
            IDLE: begin
                if (start) begin
                    next_state = ACCUMULATE;
                end
            end

            ACCUMULATE: begin
                // Wait for all inputs (signaled by x_last)
                if (x_valid && x_last) begin
                    next_state = COMPUTE_RSQRT;
                end
            end

            COMPUTE_RSQRT: begin
                // One cycle to compute rsqrt
                next_state = OUTPUT;
            end

            OUTPUT: begin
                // Output all normalized values
                if (read_ptr >= input_count - 1) begin
                    compute_done = 1'b1;
                    next_state = IDLE;
                end
            end

            default: begin
                next_state = IDLE;
            end
        endcase
    end

    //=========================================================================
    // Registered Output Pipeline
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            y_out_reg <= '0;
            y_valid_reg <= 1'b0;
        end else begin
            // Output is valid during OUTPUT state
            // Parameter-safe slicing: check if range is valid, else take lower bits
            if ((FRAC_BITS + OUTPUT_WIDTH) <= $bits(y_prescale)) begin
                y_out_reg <= y_prescale[FRAC_BITS +: OUTPUT_WIDTH];
            end else begin
                // Fallback for narrow widths (e.g. INT8), just take MSBs or fitting bits
                y_out_reg <= y_prescale[OUTPUT_WIDTH-1:0]; 
            end
            y_valid_reg <= (state == OUTPUT) && (read_ptr < input_count);
        end
    end

    //=========================================================================
    // Output Assignments
    //=========================================================================
    assign y_out = y_out_reg;
    assign y_valid = y_valid_reg;

    // Ready to accept input during IDLE or ACCUMULATE
    assign x_ready = (state == IDLE) || (state == ACCUMULATE);

    // Busy when not idle
    assign busy = (state != IDLE);

    // Ready when idle
    assign ready = (state == IDLE);

    // Done pulse
    assign done = compute_done;

endmodule
