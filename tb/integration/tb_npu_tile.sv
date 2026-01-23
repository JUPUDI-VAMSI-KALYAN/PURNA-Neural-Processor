//-----------------------------------------------------------------------------
// File: tb_npu_tile.sv
// Description: Testbench for NPU Tile integration
//              Tests all operation modes and datapath integration
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_npu_tile;
    import npu_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int TILE_SIZE  = 64;
    parameter int DATA_WIDTH = 8;
    parameter int ACC_WIDTH  = 32;
    parameter int SRAM_DEPTH = 4096;

    // Clock period
    parameter time CLK_PERIOD = 10ns;

    // Operation modes
    localparam logic [2:0] MODE_MATMUL     = 3'b000;
    localparam logic [2:0] MODE_SOFTMAX    = 3'b001;
    localparam logic [2:0] MODE_RMSNORM    = 3'b010;
    localparam logic [2:0] MODE_ACTIVATION = 3'b011;
    localparam logic [2:0] MODE_RESIDUAL   = 3'b100;

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                        clk;
    logic                        rst_n;
    logic [2:0]                  op_mode;
    logic                        op_start;
    logic                        op_done;
    logic                        op_busy;
    logic [15:0]                 cfg_seq_len;
    logic [15:0]                 cfg_head_dim;
    logic [1:0]                  cfg_activation;
    logic                        cfg_accumulate;
    logic                        weight_valid;
    logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] weight_row;
    logic                        weight_ready;
    logic                        act_valid;
    logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] act_row;
    logic                        act_ready;
    logic                        result_valid;
    logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] result_row;
    logic                        result_ready;
    logic                        accum_write_en;
    logic [11:0]                 accum_addr;
    logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] accum_wdata;
    logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] accum_rdata;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    npu_tile #(
        .TILE_SIZE(TILE_SIZE),
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH(ACC_WIDTH),
        .SRAM_DEPTH(SRAM_DEPTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .op_mode(op_mode),
        .op_start(op_start),
        .op_done(op_done),
        .op_busy(op_busy),
        .cfg_seq_len(cfg_seq_len),
        .cfg_head_dim(cfg_head_dim),
        .cfg_activation(cfg_activation),
        .cfg_accumulate(cfg_accumulate),
        .weight_valid(weight_valid),
        .weight_row(weight_row),
        .weight_ready(weight_ready),
        .act_valid(act_valid),
        .act_row(act_row),
        .act_ready(act_ready),
        .result_valid(result_valid),
        .result_row(result_row),
        .result_ready(result_ready),
        .accum_write_en(accum_write_en),
        .accum_addr(accum_addr),
        .accum_wdata(accum_wdata),
        .accum_rdata(accum_rdata)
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
        op_mode = MODE_MATMUL;
        op_start = 0;
        cfg_seq_len = 64;
        cfg_head_dim = 64;
        cfg_activation = 2'b00;  // GELU
        cfg_accumulate = 0;
        weight_valid = 0;
        weight_row = '0;
        act_valid = 0;
        act_row = '0;
        result_ready = 1;
        accum_write_en = 0;
        accum_addr = '0;
        accum_wdata = '0;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);
    endtask

    // Send weight and activation rows
    task automatic send_data_row(
        input logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] w_data,
        input logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] a_data
    );
        @(posedge clk);
        weight_valid = 1;
        weight_row = w_data;
        act_valid = 1;
        act_row = a_data;

        wait(weight_ready && act_ready);
        @(posedge clk);
        weight_valid = 0;
        act_valid = 0;
    endtask

    // Wait for operation to complete
    task automatic wait_op_done(input int timeout_cycles = 1000);
        int count = 0;
        while (!op_done && count < timeout_cycles) begin
            @(posedge clk);
            count++;
        end
        if (!op_done) begin
            $display("ERROR: Operation timeout after %0d cycles", timeout_cycles);
            tests_failed++;
        end
    endtask

    // Start operation
    task automatic start_operation(input logic [2:0] mode);
        op_mode = mode;
        @(posedge clk);
        op_start = 1;
        @(posedge clk);
        op_start = 0;
    endtask

    //=========================================================================
    // Test 1: MatMul Mode
    //=========================================================================
    task automatic test_matmul();
        logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] w_row, a_row;

        $display("\n=================================================");
        $display("Test 1: MatMul Mode");
        $display("=================================================");

        // Configure
        cfg_accumulate = 0;

        // Create simple test pattern: weight[i] = i, act[i] = 1
        for (int i = 0; i < TILE_SIZE; i++) begin
            w_row[i] = i[DATA_WIDTH-1:0];
            a_row[i] = 8'd1;
        end

        // Start MatMul operation
        start_operation(MODE_MATMUL);

        // Send one row of data
        send_data_row(w_row, a_row);

        // Wait for completion
        wait_op_done(200);

        // Check result
        if (op_done) begin
            @(posedge clk);
            if (result_valid) begin
                $display("PASS: Test 1 - MatMul completed");
                $display("  Result[0] = %0d", result_row[0]);
                $display("  Result[63] = %0d", result_row[63]);
                tests_passed++;
            end else begin
                $display("FAIL: Test 1 - No valid result");
                tests_failed++;
            end
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Softmax Pipeline
    //=========================================================================
    task automatic test_softmax();
        logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] scores;

        $display("\n=================================================");
        $display("Test 2: Softmax Pipeline");
        $display("=================================================");

        // Configure
        cfg_seq_len = 16;  // Shorter sequence for test
        cfg_accumulate = 0;

        // Create attention scores (simple pattern)
        for (int i = 0; i < TILE_SIZE; i++) begin
            scores[i] = (i < 16) ? 8'd10 : 8'd0;
        end

        // Start Softmax operation
        start_operation(MODE_SOFTMAX);

        // Send score data
        send_data_row('0, scores);  // Weight not used in softmax

        // Wait for completion
        wait_op_done(500);

        // Check result
        if (op_done) begin
            @(posedge clk);
            if (result_valid) begin
                $display("PASS: Test 2 - Softmax completed");
                $display("  Probability[0] = %0d", result_row[0]);
                tests_passed++;
            end else begin
                $display("FAIL: Test 2 - No valid result");
                tests_failed++;
            end
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: FFN Pipeline (MatMul → Activation)
    //=========================================================================
    task automatic test_ffn_activation();
        logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] w_row, a_row;

        $display("\n=================================================");
        $display("Test 3: FFN Pipeline (Activation)");
        $display("=================================================");

        // Configure for GELU activation
        cfg_activation = 2'b00;  // GELU
        cfg_accumulate = 0;

        // Create test pattern
        for (int i = 0; i < TILE_SIZE; i++) begin
            w_row[i] = 8'd2;
            a_row[i] = 8'd2;
        end

        // First: MatMul
        start_operation(MODE_MATMUL);
        send_data_row(w_row, a_row);
        wait_op_done(200);

        if (op_done) begin
            $display("  MatMul stage completed");
        end

        repeat(5) @(posedge clk);

        // Second: Activation
        start_operation(MODE_ACTIVATION);

        // Activation operates on compute tile output
        // Just trigger the operation
        @(posedge clk);

        wait_op_done(300);

        // Check result
        if (op_done) begin
            @(posedge clk);
            if (result_valid) begin
                $display("PASS: Test 3 - FFN pipeline completed");
                $display("  Activated[0] = %0d", result_row[0]);
                tests_passed++;
            end else begin
                $display("FAIL: Test 3 - No valid result");
                tests_failed++;
            end
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: Full Attention (Q×K^T → Softmax → ×V)
    //=========================================================================
    task automatic test_full_attention();
        logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] q_row, k_row, v_row;

        $display("\n=================================================");
        $display("Test 4: Full Attention Flow");
        $display("=================================================");

        cfg_seq_len = 8;
        cfg_accumulate = 0;

        // Create Q, K, V patterns
        for (int i = 0; i < TILE_SIZE; i++) begin
            q_row[i] = (i < 8) ? 8'd5 : 8'd0;
            k_row[i] = (i < 8) ? 8'd3 : 8'd0;
            v_row[i] = (i < 8) ? 8'd7 : 8'd0;
        end

        // Step 1: Q × K^T
        $display("  Step 1: Q × K^T");
        start_operation(MODE_MATMUL);
        send_data_row(q_row, k_row);
        wait_op_done(200);

        if (op_done) begin
            $display("    Q×K^T completed");
        end
        repeat(5) @(posedge clk);

        // Step 2: Softmax
        $display("  Step 2: Softmax");
        start_operation(MODE_SOFTMAX);
        wait_op_done(500);

        if (op_done) begin
            $display("    Softmax completed");
        end
        repeat(5) @(posedge clk);

        // Step 3: Attn × V
        $display("  Step 3: Attn × V");
        start_operation(MODE_MATMUL);
        send_data_row('0, v_row);  // Use previous attention output
        wait_op_done(200);

        // Check final result
        if (op_done) begin
            @(posedge clk);
            if (result_valid) begin
                $display("PASS: Test 4 - Full attention completed");
                $display("  Output[0] = %0d", result_row[0]);
                tests_passed++;
            end else begin
                $display("FAIL: Test 4 - No valid result");
                tests_failed++;
            end
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Residual Add
    //=========================================================================
    task automatic test_residual_add();
        logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] data_row;
        logic [TILE_SIZE-1:0][ACC_WIDTH-1:0] residual_data;

        $display("\n=================================================");
        $display("Test 5: Residual Add");
        $display("=================================================");

        cfg_accumulate = 0;

        // Prepare residual data in accumulator buffer
        for (int i = 0; i < TILE_SIZE; i++) begin
            residual_data[i] = 32'd100;
        end

        // Write to accumulator buffer
        @(posedge clk);
        accum_write_en = 1;
        accum_addr = 12'd0;
        accum_wdata = residual_data;
        @(posedge clk);
        accum_write_en = 0;

        repeat(3) @(posedge clk);

        // Create new data
        for (int i = 0; i < TILE_SIZE; i++) begin
            data_row[i] = 8'd10;
        end

        // Run MatMul first
        start_operation(MODE_MATMUL);
        send_data_row(data_row, data_row);
        wait_op_done(200);

        repeat(5) @(posedge clk);

        // Now apply residual mode (requantization + add)
        start_operation(MODE_RESIDUAL);
        wait_op_done(300);

        // Check result
        if (op_done) begin
            @(posedge clk);
            if (result_valid) begin
                $display("PASS: Test 5 - Residual add completed");
                $display("  Result[0] = %0d", result_row[0]);
                tests_passed++;
            end else begin
                $display("FAIL: Test 5 - No valid result");
                tests_failed++;
            end
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 6: Mode Switching
    //=========================================================================
    task automatic test_mode_switching();
        logic [TILE_SIZE-1:0][DATA_WIDTH-1:0] test_data;
        logic [2:0] test_modes[4];
        int mode_count;

        $display("\n=================================================");
        $display("Test 6: Mode Switching");
        $display("=================================================");

        cfg_accumulate = 0;
        mode_count = 0;

        // Create test data
        for (int i = 0; i < TILE_SIZE; i++) begin
            test_data[i] = 8'd3;
        end

        // Test switching between modes
        test_modes[0] = MODE_MATMUL;
        test_modes[1] = MODE_ACTIVATION;
        test_modes[2] = MODE_MATMUL;
        test_modes[3] = MODE_RMSNORM;

        for (int idx = 0; idx < 4; idx++) begin
            $display("  Testing mode %0d", test_modes[idx]);

            start_operation(test_modes[idx]);

            if (test_modes[idx] == MODE_MATMUL) begin
                send_data_row(test_data, test_data);
            end

            wait_op_done(300);

            if (op_done) begin
                mode_count++;
                $display("    Mode %0d completed", test_modes[idx]);
            end

            repeat(5) @(posedge clk);
        end

        if (mode_count == 4) begin
            $display("PASS: Test 6 - All mode switches successful");
            tests_passed++;
        end else begin
            $display("FAIL: Test 6 - Only %0d/4 modes completed", mode_count);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Main Test
    //=========================================================================
    initial begin
        $display("=================================================");
        $display("NPU Tile Integration Testbench");
        $display("=================================================");

        do_reset();

        // Run all tests
        test_matmul();
        test_softmax();
        test_ffn_activation();
        test_full_attention();
        test_residual_add();
        test_mode_switching();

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
