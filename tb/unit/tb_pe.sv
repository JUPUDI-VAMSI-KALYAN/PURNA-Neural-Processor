//-----------------------------------------------------------------------------
// File: tb_pe.sv
// Description: Testbench for Processing Element
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_pe;

    import npu_pkg::*;
    import tb_pkg::*;

    //=========================================================================
    // Signals
    //=========================================================================
    logic                       clk;
    logic                       rst_n;
    precision_mode_t            precision_mode;
    logic                       enable;
    logic                       load_weight;
    logic                       clear_acc;
    logic [DATA_WIDTH_INT8-1:0] weight_in;
    logic [DATA_WIDTH_INT8-1:0] weight_out;
    logic [DATA_WIDTH_INT8-1:0] act_in;
    logic [DATA_WIDTH_INT8-1:0] act_out;
    logic [ACC_WIDTH-1:0]       psum_in;
    logic [ACC_WIDTH-1:0]       psum_out;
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
    pe #(
        .PE_ROW(0),
        .PE_COL(0)
    ) u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .precision_mode (precision_mode),
        .enable         (enable),
        .load_weight    (load_weight),
        .clear_acc      (clear_acc),
        .weight_in      (weight_in),
        .weight_out     (weight_out),
        .act_in         (act_in),
        .act_out        (act_out),
        .psum_in        (psum_in),
        .psum_out       (psum_out),
        .valid_out      (valid_out)
    );

    //=========================================================================
    // Test Stimulus
    //=========================================================================
    initial begin
        // Initialize
        precision_mode = PREC_INT8;
        enable = 1'b0;
        load_weight = 1'b0;
        clear_acc = 1'b0;
        weight_in = '0;
        act_in = '0;
        psum_in = '0;

        // Wait for reset
        @(posedge rst_n);
        repeat (5) @(posedge clk);

        // Test 1: Load weight
        log_info("Test 1: Load weight");
        weight_in = 8'd42;
        load_weight = 1'b1;
        @(posedge clk);
        load_weight = 1'b0;

        // Test 2: Stream activations
        log_info("Test 2: Stream activations");
        enable = 1'b1;
        for (int i = 0; i < 10; i++) begin
            act_in = i[7:0];
            psum_in = '0;
            @(posedge clk);
        end

        // Test 3: Verify weight forwarding
        log_info("Test 3: Weight forwarding");
        load_weight = 1'b1;
        weight_in = 8'd99;
        @(posedge clk);
        // Check weight_out equals weight_in

        // Test 4: Verify activation forwarding
        log_info("Test 4: Activation forwarding");
        load_weight = 1'b0;
        act_in = 8'd77;
        @(posedge clk);
        @(posedge clk);
        // Check act_out equals previous act_in (pipelined)

        repeat (10) @(posedge clk);

        log_info("PE tests complete");
        $finish;
    end

    //=========================================================================
    // Waveform Dump
    //=========================================================================
    initial begin
        $dumpfile("tb_pe.vcd");
        $dumpvars(0, tb_pe);
    end

endmodule
