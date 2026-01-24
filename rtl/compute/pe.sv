//-----------------------------------------------------------------------------
// File: pe.sv
// Description: Processing Element for systolic array (Weight-Stationary)
//              Contains MAC unit and dataflow logic for systolic operation
//              - Weights: Loaded once, held stationary in MAC's weight register
//              - Activations: Flow left-to-right, 1 cycle delay per PE
//              - Partial Sums: Flow top-to-bottom, accumulated at each PE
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
    // Weight Input (systolic weight distribution)
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  weight_in,          // Weight from left/controller
    output logic [DATA_WIDTH_INT8-1:0]  weight_out,         // Weight to right neighbor

    //-------------------------------------------------------------------------
    // Activation Input (systolic flow: left to right)
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  act_in,             // Activation from left
    output logic [DATA_WIDTH_INT8-1:0]  act_out,            // Activation to right (1 cycle delayed)

    //-------------------------------------------------------------------------
    // Partial Sum Interface (vertical accumulation: top to bottom)
    //-------------------------------------------------------------------------
    input  logic [ACC_WIDTH-1:0]        psum_in,            // Partial sum from PE above
    output logic [ACC_WIDTH-1:0]        psum_out,           // Partial sum to PE below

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
        .act_in         (act_in),
        .acc_in         (psum_in),
        .acc_out        (mac_result),
        .valid_out      (mac_valid)
    );

    //=========================================================================
    // Weight Forwarding (systolic weight distribution: left to right)
    // Captures weight on load_weight pulse and forwards to right neighbor
    // Enables staggered weight loading across PE columns
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            weight_pipe_reg <= '0;
        end else begin
            // Always forward to fill pipeline
            weight_pipe_reg <= weight_in;
        end
    end

    // Forward weight to right neighbor (1 cycle delayed from input)
    assign weight_out = weight_pipe_reg;

    //=========================================================================
    // Activation Forwarding (systolic flow: left to right)
    // Captures activation and forwards to right neighbor with 1 cycle delay
    // This creates the diagonal wavefront of activations across the array
    // CRITICAL: Must ALWAYS forward to allow activations to propagate across
    // the full array width (64 cycles for 64×64). Gating with 'enable' would
    // freeze the pipeline and prevent rightmost columns from receiving data.
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            act_reg <= '0;
        end else begin
            act_reg <= act_in;
        end
    end

    // Forward activation to right neighbor (1 cycle delayed from input)
    assign act_out = act_reg;

    //=========================================================================
    // Partial Sum Output
    //=========================================================================
    assign psum_out  = mac_result;
    assign valid_out = mac_valid;

endmodule
