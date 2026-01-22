//-----------------------------------------------------------------------------
// File: requant.sv
// Description: Requantization Unit (INT32 -> INT8/INT4)
//              Per-channel scaling, rounding, and saturation
//              Converts accumulator outputs back to low precision for next layer
//
//              Algorithm:
//              y = clamp(round(x * scale), min_val, max_val)
//              Scale is reciprocal (1/S) to avoid division
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module requant
    import npu_pkg::*;
#(
    parameter int IN_WIDTH       = 32,               // Input (accumulator) width
    parameter int OUT_WIDTH_INT8 = 8,                // INT8 output width
    parameter int OUT_WIDTH_INT4 = 4,                // INT4 output width
    parameter int SCALE_WIDTH    = 16,               // Scale factor width (Q0.16)
    parameter int NUM_CHANNELS   = 64                // Per-channel scales
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  precision_mode_t             out_precision,       // INT8 or INT4
    input  logic                        enable,

    //-------------------------------------------------------------------------
    // Scale factors (pre-loaded, per-channel)
    // Scale is reciprocal: scale = 1/S where S is original quantization scale
    //-------------------------------------------------------------------------
    input  logic                        scale_wr_en,
    input  logic [$clog2(NUM_CHANNELS)-1:0] scale_wr_addr,
    input  logic [SCALE_WIDTH-1:0]      scale_wr_data,

    //-------------------------------------------------------------------------
    // Input Interface (from accumulator)
    //-------------------------------------------------------------------------
    input  logic                        in_valid,
    input  logic [$clog2(NUM_CHANNELS)-1:0] in_channel,      // Which channel
    input  logic signed [IN_WIDTH-1:0]  in_data,

    //-------------------------------------------------------------------------
    // Output Interface
    //-------------------------------------------------------------------------
    output logic                        out_valid,
    output logic signed [OUT_WIDTH_INT8-1:0] out_data_int8,
    output logic signed [OUT_WIDTH_INT4-1:0] out_data_int4,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        overflow_flag,       // Saturation occurred
    output logic                        ready
);

    //=========================================================================
    // Local Parameters
    //=========================================================================
    localparam int CHAN_ADDR_W = $clog2(NUM_CHANNELS);

    // Saturation limits
    localparam logic signed [IN_WIDTH-1:0] INT8_MAX = 127;
    localparam logic signed [IN_WIDTH-1:0] INT8_MIN = -128;
    localparam logic signed [IN_WIDTH-1:0] INT4_MAX = 7;
    localparam logic signed [IN_WIDTH-1:0] INT4_MIN = -8;

    //=========================================================================
    // Scale Factor Buffer
    //=========================================================================
    logic [SCALE_WIDTH-1:0] scale_buffer [NUM_CHANNELS-1:0];

    always_ff @(posedge clk) begin
        if (scale_wr_en) begin
            scale_buffer[scale_wr_addr] <= scale_wr_data;
        end
    end

    //=========================================================================
    // Pipeline Stage 1: Read scale and start multiply
    //=========================================================================
    logic [SCALE_WIDTH-1:0] scale_value;
    logic signed [IN_WIDTH-1:0] in_data_reg;
    logic in_valid_p1;
    precision_mode_t out_precision_p1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scale_value <= '0;
            in_data_reg <= '0;
            in_valid_p1 <= 1'b0;
            out_precision_p1 <= PREC_INT8;
        end else if (enable && in_valid) begin
            scale_value <= scale_buffer[in_channel];
            in_data_reg <= in_data;
            in_valid_p1 <= 1'b1;
            out_precision_p1 <= out_precision;
        end else begin
            in_valid_p1 <= 1'b0;
        end
    end

    //=========================================================================
    // Pipeline Stage 2: Multiply (scaling)
    // Multiply input by reciprocal scale (avoids division)
    // Scale is Q0.16 format, so result needs >> 16 to get integer
    //=========================================================================
    logic signed [IN_WIDTH+SCALE_WIDTH-1:0] scaled_full;
    logic signed [IN_WIDTH-1:0] scaled;
    logic in_valid_p2;
    precision_mode_t out_precision_p2;

    // Combinational multiply
    assign scaled_full = in_data_reg * $signed({1'b0, scale_value});

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scaled <= '0;
            in_valid_p2 <= 1'b0;
            out_precision_p2 <= PREC_INT8;
        end else if (in_valid_p1) begin
            // Right shift by SCALE_WIDTH to get integer result
            // Take lower IN_WIDTH bits (implicit truncation to signed IN_WIDTH)
            scaled <= IN_WIDTH'(scaled_full >>> SCALE_WIDTH);
            in_valid_p2 <= 1'b1;
            out_precision_p2 <= out_precision_p1;
        end else begin
            in_valid_p2 <= 1'b0;
        end
    end

    //=========================================================================
    // Pipeline Stage 3: Rounding (round-to-nearest-even / banker's rounding)
    //=========================================================================
    logic round_bit;
    logic sticky_bit;
    logic signed [IN_WIDTH-1:0] rounded;
    logic in_valid_p3;
    precision_mode_t out_precision_p3;

    // Extract rounding bits from the full product (before shift)
    // round_bit is MSB of discarded fraction
    // sticky_bit is OR of remaining discarded bits
    always_comb begin
        // For rounding, look at the bits we shifted away
        // In the registered version, we need to track these from p1
        round_bit = scaled_full[SCALE_WIDTH-1];
        sticky_bit = |scaled_full[SCALE_WIDTH-2:0];
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rounded <= '0;
            in_valid_p3 <= 1'b0;
            out_precision_p3 <= PREC_INT8;
        end else if (in_valid_p2) begin
            // Round-to-nearest-even (banker's rounding)
            // Round up if round_bit=1 AND (sticky_bit=1 OR result LSB=1)
            if (round_bit && (sticky_bit || scaled[0])) begin
                rounded <= scaled + 1;
            end else begin
                rounded <= scaled;
            end
            in_valid_p3 <= 1'b1;
            out_precision_p3 <= out_precision_p2;
        end else begin
            in_valid_p3 <= 1'b0;
        end
    end

    //=========================================================================
    // Pipeline Stage 4: Saturation and Output
    //=========================================================================
    logic signed [OUT_WIDTH_INT8-1:0] saturated_int8;
    logic signed [OUT_WIDTH_INT4-1:0] saturated_int4;
    logic overflow_int8;
    logic overflow_int4;

    // INT8 saturation (combinational)
    always_comb begin
        overflow_int8 = 1'b0;
        if (rounded > INT8_MAX) begin
            saturated_int8 = INT8_MAX[OUT_WIDTH_INT8-1:0];
            overflow_int8 = 1'b1;
        end else if (rounded < INT8_MIN) begin
            saturated_int8 = INT8_MIN[OUT_WIDTH_INT8-1:0];
            overflow_int8 = 1'b1;
        end else begin
            saturated_int8 = rounded[OUT_WIDTH_INT8-1:0];
        end
    end

    // INT4 saturation (combinational)
    always_comb begin
        overflow_int4 = 1'b0;
        if (rounded > INT4_MAX) begin
            saturated_int4 = INT4_MAX[OUT_WIDTH_INT4-1:0];
            overflow_int4 = 1'b1;
        end else if (rounded < INT4_MIN) begin
            saturated_int4 = INT4_MIN[OUT_WIDTH_INT4-1:0];
            overflow_int4 = 1'b1;
        end else begin
            saturated_int4 = rounded[OUT_WIDTH_INT4-1:0];
        end
    end

    // Output registers
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 1'b0;
            out_data_int8 <= '0;
            out_data_int4 <= '0;
            overflow_flag <= 1'b0;
        end else if (in_valid_p3) begin
            out_valid <= 1'b1;
            out_data_int8 <= saturated_int8;
            out_data_int4 <= saturated_int4;
            overflow_flag <= (out_precision_p3 == PREC_INT8) ? overflow_int8 : overflow_int4;
        end else begin
            out_valid <= 1'b0;
            overflow_flag <= 1'b0;
        end
    end

    //=========================================================================
    // Ready Signal
    //=========================================================================
    assign ready = enable;

endmodule
