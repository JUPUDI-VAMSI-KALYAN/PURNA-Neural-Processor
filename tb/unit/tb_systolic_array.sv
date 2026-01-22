//-----------------------------------------------------------------------------
// File: tb_systolic_array.sv
// Description: Testbench for Systolic Array
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_systolic_array;

    import npu_pkg::*;
    import tb_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int TEST_SIZE = 4;  // Small array for testing (4x4 instead of 64x64)

    //=========================================================================
    // Signals
    //=========================================================================
    logic                       clk;
    logic                       rst_n;
    precision_mode_t            precision_mode;
    logic                       enable;
    logic                       load_weight;
    logic                       clear_acc;
    logic                       start_compute;
    logic [DATA_WIDTH_INT8-1:0] weight_in [TEST_SIZE];
    logic                       weight_valid;
    logic [DATA_WIDTH_INT8-1:0] act_in [TEST_SIZE];
    logic                       act_valid;
    logic [ACC_WIDTH-1:0]       result_out [TEST_SIZE];
    logic                       result_valid;
    logic                       busy;
    logic                       done;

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
    systolic_array #(
        .ARRAY_SIZE(TEST_SIZE)
    ) u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .precision_mode (precision_mode),
        .enable         (enable),
        .load_weight    (load_weight),
        .clear_acc      (clear_acc),
        .start_compute  (start_compute),
        .weight_in      (weight_in),
        .weight_valid   (weight_valid),
        .act_in         (act_in),
        .act_valid      (act_valid),
        .result_out     (result_out),
        .result_valid   (result_valid),
        .busy           (busy),
        .done           (done)
    );

    //=========================================================================
    // Test Data
    //=========================================================================
    // Simple 4x4 matrix multiply: C = A * B
    // A (weights):  [[1,2,3,4], [5,6,7,8], [9,10,11,12], [13,14,15,16]]
    // B (activations): identity for simplicity

    //=========================================================================
    // Test Stimulus
    //=========================================================================
    initial begin
        // Initialize
        precision_mode = PREC_INT8;
        enable = 1'b0;
        load_weight = 1'b0;
        clear_acc = 1'b0;
        start_compute = 1'b0;
        weight_valid = 1'b0;
        act_valid = 1'b0;
        for (int i = 0; i < TEST_SIZE; i++) begin
            weight_in[i] = '0;
            act_in[i] = '0;
        end

        // Wait for reset
        @(posedge rst_n);
        repeat (5) @(posedge clk);

        // Test 1: Load weights
        log_info("Test 1: Load weights");
        load_weight = 1'b1;
        weight_valid = 1'b1;
        for (int row = 0; row < TEST_SIZE; row++) begin
            for (int col = 0; col < TEST_SIZE; col++) begin
                weight_in[col] = (row * TEST_SIZE + col + 1);
            end
            @(posedge clk);
        end
        load_weight = 1'b0;
        weight_valid = 1'b0;

        // Test 2: Clear accumulators
        log_info("Test 2: Clear accumulators");
        clear_acc = 1'b1;
        @(posedge clk);
        clear_acc = 1'b0;

        // Test 3: Stream activations (identity matrix)
        log_info("Test 3: Compute with identity matrix");
        enable = 1'b1;
        start_compute = 1'b1;
        act_valid = 1'b1;

        for (int col = 0; col < TEST_SIZE * 2; col++) begin
            for (int row = 0; row < TEST_SIZE; row++) begin
                // Skewed input for systolic timing
                int idx = col - row;
                if (idx >= 0 && idx < TEST_SIZE) begin
                    act_in[row] = (idx == row) ? 8'd1 : 8'd0;  // Identity
                end else begin
                    act_in[row] = 8'd0;
                end
            end
            @(posedge clk);
        end
        start_compute = 1'b0;
        act_valid = 1'b0;

        // Wait for results
        log_info("Waiting for results...");
        repeat (TEST_SIZE * 3) @(posedge clk);

        // Check results
        if (result_valid) begin
            log_info("Results received");
            for (int i = 0; i < TEST_SIZE; i++) begin
                $display("  result_out[%0d] = %0d", i, result_out[i]);
            end
        end

        repeat (10) @(posedge clk);

        log_info("Systolic array tests complete");
        $finish;
    end

    //=========================================================================
    // Waveform Dump
    //=========================================================================
    initial begin
        $dumpfile("tb_systolic_array.vcd");
        $dumpvars(0, tb_systolic_array);
    end

endmodule
