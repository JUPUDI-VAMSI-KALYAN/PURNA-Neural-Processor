//-----------------------------------------------------------------------------
// File: noc_mesh_2x2.sv
// Description: Top-level 2x2 NoC Mesh
//              - Instantiates 4 Routers
//              - Mapping:
//                Router 0: (0,0) Top-Left
//                Router 1: (1,0) Top-Right
//                Router 2: (0,1) Bottom-Left
//                Router 3: (1,1) Bottom-Right
//-----------------------------------------------------------------------------

/* verilator lint_off UNOPTFLAT */

module noc_mesh_2x2 import npu_pkg::*; (
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Local Ports (To/From Compute Tiles)
    //-------------------------------------------------------------------------
    input  logic [3:0]                  tile_rx_valid,  // From Tile -> Router
    input  noc_flit_t                   tile_rx_flit [4],
    output logic [3:0]                  tile_rx_ready,

    output logic [3:0]                  tile_tx_valid,  // From Router -> Tile
    output noc_flit_t                   tile_tx_flit [4],
    input  logic [3:0]                  tile_tx_ready,

    //-------------------------------------------------------------------------
    // External Coordinator Interface (Connects to Router 0,0 North)
    //-------------------------------------------------------------------------
    input  logic                        coord_rx_valid, // Coord -> Mesh (Rx from Mesh POV)
    input  noc_flit_t                   coord_rx_flit,
    output logic                        coord_rx_ready,

    output logic                        coord_tx_valid, // Mesh -> Coord (Tx from Mesh POV)
    output noc_flit_t                   coord_tx_flit,
    input  logic                        coord_tx_ready
);

    //=========================================================================
    // Internal Signals
    //=========================================================================
    // Router Interface Signals [RouterID][PortID]
    // Port IDs: 0=Local, 1=N, 2=E, 3=S, 4=W
    
    logic [4:0] r_rx_valid [4];
    noc_flit_t  r_rx_flit  [4][5];
    logic [4:0] r_rx_ready [4];

    logic [4:0] r_tx_valid [4];
    noc_flit_t  r_tx_flit  [4][5];
    logic [4:0] r_tx_ready [4];

    // IDs
    localparam int R00 = 0; // (0,0)
    localparam int R10 = 1; // (1,0)
    localparam int R01 = 2; // (0,1)
    localparam int R11 = 3; // (1,1)

    //=========================================================================
    // Router Instantiations
    //=========================================================================
    
    // Router (0,0)
    noc_router #(.X_COORD(0), .Y_COORD(0)) u_r00 (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_rx_valid[R00]), .rx_flit(r_rx_flit[R00]), .rx_ready(r_rx_ready[R00]),
        .tx_valid(r_tx_valid[R00]), .tx_flit(r_tx_flit[R00]), .tx_ready(r_tx_ready[R00])
    );

    // Router (1,0)
    noc_router #(.X_COORD(1), .Y_COORD(0)) u_r10 (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_rx_valid[R10]), .rx_flit(r_rx_flit[R10]), .rx_ready(r_rx_ready[R10]),
        .tx_valid(r_tx_valid[R10]), .tx_flit(r_tx_flit[R10]), .tx_ready(r_tx_ready[R10])
    );

    // Router (0,1)
    noc_router #(.X_COORD(0), .Y_COORD(1)) u_r01 (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_rx_valid[R01]), .rx_flit(r_rx_flit[R01]), .rx_ready(r_rx_ready[R01]),
        .tx_valid(r_tx_valid[R01]), .tx_flit(r_tx_flit[R01]), .tx_ready(r_tx_ready[R01])
    );

    // Router (1,1)
    noc_router #(.X_COORD(1), .Y_COORD(1)) u_r11 (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_rx_valid[R11]), .rx_flit(r_rx_flit[R11]), .rx_ready(r_rx_ready[R11]),
        .tx_valid(r_tx_valid[R11]), .tx_flit(r_tx_flit[R11]), .tx_ready(r_tx_ready[R11])
    );

    //=========================================================================
    // Wiring Local Ports (Port 0)
    //=========================================================================
    genvar i;
    generate
        for (i = 0; i < 4; i++) begin : local_conn
            // To Router
            assign r_rx_valid[i][0] = tile_rx_valid[i];
            assign r_rx_flit[i][0]  = tile_rx_flit[i];
            assign tile_rx_ready[i] = r_rx_ready[i][0];
            
            // From Router
            assign tile_tx_valid[i] = r_tx_valid[i][0];
            assign tile_tx_flit[i]  = r_tx_flit[i][0];
            assign r_tx_ready[i][0] = tile_tx_ready[i];
        end
    endgenerate

    //=========================================================================
    // Wiring Mesh Connections (Horizontal)
    //=========================================================================
    //=========================================================================
    // Horizontal Links (East-West)
    //=========================================================================
    
    //-------------------------------------
    // Row 0: R00(East) <-> R10(West)
    //-------------------------------------
    // R00.East Out -> Link -> R10.West In
    noc_link u_link_r00_e (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_tx_valid[R00][2]), .rx_flit(r_tx_flit[R00][2]), .rx_ready(r_tx_ready[R00][2]),
        .tx_valid(r_rx_valid[R10][4]), .tx_flit(r_rx_flit[R10][4]), .tx_ready(r_rx_ready[R10][4])
    );

    // R10.West Out -> Link -> R00.East In
    noc_link u_link_r10_w (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_tx_valid[R10][4]), .rx_flit(r_tx_flit[R10][4]), .rx_ready(r_tx_ready[R10][4]),
        .tx_valid(r_rx_valid[R00][2]), .tx_flit(r_rx_flit[R00][2]), .tx_ready(r_rx_ready[R00][2])
    );

    //-------------------------------------
    // Row 1: R01(East) <-> R11(West)
    //-------------------------------------
    // R01.East Out -> Link -> R11.West In
    noc_link u_link_r01_e (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_tx_valid[R01][2]), .rx_flit(r_tx_flit[R01][2]), .rx_ready(r_tx_ready[R01][2]),
        .tx_valid(r_rx_valid[R11][4]), .tx_flit(r_rx_flit[R11][4]), .tx_ready(r_rx_ready[R11][4])
    );

    // R11.West Out -> Link -> R01.East In
    noc_link u_link_r11_w (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_tx_valid[R11][4]), .rx_flit(r_tx_flit[R11][4]), .rx_ready(r_tx_ready[R11][4]),
        .tx_valid(r_rx_valid[R01][2]), .tx_flit(r_rx_flit[R01][2]), .tx_ready(r_rx_ready[R01][2])
    );

    //=========================================================================
    // Wiring Mesh Connections (Vertical)
    //=========================================================================
    //=========================================================================
    // Vertical Links (North-South)
    //=========================================================================
    
    //-------------------------------------
    // Col 0: R00(South) <-> R01(North)
    //-------------------------------------
    // R00.South Out -> Link -> R01.North In
    noc_link u_link_r00_s (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_tx_valid[R00][3]), .rx_flit(r_tx_flit[R00][3]), .rx_ready(r_tx_ready[R00][3]),
        .tx_valid(r_rx_valid[R01][1]), .tx_flit(r_rx_flit[R01][1]), .tx_ready(r_rx_ready[R01][1])
    );

    // R01.North Out -> Link -> R00.South In
    noc_link u_link_r01_n (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_tx_valid[R01][1]), .rx_flit(r_tx_flit[R01][1]), .rx_ready(r_tx_ready[R01][1]),
        .tx_valid(r_rx_valid[R00][3]), .tx_flit(r_rx_flit[R00][3]), .tx_ready(r_rx_ready[R00][3])
    );

    //-------------------------------------
    // Col 1: R10(South) <-> R11(North)
    //-------------------------------------
    // R10.South Out -> Link -> R11.North In
    noc_link u_link_r10_s (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_tx_valid[R10][3]), .rx_flit(r_tx_flit[R10][3]), .rx_ready(r_tx_ready[R10][3]),
        .tx_valid(r_rx_valid[R11][1]), .tx_flit(r_rx_flit[R11][1]), .tx_ready(r_rx_ready[R11][1])
    );

    // R11.North Out -> Link -> R10.South In
    noc_link u_link_r11_n (
        .clk(clk), .rst_n(rst_n),
        .rx_valid(r_tx_valid[R11][1]), .rx_flit(r_tx_flit[R11][1]), .rx_ready(r_tx_ready[R11][1]),
        .tx_valid(r_rx_valid[R10][3]), .tx_flit(r_rx_flit[R10][3]), .tx_ready(r_rx_ready[R10][3])
    );

    //=========================================================================
    // Boundary Tie-offs & Coordinator Connection
    //=========================================================================
    // R00: North(1) West(4)
    // North(1) Connects to Coordinator
    assign r_rx_valid[R00][1] = coord_rx_valid;
    assign r_rx_flit[R00][1]  = coord_rx_flit;
    assign coord_rx_ready     = r_rx_ready[R00][1];

    assign coord_tx_valid     = r_tx_valid[R00][1];
    assign coord_tx_flit      = r_tx_flit[R00][1];
    assign r_tx_ready[R00][1] = coord_tx_ready;

    // R00 West(4)
    assign r_rx_valid[R00][4] = 0;
    assign r_rx_flit[R00][4] = '0;

    // R10: North(1) East(2)
    assign r_rx_valid[R10][1] = 0;
    assign r_rx_flit[R10][1] = '0;
    assign r_rx_valid[R10][2] = 0;
    assign r_rx_flit[R10][2] = '0;

    // R01: South(3) West(4)
    assign r_rx_valid[R01][3] = 0;
    assign r_rx_flit[R01][3] = '0;
    assign r_rx_valid[R01][4] = 0;
    assign r_rx_flit[R01][4] = '0;

    // R11: South(3) East(2)
    assign r_rx_valid[R11][3] = 0;
    assign r_rx_flit[R11][3] = '0;
    assign r_rx_valid[R11][2] = 0;
    assign r_rx_flit[R11][2] = '0;

endmodule
