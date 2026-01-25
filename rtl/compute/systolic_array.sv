//-----------------------------------------------------------------------------
// File: systolic_array.sv
// Description: Parameterized Systolic Array for matrix multiplication
//              Weight-stationary dataflow:
//              - Weights: Loaded row-by-row with systolic distribution
//              - Activations: Flow left-to-right with input skewing
//              - Partial Sums: Flow top-to-bottom, accumulated at each PE
//
//              For C[M×N] = A[M×K] × B[K×N]:
//              - Weights (A): Loaded and held stationary
//              - Activations (B): Streamed with skew for alignment
//              - Output (C): Partial sums drain from bottom row
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module systolic_array
    import npu_pkg::*;
#(
    parameter int ARRAY_SIZE = TILE_SIZE                    // Default 64x64
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control Interface
    //-------------------------------------------------------------------------
    input  precision_mode_t             precision_mode,     // INT8 or INT4 mode
    input  logic                        enable,             // Global enable
    input  logic                        load_weight,        // Weight load phase
    input  logic                        clear_acc,          // Clear all accumulators
    input  logic                        start_compute,      // Start computation (unused, kept for compatibility)

    //-------------------------------------------------------------------------
    // Weight Interface (left edge, one weight per row)
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  weight_in [ARRAY_SIZE],     // Weight per row
    input  logic                        weight_valid,               // Weight data valid

    //-------------------------------------------------------------------------
    // Activation Interface (left edge, skewed input)
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  act_in [ARRAY_SIZE],        // Activation per row
    input  logic                        act_valid,                  // Activation data valid

    //-------------------------------------------------------------------------
    // Partial Sum Input (top edge, for chaining arrays)
    //-------------------------------------------------------------------------
    input  logic [ACC_WIDTH-1:0]        psum_in [ARRAY_SIZE],

    //-------------------------------------------------------------------------
    // Output Interface (bottom edge, accumulated results)
    //-------------------------------------------------------------------------
    output logic [ACC_WIDTH-1:0]        result_out [ARRAY_SIZE],    // Result per column
    output logic                        result_valid,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        busy,               // Array is computing
    output logic                        done                // Computation complete
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // PE interconnect: horizontal weight flow
    logic [DATA_WIDTH_INT8-1:0] weight_h [ARRAY_SIZE][ARRAY_SIZE];


    // PE interconnect: horizontal activation flow
    logic [DATA_WIDTH_INT8-1:0] act_h [ARRAY_SIZE][ARRAY_SIZE];

    // PE interconnect: vertical partial sum flow
    logic [ACC_WIDTH-1:0] psum_v [ARRAY_SIZE+1][ARRAY_SIZE];

    // PE valid outputs
    logic valid_pe [ARRAY_SIZE][ARRAY_SIZE];

    // Skewed activations (input to column 0 of each row)
    logic [DATA_WIDTH_INT8-1:0] act_skewed [ARRAY_SIZE];

    // Skew registers: Row i needs i-stage delay
    // Maximum skew depth is ARRAY_SIZE-1
    logic [DATA_WIDTH_INT8-1:0] act_skew_reg [ARRAY_SIZE][ARRAY_SIZE];

    // Delayed load_weight signals for staggered weight loading
    logic load_weight_delayed [ARRAY_SIZE];

    // Valid output timing
    localparam int PIPELINE_LATENCY = 2 * ARRAY_SIZE - 1;
    logic [$clog2(PIPELINE_LATENCY+1)-1:0] valid_counter;
    logic computing;

    //=========================================================================
    // Input Skewing for Activations
    // Row 0: No delay (direct connection)
    // Row 1: 1 cycle delay
    // Row 2: 2 cycle delay
    // ...
    // Row N-1: N-1 cycle delay
    //
    // This ensures diagonal alignment for matrix multiplication
    //=========================================================================

    genvar skew_row;
    generate
        for (skew_row = 0; skew_row < ARRAY_SIZE; skew_row++) begin : gen_skew
            if (skew_row == 0) begin : gen_no_skew
                // Row 0: Direct connection, no delay
                assign act_skewed[0] = act_in[0];
            end else begin : gen_with_skew
                // Row skew_row: skew_row stages of delay
                // CRITICAL: Must ALWAYS shift to maintain diagonal wavefront alignment
                // Gating with 'enable' would break the systolic dataflow
                always_ff @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        for (int i = 0; i < skew_row; i++) begin
                            act_skew_reg[skew_row][i] <= '0;
                        end
                    end else begin
                        // First stage gets input
                        act_skew_reg[skew_row][0] <= act_in[skew_row];
                        // Subsequent stages shift
                        for (int i = 1; i < skew_row; i++) begin
                            act_skew_reg[skew_row][i] <= act_skew_reg[skew_row][i-1];
                        end
                    end
                end
                // Output is the last stage of the shift register
                assign act_skewed[skew_row] = act_skew_reg[skew_row][skew_row-1];
            end
        end
    endgenerate

    //=========================================================================
    // Staggered Weight Loading
    // Row 0 receives load_weight immediately
    // Row 1 receives load_weight delayed by 1 cycle
    // Row 2 receives load_weight delayed by 2 cycles
    // ...
    // This enables systolic weight distribution across the array
    //
    // CRITICAL FIX: Prevent staggered signals from continuing during computation
    //=========================================================================

    assign load_weight_delayed[0] = load_weight;

    genvar load_row;
    generate
        for (load_row = 1; load_row < ARRAY_SIZE; load_row++) begin : gen_load_delay
            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    load_weight_delayed[load_row] <= 1'b0;
                end else begin
                    // CRITICAL FIX: Only shift when load_weight is high
                    // This prevents the shift register from continuing to propagate after
                    // the external load_weight signal goes low, which would overwrite
                    // the loaded weights with zeros during computation
                    if (load_weight) begin
                        load_weight_delayed[load_row] <= load_weight_delayed[load_row-1];
                    end
                    // Otherwise, hold the current value (don't overwrite weights)
                end
            end
        end
    endgenerate

    //=========================================================================
    // Connect Top Edge (Partial Sum Inputs)
    // Row 0 receives external psum_in (typically 0, or from another array)
    //=========================================================================

    genvar psum_col;
    generate
        for (psum_col = 0; psum_col < ARRAY_SIZE; psum_col++) begin : gen_psum_top
            assign psum_v[0][psum_col] = psum_in[psum_col];
        end
    endgenerate

    //=========================================================================
    // PE Array Generation
    // ARRAY_SIZE × ARRAY_SIZE grid of Processing Elements
    //=========================================================================

    genvar row, col;
    generate
        for (row = 0; row < ARRAY_SIZE; row++) begin : gen_row
            for (col = 0; col < ARRAY_SIZE; col++) begin : gen_col

                pe #(
                    .PE_ROW(row),
                    .PE_COL(col)
                ) u_pe (
                    .clk            (clk),
                    .rst_n          (rst_n),
                    .precision_mode (precision_mode),
                    .enable         (enable),
                    .load_weight    (load_weight_delayed[row]),
                    .clear_acc      (clear_acc),
                    // Weight flow (horizontal, left to right)
                    // CRITICAL FIX: Systolic weight distribution - only column 0 gets external input,
                    // other columns get weights from their left neighbors
                    .weight_in      ((col == 0) ? weight_in[row] : weight_h[row][col-1]),
                    .weight_out     (weight_h[row][col]),
                    // Activation flow (horizontal, left to right)
                    .act_in         ((col == 0) ? act_skewed[row] : act_h[row][col-1]),
                    .act_out        (act_h[row][col]),
                    // Partial sum flow (vertical, top to bottom)
                    .psum_in        (psum_v[row][col]),
                    .psum_out       (psum_v[row+1][col]),
                    .valid_out      (valid_pe[row][col])
                );

                // Debug: Monitor PE[3][3] (bottom-right corner) to see if it's working
                if (row == ARRAY_SIZE-1 && col == ARRAY_SIZE-1) begin : gen_debug_pe
                    always_ff @(posedge clk) begin
                        if (enable && result_valid) begin
                            $display("  [PE[%0d][%0d] DEBUG] weight_in=%0d, act_in=%0d, psum_in=%0d, psum_out=%0d",
                                     row, col, 
                                     (col == 0) ? weight_in[row] : weight_h[row][col-1],
                                     (col == 0) ? act_skewed[row] : act_h[row][col-1],
                                     psum_v[row][col], psum_v[row+1][col]);
                        end
                    end
                end

                // Debug: Monitor PE[3][0] (bottom-left corner) to see why it's not working
                if (row == ARRAY_SIZE-1 && col == 0) begin : gen_debug_pe_left
                    always_ff @(posedge clk) begin
                        if (enable && result_valid) begin
                            $display("  [PE[%0d][%0d] DEBUG] weight_in=%0d, act_in=%0d, psum_in=%0d, psum_out=%0d",
                                     row, col, 
                                     (col == 0) ? weight_in[row] : weight_h[row][col-1],
                                     (col == 0) ? act_skewed[row] : act_h[row][col-1],
                                     psum_v[row][col], psum_v[row+1][col]);
                        end
                    end
                end
            end
        end
    endgenerate

    //=========================================================================
    // Output Connections
    // Results come from bottom row of the array
    //=========================================================================

    //=========================================================================
    // Output Connections with Deskewing
    // Col 0 arrives earliest (needs max delay). Col N-1 arrives last (no delay).
    // Delay for Col j = (ARRAY_SIZE - 1) - j
    //=========================================================================
    logic [ACC_WIDTH-1:0] deskew_reg [ARRAY_SIZE][ARRAY_SIZE]; // Sparse array usage

    genvar out_col;
    generate
        for (out_col = 0; out_col < ARRAY_SIZE; out_col++) begin : gen_output
            localparam int DELAY = ARRAY_SIZE - 1 - out_col;

            if (DELAY == 0) begin : gen_no_delay
                assign result_out[out_col] = psum_v[ARRAY_SIZE][out_col];
            end else begin : gen_with_delay
                always_ff @(posedge clk or negedge rst_n) begin
                    if (!rst_n) begin
                        for (int k = 0; k < DELAY; k++) deskew_reg[out_col][k] <= '0;
                    end else begin
                        // Shift in the new partial sum
                        deskew_reg[out_col][0] <= psum_v[ARRAY_SIZE][out_col];
                        for (int k = 1; k < DELAY; k++) begin
                            deskew_reg[out_col][k] <= deskew_reg[out_col][k-1];
                        end
                    end
                end
                // Output comes from the end of the shift register
                assign result_out[out_col] = deskew_reg[out_col][DELAY-1];
            end
        end
    endgenerate

    // Debug: Monitor the ALIGNED results
    always_ff @(posedge clk) begin
        if (enable && result_valid) begin
            $display("  [SYSTOLIC DEBUG] result_valid=1, result_out = [%0d, %0d, %0d, %0d]",
                     result_out[0], result_out[1], result_out[2], result_out[3]);
        end
    end

    //=========================================================================
    // Valid Output Timing and Status
    // Valid asserts after full pipeline latency from start of computation
    // Latency = ARRAY_SIZE (activation skew) + ARRAY_SIZE (array traversal) + 1
    // CRITICAL: result_valid stays high until next clear_acc
    //=========================================================================

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_counter <= '0;
            result_valid <= 1'b0;
            computing <= 1'b0;
        end else if (clear_acc) begin
            valid_counter <= '0;
            result_valid <= 1'b0;
            computing <= 1'b0;
        end else if (enable && !computing) begin
            // Start counting when enable goes high
            computing <= 1'b1;
            valid_counter <= '0;
        end else if (computing && enable) begin
            if (valid_counter < PIPELINE_LATENCY[$bits(valid_counter)-1:0]) begin
                valid_counter <= valid_counter + 1;
            end else begin
                result_valid <= 1'b1;
            end
        end else if (!enable && computing) begin
            // When enable goes low, stop computing but keep result_valid high
            // Results remain valid until next clear_acc
            computing <= 1'b0;
            // result_valid stays high - don't clear it here
        end
    end

    // Busy when computing or loading weights
    assign busy = computing || load_weight;

    // Done when valid and not computing anymore
    assign done = result_valid && !computing;

endmodule
