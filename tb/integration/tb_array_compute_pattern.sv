//-----------------------------------------------------------------------------
// File: tb_array_compute_pattern.sv
// Description: Test systolic array with compute tile's exact pattern
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_array_compute_pattern
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int ARRAY_SIZE = 4;
    localparam int CLK_PERIOD = 10;
    localparam int WEIGHT_LOAD_CYCLES = 2 * ARRAY_SIZE - 1;
    localparam int ACT_STREAM_CYCLES = ARRAY_SIZE + (2 * ARRAY_SIZE + 1);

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

    // Test state
    int weight_load_cnt;
    int act_stream_cnt;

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
        weight_load_cnt = 0;
        act_stream_cnt = 0;

        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_in[i] = 0;
            act_in[i] = 0;
            psum_in[i] = 0;
        end

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n=== Systolic Array with Compute Tile Pattern ===");

        // Clear accumulators
        clear_acc = 1;
        @(posedge clk);
        clear_acc = 0;

        // Load weights using compute tile pattern
        $display("Loading weights with compute tile pattern...");
        load_weight = 1;
        weight_valid = 1;
        
        for (weight_load_cnt = 0; weight_load_cnt < WEIGHT_LOAD_CYCLES; weight_load_cnt++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                automatic int col = weight_load_cnt - row;
                if (col >= 0 && col < ARRAY_SIZE) begin
                    weight_in[row] = 8'd1;  // All-ones weight
                end else begin
                    weight_in[row] = 8'd0;
                end
            end
            $display("  [Weight Cycle %0d] weight_in = [%0d, %0d, %0d, %0d]",
                     weight_load_cnt, weight_in[0], weight_in[1], weight_in[2], weight_in[3]);
            @(posedge clk);
        end
        
        load_weight = 0;
        weight_valid = 0;

        // Clear accumulators again
        clear_acc = 1;
        @(posedge clk);
        clear_acc = 0;

        // Stream activations using compute tile pattern
        $display("Streaming activations with compute tile pattern...");
        enable = 1;
        act_valid = 1;
        
        for (act_stream_cnt = 0; act_stream_cnt < ACT_STREAM_CYCLES; act_stream_cnt++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                if (act_stream_cnt < ARRAY_SIZE) begin
                    act_in[row] = 8'd1;  // All-ones activation
                end else begin
                    act_in[row] = 8'd1;  // Continue with ones
                end
            end
            if (act_stream_cnt < 8) begin
                $display("  [Act Cycle %0d] act_in = [%0d, %0d, %0d, %0d]",
                         act_stream_cnt, act_in[0], act_in[1], act_in[2], act_in[3]);
            end
            @(posedge clk);
        end

        // Wait for results
        while (!result_valid) begin
            @(posedge clk);
        end

        $display("Results: [%0d, %0d, %0d, %0d]", 
                 result_out[0], result_out[1], result_out[2], result_out[3]);
        $display("Expected: [4, 4, 4, 4]");

        // Check results
        if (result_out[0] == 4 && result_out[1] == 4 && 
            result_out[2] == 4 && result_out[3] == 4) begin
            $display("*** TEST PASSED ***");
        end else begin
            $display("*** TEST FAILED ***");
        end

        enable = 0;
        act_valid = 0;

        $finish;
    end

    // Timeout watchdog
    initial begin
        #100000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule