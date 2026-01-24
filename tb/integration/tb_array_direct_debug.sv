//-----------------------------------------------------------------------------
// File: tb_array_direct_debug.sv
// Description: Direct test of systolic array with compute tile's exact data pattern
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_array_direct_debug
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int ARRAY_SIZE = 4;
    localparam int CLK_PERIOD = 10;
    localparam int PIPELINE_LATENCY = 2 * ARRAY_SIZE + 1;

    //=========================================================================
    // Signals
    //=========================================================================
    logic clk;
    logic rst_n;

    // Systolic array signals
    precision_mode_t precision_mode;
    logic enable;
    logic load_weight;
    logic clear_acc;
    logic start_compute;
    logic [DATA_WIDTH_INT8-1:0] weight_in [ARRAY_SIZE];
    logic weight_valid;
    logic [DATA_WIDTH_INT8-1:0] act_in [ARRAY_SIZE];
    logic act_valid;
    logic [ACC_WIDTH-1:0] psum_in [ARRAY_SIZE];
    logic [ACC_WIDTH-1:0] result_out [ARRAY_SIZE];
    logic result_valid;
    logic busy;
    logic done;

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
    systolic_array #(
        .ARRAY_SIZE(ARRAY_SIZE)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .precision_mode(precision_mode),
        .enable(enable),
        .load_weight(load_weight),
        .clear_acc(clear_acc),
        .start_compute(start_compute),
        .weight_in(weight_in),
        .weight_valid(weight_valid),
        .act_in(act_in),
        .act_valid(act_valid),
        .psum_in(psum_in),
        .result_out(result_out),
        .result_valid(result_valid),
        .busy(busy),
        .done(done)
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
        start_compute = 0;
        weight_valid = 0;
        act_valid = 0;
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_in[i] = '0;
            act_in[i] = '0;
            psum_in[i] = '0;
        end

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n=== Array Direct Debug Test ===");
        $display("Replicating compute tile's exact data pattern...");

        // Clear accumulators (like compute tile does)
        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Load weights exactly like compute tile (cycles 0-5 from debug output)
        $display("Loading weights with compute tile pattern...");
        load_weight = 1'b1;
        weight_valid = 1'b1;
        
        // Cycle 0: weight_to_array = [1, 1, 0, 0]
        weight_in[0] = 8'd1; weight_in[1] = 8'd1; weight_in[2] = 8'd0; weight_in[3] = 8'd0;
        @(posedge clk);
        
        // Cycle 1: weight_to_array = [1, 1, 1, 0]
        weight_in[0] = 8'd1; weight_in[1] = 8'd1; weight_in[2] = 8'd1; weight_in[3] = 8'd0;
        @(posedge clk);
        
        // Cycle 2: weight_to_array = [1, 1, 1, 1]
        weight_in[0] = 8'd1; weight_in[1] = 8'd1; weight_in[2] = 8'd1; weight_in[3] = 8'd1;
        @(posedge clk);
        
        // Cycle 3: weight_to_array = [0, 1, 1, 1]
        weight_in[0] = 8'd0; weight_in[1] = 8'd1; weight_in[2] = 8'd1; weight_in[3] = 8'd1;
        @(posedge clk);
        
        // Cycle 4: weight_to_array = [0, 0, 1, 1]
        weight_in[0] = 8'd0; weight_in[1] = 8'd0; weight_in[2] = 8'd1; weight_in[3] = 8'd1;
        @(posedge clk);
        
        // Cycle 5: weight_to_array = [0, 0, 0, 1]
        weight_in[0] = 8'd0; weight_in[1] = 8'd0; weight_in[2] = 8'd0; weight_in[3] = 8'd1;
        @(posedge clk);

        load_weight = 1'b0;
        weight_valid = 1'b0;
        for (int i = 0; i < ARRAY_SIZE; i++) weight_in[i] = 8'd0;

        // Clear accumulators again (like compute tile does)
        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Stream activations exactly like compute tile (cycles 6-19 from debug output)
        $display("Streaming activations with compute tile pattern...");
        enable = 1'b1;
        act_valid = 1'b1;

        // Cycles 6-9: act_to_array = [1, 1, 1, 1]
        for (int cycle = 0; cycle < 4; cycle++) begin
            for (int i = 0; i < ARRAY_SIZE; i++) act_in[i] = 8'd1;
            @(posedge clk);
            $display("  [Cycle %0d] act_in = [1, 1, 1, 1], result_out = [%0d, %0d, %0d, %0d], result_valid=%b", 
                     cycle + 6, result_out[0], result_out[1], result_out[2], result_out[3], result_valid);
        end

        // Cycles 10-19: act_to_array = [0, 0, 0, 0]
        for (int cycle = 0; cycle < 10; cycle++) begin
            for (int i = 0; i < ARRAY_SIZE; i++) act_in[i] = 8'd0;
            @(posedge clk);
            $display("  [Cycle %0d] act_in = [0, 0, 0, 0], result_out = [%0d, %0d, %0d, %0d], result_valid=%b", 
                     cycle + 10, result_out[0], result_out[1], result_out[2], result_out[3], result_valid);
        end

        enable = 1'b0;
        act_valid = 1'b0;

        // Wait a few more cycles
        repeat(5) @(posedge clk);

        // Check final results
        $display("\nFinal Results:");
        $display("  [%0d, %0d, %0d, %0d]", result_out[0], result_out[1], result_out[2], result_out[3]);
        $display("Expected: [4, 4, 4, 4] (all-ones × all-ones = 4 for 4×4)");
        
        if (result_out[0] == 4 && result_out[1] == 4 && result_out[2] == 4 && result_out[3] == 4) begin
            $display("*** TEST PASSED ***");
        end else begin
            $display("*** TEST FAILED ***");
        end

        $finish;
    end

    // Timeout watchdog
    initial begin
        #50000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule