//-----------------------------------------------------------------------------
// File: tb_mac_unit.sv
// Description: Testbench for MAC unit
//              Tests INT8/INT4 modes, accumulation, and weight-stationary
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_mac_unit;

    import npu_pkg::*;
    import tb_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int CLK_PERIOD = 10;

    //=========================================================================
    // Signals
    //=========================================================================
    logic                       clk;
    logic                       rst_n;
    precision_mode_t            precision_mode;
    logic                       enable;
    logic                       clear_acc;
    logic                       load_weight;
    logic [DATA_WIDTH_INT8-1:0] weight_in;
    logic [DATA_WIDTH_INT8-1:0] act_in;
    logic [ACC_WIDTH-1:0]       acc_in;
    logic [ACC_WIDTH-1:0]       acc_out;
    logic                       valid_out;

    // Test tracking
    int test_pass = 0;
    int test_fail = 0;

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 1'b0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=========================================================================
    // Reset Generation
    //=========================================================================
    initial begin
        rst_n = 1'b0;
        repeat (10) @(posedge clk);
        rst_n = 1'b1;
    end

    //=========================================================================
    // Timeout Watchdog
    //=========================================================================
    initial begin
        #100000;
        $display("[TIMEOUT] Simulation exceeded timeout");
        $finish;
    end

    //=========================================================================
    // DUT
    //=========================================================================
    mac_unit u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .precision_mode (precision_mode),
        .enable         (enable),
        .clear_acc      (clear_acc),
        .load_weight    (load_weight),
        .weight_in      (weight_in),
        .act_in         (act_in),
        .acc_in         (acc_in),
        .acc_out        (acc_out),
        .valid_out      (valid_out)
    );

    //=========================================================================
    // Test Tasks
    //=========================================================================

    task automatic check_result(
        input string test_name,
        input logic signed [ACC_WIDTH-1:0] expected,
        input logic signed [ACC_WIDTH-1:0] actual
    );
        if (actual === expected) begin
            $display("[PASS] %s: expected=%0d, got=%0d", test_name, expected, actual);
            test_pass++;
        end else begin
            $display("[FAIL] %s: expected=%0d, got=%0d", test_name, expected, actual);
            test_fail++;
        end
    endtask

    // Task to apply inputs and wait
    task automatic apply_and_wait();
        @(posedge clk);
        #1; // Small delay after clock edge for stability
    endtask

    //=========================================================================
    // Test Stimulus
    //=========================================================================
    initial begin
        // Initialize all signals
        precision_mode = PREC_INT8;
        enable = 1'b0;
        clear_acc = 1'b0;
        load_weight = 1'b0;
        weight_in = '0;
        act_in = '0;
        acc_in = '0;

        // Wait for reset
        @(posedge rst_n);
        repeat (5) @(posedge clk);
        #1;

        $display("\n========================================");
        $display(" MAC Unit Testbench");
        $display("========================================\n");

        //---------------------------------------------------------------------
        // Test 1: INT8 Mode - Single multiply-accumulate
        //         Weight = 5, Activation = 10, acc_in = 0
        //         Expected: 5 * 10 + 0 = 50
        //---------------------------------------------------------------------
        $display("Test 1: INT8 Single Multiply-Accumulate");

        // Clear accumulator
        clear_acc = 1'b1;
        apply_and_wait();
        clear_acc = 1'b0;

        // Load weight = 5
        weight_in = 8'd5;
        load_weight = 1'b1;
        apply_and_wait();
        load_weight = 1'b0;

        // Perform MAC: 5 * 10 + 0
        enable = 1'b1;
        act_in = 8'd10;
        acc_in = 32'd0;
        apply_and_wait();
        enable = 1'b0;

        check_result("INT8 Single MAC (5*10+0)", 32'sd50, $signed(acc_out));

        //---------------------------------------------------------------------
        // Test 2: Accumulation Chain
        //         Weight = 2, activations [1, 2, 3, 4]
        //         Chain: 2*1=2, 2+2*2=6, 6+2*3=12, 12+2*4=20
        //---------------------------------------------------------------------
        $display("\nTest 2: INT8 Accumulation Chain");

        // Clear accumulator
        clear_acc = 1'b1;
        apply_and_wait();
        clear_acc = 1'b0;

        // Load weight = 2
        weight_in = 8'd2;
        load_weight = 1'b1;
        apply_and_wait();
        load_weight = 1'b0;

        // MAC 1: 2 * 1 + 0 = 2
        enable = 1'b1;
        act_in = 8'd1;
        acc_in = 32'd0;
        apply_and_wait();
        // acc_out should now be 2

        // MAC 2: 2 * 2 + 2 = 6
        act_in = 8'd2;
        acc_in = acc_out;
        apply_and_wait();

        // MAC 3: 2 * 3 + 6 = 12
        act_in = 8'd3;
        acc_in = acc_out;
        apply_and_wait();

        // MAC 4: 2 * 4 + 12 = 20
        act_in = 8'd4;
        acc_in = acc_out;
        apply_and_wait();
        enable = 1'b0;

        check_result("INT8 Chain (2*1 + 2*2 + 2*3 + 2*4)", 32'sd20, $signed(acc_out));

        //---------------------------------------------------------------------
        // Test 3: Clear Accumulator
        //---------------------------------------------------------------------
        $display("\nTest 3: Clear Accumulator");

        clear_acc = 1'b1;
        apply_and_wait();
        clear_acc = 1'b0;
        apply_and_wait();

        check_result("Clear Accumulator", 32'sd0, $signed(acc_out));

        //---------------------------------------------------------------------
        // Test 4: Signed Multiplication
        //         Weight = -1 (0xFF), Activation = 10 -> -10
        //---------------------------------------------------------------------
        $display("\nTest 4: Signed Multiplication");

        clear_acc = 1'b1;
        apply_and_wait();
        clear_acc = 1'b0;

        // Load weight = -1 (0xFF in 2's complement)
        weight_in = 8'hFF;
        load_weight = 1'b1;
        apply_and_wait();
        load_weight = 1'b0;

        // Multiply by 10
        enable = 1'b1;
        act_in = 8'd10;
        acc_in = 32'd0;
        apply_and_wait();
        enable = 1'b0;

        check_result("Signed (-1 * 10)", -32'sd10, $signed(acc_out));

        //---------------------------------------------------------------------
        // Test 5: Partial Sum Pass-through (acc_in)
        //         Weight = 3, Activation = 4, acc_in = 100
        //         Expected: 3 * 4 + 100 = 112
        //---------------------------------------------------------------------
        $display("\nTest 5: Partial Sum Pass-through");

        clear_acc = 1'b1;
        apply_and_wait();
        clear_acc = 1'b0;

        // Load weight = 3
        weight_in = 8'd3;
        load_weight = 1'b1;
        apply_and_wait();
        load_weight = 1'b0;

        // Multiply with acc_in = 100
        enable = 1'b1;
        act_in = 8'd4;
        acc_in = 32'd100;
        apply_and_wait();
        enable = 1'b0;

        check_result("Partial Sum (3*4 + 100)", 32'sd112, $signed(acc_out));

        //---------------------------------------------------------------------
        // Test 6: INT4 Mode - Dual Multiply
        //         weight_in = 0x12 -> hi=1, lo=2
        //         act_in = 0x34 -> hi=3, lo=4
        //         Expected: (1*3) + (2*4) = 3 + 8 = 11
        //---------------------------------------------------------------------
        $display("\nTest 6: INT4 Dual Multiply");

        precision_mode = PREC_INT4;
        clear_acc = 1'b1;
        apply_and_wait();
        clear_acc = 1'b0;

        // Load weight = 0x12 (hi=1, lo=2)
        weight_in = 8'h12;
        load_weight = 1'b1;
        apply_and_wait();
        load_weight = 1'b0;

        // Activate = 0x34 (hi=3, lo=4)
        enable = 1'b1;
        act_in = 8'h34;
        acc_in = 32'd0;
        apply_and_wait();
        enable = 1'b0;

        check_result("INT4 Dual ((1*3) + (2*4))", 32'sd11, $signed(acc_out));

        //---------------------------------------------------------------------
        // Test 7: INT4 Signed Values
        //         weight_in = 0xFE -> hi=-1 (0xF), lo=-2 (0xE)
        //         act_in = 0x21 -> hi=2, lo=1
        //         Expected: (-1*2) + (-2*1) = -2 + -2 = -4
        //---------------------------------------------------------------------
        $display("\nTest 7: INT4 Signed Values");

        clear_acc = 1'b1;
        apply_and_wait();
        clear_acc = 1'b0;

        // Load weight = 0xFE (hi=-1, lo=-2 in 4-bit signed)
        weight_in = 8'hFE;
        load_weight = 1'b1;
        apply_and_wait();
        load_weight = 1'b0;

        // Activate = 0x21 (hi=2, lo=1)
        enable = 1'b1;
        act_in = 8'h21;
        acc_in = 32'd0;
        apply_and_wait();
        enable = 1'b0;

        check_result("INT4 Signed ((-1*2) + (-2*1))", -32'sd4, $signed(acc_out));

        //---------------------------------------------------------------------
        // Test 8: Valid Signal Timing
        //---------------------------------------------------------------------
        $display("\nTest 8: Valid Signal Timing");

        precision_mode = PREC_INT8;
        enable = 1'b0;
        apply_and_wait();

        if (valid_out == 1'b0) begin
            $display("[PASS] Valid low when enable is low");
            test_pass++;
        end else begin
            $display("[FAIL] Valid should be low when enable is low");
            test_fail++;
        end

        enable = 1'b1;
        apply_and_wait();

        if (valid_out == 1'b1) begin
            $display("[PASS] Valid high 1 cycle after enable");
            test_pass++;
        end else begin
            $display("[FAIL] Valid should be high 1 cycle after enable");
            test_fail++;
        end

        enable = 1'b0;

        //---------------------------------------------------------------------
        // Summary
        //---------------------------------------------------------------------
        repeat (5) @(posedge clk);

        $display("\n========================================");
        $display(" Test Summary");
        $display("========================================");
        $display(" PASSED: %0d", test_pass);
        $display(" FAILED: %0d", test_fail);
        $display("========================================\n");

        if (test_fail == 0) begin
            $display("*** ALL TESTS PASSED ***\n");
        end else begin
            $display("*** SOME TESTS FAILED ***\n");
        end

        $finish;
    end

    //=========================================================================
    // Waveform Dump
    //=========================================================================
    initial begin
        $dumpfile("tb_mac_unit.vcd");
        $dumpvars(0, tb_mac_unit);
    end

endmodule
