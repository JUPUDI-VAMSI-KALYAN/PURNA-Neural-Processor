//-----------------------------------------------------------------------------
// File: tb_requant.sv
// Description: Testbench for requantization unit
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_requant;
    import npu_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int IN_WIDTH       = 32;
    parameter int OUT_WIDTH_INT8 = 8;
    parameter int OUT_WIDTH_INT4 = 4;
    parameter int SCALE_WIDTH    = 16;
    parameter int NUM_CHANNELS   = 64;

    // Clock period
    localparam time CLK_PERIOD = 10ns;

    // Q0.16 scale values
    // Note: scale = value / 65536, so max scale < 1.0
    localparam logic [SCALE_WIDTH-1:0] SCALE_ONE  = 16'hFFFF;  // ~0.99998
    localparam logic [SCALE_WIDTH-1:0] SCALE_HALF = 16'h8000;  // 0.5 exactly
    localparam logic [SCALE_WIDTH-1:0] SCALE_QTR  = 16'h4000;  // 0.25 exactly

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                        clk;
    logic                        rst_n;
    precision_mode_t             out_precision;
    logic                        enable;
    logic                        scale_wr_en;
    logic [$clog2(NUM_CHANNELS)-1:0] scale_wr_addr;
    logic [SCALE_WIDTH-1:0]      scale_wr_data;
    logic                        in_valid;
    logic [$clog2(NUM_CHANNELS)-1:0] in_channel;
    logic signed [IN_WIDTH-1:0]  in_data;
    logic                        out_valid;
    logic signed [OUT_WIDTH_INT8-1:0] out_data_int8;
    logic signed [OUT_WIDTH_INT4-1:0] out_data_int4;
    logic                        overflow_flag;
    logic                        ready;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    requant #(
        .IN_WIDTH       (IN_WIDTH),
        .OUT_WIDTH_INT8 (OUT_WIDTH_INT8),
        .OUT_WIDTH_INT4 (OUT_WIDTH_INT4),
        .SCALE_WIDTH    (SCALE_WIDTH),
        .NUM_CHANNELS   (NUM_CHANNELS)
    ) dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .out_precision  (out_precision),
        .enable         (enable),
        .scale_wr_en    (scale_wr_en),
        .scale_wr_addr  (scale_wr_addr),
        .scale_wr_data  (scale_wr_data),
        .in_valid       (in_valid),
        .in_channel     (in_channel),
        .in_data        (in_data),
        .out_valid      (out_valid),
        .out_data_int8  (out_data_int8),
        .out_data_int4  (out_data_int4),
        .overflow_flag  (overflow_flag),
        .ready          (ready)
    );

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=========================================================================
    // Test Counters
    //=========================================================================
    int tests_passed = 0;
    int tests_failed = 0;

    //=========================================================================
    // Helper Tasks
    //=========================================================================

    // Reset
    task automatic do_reset();
        rst_n = 0;
        enable = 0;
        out_precision = PREC_INT8;
        scale_wr_en = 0;
        scale_wr_addr = 0;
        scale_wr_data = 0;
        in_valid = 0;
        in_channel = 0;
        in_data = 0;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);
    endtask

    // Write scale factor for a channel
    task automatic write_scale(
        input logic [$clog2(NUM_CHANNELS)-1:0] channel,
        input logic [SCALE_WIDTH-1:0] scale
    );
        @(posedge clk);
        scale_wr_en = 1;
        scale_wr_addr = channel;
        scale_wr_data = scale;
        @(posedge clk);
        scale_wr_en = 0;
    endtask

    // Send input and wait for output_valid, then check
    task automatic send_and_check(
        input logic signed [IN_WIDTH-1:0] data,
        input logic [$clog2(NUM_CHANNELS)-1:0] channel,
        input precision_mode_t precision,
        input logic signed [OUT_WIDTH_INT8-1:0] expected_int8,
        input logic signed [OUT_WIDTH_INT4-1:0] expected_int4,
        input logic expected_overflow,
        input string test_name
    );
        logic signed [OUT_WIDTH_INT8-1:0] result_int8;
        logic signed [OUT_WIDTH_INT4-1:0] result_int4;
        logic result_overflow;
        int timeout_count;

        out_precision = precision;

        // Send input
        @(posedge clk);
        in_valid = 1;
        in_channel = channel;
        in_data = data;
        @(posedge clk);
        in_valid = 0;

        // Wait for out_valid
        timeout_count = 0;
        while (!out_valid && timeout_count < 10) begin
            @(posedge clk);
            timeout_count++;
        end

        if (!out_valid) begin
            $display("FAIL: %s - Timeout waiting for out_valid", test_name);
            tests_failed++;
            return;
        end

        // Capture results on the cycle when out_valid is high
        result_int8 = out_data_int8;
        result_int4 = out_data_int4;
        result_overflow = overflow_flag;

        // Check results based on precision mode
        if (precision == PREC_INT8) begin
            if (result_int8 == expected_int8 && result_overflow == expected_overflow) begin
                $display("PASS: %s - in=%0d, out_int8=%0d, overflow=%b",
                         test_name, data, result_int8, result_overflow);
                tests_passed++;
            end else begin
                $display("FAIL: %s - in=%0d, expected_int8=%0d got=%0d, expected_ovf=%b got=%b",
                         test_name, data, expected_int8, result_int8,
                         expected_overflow, result_overflow);
                tests_failed++;
            end
        end else begin
            if (result_int4 == expected_int4 && result_overflow == expected_overflow) begin
                $display("PASS: %s - in=%0d, out_int4=%0d, overflow=%b",
                         test_name, data, result_int4, result_overflow);
                tests_passed++;
            end else begin
                $display("FAIL: %s - in=%0d, expected_int4=%0d got=%0d, expected_ovf=%b got=%b",
                         test_name, data, expected_int4, result_int4,
                         expected_overflow, result_overflow);
                tests_failed++;
            end
        end
    endtask

    //=========================================================================
    // Main Test
    //=========================================================================
    initial begin
        $display("=================================================");
        $display("Requantization Unit Testbench");
        $display("=================================================");

        do_reset();

        //---------------------------------------------------------------------
        // Test 1: No Scaling (scale ≈ 1.0)
        // Scale 0xFFFF = 65535/65536 ≈ 0.99998
        // With rounding, small values stay the same
        //---------------------------------------------------------------------
        $display("\n--- Test 1: No Scaling (scale ≈ 1.0) ---");
        write_scale(0, SCALE_ONE);
        enable = 1;

        // Test various values (scale ~1.0 rounds back to original for small values)
        send_and_check(32'd100, 0, PREC_INT8, 8'sd100, 4'sd7, 1'b0, "T1.1: 100 -> 100");
        send_and_check(32'd50,  0, PREC_INT8, 8'sd50,  4'sd7, 1'b0, "T1.2: 50 -> 50");
        send_and_check(-32'sd50, 0, PREC_INT8, -8'sd50, -4'sd7, 1'b0, "T1.3: -50 -> -50");
        send_and_check(32'd0,   0, PREC_INT8, 8'sd0,   4'sd0, 1'b0, "T1.4: 0 -> 0");

        //---------------------------------------------------------------------
        // Test 2: Scale Down (scale = 0.5)
        // Scale 0x8000 = 32768/65536 = 0.5 exactly
        //---------------------------------------------------------------------
        $display("\n--- Test 2: Scale Down (scale = 0.5) ---");
        write_scale(1, SCALE_HALF);

        send_and_check(32'd200, 1, PREC_INT8, 8'sd100, 4'sd7, 1'b0, "T2.1: 200*0.5 -> 100");
        send_and_check(32'd100, 1, PREC_INT8, 8'sd50,  4'sd7, 1'b0, "T2.2: 100*0.5 -> 50");
        send_and_check(-32'sd100, 1, PREC_INT8, -8'sd50, -4'sd7, 1'b0, "T2.3: -100*0.5 -> -50");

        //---------------------------------------------------------------------
        // Test 3: Saturation (INT8)
        // With scale ~1.0, large values should saturate
        //---------------------------------------------------------------------
        $display("\n--- Test 3: Saturation (INT8) ---");

        // Large positive - should saturate to 127
        send_and_check(32'd500, 0, PREC_INT8, 8'sd127, 4'sd7, 1'b1, "T3.1: 500 -> 127 (sat)");

        // Large negative - should saturate to -128
        send_and_check(-32'sd500, 0, PREC_INT8, -8'sd128, -4'sd8, 1'b1, "T3.2: -500 -> -128 (sat)");

        // Boundary value
        send_and_check(32'd127, 0, PREC_INT8, 8'sd127, 4'sd7, 1'b0, "T3.3: 127 -> 127 (no sat)");
        send_and_check(-32'sd128, 0, PREC_INT8, -8'sd128, -4'sd8, 1'b0, "T3.4: -128 -> -128 (no sat)");

        //---------------------------------------------------------------------
        // Test 4: INT4 Mode
        // INT4 range is [-8, 7]
        //---------------------------------------------------------------------
        $display("\n--- Test 4: INT4 Mode ---");

        // Normal values (within range)
        send_and_check(32'd5,  0, PREC_INT4, 8'sd5, 4'sd5, 1'b0, "T4.1: 5 -> 5 (INT4)");
        send_and_check(-32'sd5, 0, PREC_INT4, -8'sd5, -4'sd5, 1'b0, "T4.2: -5 -> -5 (INT4)");
        send_and_check(32'd7,  0, PREC_INT4, 8'sd7, 4'sd7, 1'b0, "T4.3: 7 -> 7 (INT4 max)");
        send_and_check(-32'sd8, 0, PREC_INT4, -8'sd8, -4'sd8, 1'b0, "T4.4: -8 -> -8 (INT4 min)");

        // Saturate to INT4 max (7)
        send_and_check(32'd20, 0, PREC_INT4, 8'sd20, 4'sd7, 1'b1, "T4.5: 20 -> 7 (INT4 sat)");

        // Saturate to INT4 min (-8)
        send_and_check(-32'sd20, 0, PREC_INT4, -8'sd20, -4'sd8, 1'b1, "T4.6: -20 -> -8 (INT4 sat)");

        //---------------------------------------------------------------------
        // Test 5: Per-Channel Scales
        //---------------------------------------------------------------------
        $display("\n--- Test 5: Per-Channel Scales ---");

        // Set different scales for channels 2, 3, 4
        write_scale(2, SCALE_ONE);   // ~1.0
        write_scale(3, SCALE_HALF);  // 0.5
        write_scale(4, SCALE_QTR);   // 0.25

        // Same input, different channels, different outputs
        send_and_check(32'd100, 2, PREC_INT8, 8'sd100, 4'sd7, 1'b0, "T5.1: 100*1.0 -> 100");
        send_and_check(32'd100, 3, PREC_INT8, 8'sd50,  4'sd7, 1'b0, "T5.2: 100*0.5 -> 50");
        send_and_check(32'd100, 4, PREC_INT8, 8'sd25,  4'sd7, 1'b0, "T5.3: 100*0.25 -> 25");

        //---------------------------------------------------------------------
        // Test 6: Rounding (Round-to-nearest-even / banker's rounding)
        // With scale 0.5, odd numbers give x.5 which should round to even
        // 101 * 0.5 = 50.5 -> round to 50 (even)
        // 103 * 0.5 = 51.5 -> round to 52 (even)
        // 99 * 0.5 = 49.5 -> round to 50 (even)
        // 97 * 0.5 = 48.5 -> round to 48 (even)
        //---------------------------------------------------------------------
        $display("\n--- Test 6: Rounding (Round-to-nearest-even) ---");

        send_and_check(32'd101, 1, PREC_INT8, 8'sd50, 4'sd7, 1'b0, "T6.1: 101*0.5=50.5 -> 50 (round to even)");
        send_and_check(32'd103, 1, PREC_INT8, 8'sd52, 4'sd7, 1'b0, "T6.2: 103*0.5=51.5 -> 52 (round to even)");
        send_and_check(32'd99,  1, PREC_INT8, 8'sd50, 4'sd7, 1'b0, "T6.3: 99*0.5=49.5 -> 50 (round to even)");
        send_and_check(32'd97,  1, PREC_INT8, 8'sd48, 4'sd7, 1'b0, "T6.4: 97*0.5=48.5 -> 48 (round to even)");

        // Also test positive rounding up
        send_and_check(32'd102, 1, PREC_INT8, 8'sd51, 4'sd7, 1'b0, "T6.5: 102*0.5=51 -> 51 (exact)");
        send_and_check(32'd105, 1, PREC_INT8, 8'sd52, 4'sd7, 1'b0, "T6.6: 105*0.5=52.5 -> 52 (round to even)");

        //---------------------------------------------------------------------
        // Summary
        //---------------------------------------------------------------------
        repeat(5) @(posedge clk);

        $display("\n=================================================");
        $display("Test Summary");
        $display("=================================================");
        $display("Passed: %0d", tests_passed);
        $display("Failed: %0d", tests_failed);

        if (tests_failed == 0) begin
            $display("\n*** ALL TESTS PASSED ***\n");
        end else begin
            $display("\n*** SOME TESTS FAILED ***\n");
        end

        $finish;
    end

    //=========================================================================
    // Timeout
    //=========================================================================
    initial begin
        #100000;
        $display("ERROR: Simulation timeout!");
        $finish;
    end

endmodule
