//-----------------------------------------------------------------------------
// File: clk_rst_gen.sv
// Description: Clock and Reset Generator for testbenches
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module clk_rst_gen
    import tb_pkg::*;
#(
    parameter int CLK_PERIOD_NS = TB_CLK_PERIOD_NS,         // Clock period in ns
    parameter int RST_CYCLES = 10                           // Reset duration in cycles
)(
    output logic clk,
    output logic rst_n
);

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD_NS/2) clk = ~clk;
    end

    //=========================================================================
    // Reset Generation
    //=========================================================================
    initial begin
        rst_n = 1'b0;
        repeat (RST_CYCLES) @(posedge clk);
        rst_n = 1'b1;
    end

    //=========================================================================
    // Timeout Watchdog
    //=========================================================================
    initial begin
        repeat (TB_TIMEOUT_CYCLES) @(posedge clk);
        $display("[TIMEOUT] Simulation exceeded %0d cycles", TB_TIMEOUT_CYCLES);
        $finish;
    end

endmodule
