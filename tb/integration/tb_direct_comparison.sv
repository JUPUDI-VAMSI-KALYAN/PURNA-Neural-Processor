//-----------------------------------------------------------------------------
// File: tb_direct_comparison.sv
// Description: Direct comparison between unit test pattern and compute tile pattern
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_direct_comparison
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
    logic [7:0] weight_in [ARRAY_SIZE];
    logic weight_valid;
    logic [7:0] act_in [ARRAY_SIZE];
    logic act_valid;
    logic [31:0] psum_in [ARRAY_SIZE];
    logic [31:0] result_out [ARRAY_SIZE];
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

        $display("\n=== Direct Comparison Test ===");

        //---------------------------------------------------------------------
        // Test 1: Unit Test Pattern (Known Working)
        //---------------------------------------------------------------------
        $display("\nTest 1: Unit Test Pattern (should work)");

        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Load all-ones weights (unit test pattern)
        load_weight = 1'b1;
        weight_valid = 1'b1;
        for (int cycle = 0; cycle < ARRAY_SIZE + ARRAY_SIZE - 1; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                weight_in[row] = 8'd1;
            end
            @(posedge clk);
        end
        load_weight = 1'b0;
        weight_valid = 1'b0;

        // Clear accumulators
        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Stream all-ones activations (unit test pattern)
        enable = 1'b1;
        act_valid = 1'b1;
        for (int cycle = 0; cycle < ARRAY_SIZE + PIPELINE_LATENCY; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_in[row] = 8'd1;
            end
            @(posedge clk);
        end

        enable = 1'b0;
        act_valid = 1'b0;

        $display("Unit test pattern results: [%0d, %0d, %0d, %0d]", 
                 result_out[0], result_out[1], result_out[2], result_out[3]);

        //---------------------------------------------------------------------
        // Test 2: Compute Tile Pattern (Currently Failing)
        //---------------------------------------------------------------------
        $display("\nTest 2: Compute Tile Pattern (currently failing)");

        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Load weights with compute tile pattern
        load_weight = 1'b1;
        weight_valid = 1'b1;
        for (int cycle = 0; cycle < ARRAY_SIZE + ARRAY_SIZE - 1; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                // Compute tile weight loading pattern
                int col_idx = cycle - row;
                if (col_idx >= 0 && col_idx < ARRAY_SIZE) begin
                    weight_in[row] = 8'd1;  // All-ones weight
                end else begin
                    weight_in[row] = 8'd0;
                end
            end
            @(posedge clk);
            $display("  Weight cycle %0d: [%0d, %0d, %0d, %0d]", cycle,
                     weight_in[0], weight_in[1], weight_in[2], weight_in[3]);
        end
        load_weight = 1'b0;
        weight_valid = 1'b0;

        // Clear accumulators
        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Stream activations with compute tile pattern
        enable = 1'b1;
        act_valid = 1'b1;
        
        // First ARRAY_SIZE cycles: stream columns
        for (int cycle = 0; cycle < ARRAY_SIZE; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_in[row] = 8'd1;  // All-ones activation
            end
            @(posedge clk);
            $display("  Act cycle %0d: [%0d, %0d, %0d, %0d]", cycle,
                     act_in[0], act_in[1], act_in[2], act_in[3]);
        end
        
        // Remaining cycles: continue with last column data
        for (int cycle = ARRAY_SIZE; cycle < ARRAY_SIZE + PIPELINE_LATENCY; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_in[row] = 8'd1;  // Continue with all-ones
            end
            @(posedge clk);
            if (cycle < ARRAY_SIZE + 5) begin  // Only show first few
                $display("  Act cycle %0d: [%0d, %0d, %0d, %0d]", cycle,
                         act_in[0], act_in[1], act_in[2], act_in[3]);
            end
        end

        enable = 1'b0;
        act_valid = 1'b0;

        $display("Compute tile pattern results: [%0d, %0d, %0d, %0d]", 
                 result_out[0], result_out[1], result_out[2], result_out[3]);

        $display("\nComparison:");
        $display("  Unit test:    [4, 4, 4, 4] (expected)");
        $display("  Compute tile: [%0d, %0d, %0d, %0d]", 
                 result_out[0], result_out[1], result_out[2], result_out[3]);

        $finish;
    end

    // Timeout watchdog
    initial begin
        #100000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule