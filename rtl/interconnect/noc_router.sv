//-----------------------------------------------------------------------------
// File: noc_router.sv
// Description: 2D Mesh NoC Router
//              5-port router with XY routing for deterministic paths
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module noc_router
    import npu_pkg::*;
#(
    parameter int ROUTER_X = 0,                             // Router X coordinate
    parameter int ROUTER_Y = 0,                             // Router Y coordinate
    parameter int NUM_VCS  = 2                              // Virtual channels
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Local Port (to/from compute tile)
    //-------------------------------------------------------------------------
    input  noc_flit_t                   local_in,
    input  logic                        local_in_valid,
    output logic                        local_in_ready,

    output noc_flit_t                   local_out,
    output logic                        local_out_valid,
    input  logic                        local_out_ready,

    //-------------------------------------------------------------------------
    // North Port
    //-------------------------------------------------------------------------
    input  noc_flit_t                   north_in,
    input  logic                        north_in_valid,
    output logic                        north_in_ready,

    output noc_flit_t                   north_out,
    output logic                        north_out_valid,
    input  logic                        north_out_ready,

    //-------------------------------------------------------------------------
    // South Port
    //-------------------------------------------------------------------------
    input  noc_flit_t                   south_in,
    input  logic                        south_in_valid,
    output logic                        south_in_ready,

    output noc_flit_t                   south_out,
    output logic                        south_out_valid,
    input  logic                        south_out_ready,

    //-------------------------------------------------------------------------
    // East Port
    //-------------------------------------------------------------------------
    input  noc_flit_t                   east_in,
    input  logic                        east_in_valid,
    output logic                        east_in_ready,

    output noc_flit_t                   east_out,
    output logic                        east_out_valid,
    input  logic                        east_out_ready,

    //-------------------------------------------------------------------------
    // West Port
    //-------------------------------------------------------------------------
    input  noc_flit_t                   west_in,
    input  logic                        west_in_valid,
    output logic                        west_in_ready,

    output noc_flit_t                   west_out,
    output logic                        west_out_valid,
    input  logic                        west_out_ready
);

    //=========================================================================
    // XY Routing Logic
    //=========================================================================

    // TODO: Implement XY dimension-order routing
    // - First route in X direction, then Y direction
    // - Deterministic, deadlock-free for 2D mesh

    // function automatic logic [2:0] compute_output_port(noc_flit_t flit);
    //     if (flit.dst_x < ROUTER_X) return WEST;
    //     else if (flit.dst_x > ROUTER_X) return EAST;
    //     else if (flit.dst_y < ROUTER_Y) return SOUTH;
    //     else if (flit.dst_y > ROUTER_Y) return NORTH;
    //     else return LOCAL;
    // endfunction

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Input buffers (FIFOs) for each port
    // TODO: Route computation for each input
    // TODO: Crossbar switch (5x5)
    // TODO: Round-robin or priority arbitration
    // TODO: Output port allocation
    // TODO: Credit-based flow control

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign local_in_ready = 1'b1;
    assign local_out       = '0;
    assign local_out_valid = 1'b0;

    assign north_in_ready = 1'b1;
    assign north_out       = '0;
    assign north_out_valid = 1'b0;

    assign south_in_ready = 1'b1;
    assign south_out       = '0;
    assign south_out_valid = 1'b0;

    assign east_in_ready  = 1'b1;
    assign east_out        = '0;
    assign east_out_valid  = 1'b0;

    assign west_in_ready  = 1'b1;
    assign west_out        = '0;
    assign west_out_valid  = 1'b0;

endmodule
