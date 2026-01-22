//-----------------------------------------------------------------------------
// File: requant.sv
// Description: Requantization Unit (INT32 -> INT8/INT4)
//              Scale, round, and saturate accumulator values
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module requant
    import npu_pkg::*;
#(
    parameter int INPUT_WIDTH  = ACC_WIDTH,                 // 32-bit accumulator input
    parameter int OUTPUT_WIDTH = DATA_WIDTH_INT8            // 8-bit output default
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  precision_mode_t             output_prec,        // INT8 or INT4 output
    input  logic [15:0]                 scale,              // Quantization scale (fixed-point)
    input  logic [7:0]                  zero_point,         // Zero point offset
    input  logic                        enable,

    //-------------------------------------------------------------------------
    // Input Interface
    //-------------------------------------------------------------------------
    input  logic [INPUT_WIDTH-1:0]      acc_in,             // Accumulator input
    input  logic                        acc_valid,
    output logic                        acc_ready,

    //-------------------------------------------------------------------------
    // Output Interface
    //-------------------------------------------------------------------------
    output logic [OUTPUT_WIDTH-1:0]     quant_out,          // Quantized output
    output logic                        quant_valid,
    input  logic                        quant_ready,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        overflow,           // Saturation occurred
    output logic                        underflow           // Underflow occurred
);

    //=========================================================================
    // Internal Signals
    //=========================================================================
    logic [INPUT_WIDTH+15:0] scaled;                        // Scaled value
    logic [INPUT_WIDTH-1:0]  rounded;                       // After rounding
    logic [OUTPUT_WIDTH-1:0] saturated;                     // After saturation

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Scaling
    // - scaled = acc_in * scale (fixed-point multiply)

    // TODO: Rounding (round-to-nearest-even preferred)
    // - rounded = round(scaled >> shift)

    // TODO: Zero point addition
    // - offset = rounded + zero_point

    // TODO: Saturation to output range
    // - INT8: clamp to [-128, 127]
    // - INT4: clamp to [-8, 7]

    // TODO: Overflow/underflow detection

    // TODO: Pipeline stages for timing

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign acc_ready   = 1'b1;
    assign quant_out   = '0;
    assign quant_valid = 1'b0;
    assign overflow    = 1'b0;
    assign underflow   = 1'b0;

endmodule
