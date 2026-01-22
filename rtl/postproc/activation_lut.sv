//-----------------------------------------------------------------------------
// File: activation_lut.sv
// Description: Activation Function LUT (GELU/SiLU)
//              Table-based approximation with linear interpolation
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module activation_lut
    import npu_pkg::*;
#(
    parameter int INPUT_WIDTH   = DATA_WIDTH_INT8,          // Input precision
    parameter int OUTPUT_WIDTH  = DATA_WIDTH_INT8,          // Output precision
    parameter int LUT_DEPTH     = 256,                      // LUT entries
    parameter int LUT_ADDR_W    = $clog2(LUT_DEPTH)
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  logic [1:0]                  func_sel,           // 0: GELU, 1: SiLU, 2: ReLU
    input  logic                        enable,

    //-------------------------------------------------------------------------
    // Input Interface
    //-------------------------------------------------------------------------
    input  logic [INPUT_WIDTH-1:0]      x_in,               // Input value
    input  logic                        x_valid,
    output logic                        x_ready,

    //-------------------------------------------------------------------------
    // Output Interface
    //-------------------------------------------------------------------------
    output logic [OUTPUT_WIDTH-1:0]     y_out,              // Activation output
    output logic                        y_valid,
    input  logic                        y_ready
);

    //=========================================================================
    // LUT Storage
    //=========================================================================
    // Pre-computed activation values
    // GELU: 0.5 * x * (1 + tanh(sqrt(2/pi) * (x + 0.044715 * x^3)))
    // SiLU: x * sigmoid(x)

    logic [OUTPUT_WIDTH-1:0] gelu_lut [LUT_DEPTH];
    logic [OUTPUT_WIDTH-1:0] silu_lut [LUT_DEPTH];

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Initialize LUTs with pre-computed values
    // - Generate at synthesis time or load from file

    // TODO: Address mapping
    // - Map signed input to unsigned LUT address
    // - Handle symmetry for odd functions

    // TODO: LUT lookup with function selection
    // - case (func_sel)
    //     0: y_out = gelu_lut[addr]
    //     1: y_out = silu_lut[addr]
    //     2: y_out = (x_in[INPUT_WIDTH-1]) ? 0 : x_in  // ReLU

    // TODO: Optional linear interpolation between LUT entries
    // - y = y0 + (y1 - y0) * frac

    // TODO: Pipeline for timing

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign x_ready = 1'b1;
    assign y_out   = '0;
    assign y_valid = 1'b0;

endmodule
