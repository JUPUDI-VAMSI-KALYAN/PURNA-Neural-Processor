//-----------------------------------------------------------------------------
// File: tb_rmsnorm.sv
// Description: Unit testbench for RMSNorm module
//              Tests:
//              1. Unit vector [1,0,0,0] → RMS=0.5, output scaled by 2
//              2. Uniform vector [1,1,1,1] → RMS=1.0, output unchanged
//              3. With gamma scaling
//              4. Larger dimension (8 elements)
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_rmsnorm;

    import npu_pkg::*;
    import tb_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int CLK_PERIOD = 10;
    localparam int INPUT_WIDTH = 16;
    localparam int OUTPUT_WIDTH = 16;
    localparam int GAMMA_WIDTH = 16;
    localparam int HIDDEN_DIM = 64;
    localparam int FRAC_BITS = 12;

    // Fixed-point 1.0 = 4096 (2^12)
    localparam logic signed [INPUT_WIDTH-1:0] FIXED_ONE = (1 << FRAC_BITS);

    //=========================================================================
    // Signals
    //=========================================================================
    logic                           clk;
    logic                           rst_n;

    // Control
    logic                           start;
    logic [$clog2(HIDDEN_DIM)-1:0]  dim_size;

    // Input interface
    logic signed [INPUT_WIDTH-1:0]  x_in;
    logic                           x_valid;
    logic                           x_last;
    logic                           x_ready;

    // Gamma interface
    logic                           gamma_wr_en;
    logic [$clog2(HIDDEN_DIM)-1:0]  gamma_wr_addr;
    logic signed [GAMMA_WIDTH-1:0]  gamma_wr_data;

    // Output interface
    logic signed [OUTPUT_WIDTH-1:0] y_out;
    logic                           y_valid;

    // Status
    logic                           busy;
    logic                           ready;
    logic                           done;

    // Test tracking
    int test_pass;
    int test_fail;

    // Test data storage
    logic signed [OUTPUT_WIDTH-1:0] captured_outputs [HIDDEN_DIM-1:0];
    int output_count;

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
        #10000000;
        $display("[TIMEOUT] Simulation exceeded timeout");
        $finish;
    end

    //=========================================================================
    // DUT Instance
    //=========================================================================
    rmsnorm #(
        .INPUT_WIDTH    (INPUT_WIDTH),
        .OUTPUT_WIDTH   (OUTPUT_WIDTH),
        .GAMMA_WIDTH    (GAMMA_WIDTH),
        .HIDDEN_DIM     (HIDDEN_DIM),
        .FRAC_BITS      (FRAC_BITS)
    ) u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (start),
        .dim_size       (dim_size),
        .x_in           (x_in),
        .x_valid        (x_valid),
        .x_last         (x_last),
        .x_ready        (x_ready),
        .gamma_wr_en    (gamma_wr_en),
        .gamma_wr_addr  (gamma_wr_addr),
        .gamma_wr_data  (gamma_wr_data),
        .y_out          (y_out),
        .y_valid        (y_valid),
        .busy           (busy),
        .ready          (ready),
        .done           (done)
    );

    //=========================================================================
    // Test Tasks
    //=========================================================================

    task automatic apply_and_wait();
        @(posedge clk);
        #1;
    endtask

    // Load gamma values (all set to same value initially)
    task automatic load_gamma_uniform(input logic signed [GAMMA_WIDTH-1:0] value, input int count);
        $display("  Loading gamma = %0d for %0d elements", value, count);
        for (int i = 0; i < count; i++) begin
            gamma_wr_en = 1'b1;
            gamma_wr_addr = i[$clog2(HIDDEN_DIM)-1:0];
            gamma_wr_data = value;
            apply_and_wait();
        end
        gamma_wr_en = 1'b0;
    endtask

    // Load gamma values (array)
    task automatic load_gamma_array(input logic signed [GAMMA_WIDTH-1:0] values [], input int count);
        $display("  Loading gamma array for %0d elements", count);
        for (int i = 0; i < count; i++) begin
            gamma_wr_en = 1'b1;
            gamma_wr_addr = i[$clog2(HIDDEN_DIM)-1:0];
            gamma_wr_data = values[i];
            apply_and_wait();
        end
        gamma_wr_en = 1'b0;
    endtask

    // Start RMSNorm operation
    task automatic start_rmsnorm(input int dim);
        dim_size = dim[$clog2(HIDDEN_DIM)-1:0];
        start = 1'b1;
        apply_and_wait();
        start = 1'b0;
        apply_and_wait();
    endtask

    // Send input values (not last)
    task automatic send_input(input logic signed [INPUT_WIDTH-1:0] value);
        x_in = value;
        x_valid = 1'b1;
        x_last = 1'b0;
        apply_and_wait();
        x_valid = 1'b0;
    endtask

    // Send last input value
    task automatic send_last_input(input logic signed [INPUT_WIDTH-1:0] value);
        x_in = value;
        x_valid = 1'b1;
        x_last = 1'b1;
        apply_and_wait();
        x_valid = 1'b0;
        x_last = 1'b0;
    endtask

    // Wait for y_valid and capture outputs
    task automatic capture_outputs(input int expected_count);
        int timeout_cnt;
        timeout_cnt = 0;
        output_count = 0;

        // Wait for y_valid to go high
        while (!y_valid && timeout_cnt < 100) begin
            apply_and_wait();
            timeout_cnt++;
        end

        if (!y_valid) begin
            $display("[FAIL] y_valid never went high");
            test_fail++;
            return;
        end

        timeout_cnt = 0;
        while (output_count < expected_count && timeout_cnt < 200) begin
            if (y_valid) begin
                captured_outputs[output_count] = y_out;
                output_count++;
            end
            apply_and_wait();
            timeout_cnt++;
        end

        if (output_count < expected_count) begin
            $display("[FAIL] Only captured %0d/%0d outputs", output_count, expected_count);
            test_fail++;
        end
    endtask

    // Wait for module to return to ready
    task automatic wait_for_ready();
        int timeout_cnt;
        timeout_cnt = 0;
        while (!ready && timeout_cnt < 1000) begin
            apply_and_wait();
            timeout_cnt++;
        end
    endtask

    //=========================================================================
    // Test Stimulus
    //=========================================================================
    initial begin
        // Initialize
        test_pass = 0;
        test_fail = 0;
        start = 1'b0;
        dim_size = '0;
        x_in = '0;
        x_valid = 1'b0;
        x_last = 1'b0;
        gamma_wr_en = 1'b0;
        gamma_wr_addr = '0;
        gamma_wr_data = '0;
        output_count = 0;

        for (int i = 0; i < HIDDEN_DIM; i++) begin
            captured_outputs[i] = '0;
        end

        // Wait for reset
        @(posedge rst_n);
        repeat (5) @(posedge clk);
        #1;

        $display("\n========================================");
        $display(" RMSNorm Testbench");
        $display("========================================\n");

        //---------------------------------------------------------------------
        // Test 1: Uniform Vector [1,1,1,1]
        // RMS(x) = sqrt(sum(1^2)/4) = sqrt(1) = 1.0
        // Output: y[i] = x[i] / 1.0 * gamma = 1.0 * 1.0 = 1.0
        //---------------------------------------------------------------------
        $display("Test 1: Uniform Vector [1,1,1,1]");

        // Load gamma = 1.0
        load_gamma_uniform(FIXED_ONE, 4);

        wait_for_ready();
        start_rmsnorm(4);

        // Send uniform inputs [1.0, 1.0, 1.0, 1.0]
        send_input(FIXED_ONE);
        send_input(FIXED_ONE);
        send_input(FIXED_ONE);
        send_last_input(FIXED_ONE);

        // Capture outputs
        capture_outputs(4);

        $display("  Captured outputs: %0d, %0d, %0d, %0d",
                 captured_outputs[0], captured_outputs[1],
                 captured_outputs[2], captured_outputs[3]);

        // For uniform input, RMS = 1.0, so output should be same as input
        // Allow 20% tolerance for fixed-point approximations
        if (captured_outputs[0] > (FIXED_ONE * 80 / 100) &&
            captured_outputs[0] < (FIXED_ONE * 120 / 100)) begin
            $display("[PASS] Test 1: Uniform output ~= 1.0");
            test_pass++;
        end else begin
            $display("[FAIL] Test 1: Expected ~%0d, got %0d", FIXED_ONE, captured_outputs[0]);
            test_fail++;
        end

        wait_for_ready();
        repeat (5) @(posedge clk);

        //---------------------------------------------------------------------
        // Test 2: Larger Values [2,2,2,2]
        // RMS(x) = sqrt(sum(4)/4) = sqrt(4) = 2.0
        // Output: y[i] = x[i] / 2.0 * gamma = 2.0 / 2.0 * 1.0 = 1.0
        //---------------------------------------------------------------------
        $display("\nTest 2: Larger Values [2,2,2,2]");

        // Clear outputs
        for (int i = 0; i < HIDDEN_DIM; i++) captured_outputs[i] = '0;

        // Load gamma = 1.0
        load_gamma_uniform(FIXED_ONE, 4);

        wait_for_ready();
        start_rmsnorm(4);

        // Send inputs [2.0, 2.0, 2.0, 2.0]
        send_input(2 * FIXED_ONE);
        send_input(2 * FIXED_ONE);
        send_input(2 * FIXED_ONE);
        send_last_input(2 * FIXED_ONE);

        capture_outputs(4);

        $display("  Captured outputs: %0d, %0d, %0d, %0d",
                 captured_outputs[0], captured_outputs[1],
                 captured_outputs[2], captured_outputs[3]);

        // RMS = 2.0, so output = 2.0 / 2.0 = 1.0
        if (captured_outputs[0] > (FIXED_ONE * 70 / 100) &&
            captured_outputs[0] < (FIXED_ONE * 130 / 100)) begin
            $display("[PASS] Test 2: Normalized output ~= 1.0");
            test_pass++;
        end else begin
            $display("[FAIL] Test 2: Expected ~%0d, got %0d", FIXED_ONE, captured_outputs[0]);
            test_fail++;
        end

        wait_for_ready();
        repeat (5) @(posedge clk);

        //---------------------------------------------------------------------
        // Test 3: With Gamma Scaling
        // Input: [2,2,2,2], gamma = [1,2,3,4]
        // RMS = 2.0
        // Output: y[i] = (x[i] / 2.0) * gamma[i] = [1,2,3,4]
        //---------------------------------------------------------------------
        $display("\nTest 3: With Gamma Scaling");

        // Clear outputs
        for (int i = 0; i < HIDDEN_DIM; i++) captured_outputs[i] = '0;

        // Load gamma = [1.0, 2.0, 3.0, 4.0]
        begin
            logic signed [GAMMA_WIDTH-1:0] gamma_vals [4];
            gamma_vals[0] = FIXED_ONE;
            gamma_vals[1] = 2 * FIXED_ONE;
            gamma_vals[2] = 3 * FIXED_ONE;
            gamma_vals[3] = 4 * FIXED_ONE;
            load_gamma_array(gamma_vals, 4);
        end

        wait_for_ready();
        start_rmsnorm(4);

        // Send inputs [2.0, 2.0, 2.0, 2.0]
        send_input(2 * FIXED_ONE);
        send_input(2 * FIXED_ONE);
        send_input(2 * FIXED_ONE);
        send_last_input(2 * FIXED_ONE);

        capture_outputs(4);

        $display("  Captured outputs: %0d, %0d, %0d, %0d",
                 captured_outputs[0], captured_outputs[1],
                 captured_outputs[2], captured_outputs[3]);

        // Expected outputs: [1.0, 2.0, 3.0, 4.0]
        // Check if outputs are roughly proportional
        if (captured_outputs[1] > captured_outputs[0] &&
            captured_outputs[2] > captured_outputs[1] &&
            captured_outputs[3] > captured_outputs[2]) begin
            $display("[PASS] Test 3: Gamma scaling creates increasing outputs");
            test_pass++;
        end else begin
            $display("[FAIL] Test 3: Outputs should increase with gamma");
            test_fail++;
        end

        wait_for_ready();
        repeat (5) @(posedge clk);

        //---------------------------------------------------------------------
        // Test 4: Larger Dimension (8 elements)
        //---------------------------------------------------------------------
        $display("\nTest 4: Larger Dimension (8 elements)");

        // Clear outputs
        for (int i = 0; i < HIDDEN_DIM; i++) captured_outputs[i] = '0;

        // Load gamma = 1.0 for 8 elements
        load_gamma_uniform(FIXED_ONE, 8);

        wait_for_ready();
        start_rmsnorm(8);

        // Send 8 equal inputs
        for (int i = 0; i < 7; i++) begin
            send_input(FIXED_ONE);
        end
        send_last_input(FIXED_ONE);

        capture_outputs(8);

        $display("  Captured %0d outputs", output_count);
        $display("  First 4: %0d, %0d, %0d, %0d",
                 captured_outputs[0], captured_outputs[1],
                 captured_outputs[2], captured_outputs[3]);

        if (output_count == 8) begin
            $display("[PASS] Test 4: All 8 outputs received");
            test_pass++;
        end else begin
            $display("[FAIL] Test 4: Expected 8 outputs, got %0d", output_count);
            test_fail++;
        end

        wait_for_ready();
        repeat (5) @(posedge clk);

        //---------------------------------------------------------------------
        // Test 5: FSM State Verification
        //---------------------------------------------------------------------
        $display("\nTest 5: FSM State Verification");

        wait_for_ready();

        if (ready && !busy) begin
            $display("[PASS] Test 5a: Module ready after completion");
            test_pass++;
        end else begin
            $display("[FAIL] Test 5a: ready=%0b, busy=%0b", ready, busy);
            test_fail++;
        end

        // Start and verify busy
        load_gamma_uniform(FIXED_ONE, 2);
        start_rmsnorm(2);

        if (busy && !ready) begin
            $display("[PASS] Test 5b: Module busy after start");
            test_pass++;
        end else begin
            $display("[FAIL] Test 5b: ready=%0b, busy=%0b", ready, busy);
            test_fail++;
        end

        // Complete operation
        send_last_input(FIXED_ONE);
        capture_outputs(1);
        wait_for_ready();

        if (ready && !busy) begin
            $display("[PASS] Test 5c: Module returns to ready after operation");
            test_pass++;
        end else begin
            $display("[FAIL] Test 5c: ready=%0b, busy=%0b", ready, busy);
            test_fail++;
        end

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
        $dumpfile("tb_rmsnorm.vcd");
        $dumpvars(0, tb_rmsnorm);
    end

endmodule
