//-----------------------------------------------------------------------------
// File: noc_mesh_2x2.sv
// Description: 2x2 Mesh NoC for 4 Compute Tiles
//              Instantiates routers and links for inter-tile communication
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module noc_mesh_2x2
    import npu_pkg::*;
(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Tile 0 (0,0) - Bottom Left
    //-------------------------------------------------------------------------
    input  noc_flit_t                   tile0_in,
    input  logic                        tile0_in_valid,
    output logic                        tile0_in_ready,

    output noc_flit_t                   tile0_out,
    output logic                        tile0_out_valid,
    input  logic                        tile0_out_ready,

    //-------------------------------------------------------------------------
    // Tile 1 (1,0) - Bottom Right
    //-------------------------------------------------------------------------
    input  noc_flit_t                   tile1_in,
    input  logic                        tile1_in_valid,
    output logic                        tile1_in_ready,

    output noc_flit_t                   tile1_out,
    output logic                        tile1_out_valid,
    input  logic                        tile1_out_ready,

    //-------------------------------------------------------------------------
    // Tile 2 (0,1) - Top Left
    //-------------------------------------------------------------------------
    input  noc_flit_t                   tile2_in,
    input  logic                        tile2_in_valid,
    output logic                        tile2_in_ready,

    output noc_flit_t                   tile2_out,
    output logic                        tile2_out_valid,
    input  logic                        tile2_out_ready,

    //-------------------------------------------------------------------------
    // Tile 3 (1,1) - Top Right
    //-------------------------------------------------------------------------
    input  noc_flit_t                   tile3_in,
    input  logic                        tile3_in_valid,
    output logic                        tile3_in_ready,

    output noc_flit_t                   tile3_out,
    output logic                        tile3_out_valid,
    input  logic                        tile3_out_ready
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Router-to-router links
    // Horizontal links
    noc_flit_t link_r0_r1_fwd, link_r0_r1_rev;
    noc_flit_t link_r2_r3_fwd, link_r2_r3_rev;
    // Vertical links
    noc_flit_t link_r0_r2_fwd, link_r0_r2_rev;
    noc_flit_t link_r1_r3_fwd, link_r1_r3_rev;

    logic link_r0_r1_fwd_valid, link_r0_r1_rev_valid;
    logic link_r2_r3_fwd_valid, link_r2_r3_rev_valid;
    logic link_r0_r2_fwd_valid, link_r0_r2_rev_valid;
    logic link_r1_r3_fwd_valid, link_r1_r3_rev_valid;

    //=========================================================================
    // Mesh Topology
    //=========================================================================
    //
    //     (0,1)-----(1,1)
    //       |         |
    //       |         |
    //     (0,0)-----(1,0)
    //
    // 4 routers, 4 horizontal/vertical links

    //=========================================================================
    // Router Instances
    //=========================================================================

    // TODO: Instantiate 4 routers
    // noc_router #(.ROUTER_X(0), .ROUTER_Y(0)) u_router_00 (...);
    // noc_router #(.ROUTER_X(1), .ROUTER_Y(0)) u_router_10 (...);
    // noc_router #(.ROUTER_X(0), .ROUTER_Y(1)) u_router_01 (...);
    // noc_router #(.ROUTER_X(1), .ROUTER_Y(1)) u_router_11 (...);

    //=========================================================================
    // Link Instances
    //=========================================================================

    // TODO: Instantiate horizontal links
    // noc_link u_link_h0 (...);  // Router(0,0) <-> Router(1,0)
    // noc_link u_link_h1 (...);  // Router(0,1) <-> Router(1,1)

    // TODO: Instantiate vertical links
    // noc_link u_link_v0 (...);  // Router(0,0) <-> Router(0,1)
    // noc_link u_link_v1 (...);  // Router(1,0) <-> Router(1,1)

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Connect routers to tiles (local ports)
    // TODO: Connect routers to links (directional ports)
    // TODO: Terminate unused edge ports

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign tile0_in_ready  = 1'b1;
    assign tile0_out       = '0;
    assign tile0_out_valid = 1'b0;

    assign tile1_in_ready  = 1'b1;
    assign tile1_out       = '0;
    assign tile1_out_valid = 1'b0;

    assign tile2_in_ready  = 1'b1;
    assign tile2_out       = '0;
    assign tile2_out_valid = 1'b0;

    assign tile3_in_ready  = 1'b1;
    assign tile3_out       = '0;
    assign tile3_out_valid = 1'b0;

endmodule
