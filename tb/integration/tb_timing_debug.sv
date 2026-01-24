//-----------------------------------------------------------------------------
// File: tb_timing_debug.sv
// Description: Debug timing differences between unit test and compute tile
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_timing_debug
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

    int cycle_count;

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
    // Cycle Counter
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_count <= 0;
        end else begin
            cycle_count <= cycle_count + 1;
        end
    end

    //=========================================================================
    // Monitor Results
    //=========================================================================
    always_ff @(posedge clk) begin
        if (enable || result_valid) begin
            $display("[Cycle %0d] enable=%b, act_valid=%b, result_valid=%b, results=[%0d,%0d,%0d,%0d]",
                     cycle_count, enable, act_valid, result_valid,
                     result_out[0], result_out[1], result_out[2], result_out[3]);
        end
    end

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

        $display("\n=== Timing Debug Test ===");

        //---------------------------------------------------------------------
        // Test: Unit Test Pattern with Detailed Timing
        //---------------------------------------------------------------------
        $display("\nUnit Test Pattern with Detailed Timing:");

        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Load all-ones weights
        $display("Loading weights...");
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

        // Stream all-ones activations with EXACT unit test timing
        $display("Streaming activations (unit test pattern)...");
        enable = 1'b1;
        act_valid = 1'b1;
        
        // Unit test streams for ARRAY_SIZE + PIPELINE_LATENCY cycles
        for (int cycle = 0; cycle < ARRAY_SIZE + PIPELINE_LATENCY; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_in[row] = 8'd1;
            end
            @(posedge clk);
            $display("  Streaming cycle %0d/%0d", cycle+1, ARRAY_SIZE + PIPELINE_LATENCY);
        end

        // Keep enable high for a few more cycles to see final results
        for (int cycle = 0; cycle < 5; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_in[row] = 8'd0;  // Stop streaming data
            end
            @(posedge clk);
        end

        enable = 1'b0;
        act_valid = 1'b0;

        $display("Final results: [%0d, %0d, %0d, %0d]", 
                 result_out[0], result_out[1], result_out[2], result_out[3]);

        //---------------------------------------------------------------------
        // Test: Compute Tile Pattern with Detailed Timing
        //---------------------------------------------------------------------
        $display("\nCompute Tile Pattern with Detailed Timing:");

        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Load weights (same as unit test)
        $display("Loading weights...");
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

        // Stream activations with COMPUTE TILE timing
        $display("Streaming activations (compute tile pattern)...");
        
        // STREAM_ACT state: stream for ACT_STREAM_CYCLES
        enable = 1'b1;
        act_valid = 1'b1;
        
        for (int cycle = 0; cycle < ARRAY_SIZE + PIPELINE_LATENCY; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_in[row] = 8'd1;
            end
            @(posedge clk);
            $display("  STREAM_ACT cycle %0d/%0d", cycle+1, ARRAY_SIZE + PIPELINE_LATENCY);
        end
        
        // DRAIN_RESULTS state: keep enable high, wait for result_valid
        $display("Entering DRAIN_RESULTS state...");
        for (int cycle = 0; cycle < 10; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_in[row] = 8'd1;  // Keep streaming as per compute tile
            end
            @(posedge clk);
            $display("  DRAIN_RESULTS cycle %0d, result_valid=%b", cycle+1, result_valid);
            if (result_valid) begin
                $display("  Result valid detected, would transition to DONE");
                break;
            end
        end

        enable = 1'b0;
        act_valid = 1'b0;

        $display("Final results: [%0d, %0d, %0d, %0d]", 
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