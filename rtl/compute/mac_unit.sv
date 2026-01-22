//-----------------------------------------------------------------------------
// File: mac_unit.sv
// Description: INT8/INT4 Multiply-Accumulate Unit
//              Supports weight-stationary dataflow with configurable precision
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module mac_unit
    import npu_pkg::*;
(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control Interface
    //-------------------------------------------------------------------------
    input  precision_mode_t             precision_mode,     // INT8 or INT4 mode
    input  logic                        enable,             // Enable computation
    input  logic                        clear_acc,          // Clear accumulator

    //-------------------------------------------------------------------------
    // Data Inputs
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  weight_in,          // Weight (stationary)
    input  logic [DATA_WIDTH_INT8-1:0]  act_in,             // Activation (streaming)

    //-------------------------------------------------------------------------
    // Accumulator Interface
    //-------------------------------------------------------------------------
    input  logic [ACC_WIDTH-1:0]        acc_in,             // Partial sum input
    output logic [ACC_WIDTH-1:0]        acc_out,            // Partial sum output

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        valid_out           // Output valid
);

    //=========================================================================
    // Internal Signals
    //=========================================================================
    logic [ACC_WIDTH-1:0] product;
    logic [ACC_WIDTH-1:0] acc_reg;
    logic                 valid_reg;

    // INT4 unpacked operands (for 2x throughput mode)
    logic [DATA_WIDTH_INT4-1:0] weight_hi, weight_lo;
    logic [DATA_WIDTH_INT4-1:0] act_hi, act_lo;

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Implement INT8 signed multiply
    // - weight_in * act_in -> product (sign-extended to ACC_WIDTH)

    // TODO: Implement INT4 mode (2x throughput)
    // - Unpack weight_in into weight_hi[7:4] and weight_lo[3:0]
    // - Unpack act_in into act_hi[7:4] and act_lo[3:0]
    // - Compute two INT4 MACs per cycle

    // TODO: Accumulator logic
    // - acc_reg <= clear_acc ? '0 : (acc_in + product)

    // TODO: Pipeline registers for timing closure at 1 GHz

    // TODO: Output assignment
    // - acc_out <= acc_reg
    // - valid_out <= valid_reg

    //=========================================================================
    // Placeholder assignments (remove after implementation)
    //=========================================================================
    assign acc_out   = '0;
    assign valid_out = 1'b0;

endmodule
