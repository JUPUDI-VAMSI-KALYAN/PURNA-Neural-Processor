//-----------------------------------------------------------------------------
// File: tb_pe_chain_debug.sv
// Description: Debug PE chain to verify horizontal activation flow
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_pe_chain_debug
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

    // Control signals
    precision_mode_t precision_mode;
    logic enable;
    logic load_weight;
    logic clear_acc;

    // Chain signals
    logic [DATA_WIDTH_INT8-1:0] act_in;
    logic [DATA_WIDTH_INT8-1:0] act_chain;
    logic [DATA_WIDTH_INT8-1:0] act_out;

    // Other PE signals
    logic [DATA_WIDTH_INT8-1:0] weight_in1, weight_in2;
    logic [DATA_WIDTH_INT8-1:0] weight_out1, weight_out2;
    logic [ACC_WIDTH-1:0] psum_in1, psum_in2;
    logic [ACC_WIDTH-1:0] psum_out1, psum_out2;
    logic valid_out1, valid_out2;

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=========================================================================
    // PE Chain: PE1 -> PE2
    //=========================================================================
    pe #(
        .PE_ROW(0),
        .PE_COL(0)
    ) u_pe1 (
        .clk(clk),
        .rst_n(rst_n),
        .precision_mode(precision_mode),
        .enable(enable),
        .load_weight(load_weight),
        .clear_acc(clear_acc),
        .weight_in(weight_in1),
        .weight_out(weight_out1),
        .act_in(act_in),
        .act_out(act_chain),  // This should go to PE2
        .psum_in(psum_in1),
        .psum_out(psum_out1),
        .valid_out(valid_out1)
    );

    pe #(
        .PE_ROW(0),
        .PE_COL(1)
    ) u_pe2 (
        .clk(clk),
        .rst_n(rst_n),
        .precision_mode(precision_mode),
        .enable(enable),
        .load_weight(load_weight),
        .clear_acc(clear_acc),
        .weight_in(weight_in2),
        .weight_out(weight_out2),
        .act_in(act_chain),   // This should come from PE1
        .act_out(act_out),
        .psum_in(psum_in2),
        .psum_out(psum_out2),
        .valid_out(valid_out2)
    );

    //=========================================================================
    // Test
    //=========================================================================
    initial begin
        // Initialize
        rst_n = 0;
        precision_mode = PREC_INT8;
        enable = 1;
        load_weight = 0;
        clear_acc = 0;
        act_in = '0;
        weight_in1 = '0;
        weight_in2 = '0;
        psum_in1 = '0;
        psum_in2 = '0;

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n=== PE Chain Debug ===");
        $display("Testing 2-PE chain: PE1 -> PE2");

        // Test activation chaining
        for (int cycle = 0; cycle < 10; cycle++) begin
            act_in = cycle + 1; // Send 1, 2, 3, 4, 5, 6, 7, 8, 9, 10
            $display("  Cycle %0d: act_in=%0d, act_chain=%0d, act_out=%0d", 
                     cycle, act_in, act_chain, act_out);
            @(posedge clk);
        end

        $display("\n=== Analysis ===");
        $display("Expected pattern:");
        $display("  act_chain should be act_in delayed by 1 cycle");
        $display("  act_out should be act_chain delayed by 1 cycle (total 2 cycles from act_in)");

        $finish;
    end

    // Timeout watchdog
    initial begin
        #50000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule