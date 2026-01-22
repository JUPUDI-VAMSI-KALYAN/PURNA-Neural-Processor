//-----------------------------------------------------------------------------
// File: tb_vec_to_stream.sv
// Description: Testbench for vector-to-stream adapter
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_vec_to_stream;
    import npu_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int VECTOR_LEN = 64;
    parameter int DATA_WIDTH = 32;
    parameter time CLK_PERIOD = 10ns;

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                                  clk;
    logic                                  rst_n;
    logic                                  vec_valid;
    logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] vec_data;
    logic                                  vec_last;
    logic                                  vec_ready;
    logic                                  stream_valid;
    logic [DATA_WIDTH-1:0]                 stream_data;
    logic                                  stream_last;
    logic                                  stream_ready;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    vec_to_stream #(
        .VECTOR_LEN(VECTOR_LEN),
        .DATA_WIDTH(DATA_WIDTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .vec_valid(vec_valid),
        .vec_data(vec_data),
        .vec_last(vec_last),
        .vec_ready(vec_ready),
        .stream_valid(stream_valid),
        .stream_data(stream_data),
        .stream_last(stream_last),
        .stream_ready(stream_ready)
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
        vec_valid = 0;
        vec_data = '0;
        vec_last = 0;
        stream_ready = 1;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);
    endtask

    // Send a vector
    task automatic send_vector(
        input logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] data,
        input logic last_flag
    );
        vec_valid = 1;
        vec_data = data;
        vec_last = last_flag;

        // Wait for module to accept (vec_ready should be high if buffer empty)
        @(posedge clk);
        wait(vec_ready);
        @(posedge clk);

        vec_valid = 0;
        vec_last = 0;
    endtask

    // Collect stream output
    task automatic collect_stream(
        output logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected_data,
        output int num_elements,
        output logic last_seen,
        input int max_cycles = 200
    );
        int count = 0;
        int cycle_count = 0;
        last_seen = 0;

        while (cycle_count < max_cycles) begin
            @(posedge clk);
            cycle_count++;

            if (stream_valid && stream_ready) begin
                collected_data[count] = stream_data;
                count++;

                if (stream_last) begin
                    last_seen = 1;
                    break;
                end

                if (count >= VECTOR_LEN) begin
                    break;
                end
            end
        end

        num_elements = count;
    endtask

    //=========================================================================
    // Test 1: Single Vector Serialization
    //=========================================================================
    task automatic test_single_vector();
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] test_vec;
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected;
        int num_collected;
        logic last_seen;
        int errors = 0;

        $display("\n=================================================");
        $display("Test 1: Single Vector Serialization");
        $display("=================================================");

        // Create test vector with incrementing pattern
        for (int i = 0; i < VECTOR_LEN; i++) begin
            test_vec[i] = 32'h1000 + i;
        end

        // Send vector with last flag
        fork
            send_vector(test_vec, 1'b1);
            collect_stream(collected, num_collected, last_seen, 200);
        join

        // Verify
        if (num_collected != VECTOR_LEN) begin
            $display("FAIL: Expected %0d elements, got %0d", VECTOR_LEN, num_collected);
            errors++;
        end

        if (!last_seen) begin
            $display("FAIL: stream_last not asserted");
            errors++;
        end

        for (int i = 0; i < num_collected; i++) begin
            if (collected[i] !== test_vec[i]) begin
                $display("FAIL: Element [%0d] mismatch: expected 0x%08x, got 0x%08x",
                         i, test_vec[i], collected[i]);
                errors++;
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - Single vector serialized correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Back-to-Back Vectors
    //=========================================================================
    task automatic test_back_to_back();
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] vec1, vec2;
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected1, collected2;
        int num_collected1, num_collected2;
        logic last_seen1, last_seen2;
        int errors = 0;

        $display("\n=================================================");
        $display("Test 2: Back-to-Back Vectors");
        $display("=================================================");

        // Create two test vectors
        for (int i = 0; i < VECTOR_LEN; i++) begin
            vec1[i] = 32'hAAAA0000 + i;
            vec2[i] = 32'hBBBB0000 + i;
        end

        // Send first vector (not last)
        fork
            send_vector(vec1, 1'b0);
            collect_stream(collected1, num_collected1, last_seen1, 200);
        join

        // Verify first vector
        if (num_collected1 != VECTOR_LEN) begin
            $display("FAIL: Vec1 - Expected %0d elements, got %0d", VECTOR_LEN, num_collected1);
            errors++;
        end

        if (last_seen1) begin
            $display("FAIL: Vec1 - stream_last should not be asserted");
            errors++;
        end

        for (int i = 0; i < num_collected1; i++) begin
            if (collected1[i] !== vec1[i]) begin
                $display("FAIL: Vec1[%0d] mismatch", i);
                errors++;
            end
        end

        // Send second vector (last)
        fork
            send_vector(vec2, 1'b1);
            collect_stream(collected2, num_collected2, last_seen2, 200);
        join

        // Verify second vector
        if (num_collected2 != VECTOR_LEN) begin
            $display("FAIL: Vec2 - Expected %0d elements, got %0d", VECTOR_LEN, num_collected2);
            errors++;
        end

        if (!last_seen2) begin
            $display("FAIL: Vec2 - stream_last not asserted");
            errors++;
        end

        for (int i = 0; i < num_collected2; i++) begin
            if (collected2[i] !== vec2[i]) begin
                $display("FAIL: Vec2[%0d] mismatch", i);
                errors++;
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - Back-to-back vectors serialized correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: Backpressure Handling
    //=========================================================================
    task automatic test_backpressure();
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] test_vec;
        int collected_count;
        int cycle_count;
        int errors;

        collected_count = 0;
        cycle_count = 0;
        errors = 0;

        $display("\n=================================================");
        $display("Test 3: Backpressure Handling");
        $display("=================================================");

        // Create test vector
        for (int i = 0; i < VECTOR_LEN; i++) begin
            test_vec[i] = 32'hCCCC0000 + i;
        end

        // Start with backpressure ready
        stream_ready = 1;

        // Send vector and collect with intermittent backpressure
        fork
            // Sender
            send_vector(test_vec, 1'b1);

            // Collector with backpressure
            begin
                while (collected_count < VECTOR_LEN && cycle_count < 300) begin
                    @(posedge clk);

                    // Apply backpressure every 3rd cycle
                    stream_ready = (cycle_count % 3 != 0);
                    cycle_count++;

                    if (stream_valid && stream_ready) begin
                        if (stream_data !== test_vec[collected_count]) begin
                            $display("FAIL: Element [%0d] mismatch with backpressure", collected_count);
                            errors++;
                        end
                        collected_count++;
                    end
                end
            end
        join

        stream_ready = 1;

        if (collected_count != VECTOR_LEN) begin
            $display("FAIL: Only collected %0d/%0d elements with backpressure",
                     collected_count, VECTOR_LEN);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 3 - Backpressure handled correctly");
            $display("  Took %0d cycles with backpressure", cycle_count);
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: vec_last Flag Propagation
    //=========================================================================
    task automatic test_vec_last_flag();
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] test_vec1, test_vec2;
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected1, collected2;
        int num_collected1, num_collected2;
        logic last_seen1, last_seen2;
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 4: vec_last Flag Propagation");
        $display("=================================================");

        // Create test vectors
        for (int i = 0; i < VECTOR_LEN; i++) begin
            test_vec1[i] = i;
            test_vec2[i] = i + 100;
        end

        // Test 1: Send with vec_last=0, stream_last should never assert
        $display("  Part 1: Testing vec_last=0");
        fork
            send_vector(test_vec1, 1'b0);
            collect_stream(collected1, num_collected1, last_seen1, 200);
        join

        if (num_collected1 != VECTOR_LEN) begin
            $display("FAIL: Part 1 - Expected %0d elements, got %0d", VECTOR_LEN, num_collected1);
            errors++;
        end

        if (last_seen1) begin
            $display("FAIL: Part 1 - stream_last should not be asserted when vec_last=0");
            errors++;
        end

        repeat(5) @(posedge clk);

        // Test 2: Send with vec_last=1, stream_last should assert on last element
        $display("  Part 2: Testing vec_last=1");
        fork
            send_vector(test_vec2, 1'b1);
            collect_stream(collected2, num_collected2, last_seen2, 200);
        join

        if (num_collected2 != VECTOR_LEN) begin
            $display("FAIL: Part 2 - Expected %0d elements, got %0d", VECTOR_LEN, num_collected2);
            errors++;
        end

        if (!last_seen2) begin
            $display("FAIL: Part 2 - stream_last should be asserted when vec_last=1");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 4 - vec_last propagated correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Reset Behavior
    //=========================================================================
    task automatic test_reset();
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] test_vec;
        logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] collected;
        int errors;
        int count;
        int num_collected;
        logic last_seen;

        errors = 0;
        count = 0;

        $display("\n=================================================");
        $display("Test 5: Reset Behavior");
        $display("=================================================");

        // Create test vector
        for (int i = 0; i < VECTOR_LEN; i++) begin
            test_vec[i] = 32'hDEAD0000 + i;
        end

        // Send vector and reset mid-stream
        fork
            send_vector(test_vec, 1'b1);
            begin
                // Let some elements stream out
                repeat(10) @(posedge clk);
                // Then abort by applying reset (will break out of the fork)
            end
        join_any
        disable fork;

        // Apply reset
        rst_n = 0;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        // Check that outputs are idle
        if (stream_valid) begin
            $display("FAIL: stream_valid asserted after reset");
            errors++;
        end

        if (!vec_ready) begin
            $display("FAIL: vec_ready not ready after reset");
            errors++;
        end

        // Verify can accept new vector after reset
        fork
            send_vector(test_vec, 1'b1);
            collect_stream(collected, num_collected, last_seen, 200);
        join

        if (num_collected != VECTOR_LEN) begin
            $display("FAIL: Only received %0d elements after reset", num_collected);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 5 - Reset behavior correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 5 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Main Test
    //=========================================================================
    initial begin
        $display("=================================================");
        $display("Vector-to-Stream Adapter Testbench");
        $display("=================================================");

        do_reset();

        // Run all tests
        test_single_vector();
        test_back_to_back();
        test_backpressure();
        test_vec_last_flag();
        test_reset();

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
