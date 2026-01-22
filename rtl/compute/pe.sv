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
    logic [DATA_WIDTH_INT8-1:0] act_reg;                    // Activation pipeline register
    logic [DATA_WIDTH_INT8-1:0] weight_pipe_reg;            // Weight forwarding register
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
        .load_weight    (load_weight),
        .weight_in      (weight_in),
        .act_in         (act_reg),
        .acc_in         (psum_in),
        .acc_out        (mac_result),
        .valid_out      (mac_valid)
    );

    //=========================================================================
    // Weight Forwarding (for broadcast during load phase)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            weight_pipe_reg <= '0;
        end else if (load_weight) begin
            weight_pipe_reg <= weight_in;
        end
    end

    // Forward weight to right neighbor during load phase
    assign weight_out = weight_pipe_reg;

    //=========================================================================
    // Activation Forwarding (systolic flow - top to bottom)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            act_reg <= '0;
        end else if (enable) begin
            act_reg <= act_in;
        end
    end

    // Forward activation to bottom neighbor
    assign act_out = act_reg;

    //=========================================================================
    // Partial Sum Output
    //=========================================================================
    assign psum_out  = mac_result;
    assign valid_out = mac_valid;

endmodule
