//-----------------------------------------------------------------------------
// File: noc_router.sv
// Description: 5-Port NoC Router with XY Routing
//              - Ports: Local (0), North (1), East (2), South (3), West (4)
//              - Routing: XY Deterministic (X first, then Y)
//              - Arbitration: Round-Robin
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

/* verilator lint_off UNOPTFLAT */
/* verilator lint_off UNSIGNED */
/* verilator lint_off LATCH */

module noc_router import npu_pkg::*; #(
    parameter int X_COORD = 0,
    parameter int Y_COORD = 0
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Input Ports (From Neighbors/Local)
    //-------------------------------------------------------------------------
    input  logic [4:0]                  rx_valid,
    input  noc_flit_t                   rx_flit [5],
    output logic [4:0]                  rx_ready,

    //-------------------------------------------------------------------------
    // Output Ports (To Neighbors/Local)
    //-------------------------------------------------------------------------
    output logic [4:0]                  tx_valid,
    output noc_flit_t                   tx_flit [5],
    input  logic [4:0]                  tx_ready
);

    //=========================================================================
    // Local Parameters
    //=========================================================================
    localparam int LOCAL = 0;
    localparam int NORTH = 1;
    localparam int EAST  = 2;
    localparam int SOUTH = 3;
    localparam int WEST  = 4;

    //=========================================================================
    // Routing Function (XY Routing)
    //=========================================================================
    function automatic int get_dest_port(noc_flit_t flit);
        logic [NOC_ADDR_WIDTH-1:0] dx;
        logic [NOC_ADDR_WIDTH-1:0] dy;
        
        dx = flit.dst_x;
        dy = flit.dst_y;

        if (32'(dx) < X_COORD)      return WEST;
        else if (32'(dx) > X_COORD) return EAST;
        else if (32'(dy) < Y_COORD) return NORTH;
        else if (32'(dy) > Y_COORD) return SOUTH;
        else                   return LOCAL;
    endfunction

    //=========================================================================
    // Internal Crossbar Wires
    // req[input_port][output_port]
    //=========================================================================
    logic [4:0][4:0] req; // [src][dst]
    logic [4:0][4:0] grant; // [dst][src]

    // 1. Calculate Requests (Lookahead Routing)
    always_comb begin
        req = '0;
        for (int i = 0; i < 5; i++) begin
            if (rx_valid[i]) begin
                int dst;
                dst = get_dest_port(rx_flit[i]);
                req[i][dst] = 1'b1;
            end
        end
    end

    // 2. Output Port Arbitration (Round Robin per Output Port)
    // For each output port, pick one valid input request
    // Stores the last granted arbiter state
    logic [2:0] rr_ptr [5]; // 0..4

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for(int k=0; k<5; k++) rr_ptr[k] <= '0;
        end else begin
            for (int dst = 0; dst < 5; dst++) begin
                // If current grant was accepted, rotate priorities
                // (Simple logic: if any grant was active, advance)
                if (|grant[dst] && tx_ready[dst]) begin
                    if (rr_ptr[dst] == 4) rr_ptr[dst] <= 0;
                    else                  rr_ptr[dst] <= rr_ptr[dst] + 1;
                end
            end
        end
    end

    // Combinational Arbiter Logic
    always_comb begin
        grant = '0;
        for (int dst = 0; dst < 5; dst++) begin
            // Check inputs starting from rr_ptr
            // This is a naive priority encoder loop - simpler for readable implementation
            logic found;
            found = 0;
            
            // Pass 1: rr_ptr to 4
            for (int src = 0; src < 5; src++) begin
                // Use local variable to wrap around relative to ptr? 
                // Hardcoded loops are clearer in SV
            end

            // Implementation of Round Robin Grant
            // We search for the first request starting from rr_ptr
            for (int i = 0; i < 5; i++) begin
                int candidate_src;
                candidate_src = (32'(rr_ptr[dst]) + i) % 5;
                
                if (!found && req[candidate_src][dst]) begin
                    grant[dst][candidate_src] = 1'b1;
                    found = 1;
                end
            end
        end
    end

    // 3. Crossbar Connection & Handshaking
    always_comb begin
        tx_valid = '0;
        rx_ready = '0;
        
        // Zero out data initially
        for(int k=0; k<5; k++) tx_flit[k] = '0;

        // For each Output, perform Muxing
        for (int dst = 0; dst < 5; dst++) begin
            for (int src = 0; src < 5; src++) begin
                if (grant[dst][src]) begin
                    tx_valid[dst] = rx_valid[src];
                    tx_flit[dst]  = rx_flit[src];
                    rx_ready[src] = tx_ready[dst]; // Backpressure propagation
                end
            end
        end
    end

endmodule
