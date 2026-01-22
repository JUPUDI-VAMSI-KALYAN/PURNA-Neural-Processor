//-----------------------------------------------------------------------------
// File: pe.sv
// Description: Processing Element for systolic array
//              Contains MAC unit, weight register, and routing logic
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module pe
    import npu_pkg::*;
#(
    parameter int PE_ROW = 0,                               // PE row position
    parameter int PE_COL = 0                                // PE column position
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control Interface
    //-------------------------------------------------------------------------
    input  precision_mode_t             precision_mode,     // INT8 or INT4 mode
    input  logic                        enable,             // Enable computation
    input  logic                        load_weight,        // Load weight into register
    input  logic                        clear_acc,          // Clear accumulator

    //-------------------------------------------------------------------------
    // Weight Input (from left neighbor or weight buffer)
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  weight_in,          // Weight input
    output logic [DATA_WIDTH_INT8-1:0]  weight_out,         // Weight output (to right)

    //-------------------------------------------------------------------------
    // Activation Input (from top neighbor or activation buffer)
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  act_in,             // Activation from top
    output logic [DATA_WIDTH_INT8-1:0]  act_out,            // Activation to bottom

    //-------------------------------------------------------------------------
    // Partial Sum Interface (vertical accumulation)
    //-------------------------------------------------------------------------
    input  logic [ACC_WIDTH-1:0]        psum_in,            // Partial sum from top
    output logic [ACC_WIDTH-1:0]        psum_out,           // Partial sum to bottom

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        valid_out           // Output valid
);

    //=========================================================================
    // Internal Signals
    //=========================================================================
    logic [DATA_WIDTH_INT8-1:0] weight_reg;                 // Stationary weight register
    logic [DATA_WIDTH_INT8-1:0] act_reg;                    // Activation pipeline register
    logic [ACC_WIDTH-1:0]       mac_result;
    logic                       mac_valid;

    //=========================================================================
    // MAC Unit Instance
    //=========================================================================
    mac_unit u_mac (
        .clk            (clk),
        .rst_n          (rst_n),
        .precision_mode (precision_mode),
        .enable         (enable),
        .clear_acc      (clear_acc),
        .weight_in      (weight_reg),
        .act_in         (act_reg),
        .acc_in         (psum_in),
        .acc_out        (mac_result),
        .valid_out      (mac_valid)
    );

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Weight register logic
    // - Load weight when load_weight is asserted
    // - Hold weight during computation (weight-stationary)

    // TODO: Activation forwarding
    // - Register act_in and forward to act_out (systolic flow)

    // TODO: Weight forwarding for broadcast
    // - Forward weight_in to weight_out during load phase

    // TODO: Partial sum routing
    // - psum_out <= mac_result

    //=========================================================================
    // Placeholder assignments (remove after implementation)
    //=========================================================================
    assign weight_out = '0;
    assign act_out    = '0;
    assign psum_out   = '0;
    assign valid_out  = 1'b0;

endmodule
