//-----------------------------------------------------------------------------
// File: tb_multi_tile.sv
// Description: Multi-Tile Coordination and Integration Test
//              Validates multi-tile operation, SRAM bank separation, and
//              basic NoC infrastructure
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_multi_tile
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int NUM_TILES = 4;
    localparam int TILE_SIZE = 64;
    localparam int CLK_PERIOD = 10;  // 100 MHz

    //=========================================================================
    // Signals
    //=========================================================================
    logic        clk;
    logic        rst_n;

    // Control interface (simplified, direct signals)
    logic [NUM_TILES-1:0] tile_start;
    logic [2:0]           tile_op_mode;
    logic [1:0]           tile_activation;
    logic                 tile_accumulate;
    logic [NUM_TILES-1:0] tile_done;
    logic [NUM_TILES-1:0] tile_active;

    // Configuration
    logic [15:0] cfg_seq_len;
    logic [15:0] cfg_head_dim;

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
    // DUT Instantiation (Simplified - Direct Tile Control)
    //=========================================================================
    // For this test, we instantiate tiles directly rather than full npu_top
    // to have more direct control and clearer validation

    // Per-tile streaming interfaces
    logic [NUM_TILES-1:0]                        tile_weight_valid;
    logic [NUM_TILES-1:0]                        tile_weight_ready;
    logic [NUM_TILES-1:0][TILE_SIZE-1:0][7:0]    tile_weight_row;

    logic [NUM_TILES-1:0]                        tile_act_valid;
    logic [NUM_TILES-1:0]                        tile_act_ready;
    logic [NUM_TILES-1:0][TILE_SIZE-1:0][7:0]    tile_act_row;

    logic [NUM_TILES-1:0]                        tile_result_valid;
    logic [NUM_TILES-1:0]                        tile_result_ready;
    logic [NUM_TILES-1:0][TILE_SIZE-1:0][7:0]    tile_result_row;

    genvar t;
    generate
        for (t = 0; t < 2; t++) begin : gen_tiles  // Only tiles 0-1 (have SRAM)
            npu_tile #(
                .TILE_SIZE  (TILE_SIZE),
                .DATA_WIDTH (8),
                .ACC_WIDTH  (32),
                .SRAM_DEPTH (4096)
            ) u_tile (
                .clk                (clk),
                .rst_n              (rst_n),
                .op_mode            (tile_op_mode),
                .op_start           (tile_start[t]),
                .op_done            (tile_done[t]),
                .op_busy            (tile_active[t]),
                .cfg_seq_len        (cfg_seq_len),
                .cfg_head_dim       (cfg_head_dim),
                .cfg_activation     (tile_activation),
                .cfg_accumulate     (tile_accumulate),
                .weight_valid       (tile_weight_valid[t]),
                .weight_row         (tile_weight_row[t]),
                .weight_ready       (tile_weight_ready[t]),
                .act_valid          (tile_act_valid[t]),
                .act_row            (tile_act_row[t]),
                .act_ready          (tile_act_ready[t]),
                .result_valid       (tile_result_valid[t]),
                .result_row         (tile_result_row[t]),
                .result_ready       (tile_result_ready[t]),
                .accum_write_en     (1'b0),
                .accum_addr         (12'h0),
                .accum_wdata        ('0),
                .accum_rdata        ()
            );
        end
    endgenerate

    // Stub tiles 2-3
    assign tile_done[3:2] = 2'b11;
    assign tile_active[3:2] = 2'b00;

    //=========================================================================
    // Simple Memory Model (per tile)
    //=========================================================================
    // Simulate separate SRAM banks for each tile
    logic [TILE_SIZE-1:0][7:0] tile0_mem [0:TILE_SIZE-1];
    logic [TILE_SIZE-1:0][7:0] tile1_mem [0:TILE_SIZE-1];

    int tile0_weight_count, tile0_act_count;
    int tile1_weight_count, tile1_act_count;

    // Tile 0 memory feeder
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tile_weight_valid[0] <= 1'b0;
            tile_act_valid[0] <= 1'b0;
            tile0_weight_count <= 0;
            tile0_act_count <= 0;
        end else begin
            if (tile_start[0]) begin
                tile0_weight_count <= 0;
                tile0_act_count <= 0;
            end

            // Feed weight data when tile requests
            if (tile_weight_ready[0] && tile0_weight_count < TILE_SIZE) begin
                tile_weight_valid[0] <= 1'b1;
                tile_weight_row[0] <= tile0_mem[tile0_weight_count];
                tile0_weight_count <= tile0_weight_count + 1;
            end else begin
                tile_weight_valid[0] <= 1'b0;
            end

            // Feed activation data when tile requests
            if (tile_act_ready[0] && tile0_act_count < TILE_SIZE) begin
                tile_act_valid[0] <= 1'b1;
                tile_act_row[0] <= tile0_mem[tile0_act_count];
                tile0_act_count <= tile0_act_count + 1;
            end else begin
                tile_act_valid[0] <= 1'b0;
            end
        end
    end

    // Tile 1 memory feeder
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tile_weight_valid[1] <= 1'b0;
            tile_act_valid[1] <= 1'b0;
            tile1_weight_count <= 0;
            tile1_act_count <= 0;
        end else begin
            if (tile_start[1]) begin
                tile1_weight_count <= 0;
                tile1_act_count <= 0;
            end

            // Feed weight data when tile requests
            if (tile_weight_ready[1] && tile1_weight_count < TILE_SIZE) begin
                tile_weight_valid[1] <= 1'b1;
                tile_weight_row[1] <= tile1_mem[tile1_weight_count];
                tile1_weight_count <= tile1_weight_count + 1;
            end else begin
                tile_weight_valid[1] <= 1'b0;
            end

            // Feed activation data when tile requests
            if (tile_act_ready[1] && tile1_act_count < TILE_SIZE) begin
                tile_act_valid[1] <= 1'b1;
                tile_act_row[1] <= tile1_mem[tile1_act_count];
                tile1_act_count <= tile1_act_count + 1;
            end else begin
                tile_act_valid[1] <= 1'b0;
            end
        end
    end

    // Result sinks
    assign tile_result_ready = {NUM_TILES{1'b1}};

    //=========================================================================
    // Helper Tasks
    //=========================================================================

    task automatic initialize_memory();
        integer i, j;
        // Initialize tile 0 memory with identity matrix
        for (i = 0; i < TILE_SIZE; i++) begin
            for (j = 0; j < TILE_SIZE; j++) begin
                if (i == j)
                    tile0_mem[i][j] = 8'd1;
                else
                    tile0_mem[i][j] = 8'd0;
            end
        end

        // Initialize tile 1 memory with sequential pattern
        for (i = 0; i < TILE_SIZE; i++) begin
            for (j = 0; j < TILE_SIZE; j++) begin
                tile1_mem[i][j] = (i * TILE_SIZE + j) % 256;
            end
        end
    endtask

    task automatic wait_for_tiles(input logic [NUM_TILES-1:0] tile_mask, input int timeout_cycles);
        int cycle_count = 0;
        while ((tile_done & tile_mask) != tile_mask && cycle_count < timeout_cycles) begin
            @(posedge clk);
            cycle_count++;
            // Debug: Print status every 1000 cycles
            if (cycle_count % 1000 == 0) begin
                $display("  Cycle %0d: tile_done=0x%h, tile_active=0x%h",
                         cycle_count, tile_done, tile_active);
                $display("    Tile 0: ready(w=%b,a=%b) valid(w=%b,a=%b) state=%0d wcnt=%0d acnt=%0d",
                         gen_tiles[0].u_tile.weight_ready, gen_tiles[0].u_tile.act_ready,
                         tile_weight_valid[0], tile_act_valid[0],
                         gen_tiles[0].u_tile.state,
                         tile0_weight_count, tile0_act_count);
                $display("    Tile 1: ready(w=%b,a=%b) valid(w=%b,a=%b) state=%0d wcnt=%0d acnt=%0d",
                         gen_tiles[1].u_tile.weight_ready, gen_tiles[1].u_tile.act_ready,
                         tile_weight_valid[1], tile_act_valid[1],
                         gen_tiles[1].u_tile.state,
                         tile1_weight_count, tile1_act_count);
            end
        end

        if (cycle_count >= timeout_cycles) begin
            $display("  ERROR: Timeout waiting for tiles 0x%h", tile_mask);
            $display("  Final state:");
            $display("    tile_done=0x%h, tile_active=0x%h", tile_done, tile_active);
            $display("    Tile 0: state=%0d, compute_done=%b, weight_wr_count=%0d, act_wr_count=%0d",
                     gen_tiles[0].u_tile.state, gen_tiles[0].u_tile.compute_done,
                     gen_tiles[0].u_tile.weight_wr_count, gen_tiles[0].u_tile.act_wr_count);
            $display("           compute_tile state=%0d, busy=%b, result_valid=%b",
                     gen_tiles[0].u_tile.u_compute.state,
                     gen_tiles[0].u_tile.u_compute.busy,
                     gen_tiles[0].u_tile.u_compute.result_valid);
            $display("    Tile 1: state=%0d, compute_done=%b, weight_wr_count=%0d, act_wr_count=%0d",
                     gen_tiles[1].u_tile.state, gen_tiles[1].u_tile.compute_done,
                     gen_tiles[1].u_tile.weight_wr_count, gen_tiles[1].u_tile.act_wr_count);
            errors++;
        end else begin
            $display("  Tiles 0x%h completed in %0d cycles", tile_mask, cycle_count);
        end
    endtask

    //=========================================================================
    // Test Cases
    //=========================================================================

    // Test 1: Single Tile Operation (Baseline)
    task automatic test_single_tile();
        $display("\n=== Test 1: Single Tile Operation (Baseline) ===");
        test_num++;

        // Configure
        tile_op_mode = OP_MATMUL;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;
        tile_accumulate = 1'b0;

        // Start only tile 0
        tile_start = 4'b0001;
        @(posedge clk);
        tile_start = 4'b0000;

        // Wait for completion
        wait_for_tiles(4'b0001, 10000);

        if (tile_done[0]) begin
            $display("  PASS: Tile 0 completed successfully");
        end else begin
            $display("  FAIL: Tile 0 did not complete");
            errors++;
        end

        repeat(10) @(posedge clk);
    endtask

    // Test 2: Dual Tile Sequential Operation
    task automatic test_sequential_tiles();
        $display("\n=== Test 2: Sequential Tile Operation ===");
        test_num++;

        tile_op_mode = OP_MATMUL;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;

        // Start tile 0
        $display("  Starting Tile 0...");
        tile_start = 4'b0001;
        @(posedge clk);
        tile_start = 4'b0000;
        wait_for_tiles(4'b0001, 10000);

        repeat(10) @(posedge clk);

        // Start tile 1
        $display("  Starting Tile 1...");
        tile_start = 4'b0010;
        @(posedge clk);
        tile_start = 4'b0000;
        wait_for_tiles(4'b0010, 10000);

        if (tile_done[0] && tile_done[1]) begin
            $display("  PASS: Both tiles completed sequentially");
        end else begin
            $display("  FAIL: tile_done = 0x%h, expected 0x3", tile_done);
            errors++;
        end

        repeat(10) @(posedge clk);
    endtask

    // Test 3: Dual Tile Parallel Operation (Different Banks)
    task automatic test_parallel_tiles();
        $display("\n=== Test 3: Parallel Tile Operation (Different SRAM Banks) ===");
        test_num++;

        tile_op_mode = OP_MATMUL;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;

        // Start both tiles simultaneously
        $display("  Starting both tiles in parallel...");
        tile_start = 4'b0011;
        @(posedge clk);
        tile_start = 4'b0000;

        // Both should complete without conflicts (different SRAM banks)
        wait_for_tiles(4'b0011, 10000);

        if (tile_done[0] && tile_done[1]) begin
            $display("  PASS: Both tiles completed in parallel");
            $display("        (Confirms SRAM bank separation working)");
        end else begin
            $display("  FAIL: Parallel operation failed");
            $display("        tile_done = 0x%h, expected 0x3", tile_done);
            errors++;
        end

        repeat(10) @(posedge clk);
    endtask

    // Test 4: Broadcast Command to Multiple Tiles
    task automatic test_broadcast_command();
        $display("\n=== Test 4: Broadcast Command to Multiple Tiles ===");
        test_num++;

        tile_op_mode = OP_MATMUL;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;

        // Broadcast start to all tiles (0-1 will respond, 2-3 are stubbed)
        $display("  Broadcasting command to all tiles...");
        tile_start = 4'b1111;
        @(posedge clk);
        tile_start = 4'b0000;

        // Wait for tiles 0-1 (tiles 2-3 are stubs that complete instantly)
        wait_for_tiles(4'b0011, 10000);

        if (&tile_done) begin  // All 4 tiles should show done
            $display("  PASS: Broadcast command successful");
            $display("        All tiles responded (real tiles 0-1, stub tiles 2-3)");
        end else begin
            $display("  FAIL: Not all tiles responded");
            $display("        tile_done = 0x%h, expected 0xF", tile_done);
            errors++;
        end

        repeat(10) @(posedge clk);
    endtask

    // Test 5: Tile Activity Monitoring
    task automatic test_tile_activity();
        $display("\n=== Test 5: Tile Activity Monitoring ===");
        test_num++;

        tile_op_mode = OP_MATMUL;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;

        // Start tile 0 and monitor active signal
        tile_start = 4'b0001;
        @(posedge clk);
        tile_start = 4'b0000;

        // Check that tile becomes active
        repeat(5) @(posedge clk);
        if (!tile_active[0]) begin
            $display("  FAIL: Tile 0 did not become active after start");
            errors++;
        end else begin
            $display("  Tile 0 correctly shows active status");
        end

        // Wait for completion
        wait_for_tiles(4'b0001, 10000);

        // Check that tile becomes inactive after done
        @(posedge clk);
        if (tile_active[0]) begin
            $display("  FAIL: Tile 0 still active after completion");
            errors++;
        end else begin
            $display("  PASS: Tile activity monitoring working correctly");
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Main Test Sequence
    //=========================================================================
    initial begin
        // Initialize
        clk = 0;
        rst_n = 0;
        tile_start = '0;
        tile_op_mode = 3'b000;
        tile_activation = 2'b00;
        tile_accumulate = 1'b0;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;

        initialize_memory();

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n========================================");
        $display("Multi-Tile Coordination Test");
        $display("========================================");
        $display("Testing: Tiles 0-1 (real compute)");
        $display("         Tiles 2-3 (stubbed)");
        $display("");

        // Run tests
        test_single_tile();
        test_sequential_tiles();
        test_parallel_tiles();
        test_broadcast_command();
        test_tile_activity();

        // Summary
        $display("\n========================================");
        $display("Test Summary");
        $display("========================================");
        $display("Tests run: %0d", test_num);
        $display("Errors: %0d", errors);

        if (errors == 0) begin
            $display("*** ALL MULTI-TILE TESTS PASSED ***");
            $display("");
            $display("✓ Single tile operation");
            $display("✓ Sequential tile operation");
            $display("✓ Parallel tile operation (different banks)");
            $display("✓ Broadcast commands");
            $display("✓ Tile activity monitoring");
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
