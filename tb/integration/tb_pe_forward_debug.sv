//-----------------------------------------------------------------------------
// File: tb_pe_forward_debug.sv
// Description: Debug PE activation forwarding to verify horizontal flow
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_pe_forward_debug
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int CLK_PERIOD = 10;

    //=========================================================================
    // Signals
    //=========================================================================
    logic clk;
    logic rst_n;

    // PE signals
    precision_mode_t precision_mode;
    logic enable;
    logic load_weight;
    logic clear_acc;
    logic [DATA_WIDTH_INT8-1:0] weight_in;
    logic [DATA_WIDTH_INT8-1:0] act_in;
    logic [ACC_WIDTH-1:0] psum_in;
    logic [DATA_WIDTH_INT8-1:0] weight_out;
    logic [DATA_WIDTH_INT8-1:0] act_out;
    logic [ACC_WIDTH-1:0] psum_out;
    logic valid_out;

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    pe #(
        .PE_ROW(0),
        .PE_COL(0)
    ) u_pe (
        .clk(clk),
        .rst_n(rst_n),
        .precision_mode(precision_mode),
        .enable(enable),
        .load_weight(load_weight),
        .clear_acc(clear_acc),
        .weight_in(weight_in),
        .weight_out(weight_out),
        .act_in(act_in),
        .act_out(act_out),
        .psum_in(psum_in),
        .psum_out(psum_out),
        .valid_out(valid_out)
    );

    //=========================================================================
    // Test
    //=========================================================================
    initial begin
        // Initialize
        rst_n = 0;
        precision_mode = PREC_INT8;
        enable = 0;
        load_weight = 0;
        clear_acc = 0;
        weight_in = '0;
        act_in = '0;
        psum_in = '0;

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n=== PE Activation Forwarding Debug ===");

        // Test activation forwarding
        $display("Testing activation forwarding...");
        enable = 1'b1;
        
        // Send different values and check if they're forwarded correctly
        for (int cycle = 0; cycle < 10; cycle++) begin
            act_in = cycle + 1; // Send 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
            $display("  Cycle %0d: act_in=%0d, act_out=%0d (before clk)", cycle, act_in, act_out);
            @(posedge clk);
            $display("  Cycle %0d: act_in=%0d, act_out=%0d (after clk)", cycle, act_in, act_out);
        end

        $display("\n=== Analysis ===");
        $display("act_out should be act_in delayed by 1 cycle");
        $display("Expected pattern: act_out = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]");

        $finish;
    end

    // Timeout watchdog
    initial begin
        #50000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule