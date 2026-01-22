//-----------------------------------------------------------------------------
// File: tb_mac_unit.sv
// Description: Testbench for MAC unit
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_mac_unit;

    import npu_pkg::*;
    import tb_pkg::*;

    //=========================================================================
    // Signals
    //=========================================================================
    logic                       clk;
    logic                       rst_n;
    precision_mode_t            precision_mode;
    logic                       enable;
    logic                       clear_acc;
    logic [DATA_WIDTH_INT8-1:0] weight_in;
    logic [DATA_WIDTH_INT8-1:0] act_in;
    logic [ACC_WIDTH-1:0]       acc_in;
    logic [ACC_WIDTH-1:0]       acc_out;
    logic                       valid_out;

    //=========================================================================
    // Clock and Reset
    //=========================================================================
    clk_rst_gen u_clk_rst (
        .clk   (clk),
        .rst_n (rst_n)
    );

    //=========================================================================
    // DUT
    //=========================================================================
    mac_unit u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .precision_mode (precision_mode),
        .enable         (enable),
        .clear_acc      (clear_acc),
        .weight_in      (weight_in),
        .act_in         (act_in),
        .acc_in         (acc_in),
        .acc_out        (acc_out),
        .valid_out      (valid_out)
    );

    //=========================================================================
    // Test Stimulus
    //=========================================================================
    initial begin
        // Initialize
        precision_mode = PREC_INT8;
        enable = 1'b0;
        clear_acc = 1'b0;
        weight_in = '0;
        act_in = '0;
        acc_in = '0;

        // Wait for reset
        @(posedge rst_n);
        repeat (5) @(posedge clk);

        // TODO: Add test cases

        // Test 1: Simple INT8 MAC
        log_info("Test 1: Simple INT8 MAC");
        weight_in = 8'd10;
        act_in = 8'd5;
        acc_in = 32'd0;
        enable = 1'b1;
        @(posedge clk);
        // Expected: 10 * 5 + 0 = 50

        // Test 2: Accumulation
        log_info("Test 2: Accumulation");
        weight_in = 8'd3;
        act_in = 8'd4;
        acc_in = 32'd50;
        @(posedge clk);
        // Expected: 3 * 4 + 50 = 62

        // Test 3: Signed values
        log_info("Test 3: Signed values");
        weight_in = 8'hFF;  // -1 in signed
        act_in = 8'd10;
        acc_in = 32'd0;
        @(posedge clk);
        // Expected: -1 * 10 + 0 = -10

        // Test 4: Clear accumulator
        log_info("Test 4: Clear accumulator");
        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Test 5: INT4 mode (if implemented)
        log_info("Test 5: INT4 mode");
        precision_mode = PREC_INT4;
        weight_in = 8'h12;  // Two INT4: 1 and 2
        act_in = 8'h34;     // Two INT4: 3 and 4
        acc_in = 32'd0;
        @(posedge clk);
        // Expected: (1*3) + (2*4) = 3 + 8 = 11

        repeat (10) @(posedge clk);

        log_info("MAC unit tests complete");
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
