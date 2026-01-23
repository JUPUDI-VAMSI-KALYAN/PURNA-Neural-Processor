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
    // Port Constants
    //=========================================================================
    localparam logic [2:0] PORT_LOCAL = 3'd0;
    localparam logic [2:0] PORT_NORTH = 3'd1;
    localparam logic [2:0] PORT_SOUTH = 3'd2;
    localparam logic [2:0] PORT_EAST  = 3'd3;
    localparam logic [2:0] PORT_WEST  = 3'd4;
    localparam logic [2:0] PORT_NONE  = 3'd7;

    //=========================================================================
    // XY Routing Logic
    //=========================================================================
    // XY dimension-order routing: Route in X first, then Y
    // Guarantees deadlock-freedom for 2D mesh topology
    function automatic logic [2:0] compute_output_port(noc_flit_t flit);
        // X-dimension routing (priority)
        if (flit.dst_x < ROUTER_X)
            return PORT_WEST;
        else if (flit.dst_x > ROUTER_X)
            return PORT_EAST;
        // Y-dimension routing (when X matches)
        else if (flit.dst_y < ROUTER_Y)
            return PORT_SOUTH;
        else if (flit.dst_y > ROUTER_Y)
            return PORT_NORTH;
        // Local delivery (when both X and Y match)
        else
            return PORT_LOCAL;
    endfunction

    //=========================================================================
    // Input Signals Array
    //=========================================================================
    noc_flit_t [4:0] in_flit;
    logic [4:0]      in_valid;
    logic [4:0]      in_ready;

    assign in_flit[PORT_LOCAL] = local_in;
    assign in_flit[PORT_NORTH] = north_in;
    assign in_flit[PORT_SOUTH] = south_in;
    assign in_flit[PORT_EAST]  = east_in;
    assign in_flit[PORT_WEST]  = west_in;

    assign in_valid[PORT_LOCAL] = local_in_valid;
    assign in_valid[PORT_NORTH] = north_in_valid;
    assign in_valid[PORT_SOUTH] = south_in_valid;
    assign in_valid[PORT_EAST]  = east_in_valid;
    assign in_valid[PORT_WEST]  = west_in_valid;

    assign local_in_ready = in_ready[PORT_LOCAL];
    assign north_in_ready = in_ready[PORT_NORTH];
    assign south_in_ready = in_ready[PORT_SOUTH];
    assign east_in_ready  = in_ready[PORT_EAST];
    assign west_in_ready  = in_ready[PORT_WEST];

    //=========================================================================
    // Output Signals Array
    //=========================================================================
    noc_flit_t [4:0] out_flit;
    logic [4:0]      out_valid;
    logic [4:0]      out_ready;

    assign local_out = out_flit[PORT_LOCAL];
    assign north_out = out_flit[PORT_NORTH];
    assign south_out = out_flit[PORT_SOUTH];
    assign east_out  = out_flit[PORT_EAST];
    assign west_out  = out_flit[PORT_WEST];

    assign local_out_valid = out_valid[PORT_LOCAL];
    assign north_out_valid = out_valid[PORT_NORTH];
    assign south_out_valid = out_valid[PORT_SOUTH];
    assign east_out_valid  = out_valid[PORT_EAST];
    assign west_out_valid  = out_valid[PORT_WEST];

    assign out_ready[PORT_LOCAL] = local_out_ready;
    assign out_ready[PORT_NORTH] = north_out_ready;
    assign out_ready[PORT_SOUTH] = south_out_ready;
    assign out_ready[PORT_EAST]  = east_out_ready;
    assign out_ready[PORT_WEST]  = west_out_ready;

    //=========================================================================
    // Route Computation
    //=========================================================================
    logic [4:0][2:0] output_port_request;  // Which output port each input requests

    always_comb begin
        for (int in_port = 0; in_port < 5; in_port++) begin
            if (in_valid[in_port]) begin
                output_port_request[in_port] = compute_output_port(in_flit[in_port]);
            end else begin
                output_port_request[in_port] = PORT_NONE;
            end
        end
    end

    //=========================================================================
    // Simplified Arbitration and Crossbar
    //=========================================================================
    // Fixed priority arbitration: LOCAL > NORTH > SOUTH > EAST > WEST
    // For each output port, grant to the highest priority requesting input

    logic [4:0][2:0] grant_input;  // Which input gets each output port

    always_comb begin
        // Default: no grants
        grant_input = '{default: PORT_NONE};

        // For each output port, find highest priority input requesting it
        for (int out_port = 0; out_port < 5; out_port++) begin
            // Check inputs in priority order
            if (output_port_request[PORT_LOCAL] == out_port) begin
                grant_input[out_port] = PORT_LOCAL;
            end else if (output_port_request[PORT_NORTH] == out_port) begin
                grant_input[out_port] = PORT_NORTH;
            end else if (output_port_request[PORT_SOUTH] == out_port) begin
                grant_input[out_port] = PORT_SOUTH;
            end else if (output_port_request[PORT_EAST] == out_port) begin
                grant_input[out_port] = PORT_EAST;
            end else if (output_port_request[PORT_WEST] == out_port) begin
                grant_input[out_port] = PORT_WEST;
            end
        end
    end

    //=========================================================================
    // Crossbar Mux (5x5)
    //=========================================================================
    always_comb begin
        // Default outputs
        out_flit = '{default: '0};
        out_valid = '0;

        // Route inputs to outputs based on grants
        for (int out_port = 0; out_port < 5; out_port++) begin
            if (grant_input[out_port] != PORT_NONE) begin
                out_flit[out_port] = in_flit[grant_input[out_port]];
                out_valid[out_port] = 1'b1;
            end
        end
    end

    //=========================================================================
    // Flow Control (Ready Signal Generation)
    //=========================================================================
    always_comb begin
        // Default: not ready
        in_ready = '0;

        // Input is ready if:
        // 1. It's requesting an output port
        // 2. It won the arbitration for that output port
        // 3. The output port is ready to accept data
        for (int in_port = 0; in_port < 5; in_port++) begin
            if (in_valid[in_port]) begin
                logic [2:0] requested_out = output_port_request[in_port];
                if (requested_out != PORT_NONE &&
                    grant_input[requested_out] == in_port &&
                    out_ready[requested_out]) begin
                    in_ready[in_port] = 1'b1;
                end
            end
        end
    end

endmodule
