//-----------------------------------------------------------------------------
// File: npu_tile.sv
// Description: Single NPU Tile - Complete Inference Datapath
//              Integrates compute tile with all post-processing units
//
//              Operation Modes:
//              - MODE_MATMUL:    Q×K or Attn×V matrix multiply
//              - MODE_SOFTMAX:   Online softmax on attention scores
//              - MODE_RMSNORM:   RMSNorm normalization
//              - MODE_ACTIVATION: GELU/SiLU activation
//              - MODE_RESIDUAL:  Residual add
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module npu_tile
    import npu_pkg::*;
#(
    parameter int TILE_SIZE  = 64,
    parameter int DATA_WIDTH = 8,
    parameter int ACC_WIDTH  = 32,
    parameter int SRAM_DEPTH = 4096    // Per-tile accumulator SRAM
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control Interface
    //-------------------------------------------------------------------------
    input  logic [2:0]                  op_mode,          // Operation mode
    input  logic                        op_start,         // Start operation
    output logic                        op_done,          // Operation complete
    output logic                        op_busy,          // Busy flag

    //-------------------------------------------------------------------------
    // Configuration
    //-------------------------------------------------------------------------
    input  logic [15:0]                 cfg_seq_len,      // Sequence length
    input  logic [15:0]                 cfg_head_dim,     // Head dimension (64)
    input  logic [1:0]                  cfg_activation,   // 0=GELU, 1=SiLU, 2=ReLU
    input  logic                        cfg_accumulate,   // Accumulate with previous

    //-------------------------------------------------------------------------
    // Weight Input (from weight SRAM)
    //-------------------------------------------------------------------------
    input  logic                        weight_valid,
    input  logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] weight_row,
    output logic                        weight_ready,

    //-------------------------------------------------------------------------
    // Activation Input (from activation SRAM)
    //-------------------------------------------------------------------------
    input  logic                        act_valid,
    input  logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] act_row,
    output logic                        act_ready,

    //-------------------------------------------------------------------------
    // Result Output
    //-------------------------------------------------------------------------
    output logic                        result_valid,
    output logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] result_row,
    input  logic                        result_ready,

    //-------------------------------------------------------------------------
    // Accumulator Buffer Access (for residual connections)
    //-------------------------------------------------------------------------
    input  logic                        accum_write_en,
    input  logic [11:0]                 accum_addr,
    input  logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] accum_wdata,
    output logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] accum_rdata
);

    //=========================================================================
    // Local Parameters
    //=========================================================================
    localparam int ADDR_WIDTH = $clog2(SRAM_DEPTH);

    // Operation modes - MUST match npu_pkg op_mode_t enum values!
    // npu_pkg: OP_MATMUL=1, OP_SOFTMAX=3, OP_RMSNORM=4
    localparam logic [3:0] MODE_MATMUL     = 4'b0001;  // 1
    localparam logic [3:0] MODE_SOFTMAX    = 4'b0011;  // 3
    localparam logic [3:0] MODE_RMSNORM    = 4'b0100;  // 4
    localparam logic [3:0] MODE_ACTIVATION = 4'b0101;  // 5 (if exists)
    localparam logic [3:0] MODE_RESIDUAL   = 4'b0110;  // 6 (if exists)

    //=========================================================================
    // FSM States
    //=========================================================================
    typedef enum logic [2:0] {
        S_IDLE,
        S_LOAD_DATA,     // Pre-load weights and activations into buffers
        S_COMPUTE,
        S_POSTPROC,
        S_OUTPUT,
        S_DONE
    } state_t;

    state_t state, next_state;

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Compute tile signals
    logic compute_start, compute_done, compute_busy;
    logic compute_accumulate;
    logic compute_start_req;  // Request to start compute
    logic compute_tile_done;  // Direct done signal from compute tile

    // Streaming result interface (from compute_tile psum_out)
    logic compute_valid;
    logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] compute_result;

    // Result buffer for MATMUL (capture streaming results for later output)
    // 64 rows × 64 columns × 32-bit = 16 KB
    logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] result_buffer [64];
    logic [5:0] result_buf_wr_addr;
    logic [5:0] result_buf_rd_addr;

    // Compute done is driven by compute_tile done output

    // Softmax path signals (with adapters)
    logic softmax_enable, softmax_start, softmax_done;

    // Vec-to-stream for softmax input
    logic v2s_softmax_vec_valid, v2s_softmax_vec_ready, v2s_softmax_vec_last;
    logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] v2s_softmax_vec_data;
    logic v2s_softmax_stream_valid, v2s_softmax_stream_ready, v2s_softmax_stream_last;
    logic [ACC_WIDTH-1:0] v2s_softmax_stream_data;

    // Softmax core signals
    logic softmax_out_valid;
    logic [15:0] softmax_out_data;  // Q4.12 scalar output

    // Stream-to-vec for softmax output
    logic s2v_softmax_vec_valid, s2v_softmax_vec_ready, s2v_softmax_vec_last;
    logic [TILE_SIZE-1:0][15:0] s2v_softmax_vec_data;

    // RMSNorm path signals (with adapters and requant)
    logic rmsnorm_enable, rmsnorm_start, rmsnorm_done;

    // Requantization for rmsnorm input
    logic [TILE_SIZE-1:0] requant_rmsnorm_valid;
    logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] requant_rmsnorm_data;

    // Vec-to-stream for rmsnorm input
    logic v2s_rmsnorm_vec_valid, v2s_rmsnorm_vec_ready, v2s_rmsnorm_vec_last;
    logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] v2s_rmsnorm_vec_data;
    logic v2s_rmsnorm_stream_valid, v2s_rmsnorm_stream_ready, v2s_rmsnorm_stream_last;
    logic [DATA_WIDTH-1:0] v2s_rmsnorm_stream_data;

    // RMSNorm core signals
    logic rmsnorm_out_valid;
    logic [DATA_WIDTH-1:0] rmsnorm_out_data;  // Scalar output

    // Stream-to-vec for rmsnorm output
    logic s2v_rmsnorm_vec_valid, s2v_rmsnorm_vec_ready, s2v_rmsnorm_vec_last;
    logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] s2v_rmsnorm_vec_data;

    // Activation LUT signals
    logic activation_enable;
    logic activation_in_valid [TILE_SIZE-1:0];
    logic signed [15:0] activation_in_data [TILE_SIZE-1:0];  // Q8.8 format
    logic activation_out_valid [TILE_SIZE-1:0];
    logic signed [15:0] activation_out_data [TILE_SIZE-1:0];

    // Requantization signals
    logic requant_enable;
    logic requant_in_valid [TILE_SIZE-1:0];
    logic [5:0] requant_in_channel [TILE_SIZE-1:0];
    logic signed [ACC_WIDTH-1:0] requant_in_data [TILE_SIZE-1:0];
    logic requant_out_valid [TILE_SIZE-1:0];
    logic signed [DATA_WIDTH-1:0] requant_out_data_int8 [TILE_SIZE-1:0];

    // Postprocessing control
    logic postproc_done;
    logic [15:0] proc_counter;  // Counter for processing elements

    // Reduction signals for checking all valid
    logic all_activation_valid, all_requant_valid;

    // Output buffer
    logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] output_buffer;
    logic output_buffer_valid;
    logic [11:0] output_row_count;  // Counter for streaming multiple rows (0-63)

    //=========================================================================
    // Accumulator Buffer (for residual connections)
    //=========================================================================
    logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] accum_buffer [SRAM_DEPTH-1:0];

    always_ff @(posedge clk) begin
        if (accum_write_en) begin
            accum_buffer[accum_addr] <= accum_wdata;
        end
        accum_rdata <= accum_buffer[accum_addr];
    end

    //=========================================================================
    // Buffer Write Logic: Convert streaming interface to buffer writes
    //=========================================================================
    logic [11:0] weight_wr_count, act_wr_count;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            weight_wr_count <= '0;
            act_wr_count <= '0;
        end else begin
            // Reset counters when entering LOAD_DATA state (start of new operation)
            if (state == S_IDLE && next_state == S_LOAD_DATA) begin
                weight_wr_count <= '0;
                act_wr_count <= '0;
            end else begin
                if (weight_valid && weight_ready) begin
                    weight_wr_count <= weight_wr_count + 1;
                end
                if (act_valid && act_ready) begin
                    act_wr_count <= act_wr_count + 1;
                end
            end
        end
    end

    // Output row counter - tracks how many rows have been output
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            output_row_count <= '0;
        end else begin
            // Reset counter when entering OUTPUT state
            if (next_state == S_OUTPUT && state != S_OUTPUT) begin
                output_row_count <= '0;
            end else if (state == S_OUTPUT && output_buffer_valid && result_ready) begin
                // Increment after each successful handshake
                output_row_count <= output_row_count + 1;
            end
        end
    end

    // Ready when in LOAD_DATA state and haven't received all rows yet
    assign weight_ready = (state == S_LOAD_DATA) && (weight_wr_count < 12'd64);
    assign act_ready = (state == S_LOAD_DATA) && (act_wr_count < 12'd64);

    // Reduction logic for checking all valid signals
    always_comb begin
        all_activation_valid = 1'b1;
        all_requant_valid = 1'b1;
        for (int j = 0; j < TILE_SIZE; j++) begin
            all_activation_valid = all_activation_valid && activation_out_valid[j];
            all_requant_valid = all_requant_valid && requant_out_valid[j];
        end
    end

    //=========================================================================
    // Module Instantiation: Compute Tile
    //=========================================================================
    compute_tile #(
        .ARRAY_SIZE(TILE_SIZE)
    ) u_compute (
        .clk(clk),
        .rst_n(rst_n),
        .start(compute_start),
        .precision_mode(PREC_INT8),
        .matrix_m(cfg_head_dim),
        .matrix_k(cfg_head_dim),
        .matrix_n(cfg_head_dim),
        .busy(compute_busy),
        .done(compute_tile_done),  // Connect to compute_tile_done signal
        // CRITICAL FIX: Connect write interface properly for data loading
        .weight_wr_en(weight_valid && weight_ready),
        .weight_wr_addr(weight_wr_count[$clog2(TILE_SIZE)-1:0]),  // Use only lower bits for addressing
        .weight_wr_data(weight_row),
        .act_wr_en(act_valid && act_ready),
        .act_wr_addr(act_wr_count[$clog2(TILE_SIZE)-1:0]),       // Use only lower bits for addressing
        .act_wr_data(act_row),
        .psum_in('0),
        .psum_in_valid(1'b0),
        .psum_out(compute_result),
        .psum_out_valid(compute_valid)
    );

    //=========================================================================
    // Softmax Path: Vec-to-Stream → Softmax → Stream-to-Vec
    //=========================================================================

    // Vec-to-Stream adapter for softmax input
    vec_to_stream #(
        .VECTOR_LEN(TILE_SIZE),
        .DATA_WIDTH(ACC_WIDTH)
    ) u_v2s_softmax (
        .clk(clk),
        .rst_n(rst_n),
        .vec_valid(v2s_softmax_vec_valid),
        .vec_data(v2s_softmax_vec_data),
        .vec_last(v2s_softmax_vec_last),
        .vec_ready(v2s_softmax_vec_ready),
        .stream_valid(v2s_softmax_stream_valid),
        .stream_data(v2s_softmax_stream_data),
        .stream_last(v2s_softmax_stream_last),
        .stream_ready(v2s_softmax_stream_ready)
    );

    // Online Softmax (single scalar instance)
    online_softmax #(
        .SCORE_WIDTH(ACC_WIDTH),
        .PROB_WIDTH(16),
        .MAX_SEQ_LEN(256),
        .FRAC_BITS(12)
    ) u_softmax (
        .clk(clk),
        .rst_n(rst_n),
        .start(softmax_start),
        .score_valid(v2s_softmax_stream_valid),
        .seq_done(v2s_softmax_stream_last),  // Use seq_done instead of score_last
        .score_in(v2s_softmax_stream_data),
        .prob_valid(softmax_out_valid),
        .prob_out(softmax_out_data),
        .busy(),
        .ready(v2s_softmax_stream_ready)
    );

    // Stream-to-Vec adapter for softmax output
    stream_to_vec #(
        .VECTOR_LEN(TILE_SIZE),
        .DATA_WIDTH(16)
    ) u_s2v_softmax (
        .clk(clk),
        .rst_n(rst_n),
        .stream_valid(softmax_out_valid),
        .stream_data(softmax_out_data),
        .stream_last(v2s_softmax_stream_last),  // Pass through last flag
        .stream_ready(s2v_softmax_vec_ready),
        .vec_valid(s2v_softmax_vec_valid),
        .vec_data(s2v_softmax_vec_data),
        .vec_last(s2v_softmax_vec_last),
        .vec_ready(1'b1)  // Always ready to accept
    );

    //=========================================================================
    // RMSNorm Path: Requant → Vec-to-Stream → RMSNorm → Stream-to-Vec
    //=========================================================================

    // Requantization for rmsnorm input (parallel instances)
    genvar i;
    generate
        for (i = 0; i < TILE_SIZE; i++) begin : gen_requant_rmsnorm
            requant #(
                .IN_WIDTH(ACC_WIDTH),
                .OUT_WIDTH_INT8(DATA_WIDTH),
                .OUT_WIDTH_INT4(4),
                .SCALE_WIDTH(16),
                .NUM_CHANNELS(64)
            ) u_requant_rmsnorm (
                .clk(clk),
                .rst_n(rst_n),
                .out_precision(PREC_INT8),
                .enable(rmsnorm_enable),
                .scale_wr_en(1'b0),
                .scale_wr_addr('0),
                .scale_wr_data('0),
                .in_valid(compute_valid && (op_mode == MODE_RMSNORM)),
                .in_channel(6'd0 + i[5:0]),
                .in_data(compute_result[i]),
                .out_valid(requant_rmsnorm_valid[i]),
                .out_data_int8(requant_rmsnorm_data[i]),
                .out_data_int4(),
                .overflow_flag(),
                .ready()
            );
        end
    endgenerate

    // Collect requant outputs to vector and drive vec-to-stream adapter
    logic all_requant_rmsnorm_valid;
    always_comb begin
        all_requant_rmsnorm_valid = 1'b1;
        for (int j = 0; j < TILE_SIZE; j++) begin
            all_requant_rmsnorm_valid = all_requant_rmsnorm_valid && requant_rmsnorm_valid[j];
            v2s_rmsnorm_vec_data[j] = requant_rmsnorm_data[j];
        end
    end

    // Vec-to-Stream adapter for rmsnorm input
    vec_to_stream #(
        .VECTOR_LEN(TILE_SIZE),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_v2s_rmsnorm (
        .clk(clk),
        .rst_n(rst_n),
        .vec_valid(v2s_rmsnorm_vec_valid),
        .vec_data(v2s_rmsnorm_vec_data),
        .vec_last(v2s_rmsnorm_vec_last),
        .vec_ready(v2s_rmsnorm_vec_ready),
        .stream_valid(v2s_rmsnorm_stream_valid),
        .stream_data(v2s_rmsnorm_stream_data),
        .stream_last(v2s_rmsnorm_stream_last),
        .stream_ready(v2s_rmsnorm_stream_ready)
    );

    // RMSNorm (single scalar instance)
    rmsnorm #(
        .INPUT_WIDTH(DATA_WIDTH),
        .OUTPUT_WIDTH(DATA_WIDTH),
        .GAMMA_WIDTH(16),
        .ACC_WIDTH_INT(ACC_WIDTH),
        .RSQRT_LUT_DEPTH(256),
        .HIDDEN_DIM(TILE_SIZE),
        .FRAC_BITS(8)
    ) u_rmsnorm (
        .clk(clk),
        .rst_n(rst_n),
        .start(rmsnorm_start),
        .dim_size($clog2(TILE_SIZE)'(TILE_SIZE)),  // Full tile size (64) = 6'd64
        .x_in(v2s_rmsnorm_stream_data),
        .x_valid(v2s_rmsnorm_stream_valid),
        .x_last(v2s_rmsnorm_stream_last),
        .x_ready(v2s_rmsnorm_stream_ready),
        .gamma_wr_en(1'b0),  // Pre-loaded gamma values
        .gamma_wr_addr('0),
        .gamma_wr_data('0),
        .y_out(rmsnorm_out_data),
        .y_valid(rmsnorm_out_valid),
        .busy(),
        .ready(),
        .done(rmsnorm_done)
    );

    // Stream-to-Vec adapter for rmsnorm output
    stream_to_vec #(
        .VECTOR_LEN(TILE_SIZE),
        .DATA_WIDTH(DATA_WIDTH)
    ) u_s2v_rmsnorm (
        .clk(clk),
        .rst_n(rst_n),
        .stream_valid(rmsnorm_out_valid),
        .stream_data(rmsnorm_out_data),
        .stream_last(v2s_rmsnorm_stream_last),  // Pass through last flag
        .stream_ready(s2v_rmsnorm_vec_ready),
        .vec_valid(s2v_rmsnorm_vec_valid),
        .vec_data(s2v_rmsnorm_vec_data),
        .vec_last(s2v_rmsnorm_vec_last),
        .vec_ready(1'b1)  // Always ready to accept
    );

    //=========================================================================
    // Module Instantiation: Activation LUT (parallel instances)
    //=========================================================================
    generate
        for (i = 0; i < TILE_SIZE; i++) begin : gen_activation
            activation_lut #(
                .DATA_WIDTH(16),
                .LUT_DEPTH(256),
                .INTERP_BITS(4)
            ) u_activation (
                .clk(clk),
                .rst_n(rst_n),
                .func_sel(cfg_activation),
                .enable(activation_enable),
                .in_valid(activation_in_valid[i]),
                .in_data(activation_in_data[i]),
                .out_valid(activation_out_valid[i]),
                .out_data(activation_out_data[i])
            );
        end
    endgenerate

    //=========================================================================
    // Module Instantiation: Requantization (parallel instances)
    //=========================================================================
    generate
        for (i = 0; i < TILE_SIZE; i++) begin : gen_requant
            requant #(
                .IN_WIDTH(ACC_WIDTH),
                .OUT_WIDTH_INT8(DATA_WIDTH),
                .OUT_WIDTH_INT4(4),
                .SCALE_WIDTH(16),
                .NUM_CHANNELS(64)
            ) u_requant (
                .clk(clk),
                .rst_n(rst_n),
                .out_precision(PREC_INT8),
                .enable(requant_enable),
                .scale_wr_en(1'b0),
                .scale_wr_addr('0),
                .scale_wr_data('0),
                .in_valid(requant_in_valid[i]),
                .in_channel(requant_in_channel[i]),
                .in_data(requant_in_data[i]),
                .out_valid(requant_out_valid[i]),
                .out_data_int8(requant_out_data_int8[i]),
                .out_data_int4(),
                .overflow_flag(),
                .ready()
            );
        end
    endgenerate

    //=========================================================================
    // FSM: State Register
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
        end else begin
            state <= next_state;
        end
    end

    //=========================================================================
    // FSM: Next State Logic
    //=========================================================================
    always_comb begin
        next_state = state;

        case (state)
            S_IDLE: begin
                if (op_start) begin
                    next_state = S_LOAD_DATA;
                end
            end

            S_LOAD_DATA: begin
                // Wait for all weight and activation data to be loaded
                // CRITICAL FIX: Must load ALL 64 rows before starting compute
                if (weight_wr_count >= 12'd64 && act_wr_count >= 12'd64) begin
                    next_state = S_COMPUTE;
                end
            end

            S_COMPUTE: begin
                if (compute_done) begin
                    // For matmul without post-processing, go directly to output
                    if (op_mode == MODE_MATMUL) begin
                        next_state = S_OUTPUT;
                    end else begin
                        next_state = S_POSTPROC;
                    end
                end
            end

            S_POSTPROC: begin
                if (postproc_done) begin
                    next_state = S_OUTPUT;
                end
            end

            S_OUTPUT: begin
                // For MATMUL: output all 64 rows
                // For others: output 1 row
                automatic logic [11:0] total_rows;
                total_rows = (op_mode == MODE_MATMUL) ? 12'd64 : 12'd1;

                if (output_row_count >= total_rows) begin
                    next_state = S_DONE;
                end
            end

            S_DONE: begin
                next_state = S_IDLE;
            end

            default: begin
                next_state = S_IDLE;
            end
        endcase
    end

    //=========================================================================
    // FSM: Output Logic
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            compute_start <= 1'b0;
            compute_accumulate <= 1'b0;
            compute_start_req <= 1'b0;
            softmax_enable <= 1'b0;
            softmax_start <= 1'b0;
            rmsnorm_enable <= 1'b0;
            rmsnorm_start <= 1'b0;
            activation_enable <= 1'b0;
            requant_enable <= 1'b0;
            op_busy <= 1'b0;
            op_done <= 1'b0;
            proc_counter <= '0;
            postproc_done <= 1'b0;
        end else begin
            // Default assignments
            compute_start <= 1'b0;
            softmax_start <= 1'b0;
            rmsnorm_start <= 1'b0;
            op_done <= 1'b0;

            case (state)
                S_IDLE: begin
                    op_busy <= 1'b0;
                    proc_counter <= '0;
                    postproc_done <= 1'b0;
                    compute_start_req <= 1'b0;  // Reset for new operation

                    if (op_start) begin
                        op_busy <= 1'b1;
                        compute_accumulate <= cfg_accumulate;
                    end
                end

                S_LOAD_DATA: begin
                    // CRITICAL FIX: Stay busy during data loading phase
                    op_busy <= 1'b1;
                    // Pulse compute_start when transitioning to S_COMPUTE
                    if (next_state == S_COMPUTE && !compute_start_req) begin
                        compute_start <= 1'b1;
                        compute_start_req <= 1'b1;
                    end
                end

                S_COMPUTE: begin
                    op_busy <= 1'b1;
                    // compute_start was already pulsed in S_LOAD_DATA state

                    // Start post-processing on transition to POSTPROC
                    if (compute_done && op_mode != MODE_MATMUL) begin
                        case (op_mode)
                            MODE_SOFTMAX: softmax_start <= 1'b1;
                            MODE_RMSNORM: rmsnorm_start <= 1'b1;
                        endcase
                    end
                end

                S_POSTPROC: begin
                    op_busy <= 1'b1;

                    // Enable appropriate post-processing unit
                    case (op_mode)
                        MODE_SOFTMAX: begin
                            softmax_enable <= 1'b1;
                            // Softmax completes when stream-to-vec adapter outputs vector
                            if (s2v_softmax_vec_valid && s2v_softmax_vec_last) begin
                                postproc_done <= 1'b1;
                            end
                        end

                        MODE_RMSNORM: begin
                            rmsnorm_enable <= 1'b1;
                            // RMSNorm completes when stream-to-vec adapter outputs vector
                            if (s2v_rmsnorm_vec_valid && s2v_rmsnorm_vec_last) begin
                                postproc_done <= 1'b1;
                            end
                        end

                        MODE_ACTIVATION: begin
                            activation_enable <= 1'b1;
                            requant_enable <= 1'b1;
                            // Activation processes in parallel, done when all outputs valid
                            if (all_activation_valid) begin
                                postproc_done <= 1'b1;
                            end
                        end

                        MODE_RESIDUAL: begin
                            // Residual add path through requantization
                            requant_enable <= 1'b1;
                            if (all_requant_valid) begin
                                postproc_done <= 1'b1;
                            end
                        end

                        default: begin
                            postproc_done <= 1'b1;
                        end
                    endcase
                end

                S_OUTPUT: begin
                    op_busy <= 1'b1;
                end

                S_DONE: begin
                    op_busy <= 1'b0;
                    op_done <= 1'b1;
                end

                default: begin
                    op_busy <= 1'b0;
                end
            endcase
        end
    end

    //=========================================================================
    // Compute Done Signal Generation
    // Generate compute_done when compute tile completes operation
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            compute_done <= 1'b0;
        end else begin
            // Clear compute_done when starting new operation or leaving COMPUTE state
            if (state == S_IDLE || (state == S_COMPUTE && next_state != S_COMPUTE)) begin
                compute_done <= 1'b0;
            end
            // Set compute_done when compute tile signals done
            else if (compute_tile_done && state == S_COMPUTE) begin
                compute_done <= 1'b1;
            end
        end
    end

    //=========================================================================
    // Datapath Routing: Adapter and Post-Processing Input
    //=========================================================================
    always_comb begin
        // Default assignments for softmax path
        v2s_softmax_vec_valid = 1'b0;
        v2s_softmax_vec_data = compute_result;
        v2s_softmax_vec_last = 1'b1;  // Single vector for now

        // Default assignments for rmsnorm path
        v2s_rmsnorm_vec_valid = 1'b0;
        v2s_rmsnorm_vec_last = 1'b1;  // Single vector for now

        // Default assignments for activation path
        for (int j = 0; j < TILE_SIZE; j++) begin
            activation_in_valid[j] = 1'b0;
            activation_in_data[j] = '0;
            requant_in_valid[j] = 1'b0;
            requant_in_channel[j] = j[5:0];
            requant_in_data[j] = '0;
        end

        if (state == S_POSTPROC) begin
            case (op_mode)
                MODE_SOFTMAX: begin
                    // Drive vec-to-stream adapter for softmax directly from compute
                    v2s_softmax_vec_valid = compute_valid;
                    v2s_softmax_vec_data = compute_result;
                end

                MODE_RMSNORM: begin
                    // Drive vec-to-stream adapter for rmsnorm after requant completes
                    v2s_rmsnorm_vec_valid = all_requant_rmsnorm_valid;
                end

                MODE_ACTIVATION: begin
                    // Direct vector path through requant and activation
                    for (int j = 0; j < TILE_SIZE; j++) begin
                        requant_in_valid[j] = compute_valid;
                        requant_in_data[j] = compute_result[j];
                    end
                    // Connect requant output to activation input
                    for (int j = 0; j < TILE_SIZE; j++) begin
                        activation_in_valid[j] = requant_out_valid[j];
                        // Sign-extend INT8 to Q8.8
                        activation_in_data[j] = {{8{requant_out_data_int8[j][7]}}, requant_out_data_int8[j]};
                    end
                end

                MODE_RESIDUAL: begin
                    // Direct requantization path
                    for (int j = 0; j < TILE_SIZE; j++) begin
                        requant_in_valid[j] = compute_valid;
                        requant_in_data[j] = compute_result[j];
                    end
                end

                default: begin
                    // No post-processing
                end
            endcase
        end
    end

    //=========================================================================
    // Result Buffer Capture (for MATMUL)
    // Capture compute_result streaming output whenever valid asserts
    // CRITICAL: Results stream asynchronously from systolic array pipeline
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result_buf_wr_addr <= '0;
        end else begin
            // Reset write address when starting new operation
            if (state == S_IDLE || (state == S_LOAD_DATA && next_state == S_COMPUTE)) begin
                result_buf_wr_addr <= '0;
            end
            // Capture results whenever compute tile outputs valid data for MATMUL
            else if (compute_valid && (op_mode == MODE_MATMUL)) begin
                result_buffer[result_buf_wr_addr] <= compute_result;
                // Increment address, wrapping at 64 rows
                result_buf_wr_addr <= (result_buf_wr_addr == 6'd63) ? 6'd0 : result_buf_wr_addr + 1;
            end
        end
    end

    //=========================================================================
    // Result Buffer Read Address (for OUTPUT state)
    // FIXED: Read results in normal order - systolic array outputs correctly
    // The systolic array unit tests pass, indicating correct output ordering
    // No reversal needed in result buffer addressing
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result_buf_rd_addr <= '0;
        end else begin
            if (state == S_OUTPUT) begin
                // Read in normal order - results are stored correctly
                result_buf_rd_addr <= output_row_count[5:0];
            end else begin
                result_buf_rd_addr <= '0;
            end
        end
    end

    //=========================================================================
    // Datapath Routing: Output Selection
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            output_buffer <= '0;
            output_buffer_valid <= 1'b0;
        end else begin
            // Clear output_buffer_valid when handshake completes or leaving OUTPUT state
            if ((output_buffer_valid && result_ready) || (state != S_OUTPUT)) begin
                output_buffer_valid <= 1'b0;
            // Only set output_buffer_valid if we're not clearing it this cycle
            end else if (state == S_OUTPUT) begin
                case (op_mode)
                    MODE_MATMUL: begin
                        // Read results from result buffer in normal order
                        // FIXED: No reversal needed - systolic array outputs correctly
                        if (!output_buffer_valid) begin
                            for (int j = 0; j < TILE_SIZE; j++) begin
                                // Read in normal order: output_row_count=0 reads buffer[0]
                                output_buffer[j] <= result_buffer[output_row_count[5:0]][j][7:0];
                            end
                            output_buffer_valid <= 1'b1;
                        end
                    end

                    MODE_SOFTMAX: begin
                        // Output from stream-to-vec adapter (convert Q4.12 to INT8)
                        if (s2v_softmax_vec_valid && !output_buffer_valid) begin
                            for (int j = 0; j < TILE_SIZE; j++) begin
                                output_buffer[j] <= s2v_softmax_vec_data[j][11:4];  // Take upper 8 bits
                            end
                            output_buffer_valid <= 1'b1;
                        end
                    end

                    MODE_RMSNORM: begin
                        // Output from stream-to-vec adapter
                        if (s2v_rmsnorm_vec_valid && !output_buffer_valid) begin
                            output_buffer <= s2v_rmsnorm_vec_data;
                            output_buffer_valid <= 1'b1;
                        end
                    end

                    MODE_ACTIVATION: begin
                        // Output from activation LUT (convert Q8.8 to INT8)
                        if (all_activation_valid && !output_buffer_valid) begin
                            for (int j = 0; j < TILE_SIZE; j++) begin
                                output_buffer[j] <= activation_out_data[j][15:8];  // Take integer part
                            end
                            output_buffer_valid <= 1'b1;
                        end
                    end

                    MODE_RESIDUAL: begin
                        // Output from requantization
                        if (all_requant_valid && !output_buffer_valid) begin
                            for (int j = 0; j < TILE_SIZE; j++) begin
                                output_buffer[j] <= requant_out_data_int8[j];
                            end
                            output_buffer_valid <= 1'b1;
                        end
                    end

                    default: begin
                        output_buffer <= '0;
                        output_buffer_valid <= 1'b0;
                    end
                endcase
            end
        end
    end

    //=========================================================================
    // Output Assignment
    //=========================================================================
    assign result_valid = output_buffer_valid && (state == S_OUTPUT);
    assign result_row = output_buffer;

endmodule
