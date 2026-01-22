//-----------------------------------------------------------------------------
// File: systolic_array.sv
// Description: 64x64 Systolic Array for matrix multiplication
//              Weight-stationary dataflow with output-stationary accumulation
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module systolic_array
    import npu_pkg::*;
#(
    parameter int ARRAY_SIZE = TILE_SIZE                    // 64x64 default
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
    input  logic                        start_compute,      // Start computation

    //-------------------------------------------------------------------------
    // Weight Interface (left edge, broadcast to all columns)
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  weight_in [ARRAY_SIZE],     // Weight column
    input  logic                        weight_valid,

    //-------------------------------------------------------------------------
    // Activation Interface (top edge, skewed input)
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  act_in [ARRAY_SIZE],        // Activation row
    input  logic                        act_valid,

    //-------------------------------------------------------------------------
    // Output Interface (bottom edge, accumulated results)
    //-------------------------------------------------------------------------
    output logic [ACC_WIDTH-1:0]        result_out [ARRAY_SIZE],    // Result row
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

    // PE interconnect wires
    logic [DATA_WIDTH_INT8-1:0] weight_h [ARRAY_SIZE][ARRAY_SIZE+1];  // Horizontal weight
    logic [DATA_WIDTH_INT8-1:0] act_v    [ARRAY_SIZE+1][ARRAY_SIZE];  // Vertical activation
    logic [ACC_WIDTH-1:0]       psum_v   [ARRAY_SIZE+1][ARRAY_SIZE];  // Vertical partial sum
    logic                       valid_pe [ARRAY_SIZE][ARRAY_SIZE];

    //=========================================================================
    // PE Array Generation
    //=========================================================================

    // TODO: Generate ARRAY_SIZE x ARRAY_SIZE PE grid
    // genvar i, j;
    // generate
    //     for (i = 0; i < ARRAY_SIZE; i++) begin : gen_row
    //         for (j = 0; j < ARRAY_SIZE; j++) begin : gen_col
    //             pe #(
    //                 .PE_ROW(i),
    //                 .PE_COL(j)
    //             ) u_pe (
    //                 .clk            (clk),
    //                 .rst_n          (rst_n),
    //                 .precision_mode (precision_mode),
    //                 .enable         (enable),
    //                 .load_weight    (load_weight),
    //                 .clear_acc      (clear_acc),
    //                 .weight_in      (weight_h[i][j]),
    //                 .weight_out     (weight_h[i][j+1]),
    //                 .act_in         (act_v[i][j]),
    //                 .act_out        (act_v[i+1][j]),
    //                 .psum_in        (psum_v[i][j]),
    //                 .psum_out       (psum_v[i+1][j]),
    //                 .valid_out      (valid_pe[i][j])
    //             );
    //         end
    //     end
    // endgenerate

    // TODO: Connect weight inputs to left edge
    // TODO: Connect activation inputs to top edge (with skew for systolic timing)
    // TODO: Connect partial sum inputs (top edge = 0)
    // TODO: Capture results from bottom edge

    // TODO: Input skew registers for proper systolic timing
    // TODO: Output drain logic

    // TODO: Control FSM for load/compute/drain phases

    //=========================================================================
    // Placeholder assignments (remove after implementation)
    //=========================================================================
    assign result_out   = '{default: '0};
    assign result_valid = 1'b0;
    assign busy         = 1'b0;
    assign done         = 1'b0;

endmodule
