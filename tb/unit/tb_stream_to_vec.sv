//-----------------------------------------------------------------------------
// File: tb_stream_to_vec.sv
// Description: Testbench for stream-to-vector adapter
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_stream_to_vec;
    import npu_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int VECTOR_LEN = 64;
    parameter int DATA_WIDTH = 8;
    parameter time CLK_PERIOD = 10ns;

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                                  clk;
    logic                                  rst_n;
    logic                                  stream_valid;
    logic [DATA_WIDTH-1:0]                 stream_data;
    logic                                  stream_last;
    logic                                  stream_ready;
    logic                                  vec_valid;
    logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] vec_data;
    logic                                  vec_last;
    logic                                  vec_ready;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    stream_to_vec #(
        .VECTOR_LEN(VECTOR_LEN),
        .DATA_WIDTH(DATA_WIDTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .stream_valid(stream_valid),
        .stream_data(stream_data),
        .stream_last(stream_last),
        .stream_ready(stream_ready),
        .vec_valid(vec_valid),
        .vec_data(vec_data),
        .vec_last(vec_last),
        .vec_ready(vec_ready)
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
    int tests_passed;
    int tests_failed;

    //=========================================================================
    // Helper Tasks
    //=========================================================================

    // Reset
    task automatic do_reset();
        rst_n = 0;
        stream_valid = 0;
        stream_data = '0;
        stream_last = 0;
        vec_ready = 1;
        tests_passed = 0;
        tests_failed = 0;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);
    endtask

    // Send stream elements
    task automatic send_stream(
        input int num_elements,
        input logic [DATA_WIDTH-1:0] start_value,
        input logic last_flag
    );
        for (int i = 0; i < num_elements; i++) begin
            @(posedge clk);
            stream_valid = 1;
            stream_data = start_value + i[DATA_WIDTH-1:0];
            stream_last = (i == num_elements - 1) && last_flag;

            // Wait for ready
            wait(stream_ready);
        end

        @(posedge clk);
        stream_valid = 0;
        stream_last = 0;
    endtask

    // Collect vector output
    task automatic collect_vector(
        output logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected_data,
        output logic collected_last,
        input int timeout_cycles = 200
    );
        int cycle_count;

        cycle_count = 0;
        collected_last = 0;

        while (!vec_valid && cycle_count < timeout_cycles) begin
            @(posedge clk);
            cycle_count++;
        end

        if (vec_valid) begin
            collected_data = vec_data;
            collected_last = vec_last;

            // Deassert vec_ready to simulate backpressure
            // (for this test, we accept immediately)
            @(posedge clk);
        end
    endtask

    //=========================================================================
    // Test 1: Full Vector Collection
    //=========================================================================
    task automatic test_full_vector();
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected;
        logic collected_last;
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 1: Full Vector Collection");
        $display("=================================================");

        // Send 64 elements
        fork
            send_stream(64, 8'd0, 1'b1);
            collect_vector(collected, collected_last, 200);
        join

        // Verify
        for (int i = 0; i < VECTOR_LEN; i++) begin
            if (collected[i] !== i[DATA_WIDTH-1:0]) begin
                $display("FAIL: Element [%0d] mismatch: expected %0d, got %0d",
                         i, i, collected[i]);
                errors++;
            end
        end

        if (!collected_last) begin
            $display("FAIL: vec_last not asserted");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - Full vector collected correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Partial Vector with Zero-Padding
    //=========================================================================
    task automatic test_partial_vector();
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected;
        logic collected_last;
        int errors;
        int partial_len;

        errors = 0;
        partial_len = 30;

        $display("\n=================================================");
        $display("Test 2: Partial Vector with Zero-Padding");
        $display("=================================================");

        // Send 30 elements with stream_last
        fork
            send_stream(partial_len, 8'd100, 1'b1);
            collect_vector(collected, collected_last, 200);
        join

        // Verify first 30 elements
        for (int i = 0; i < partial_len; i++) begin
            logic [DATA_WIDTH-1:0] expected_val;
            expected_val = DATA_WIDTH'(100 + i);
            if (collected[i] !== expected_val) begin
                $display("FAIL: Element [%0d] mismatch: expected %0d, got %0d",
                         i, 100 + i, collected[i]);
                errors++;
            end
        end

        // Verify remaining elements are zero-padded
        for (int i = partial_len; i < VECTOR_LEN; i++) begin
            if (collected[i] !== 8'd0) begin
                $display("FAIL: Element [%0d] should be zero-padded, got %0d",
                         i, collected[i]);
                errors++;
            end
        end

        if (!collected_last) begin
            $display("FAIL: vec_last not asserted");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - Partial vector with zero-padding");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: Multiple Vectors
    //=========================================================================
    task automatic test_multiple_vectors();
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected1, collected2;
        logic collected_last1, collected_last2;
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 3: Multiple Vectors");
        $display("=================================================");

        // Send 128 elements (2 vectors)
        fork
            begin
                send_stream(64, 8'd0, 1'b0);   // First vector
                send_stream(64, 8'd64, 1'b1);  // Second vector
            end
            begin
                collect_vector(collected1, collected_last1, 200);
                collect_vector(collected2, collected_last2, 200);
            end
        join

        // Verify first vector
        for (int i = 0; i < VECTOR_LEN; i++) begin
            if (collected1[i] !== i[DATA_WIDTH-1:0]) begin
                $display("FAIL: Vec1 element [%0d] mismatch", i);
                errors++;
            end
        end

        if (collected_last1) begin
            $display("FAIL: Vec1 vec_last should not be asserted");
            errors++;
        end

        // Verify second vector
        for (int i = 0; i < VECTOR_LEN; i++) begin
            logic [DATA_WIDTH-1:0] expected_val;
            expected_val = DATA_WIDTH'(64 + i);
            if (collected2[i] !== expected_val) begin
                $display("FAIL: Vec2 element [%0d] mismatch", i);
                errors++;
            end
        end

        if (!collected_last2) begin
            $display("FAIL: Vec2 vec_last not asserted");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 3 - Multiple vectors collected correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: Backpressure Handling
    //=========================================================================
    task automatic test_backpressure();
        int errors;
        int collected_count;

        errors = 0;
        collected_count = 0;

        $display("\n=================================================");
        $display("Test 4: Backpressure Handling");
        $display("=================================================");

        // Send 64 elements
        fork
            send_stream(64, 8'd0, 1'b1);
            begin
                // Apply backpressure by toggling vec_ready
                int cycle_count;
                cycle_count = 0;

                while (!vec_valid && cycle_count < 200) begin
                    @(posedge clk);
                    cycle_count++;
                end

                if (vec_valid) begin
                    // Hold vec_ready low for several cycles
                    vec_ready = 0;
                    repeat(10) @(posedge clk);

                    // Then accept
                    vec_ready = 1;
                    @(posedge clk);

                    // Verify data
                    for (int i = 0; i < VECTOR_LEN; i++) begin
                        if (vec_data[i] !== i[DATA_WIDTH-1:0]) begin
                            errors++;
                        end
                    end
                    collected_count = VECTOR_LEN;
                end
            end
        join

        vec_ready = 1;

        if (collected_count != VECTOR_LEN) begin
            $display("FAIL: Expected %0d elements, got %0d", VECTOR_LEN, collected_count);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 4 - Backpressure handled correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Main Test
    //=========================================================================
    initial begin
        $display("=================================================");
        $display("Stream-to-Vector Adapter Testbench");
        $display("=================================================");

        do_reset();

        // Run all tests
        test_full_vector();
        test_partial_vector();
        test_multiple_vectors();
        test_backpressure();

        // Summary
        repeat(10) @(posedge clk);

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
        #500000;
        $display("ERROR: Simulation timeout!");
        $finish;
    end

endmodule
