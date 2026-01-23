//-----------------------------------------------------------------------------
// File: tb_cmd_decoder.sv
// Description: Testbench for Command Decoder
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_cmd_decoder
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int NUM_TILES = 4;
    parameter int CLK_PERIOD = 10;  // 10ns = 100MHz

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                      clk;
    logic                      rst_n;

    // Command input
    logic                      cmd_valid;
    logic [31:0]               cmd_data;
    logic                      cmd_ready;

    // Tile control outputs
    logic [NUM_TILES-1:0]      tile_start;
    logic [2:0]                tile_op_mode;
    logic [1:0]                tile_activation;
    logic                      tile_accumulate;

    // DMA control outputs
    logic                      dma_start;
    logic                      dma_direction;
    logic [19:0]               dma_length;

    // Configuration outputs
    logic                      cfg_valid;
    logic [7:0]                cfg_addr;
    logic [19:0]               cfg_data;

    // Status inputs
    logic [NUM_TILES-1:0]      tile_done;
    logic                      dma_done;

    // Sync/fence
    logic                      sync_req;
    logic                      sync_ack;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    cmd_decoder #(
        .NUM_TILES(NUM_TILES)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .cmd_valid(cmd_valid),
        .cmd_data(cmd_data),
        .cmd_ready(cmd_ready),
        .tile_start(tile_start),
        .tile_op_mode(tile_op_mode),
        .tile_activation(tile_activation),
        .tile_accumulate(tile_accumulate),
        .dma_start(dma_start),
        .dma_direction(dma_direction),
        .dma_length(dma_length),
        .cfg_valid(cfg_valid),
        .cfg_addr(cfg_addr),
        .cfg_data(cfg_data),
        .tile_done(tile_done),
        .dma_done(dma_done),
        .sync_req(sync_req),
        .sync_ack(sync_ack)
    );

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=========================================================================
    // Test Status
    //=========================================================================
    int tests_passed = 0;
    int tests_failed = 0;

    //=========================================================================
    // Opcode Definitions (matching RTL)
    //=========================================================================
    localparam logic [3:0] OP_NOP      = 4'h0;
    localparam logic [3:0] OP_MATMUL   = 4'h1;
    localparam logic [3:0] OP_SOFTMAX  = 4'h2;
    localparam logic [3:0] OP_RMSNORM  = 4'h3;
    localparam logic [3:0] OP_ACTIVATE = 4'h4;
    localparam logic [3:0] OP_DMA_RD   = 4'h5;
    localparam logic [3:0] OP_DMA_WR   = 4'h6;
    localparam logic [3:0] OP_SYNC     = 4'h7;
    localparam logic [3:0] OP_CONFIG   = 4'h8;
    localparam logic [3:0] OP_FENCE    = 4'h9;

    //=========================================================================
    // Helper Tasks
    //=========================================================================
    task automatic send_command(
        input logic [3:0]  opcode,
        input logic [1:0]  tile_sel,
        input logic [2:0]  mode,
        input logic [2:0]  flags,
        input logic [19:0] immediate
    );
        // Wait for ready
        while (!cmd_ready) @(posedge clk);

        // Set command data and valid
        cmd_data = {opcode, tile_sel, mode, flags, immediate};
        cmd_valid = 1;

        // Wait for handshake
        @(posedge clk);

        // Clear valid
        cmd_valid = 0;
    endtask

    //=========================================================================
    // Main Test Sequence
    //=========================================================================
    initial begin
        $display("\n=================================================");
        $display("Command Decoder Testbench");
        $display("=================================================");

        // Initialize
        rst_n = 0;
        cmd_valid = 0;
        cmd_data = '0;
        tile_done = '0;
        dma_done = 1'b1;
        sync_ack = 1'b0;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        // Run tests
        test_nop_decode();
        test_matmul_command();
        test_all_tiles_broadcast();
        test_dma_commands();
        test_fence_operation();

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
    // Test 1: NOP Decode
    //=========================================================================
    task automatic test_nop_decode();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 1: NOP Decode");
        $display("=================================================");

        // Send NOP command
        send_command(OP_NOP, 2'b00, 3'b000, 3'b000, 20'h0);

        // Verify no side effects
        @(posedge clk);
        if (tile_start != '0) begin
            $display("FAIL: tile_start should be 0, got %b", tile_start);
            errors++;
        end

        if (dma_start != 1'b0) begin
            $display("FAIL: dma_start should be 0");
            errors++;
        end

        if (cfg_valid != 1'b0) begin
            $display("FAIL: cfg_valid should be 0");
            errors++;
        end

        // Verify ready re-asserts
        if (!cmd_ready) begin
            $display("FAIL: cmd_ready should be high after NOP");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - NOP decode correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: MatMul Command
    //=========================================================================
    task automatic test_matmul_command();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 2: MatMul Command");
        $display("=================================================");

        // Send MATMUL to tile 0 with mode=101, accumulate=1
        send_command(OP_MATMUL, 2'b00, 3'b101, 3'b100, 20'h0);

        // Check tile_start[0] pulses
        @(posedge clk);
        if (tile_start[0] != 1'b1) begin
            $display("FAIL: tile_start[0] should be high");
            errors++;
        end

        if (tile_start[3:1] != 3'b000) begin
            $display("FAIL: Other tile_start bits should be low");
            errors++;
        end

        // Verify op_mode
        if (tile_op_mode != 3'b101) begin
            $display("FAIL: tile_op_mode should be 101, got %b", tile_op_mode);
            errors++;
        end

        // Verify accumulate flag
        if (tile_accumulate != 1'b1) begin
            $display("FAIL: tile_accumulate should be 1");
            errors++;
        end

        // tile_start should clear next cycle
        @(posedge clk);
        if (tile_start != '0) begin
            $display("FAIL: tile_start should clear after one cycle");
            errors++;
        end

        // Decoder should be waiting for tile_done
        if (cmd_ready) begin
            $display("FAIL: cmd_ready should be low while waiting for tile");
            errors++;
        end

        // Signal tile done
        tile_done[0] = 1'b1;
        @(posedge clk);
        @(posedge clk);
        tile_done[0] = 1'b0;

        // Verify ready re-asserts
        if (!cmd_ready) begin
            $display("FAIL: cmd_ready should be high after tile done");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - MatMul command correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: All-Tiles Broadcast
    //=========================================================================
    task automatic test_all_tiles_broadcast();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 3: All-Tiles Broadcast");
        $display("=================================================");

        // Send SOFTMAX to all tiles (tile_sel = 11)
        send_command(OP_SOFTMAX, 2'b11, 3'b010, 3'b001, 20'h0);

        // Check all tile_start bits set
        @(posedge clk);
        if (tile_start != 4'b1111) begin
            $display("FAIL: tile_start should be 1111, got %b", tile_start);
            errors++;
        end

        // Verify op_mode
        if (tile_op_mode != 3'b010) begin
            $display("FAIL: tile_op_mode should be 010, got %b", tile_op_mode);
            errors++;
        end

        // tile_start should clear
        @(posedge clk);
        if (tile_start != '0) begin
            $display("FAIL: tile_start should clear");
            errors++;
        end

        // Signal all tiles done
        tile_done = 4'b1111;
        @(posedge clk);
        @(posedge clk);
        tile_done = '0;

        // Verify ready
        if (!cmd_ready) begin
            $display("FAIL: cmd_ready should be high after all tiles done");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 3 - All-tiles broadcast correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: DMA Commands
    //=========================================================================
    task automatic test_dma_commands();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 4: DMA Commands");
        $display("=================================================");

        // Test DMA_RD (DRAM→SRAM)
        dma_done = 1'b0;
        send_command(OP_DMA_RD, 2'b00, 3'b000, 3'b000, 20'h12345);

        @(posedge clk);
        if (dma_start != 1'b1) begin
            $display("FAIL: dma_start should be high for DMA_RD");
            errors++;
        end

        if (dma_direction != 1'b0) begin
            $display("FAIL: dma_direction should be 0 for DMA_RD");
            errors++;
        end

        if (dma_length != 20'h12345) begin
            $display("FAIL: dma_length should be 12345, got %h", dma_length);
            errors++;
        end

        // dma_start should clear
        @(posedge clk);
        if (dma_start != 1'b0) begin
            $display("FAIL: dma_start should clear");
            errors++;
        end

        // Complete DMA
        dma_done = 1'b1;
        @(posedge clk);
        @(posedge clk);

        // Test DMA_WR (SRAM→DRAM)
        dma_done = 1'b0;
        send_command(OP_DMA_WR, 2'b00, 3'b000, 3'b000, 20'h67890);

        @(posedge clk);
        if (dma_start != 1'b1) begin
            $display("FAIL: dma_start should be high for DMA_WR");
            errors++;
        end

        if (dma_direction != 1'b1) begin
            $display("FAIL: dma_direction should be 1 for DMA_WR");
            errors++;
        end

        if (dma_length != 20'h67890) begin
            $display("FAIL: dma_length should be 67890, got %h", dma_length);
            errors++;
        end

        // Complete DMA
        dma_done = 1'b1;
        @(posedge clk);
        @(posedge clk);

        if (errors == 0) begin
            $display("PASS: Test 4 - DMA commands correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Fence Operation
    //=========================================================================
    task automatic test_fence_operation();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 5: Fence Operation");
        $display("=================================================");

        // Set tile 2 as busy (simulating background operation)
        tile_done = '0;
        tile_done[0] = 1'b1;
        tile_done[1] = 1'b1;
        tile_done[3] = 1'b1;
        // tile[2] = 0 (busy)
        dma_done = 1'b1;

        // Send FENCE command
        send_command(OP_FENCE, 2'b00, 3'b000, 3'b000, 20'h0);

        // Decoder should be waiting for all tiles
        @(posedge clk);
        @(posedge clk);

        // Verify decoder is waiting
        if (cmd_ready) begin
            $display("FAIL: cmd_ready should be low during FENCE wait");
            errors++;
        end

        // Signal all tiles done
        tile_done = '1;
        @(posedge clk);
        @(posedge clk);

        // Verify decoder returns to IDLE
        if (!cmd_ready) begin
            $display("FAIL: cmd_ready should be high after FENCE completes");
            errors++;
        end

        // Test FENCE with all tiles already done (should complete immediately)
        send_command(OP_FENCE, 2'b00, 3'b000, 3'b000, 20'h0);

        @(posedge clk);

        // Should return to IDLE immediately
        if (!cmd_ready) begin
            $display("FAIL: cmd_ready should be high immediately when all tiles done");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 5 - Fence operation correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 5 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    // Timeout watchdog
    initial begin
        repeat(10000) @(posedge clk);
        $display("\n*** TESTBENCH TIMEOUT ***\n");
        $finish;
    end

endmodule
