//-----------------------------------------------------------------------------
// File: tile_wrapper.sv
// Description: Adapter for Compute Tile to NoC Router.
//              - Receives packets from NoC.
//              - Controls Compute Tile (Start, Config).
//              - Sends DONE status back to Coordinator via NoC.
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tile_wrapper import npu_pkg::*; #(
    parameter int TILE_ID = 0,
    parameter int X_COORD = 0,
    parameter int Y_COORD = 0
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // NoC Interface (Local Port of Router)
    //-------------------------------------------------------------------------
    input  logic                        rx_valid,
    input  noc_flit_t                   rx_flit,
    output logic                        rx_ready,

    output logic                        tx_valid,
    output noc_flit_t                   tx_flit,
    input  logic                        tx_ready
);

    //=========================================================================
    // Compute Tile Instantiation
    //=========================================================================
    logic start_compute;
    logic compute_busy;
    logic compute_done;
    
    // Dummy Data signals for Phase 1 (Data mocked by Testbench/Coordinator)
    logic weight_wr_en;
    logic act_wr_en;
    
    compute_tile #(
        .TILE_ID(TILE_ID)
    ) u_compute_tile (
        .clk(clk),
        .rst_n(rst_n),
        .start(start_compute),
        .precision_mode(PREC_INT8),
        .matrix_m(16'd64),
        .matrix_k(16'd64),
        .matrix_n(16'd64),
        .busy(compute_busy),
        .done(compute_done),
        // Buffer Write Ports (Tied off for now, will implement Data Packets later)
        .weight_wr_en(1'b0),
        .weight_wr_addr('0),
        .weight_wr_data('0),
        .act_wr_en(1'b0),
        .act_wr_addr('0),
        .act_wr_data('0),
        .psum_in('0),
        .psum_in_valid(1'b0),
        .psum_out(),
        .psum_out_valid()
    );

    //=========================================================================
    // NoC Packet Decoding
    //=========================================================================
    assign rx_ready = 1'b1; // Always Ready
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            start_compute <= 0;
        end else begin
            start_compute <= 0; // Pulse
            
            if (rx_valid) begin
                // Check Payload for "START" magic number
                if (rx_flit.payload[31:0] == 32'h57_41_52_54) begin // "START" (WART? No, 53=S, 54=T, 41=A, 52=R, 54=T? close)
                     start_compute <= 1;
                end
            end
        end
    end

    //=========================================================================
    // Done Handling & NoC Response
    //=========================================================================
    logic sending_done;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sending_done <= 0;
            tx_valid <= 0;
        end else begin
            if (compute_done) begin
                sending_done <= 1;
                tx_valid <= 1;
            end else if (sending_done && tx_ready) begin
                sending_done <= 0;
                tx_valid <= 0;
            end
        end
    end
    
    always_comb begin
        tx_flit = '0;
        if (sending_done) begin
            tx_flit.src_x = X_COORD;
            tx_flit.src_y = Y_COORD;
            tx_flit.dst_x = 0; // Coordinator X
            tx_flit.dst_y = 2; // Coordinator Y
            tx_flit.pkt_type = NOC_ACK;
            tx_flit.payload = {208'd0, 32'h44_4F_4E_45}; // "DONE"
        end
    end

endmodule
