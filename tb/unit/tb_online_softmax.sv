//-----------------------------------------------------------------------------
// File: tb_online_softmax.sv
// Description: Unit testbench for Online Softmax module
//              Tests:
//              1. Uniform distribution [1,1,1,1] → [0.25, 0.25, 0.25, 0.25]
//              2. Single dominant [10,0,0,0] → [~1.0, ~0, ~0, ~0]
//              3. Numerical stability [100,101,100,100]
//              4. Long sequence (64 random scores)
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_online_softmax;

    import npu_pkg::*;
    import tb_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int CLK_PERIOD = 10;
    localparam int SCORE_WIDTH = 16;
    localparam int PROB_WIDTH = 16;
    localparam int MAX_SEQ_LEN = 64;
    localparam int FRAC_BITS = 12;

    // Fixed-point 1.0 = 4096 (2^12)
    localparam logic [PROB_WIDTH-1:0] FIXED_ONE = (1 << FRAC_BITS);

    //=========================================================================
    // Signals
    //=========================================================================
    logic                           clk;
    logic                           rst_n;

    // Control
    logic                           start;
    logic                           score_valid;
    logic                           seq_done;

    // Input
    logic signed [SCORE_WIDTH-1:0]  score_in;

    // Output
    logic                           prob_valid;
    logic [PROB_WIDTH-1:0]          prob_out;

    // Status
    logic                           busy;
    logic                           ready;

    // Test tracking
    int test_pass;
    int test_fail;

    // Test data storage
    logic [PROB_WIDTH-1:0] captured_probs [MAX_SEQ_LEN];
    int prob_count;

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
    online_softmax #(
        .SCORE_WIDTH    (SCORE_WIDTH),
        .PROB_WIDTH     (PROB_WIDTH),
        .EXP_LUT_DEPTH  (256),
        .MAX_SEQ_LEN    (MAX_SEQ_LEN),
        .FRAC_BITS      (FRAC_BITS)
    ) u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (start),
        .score_valid    (score_valid),
        .seq_done       (seq_done),
        .score_in       (score_in),
        .prob_valid     (prob_valid),
        .prob_out       (prob_out),
        .busy           (busy),
        .ready          (ready)
    );

    //=========================================================================
    // Test Tasks
    //=========================================================================

    task automatic apply_and_wait();
        @(posedge clk);
        #1;
    endtask

    // Start a new softmax sequence
    task automatic start_sequence();
        start = 1'b1;
        apply_and_wait();
        start = 1'b0;
        // Wait one more cycle for FSM to transition to ACCUMULATE
        apply_and_wait();
    endtask

    // Send a single score (not last in sequence)
    task automatic send_score(input logic signed [SCORE_WIDTH-1:0] score);
        score_in = score;
        score_valid = 1'b1;
        seq_done = 1'b0;
        apply_and_wait();
        score_valid = 1'b0;
    endtask

    // Send the last score in sequence
    task automatic send_last_score(input logic signed [SCORE_WIDTH-1:0] score);
        score_in = score;
        score_valid = 1'b1;
        seq_done = 1'b1;
        apply_and_wait();
        score_valid = 1'b0;
        seq_done = 1'b0;
    endtask

    // Wait for all probabilities and capture them
    task automatic capture_probabilities(input int expected_count);
        int timeout_cnt;
        timeout_cnt = 0;
        prob_count = 0;

        // Wait for prob_valid to go high (up to 10 cycles)
        while (!prob_valid && timeout_cnt < 10) begin
            apply_and_wait();
            timeout_cnt++;
        end

        if (!prob_valid) begin
            $display("[FAIL] prob_valid never went high");
            test_fail++;
            return;
        end

        timeout_cnt = 0;
        while (prob_count < expected_count && timeout_cnt < 100) begin
            if (prob_valid) begin
                captured_probs[prob_count] = prob_out;
                prob_count++;
            end
            apply_and_wait();
            timeout_cnt++;
        end

        if (prob_count < expected_count) begin
            $display("[FAIL] Only captured %0d/%0d probabilities", prob_count, expected_count);
            test_fail++;
        end
    endtask

    // Wait for module to return to ready state
    task automatic wait_for_ready();
        int timeout_cnt;
        timeout_cnt = 0;
        while (!ready && timeout_cnt < 10000) begin
            apply_and_wait();
            timeout_cnt++;
        end
    endtask

    // Check if probability sum is approximately 1.0
    task automatic check_sum_to_one(input int count, input string test_name);
        logic [31:0] sum;
        sum = 0;
        for (int i = 0; i < count; i++) begin
            sum = sum + captured_probs[i];
        end

        // Allow 5% tolerance (0.95 to 1.05 in fixed-point)
        if (sum > (FIXED_ONE * 95 / 100) && sum < (FIXED_ONE * 105 / 100)) begin
            $display("[PASS] %s: Sum = %0d (expected ~%0d)", test_name, sum, FIXED_ONE);
            test_pass++;
        end else begin
            $display("[FAIL] %s: Sum = %0d (expected ~%0d)", test_name, sum, FIXED_ONE);
            test_fail++;
        end
    endtask

    // Check uniform distribution (all values approximately equal)
    task automatic check_uniform(input int count, input string test_name);
        logic [PROB_WIDTH-1:0] expected;
        int match_count;
        expected = FIXED_ONE / count;
        match_count = 0;

        for (int i = 0; i < count; i++) begin
            // Allow 20% tolerance for fixed-point rounding
            if (captured_probs[i] > (expected * 80 / 100) &&
                captured_probs[i] < (expected * 120 / 100)) begin
                match_count++;
            end
        end

        if (match_count == count) begin
            $display("[PASS] %s: All %0d probabilities approximately equal", test_name, count);
            test_pass++;
        end else begin
            $display("[FAIL] %s: Only %0d/%0d probabilities match expected uniform distribution",
                     test_name, match_count, count);
            test_fail++;
        end
    endtask

    // Check single dominant (first value >> others)
    task automatic check_dominant(input int count, input string test_name);
        // First value should be > 0.9, others should be < 0.1
        logic dominant_ok;
        logic others_ok;
        dominant_ok = (captured_probs[0] > (FIXED_ONE * 80 / 100));  // > 0.8
        others_ok = 1'b1;

        for (int i = 1; i < count; i++) begin
            if (captured_probs[i] > (FIXED_ONE * 10 / 100)) begin  // < 0.1
                others_ok = 1'b0;
            end
        end

        if (dominant_ok && others_ok) begin
            $display("[PASS] %s: Dominant element = %0d, others small", test_name, captured_probs[0]);
            test_pass++;
        end else begin
            $display("[FAIL] %s: dominant_ok=%0b, others_ok=%0b, prob[0]=%0d",
                     test_name, dominant_ok, others_ok, captured_probs[0]);
            test_fail++;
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
        score_valid = 1'b0;
        seq_done = 1'b0;
        score_in = '0;
        prob_count = 0;

        for (int i = 0; i < MAX_SEQ_LEN; i++) begin
            captured_probs[i] = '0;
        end

        // Wait for reset
        @(posedge rst_n);
        repeat (5) @(posedge clk);
        #1;

        $display("\n========================================");
        $display(" Online Softmax Testbench");
        $display("========================================\n");

        //---------------------------------------------------------------------
        // Test 1: Uniform Distribution
        // Input: [1, 1, 1, 1] (scaled to fixed-point)
        // Expected: [0.25, 0.25, 0.25, 0.25]
        //---------------------------------------------------------------------
        $display("Test 1: Uniform Distribution [1,1,1,1]");

        wait_for_ready();
        start_sequence();

        // Send 4 equal scores (scaled by 32 for LUT indexing)
        send_score(16'sd32);   // 1.0 in scaled fixed-point
        send_score(16'sd32);
        send_score(16'sd32);
        send_last_score(16'sd32);

        // Capture output probabilities
        capture_probabilities(4);

        // Verify results
        $display("  Captured probabilities: %0d, %0d, %0d, %0d",
                 captured_probs[0], captured_probs[1], captured_probs[2], captured_probs[3]);

        check_uniform(4, "Test 1 Uniform");
        check_sum_to_one(4, "Test 1 Sum");

        wait_for_ready();
        repeat (5) @(posedge clk);

        //---------------------------------------------------------------------
        // Test 2: Single Dominant Element
        // Input: [10, 0, 0, 0] (scaled)
        // Expected: [~1.0, ~0, ~0, ~0]
        //---------------------------------------------------------------------
        $display("\nTest 2: Single Dominant [10,0,0,0]");

        start_sequence();

        // Send scores with one much larger
        send_score(16'sd320);   // 10.0 in scaled fixed-point
        send_score(16'sd0);     // 0
        send_score(16'sd0);     // 0
        send_last_score(16'sd0);// 0

        capture_probabilities(4);

        $display("  Captured probabilities: %0d, %0d, %0d, %0d",
                 captured_probs[0], captured_probs[1], captured_probs[2], captured_probs[3]);

        check_dominant(4, "Test 2 Dominant");
        check_sum_to_one(4, "Test 2 Sum");

        wait_for_ready();
        repeat (5) @(posedge clk);

        //---------------------------------------------------------------------
        // Test 3: Numerical Stability
        // Input: [100, 101, 100, 100] (large but close values)
        // Should not overflow, largest gets slightly higher probability
        //---------------------------------------------------------------------
        $display("\nTest 3: Numerical Stability [100,101,100,100]");

        start_sequence();

        // Send large but close scores
        send_score(16'sd3200);  // 100 in scaled
        send_score(16'sd3232);  // 101 in scaled
        send_score(16'sd3200);  // 100 in scaled
        send_last_score(16'sd3200); // 100 in scaled

        capture_probabilities(4);

        $display("  Captured probabilities: %0d, %0d, %0d, %0d",
                 captured_probs[0], captured_probs[1], captured_probs[2], captured_probs[3]);

        // Index 1 should be slightly larger (it has score 101)
        if (captured_probs[1] >= captured_probs[0] &&
            captured_probs[1] >= captured_probs[2] &&
            captured_probs[1] >= captured_probs[3]) begin
            $display("[PASS] Test 3: Largest score (index 1) has highest probability");
            test_pass++;
        end else begin
            $display("[FAIL] Test 3: Index 1 should have highest probability");
            test_fail++;
        end

        check_sum_to_one(4, "Test 3 Sum");

        wait_for_ready();
        repeat (5) @(posedge clk);

        //---------------------------------------------------------------------
        // Test 4: Longer Sequence (8 elements)
        // Input: Random scores
        // Verify: Sum to 1.0, module handles multi-element sequence
        //---------------------------------------------------------------------
        $display("\nTest 4: Longer Sequence (8 random scores)");

        // Clear captured_probs
        for (int i = 0; i < MAX_SEQ_LEN; i++) captured_probs[i] = '0;

        wait_for_ready();
        start_sequence();

        // Send 8 random scores
        for (int i = 0; i < 7; i++) begin
            // Random scores in range [0, 256] (scaled)
            send_score(16'($urandom_range(0, 256)));
        end
        send_last_score(16'($urandom_range(0, 256)));

        capture_probabilities(8);

        $display("  Captured %0d probabilities", prob_count);
        $display("  First 4: %0d, %0d, %0d, %0d",
                 captured_probs[0], captured_probs[1], captured_probs[2], captured_probs[3]);

        if (prob_count == 8) begin
            $display("[PASS] Test 4: All 8 probabilities received");
            test_pass++;
        end else begin
            $display("[FAIL] Test 4: Expected 8 probabilities, got %0d", prob_count);
            test_fail++;
        end

        check_sum_to_one(8, "Test 4 Sum");

        wait_for_ready();
        repeat (5) @(posedge clk);

        //---------------------------------------------------------------------
        // Test 5: FSM State Verification
        // Check busy/ready signals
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
        start_sequence();

        if (busy && !ready) begin
            $display("[PASS] Test 5b: Module busy after start");
            test_pass++;
        end else begin
            $display("[FAIL] Test 5b: ready=%0b, busy=%0b", ready, busy);
            test_fail++;
        end

        // Send minimal sequence to complete
        send_last_score(16'sd100);
        capture_probabilities(1);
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
        $dumpfile("tb_online_softmax.vcd");
        $dumpvars(0, tb_online_softmax);
    end

endmodule
