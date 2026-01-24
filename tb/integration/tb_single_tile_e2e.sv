//-----------------------------------------------------------------------------
// File: tb_single_tile_e2e.sv
// Description: End-to-End Single Tile Validation Testbench
//              Tests all operation modes with real compute pipeline
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_single_tile_e2e
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int TILE_SIZE = 64;
    localparam int DATA_WIDTH = 8;
    localparam int ACC_WIDTH = 32;
    localparam int SRAM_DEPTH = 4096;
    localparam int CLK_PERIOD = 10;  // 100 MHz

    //=========================================================================
    // Signals
    //=========================================================================
    logic                          clk;
    logic                          rst_n;

    // Control
    logic [3:0]                    op_mode;
    logic                          op_start;
    logic                          op_done;
    logic                          op_busy;

    // Configuration
    logic [15:0]                   cfg_seq_len;
    logic [15:0]                   cfg_head_dim;
    logic [1:0]                    cfg_activation;
    logic                          cfg_accumulate;

    // Weight input streaming
    logic                          weight_valid;
    logic [TILE_SIZE-1:0][7:0]     weight_row;
    logic                          weight_ready;

    // Activation input streaming
    logic                          act_valid;
    logic [TILE_SIZE-1:0][7:0]     act_row;
    logic                          act_ready;

    // Result output streaming
    logic                          result_valid;
    logic [TILE_SIZE-1:0][7:0]     result_row;
    logic                          result_ready;

    // Accumulator interface (tie off for now)
    logic                          accum_write_en;
    logic [11:0]                   accum_addr;
    logic [ACC_WIDTH-1:0]          accum_wdata;
    logic [ACC_WIDTH-1:0]          accum_rdata;

    // Test control
    int test_num = 0;
    int errors = 0;

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    npu_tile #(
        .TILE_SIZE  (TILE_SIZE),
        .DATA_WIDTH (DATA_WIDTH),
        .ACC_WIDTH  (ACC_WIDTH),
        .SRAM_DEPTH (SRAM_DEPTH)
    ) dut (
        .clk                (clk),
        .rst_n              (rst_n),
        .op_mode            (op_mode),
        .op_start           (op_start),
        .op_done            (op_done),
        .op_busy            (op_busy),
        .cfg_seq_len        (cfg_seq_len),
        .cfg_head_dim       (cfg_head_dim),
        .cfg_activation     (cfg_activation),
        .cfg_accumulate     (cfg_accumulate),
        .weight_valid       (weight_valid),
        .weight_row         (weight_row),
        .weight_ready       (weight_ready),
        .act_valid          (act_valid),
        .act_row            (act_row),
        .act_ready          (act_ready),
        .result_valid       (result_valid),
        .result_row         (result_row),
        .result_ready       (result_ready),
        .accum_write_en     (accum_write_en),
        .accum_addr         (accum_addr),
        .accum_wdata        (accum_wdata),
        .accum_rdata        (accum_rdata)
    );

    //=========================================================================
    // Helper Tasks
    //=========================================================================

    // Feed identity matrix as weights (for simple matmul test)
    task automatic feed_identity_weights();
        integer i, j;
        $display("  Feeding identity weight matrix...");

        for (i = 0; i < TILE_SIZE; i++) begin
            // Wait for ready
            wait(weight_ready);

            // Create identity row: 1 at position i, 0 elsewhere
            for (j = 0; j < TILE_SIZE; j++) begin
                if (j == i)
                    weight_row[j] = 8'd1;
                else
                    weight_row[j] = 8'd0;
            end

            weight_valid = 1'b1;
            @(posedge clk);
            weight_valid = 1'b0;
        end
        $display("  Identity weights fed successfully");
    endtask

    // Feed sequential activations (simple test pattern)
    task automatic feed_sequential_activations();
        integer i, j;
        $display("  Feeding sequential activation matrix...");

        for (i = 0; i < TILE_SIZE; i++) begin
            // Wait for ready
            wait(act_ready);

            // Create row with values [i*64, i*64+1, ..., i*64+63]
            for (j = 0; j < TILE_SIZE; j++) begin
                act_row[j] = (i * TILE_SIZE + j) % 256;
            end

            act_valid = 1'b1;
            @(posedge clk);
            act_valid = 1'b0;
        end
        $display("  Sequential activations fed successfully");
    endtask

    // Feed uniform scores for softmax (all same value)
    task automatic feed_uniform_scores(input logic [7:0] value);
        integer i, j;
        $display("  Feeding uniform scores (value=%0d)...", value);

        for (i = 0; i < TILE_SIZE; i++) begin
            // Wait for ready
            wait(act_ready);

            // All elements same value
            for (j = 0; j < TILE_SIZE; j++) begin
                act_row[j] = value;
            end

            act_valid = 1'b1;
            @(posedge clk);
            act_valid = 1'b0;
        end
        $display("  Uniform scores fed successfully");
    endtask

    // Check matmul results (should be identity * sequential = sequential)
    task automatic check_matmul_results();
        integer i, j;
        logic [7:0] expected_val;
        logic [TILE_SIZE-1:0][7:0] captured_row;
        integer wait_cycles = 0;

        $display("  Checking matmul results...");

        for (i = 0; i < TILE_SIZE; i++) begin
            // Wait for valid result with timeout
            wait_cycles = 0;
            while (!result_valid && wait_cycles < 5000) begin
                @(posedge clk);
                wait_cycles++;
                if (wait_cycles % 1000 == 0) begin
                    $display("    [Row %0d wait %0d] result_valid=%b, tile_state=%0d, output_row_count=%0d",
                             i, wait_cycles, result_valid, dut.state, dut.output_row_count);
                end
            end

            if (!result_valid) begin
                $display("    ERROR: Timeout waiting for result row %0d", i);
                errors++;
                return;
            end

            captured_row = result_row;
            $display("    Row %0d received: [0]=%0d [1]=%0d [63]=%0d (DUT count=%0d)",
                     i, captured_row[0], captured_row[1], captured_row[63], dut.output_row_count);

            result_ready = 1'b1;
            @(posedge clk);
            result_ready = 1'b0;

            // For identity matrix multiplication, output should match input
            for (j = 0; j < TILE_SIZE; j++) begin
                expected_val = (i * TILE_SIZE + j) % 256;
                if (captured_row[j] != expected_val) begin
                    if (j < 3 || j == 63) begin  // Only print first few and last
                        $display("    MISMATCH at [%0d][%0d]: expected=%0d, got=%0d",
                                 i, j, expected_val, captured_row[j]);
                    end
                    errors++;
                end
            end
        end

        if (errors == 0)
            $display("  Matmul results PASSED");
        else
            $display("  Matmul results FAILED with %0d errors", errors);
    endtask

    // Check softmax results (uniform input should give equal probabilities)
    task automatic check_softmax_results();
        integer i, j;
        logic [7:0] first_val;
        logic [TILE_SIZE-1:0][7:0] captured_row;

        $display("  Checking softmax results...");

        for (i = 0; i < TILE_SIZE; i++) begin
            // Wait for valid result
            wait(result_valid);
            captured_row = result_row;
            result_ready = 1'b1;
            @(posedge clk);
            result_ready = 1'b0;

            // For uniform inputs, all softmax outputs should be equal
            first_val = captured_row[0];
            for (j = 1; j < TILE_SIZE; j++) begin
                // Allow small tolerance for quantization
                if (captured_row[j] > first_val + 2 || captured_row[j] < first_val - 2) begin
                    $display("    MISMATCH at [%0d][%0d]: first=%0d, current=%0d",
                             i, j, first_val, captured_row[j]);
                    errors++;
                end
            end
        end

        if (errors == 0)
            $display("  Softmax results PASSED (uniform distribution verified)");
        else
            $display("  Softmax results FAILED with %0d errors", errors);
    endtask

    // Wait for operation to complete
    task automatic wait_for_done();
        integer timeout_cycles = 10000;
        integer cycle_count = 0;

        while (!op_done && cycle_count < timeout_cycles) begin
            @(posedge clk);
            cycle_count++;

            // Debug output every 500 cycles
            if (cycle_count % 500 == 0) begin
                $display("  [Cycle %0d] State=%0d, busy=%b, done=%b, compute_start=%b, compute_done=%b",
                         cycle_count, dut.state, op_busy, op_done,
                         dut.compute_start, dut.compute_done);
                $display("           weight_wr_cnt=%0d, act_wr_cnt=%0d, result_valid=%b, out_row_cnt=%0d, res_buf_wr=%0d",
                         dut.weight_wr_count, dut.act_wr_count, result_valid, dut.output_row_count, dut.result_buf_wr_addr);
                $display("           compute_tile: state=%0d, busy=%b",
                         dut.u_compute.state, dut.u_compute.busy);
            end
        end

        if (cycle_count >= timeout_cycles) begin
            $display("  ERROR: Operation timeout after %0d cycles", timeout_cycles);
            $display("  Final state: tile_state=%0d, compute_state=%0d", dut.state, dut.u_compute.state);
            $display("           weight_wr=%0d, act_wr=%0d, compute_done=%b",
                     dut.weight_wr_count, dut.act_wr_count, dut.compute_done);
            errors++;
        end else begin
            $display("  Operation completed in %0d cycles", cycle_count);
        end
    endtask

    //=========================================================================
    // Test Cases
    //=========================================================================

    // Test 1: Matmul with Identity Matrix
    task automatic test_matmul_identity();
        $display("\n=== Test 1: Matmul with Identity Matrix ===");
        test_num++;

        // Configure for matmul
        op_mode = OP_MATMUL;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;
        cfg_accumulate = 1'b0;

        // Fork parallel threads: feed inputs and check outputs
        fork
            begin
                // Start operation
                op_start = 1'b1;
                @(posedge clk);
                op_start = 1'b0;

                // Wait for operation to start requesting data
                repeat(5) @(posedge clk);

                // Feed identity weights and sequential activations
                feed_identity_weights();
                feed_sequential_activations();
            end

            begin
                // Wait for results to be valid
                wait(result_valid);
                check_matmul_results();
            end

            begin
                // Timeout watchdog
                wait_for_done();
            end
        join

        $display("Test 1 completed\n");
    endtask

    // Test 2: Softmax with Uniform Scores
    task automatic test_softmax_uniform();
        $display("\n=== Test 2: Softmax with Uniform Scores ===");
        test_num++;

        // Configure for softmax
        op_mode = OP_SOFTMAX;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;

        // Fork parallel threads
        fork
            begin
                // Start operation
                op_start = 1'b1;
                @(posedge clk);
                op_start = 1'b0;

                // Wait for operation to start requesting data
                repeat(5) @(posedge clk);

                // Feed uniform scores (value = 100)
                feed_uniform_scores(8'd100);
            end

            begin
                // Wait for results to be valid
                wait(result_valid);
                check_softmax_results();
            end

            begin
                // Timeout watchdog
                wait_for_done();
            end
        join

        $display("Test 2 completed\n");
    endtask

    // Test 3: RMSNorm (Basic Operation Check)
    task automatic test_rmsnorm_basic();
        $display("\n=== Test 3: RMSNorm Basic Operation ===");
        test_num++;

        // Configure for rmsnorm
        op_mode = OP_RMSNORM;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;

        // Fork parallel threads
        fork
            begin
                // Start operation
                op_start = 1'b1;
                @(posedge clk);
                op_start = 1'b0;

                // Wait for operation to start requesting data
                repeat(5) @(posedge clk);

                // Feed constant values
                feed_uniform_scores(8'd50);
            end

            begin
                // Wait for results and just verify completion (don't check values in detail)
                wait(result_valid);
                $display("  RMSNorm produced outputs (basic functional check passed)");
                result_ready = 1'b1;
                repeat(TILE_SIZE) @(posedge clk);
                result_ready = 1'b0;
            end

            begin
                // Timeout watchdog
                wait_for_done();
            end
        join

        $display("Test 3 completed\n");
    endtask

    // Test 4: FSM State Transitions
    task automatic test_fsm_transitions();
        $display("\n=== Test 4: FSM State Transitions ===");
        test_num++;

        // Test op_busy signal behavior
        op_mode = OP_MATMUL;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;

        if (op_busy) begin
            $display("  ERROR: op_busy should be 0 in IDLE state");
            errors++;
        end

        // Start operation
        op_start = 1'b1;
        @(posedge clk);
        op_start = 1'b0;
        @(posedge clk);

        if (!op_busy) begin
            $display("  ERROR: op_busy should be 1 after op_start");
            errors++;
        end else begin
            $display("  FSM correctly entered BUSY state");
        end

        // Wait for completion (with timeout)
        fork
            begin
                // Feed minimal data to allow operation to proceed
                repeat(5) @(posedge clk);
                feed_identity_weights();
                feed_sequential_activations();

                // Sink results
                result_ready = 1'b1;
                wait(!op_busy);
            end

            begin
                wait_for_done();
            end
        join

        @(posedge clk);
        if (op_busy) begin
            $display("  ERROR: op_busy should be 0 after op_done");
            errors++;
        end else begin
            $display("  FSM correctly returned to IDLE state");
        end

        $display("Test 4 completed\n");
    endtask

    //=========================================================================
    // Main Test Sequence
    //=========================================================================
    initial begin
        // Initialize signals
        rst_n = 0;
        op_mode = 4'b0000;
        op_start = 0;
        cfg_seq_len = 0;
        cfg_head_dim = 0;
        cfg_activation = 2'b00;
        cfg_accumulate = 0;
        weight_valid = 0;
        weight_row = '0;
        act_valid = 0;
        act_row = '0;
        result_ready = 0;
        accum_write_en = 0;
        accum_addr = 0;
        accum_wdata = 0;

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n========================================");
        $display("Single Tile End-to-End Validation");
        $display("========================================");

        // Run tests
        test_matmul_identity();
        repeat(20) @(posedge clk);

        test_softmax_uniform();
        repeat(20) @(posedge clk);

        test_rmsnorm_basic();
        repeat(20) @(posedge clk);

        test_fsm_transitions();
        repeat(20) @(posedge clk);

        // Summary
        $display("\n========================================");
        $display("Test Summary");
        $display("========================================");
        $display("Tests run: %0d", test_num);
        $display("Errors: %0d", errors);

        if (errors == 0) begin
            $display("*** ALL TESTS PASSED ***");
        end else begin
            $display("*** SOME TESTS FAILED ***");
        end

        $display("\n");
        $finish;
    end

    // Timeout watchdog
    initial begin
        #100000000;  // 100ms timeout
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule
