//-----------------------------------------------------------------------------
// File: tb_activation_lut.sv
// Description: Testbench for activation function LUT (GELU/SiLU/ReLU)
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_activation_lut;
    import npu_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int DATA_WIDTH  = 16;
    parameter int LUT_DEPTH   = 256;
    parameter int INTERP_BITS = 4;

    // Q8.8 fixed-point: 1.0 = 256
    localparam int FP_ONE = 256;

    // Clock period
    localparam time CLK_PERIOD = 10ns;

    // Function select values
    localparam logic [1:0] FUNC_GELU = 2'b00;
    localparam logic [1:0] FUNC_SILU = 2'b01;
    localparam logic [1:0] FUNC_RELU = 2'b10;

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                        clk;
    logic                        rst_n;
    logic [1:0]                  func_sel;
    logic                        enable;
    logic                        in_valid;
    logic signed [DATA_WIDTH-1:0] in_data;
    logic                        out_valid;
    logic signed [DATA_WIDTH-1:0] out_data;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    activation_lut #(
        .DATA_WIDTH  (DATA_WIDTH),
        .LUT_DEPTH   (LUT_DEPTH),
        .INTERP_BITS (INTERP_BITS)
    ) dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .func_sel  (func_sel),
        .enable    (enable),
        .in_valid  (in_valid),
        .in_data   (in_data),
        .out_valid (out_valid),
        .out_data  (out_data)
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
    // Helper Functions
    //=========================================================================

    // Convert real to Q8.8 fixed-point
    function automatic logic signed [DATA_WIDTH-1:0] to_fp(input real val);
        return DATA_WIDTH'($rtoi(val * 256.0));
    endfunction

    // Convert Q8.8 fixed-point to real
    function automatic real to_real(input logic signed [DATA_WIDTH-1:0] fp_val);
        return real'(fp_val) / 256.0;
    endfunction

    // GELU approximation (for reference)
    function automatic real gelu_ref(input real x);
        real sqrt_2_pi;
        sqrt_2_pi = 0.7978845608;
        return 0.5 * x * (1.0 + $tanh(sqrt_2_pi * (x + 0.044715 * x * x * x)));
    endfunction

    // SiLU approximation (for reference)
    function automatic real silu_ref(input real x);
        return x / (1.0 + $exp(-x));
    endfunction

    // ReLU reference
    function automatic real relu_ref(input real x);
        return (x > 0) ? x : 0.0;
    endfunction

    //=========================================================================
    // Helper Tasks
    //=========================================================================

    // Reset
    task automatic do_reset();
        rst_n = 0;
        enable = 0;
        func_sel = FUNC_GELU;
        in_valid = 0;
        in_data = 0;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);
    endtask

    // Send input and wait for output
    task automatic send_and_check(
        input logic signed [DATA_WIDTH-1:0] data,
        input logic [1:0] func,
        input real expected,
        input real tolerance,
        input string test_name
    );
        real result_real;
        real error_pct;
        int timeout_count;

        func_sel = func;

        // Send input
        @(posedge clk);
        in_valid = 1;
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

        // Convert result to real
        result_real = to_real(out_data);

        // Calculate error
        if (expected != 0.0) begin
            error_pct = (result_real - expected) / expected * 100.0;
        end else begin
            error_pct = (result_real - expected) * 100.0;
        end

        // Check within tolerance (manual abs since $abs not supported in Verilator)
        if ((result_real >= expected - tolerance && result_real <= expected + tolerance) ||
            (error_pct >= -tolerance * 100 && error_pct <= tolerance * 100)) begin
            $display("PASS: %s - in=%.4f, out=%.4f, expected=%.4f, err=%.2f%%",
                     test_name, to_real(data), result_real, expected, error_pct);
            tests_passed++;
        end else begin
            $display("FAIL: %s - in=%.4f, out=%.4f, expected=%.4f, err=%.2f%% (tol=%.2f)",
                     test_name, to_real(data), result_real, expected, error_pct, tolerance);
            tests_failed++;
        end
    endtask

    // Test ReLU with exact comparison
    task automatic test_relu_exact(
        input logic signed [DATA_WIDTH-1:0] data,
        input logic signed [DATA_WIDTH-1:0] expected,
        input string test_name
    );
        int timeout_count;

        func_sel = FUNC_RELU;

        // Send input
        @(posedge clk);
        in_valid = 1;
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

        if (out_data == expected) begin
            $display("PASS: %s - in=%0d, out=%0d", test_name, data, out_data);
            tests_passed++;
        end else begin
            $display("FAIL: %s - in=%0d, out=%0d, expected=%0d",
                     test_name, data, out_data, expected);
            tests_failed++;
        end
    endtask

    //=========================================================================
    // Main Test
    //=========================================================================
    initial begin
        $display("=================================================");
        $display("Activation LUT Testbench (GELU/SiLU/ReLU)");
        $display("=================================================");

        do_reset();
        enable = 1;

        //---------------------------------------------------------------------
        // Test 1: GELU Basic Values
        // Tolerance: 5% for approximation
        //---------------------------------------------------------------------
        $display("\n--- Test 1: GELU Basic ---");

        // GELU(0) = 0
        send_and_check(to_fp(0.0), FUNC_GELU, 0.0, 0.05, "T1.1: GELU(0)");

        // GELU(1) ≈ 0.841
        send_and_check(to_fp(1.0), FUNC_GELU, gelu_ref(1.0), 0.1, "T1.2: GELU(1)");

        // GELU(-1) ≈ -0.159
        send_and_check(to_fp(-1.0), FUNC_GELU, gelu_ref(-1.0), 0.15, "T1.3: GELU(-1)");

        // GELU(2) ≈ 1.954
        send_and_check(to_fp(2.0), FUNC_GELU, gelu_ref(2.0), 0.15, "T1.4: GELU(2)");

        // GELU(-2) ≈ -0.046
        send_and_check(to_fp(-2.0), FUNC_GELU, gelu_ref(-2.0), 0.15, "T1.5: GELU(-2)");

        //---------------------------------------------------------------------
        // Test 2: SiLU Basic Values
        // Tolerance: 5% for approximation
        //---------------------------------------------------------------------
        $display("\n--- Test 2: SiLU Basic ---");

        // SiLU(0) = 0
        send_and_check(to_fp(0.0), FUNC_SILU, 0.0, 0.05, "T2.1: SiLU(0)");

        // SiLU(1) ≈ 0.731
        send_and_check(to_fp(1.0), FUNC_SILU, silu_ref(1.0), 0.1, "T2.2: SiLU(1)");

        // SiLU(-1) ≈ -0.269
        send_and_check(to_fp(-1.0), FUNC_SILU, silu_ref(-1.0), 0.15, "T2.3: SiLU(-1)");

        // SiLU(2) ≈ 1.762
        send_and_check(to_fp(2.0), FUNC_SILU, silu_ref(2.0), 0.1, "T2.4: SiLU(2)");

        // SiLU(-2) ≈ -0.238
        send_and_check(to_fp(-2.0), FUNC_SILU, silu_ref(-2.0), 0.2, "T2.5: SiLU(-2)");

        //---------------------------------------------------------------------
        // Test 3: ReLU (exact)
        //---------------------------------------------------------------------
        $display("\n--- Test 3: ReLU (exact) ---");

        // ReLU(-5) = 0
        test_relu_exact(to_fp(-5.0), 16'sd0, "T3.1: ReLU(-5) = 0");

        // ReLU(-1) = 0
        test_relu_exact(to_fp(-1.0), 16'sd0, "T3.2: ReLU(-1) = 0");

        // ReLU(0) = 0
        test_relu_exact(16'sd0, 16'sd0, "T3.3: ReLU(0) = 0");

        // ReLU(1) = 1 (256 in Q8.8)
        test_relu_exact(to_fp(1.0), to_fp(1.0), "T3.4: ReLU(1) = 1");

        // ReLU(5) = 5 (1280 in Q8.8)
        test_relu_exact(to_fp(5.0), to_fp(5.0), "T3.5: ReLU(5) = 5");

        //---------------------------------------------------------------------
        // Test 4: Interpolation Accuracy
        // Test values between LUT entries
        //---------------------------------------------------------------------
        $display("\n--- Test 4: Interpolation Accuracy ---");

        // Test halfway between LUT entries
        // LUT step is 0.0625, so 0.5 should be well covered
        // Test at 0.5 (should interpolate between entries)
        send_and_check(to_fp(0.5), FUNC_GELU, gelu_ref(0.5), 0.1, "T4.1: GELU(0.5)");
        send_and_check(to_fp(0.5), FUNC_SILU, silu_ref(0.5), 0.1, "T4.2: SiLU(0.5)");

        // Test at 1.5
        send_and_check(to_fp(1.5), FUNC_GELU, gelu_ref(1.5), 0.1, "T4.3: GELU(1.5)");
        send_and_check(to_fp(1.5), FUNC_SILU, silu_ref(1.5), 0.1, "T4.4: SiLU(1.5)");

        // Test at -0.5
        send_and_check(to_fp(-0.5), FUNC_GELU, gelu_ref(-0.5), 0.15, "T4.5: GELU(-0.5)");
        send_and_check(to_fp(-0.5), FUNC_SILU, silu_ref(-0.5), 0.1, "T4.6: SiLU(-0.5)");

        //---------------------------------------------------------------------
        // Test 5: Saturation / Clamping
        // Input outside [-8, 8] range should be clamped
        //---------------------------------------------------------------------
        $display("\n--- Test 5: Saturation / Clamping ---");

        // Very large positive: GELU(10) ≈ 10, but clamped to 8 → GELU(8) ≈ 8
        send_and_check(to_fp(10.0), FUNC_GELU, gelu_ref(7.9375), 0.15, "T5.1: GELU(10) clamped");

        // Very large negative: GELU(-10) ≈ 0, clamped to -8 → GELU(-8) ≈ 0
        send_and_check(to_fp(-10.0), FUNC_GELU, gelu_ref(-8.0), 0.1, "T5.2: GELU(-10) clamped");

        // SiLU large positive
        send_and_check(to_fp(10.0), FUNC_SILU, silu_ref(7.9375), 0.15, "T5.3: SiLU(10) clamped");

        // SiLU large negative
        send_and_check(to_fp(-10.0), FUNC_SILU, silu_ref(-8.0), 0.1, "T5.4: SiLU(-10) clamped");

        // ReLU should pass through for large positive
        test_relu_exact(to_fp(10.0), to_fp(10.0), "T5.5: ReLU(10) = 10 (not clamped)");

        // ReLU large negative stays 0
        test_relu_exact(to_fp(-10.0), 16'sd0, "T5.6: ReLU(-10) = 0");

        //---------------------------------------------------------------------
        // Test 6: Function Switching
        // Verify correct function selection
        //---------------------------------------------------------------------
        $display("\n--- Test 6: Function Switching ---");

        // Same input, different functions should give different outputs
        // x = 1.0
        send_and_check(to_fp(1.0), FUNC_GELU, gelu_ref(1.0), 0.1, "T6.1: GELU(1)");
        send_and_check(to_fp(1.0), FUNC_SILU, silu_ref(1.0), 0.1, "T6.2: SiLU(1)");
        test_relu_exact(to_fp(1.0), to_fp(1.0), "T6.3: ReLU(1)");

        // x = -1.0
        send_and_check(to_fp(-1.0), FUNC_GELU, gelu_ref(-1.0), 0.15, "T6.4: GELU(-1)");
        send_and_check(to_fp(-1.0), FUNC_SILU, silu_ref(-1.0), 0.15, "T6.5: SiLU(-1)");
        test_relu_exact(to_fp(-1.0), 16'sd0, "T6.6: ReLU(-1)");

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
        #200000;
        $display("ERROR: Simulation timeout!");
        $finish;
    end

endmodule
