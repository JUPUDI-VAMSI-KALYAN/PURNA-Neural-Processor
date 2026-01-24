//-----------------------------------------------------------------------------
// File: noc_link.sv
// Description: Registered Link for NoC traversal
//              - Breaks critical path between Routers
//              - Simple skid buffer or register slice
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

/* verilator lint_off UNOPTFLAT */

module noc_link import npu_pkg::*; (
    input  logic                        clk,
    input  logic                        rst_n,

    // Input Side (From Source Router)
    input  logic                        rx_valid,
    input  noc_flit_t                   rx_flit,
    output logic                        rx_ready,

    // Output Side (To Dest Router)
    output logic                        tx_valid,
    output noc_flit_t                   tx_flit,
    input  logic                        tx_ready
);

    // Simple Pipeline Register (Forward Valid, Backward Ready)
    // For full throughput with backpressure, we need a skid buffer (2-deep).
    // Here we implement a simple 1-stage register, which creates a bubble on backpressure resume,
    // but is functionally correct.

    logic full;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            full     <= 1'b0;
            tx_flit  <= '0;
        end else begin
            if (rx_ready) begin
                // We can accept data
                if (rx_valid) begin
                    full    <= 1'b1;
                    tx_flit <= rx_flit;
                end else begin
                    full    <= 1'b0; // Bubble
                end
            end else if (tx_ready && full) begin
                // We transmitted, and no new data came in (condition above covers new data)
                // Actually the above `if (rx_ready)` covers the update case.
                // We only clear `full` if we tx'd but didn't rx new data.
            end
        end
    end

    // Logic: Receiver is ready if we are empty OR if downstream is ready (skid buffer logic)
    // Simplified Half-Bandwidth Logic (Toggle):
    // rx_ready = !full;
    // But we want Full Bandwidth. 
    
    // Better Implementation: Pass-through with Register ("Relay Station")
    // Let's use a standard Valid/Ready pipeline register logic.
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_valid <= 1'b0;
            // tx_flit reset not strictly needed but good for clean waves
        end else begin
            if (tx_ready || !tx_valid) begin
                tx_valid <= rx_valid;
                if (rx_valid) tx_flit <= rx_flit;
            end
        end
    end
    
    assign rx_ready = tx_ready || !tx_valid;

endmodule
