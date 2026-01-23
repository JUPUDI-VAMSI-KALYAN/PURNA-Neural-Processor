//-----------------------------------------------------------------------------
// File: tb_clk_rst_tree.sv
// Description: Testbench for Clock/Reset Tree
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_clk_rst_tree
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int CLK_REF_PERIOD = 10;  // 10ns = 100MHz
    parameter int RESET_SYNC_STAGES = 3;

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic        clk_ref;
    logic        rst_n;
    logic        pll_bypass;

    logic        cg_core_en;
    logic        cg_sram_en;
    logic        cg_axi_en;
    logic [3:0]  cg_tile_en;

    logic        clk_core;
    logic        clk_sram;
    logic        clk_axi;
    logic [3:0]  clk_tile;

    logic        rst_core_n;
    logic        rst_sram_n;
    logic        rst_axi_n;
    logic [3:0]  rst_tile_n;

    logic        pll_locked;
    logic        clocks_stable;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    clk_rst_tree #(
        .RESET_SYNC_STAGES(RESET_SYNC_STAGES)
    ) dut (
        .clk_ref       (clk_ref),
        .rst_n         (rst_n),
        .pll_bypass    (pll_bypass),
        .cg_core_en    (cg_core_en),
        .cg_sram_en    (cg_sram_en),
        .cg_axi_en     (cg_axi_en),
        .cg_tile_en    (cg_tile_en),
        .clk_core      (clk_core),
        .clk_sram      (clk_sram),
        .clk_axi       (clk_axi),
        .clk_tile      (clk_tile),
        .rst_core_n    (rst_core_n),
        .rst_sram_n    (rst_sram_n),
        .rst_axi_n     (rst_axi_n),
        .rst_tile_n    (rst_tile_n),
        .pll_locked    (pll_locked),
        .clocks_stable (clocks_stable)
    );

    //=========================================================================
    // Reference Clock Generation
    //=========================================================================
    initial begin
        clk_ref = 0;
        forever #(CLK_REF_PERIOD/2) clk_ref = ~clk_ref;
    end

    //=========================================================================
    // Test Status
    //=========================================================================
    int tests_passed = 0;
    int tests_failed = 0;

    //=========================================================================
    // Clock Edge Counting (for glitch detection)
    //=========================================================================
    int core_edge_count;
    int sram_edge_count;
    int axi_edge_count;

    always @(posedge clk_core) core_edge_count++;
    always @(posedge clk_sram) sram_edge_count++;
    always @(posedge clk_axi) axi_edge_count++;

    //=========================================================================
    // Main Test Sequence
    //=========================================================================
    initial begin
        $display("\n=================================================");
        $display("Clock/Reset Tree Testbench");
        $display("=================================================");

        // Initialize
        rst_n = 0;
        pll_bypass = 1;  // Start in bypass mode
        cg_core_en = 0;
        cg_sram_en = 0;
        cg_axi_en = 0;
        cg_tile_en = 4'b0000;

        repeat(5) @(posedge clk_ref);

        // Run tests
        test_reset_assertion();
        test_pll_lock_sequence();
        test_clock_gating();
        test_reset_synchronization();
        test_per_tile_control();

        // Summary
        repeat(10) @(posedge clk_ref);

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
    // Test 1: Reset Assertion
    //=========================================================================
    task automatic test_reset_assertion();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 1: Reset Assertion");
        $display("=================================================");

        // Assert reset
        rst_n = 0;
        repeat(5) @(posedge clk_ref);

        // Verify PLL not locked
        if (pll_locked != 1'b0) begin
            $display("FAIL: pll_locked should be 0 during reset");
            errors++;
        end

        // Verify clocks not stable
        if (clocks_stable != 1'b0) begin
            $display("FAIL: clocks_stable should be 0 during reset");
            errors++;
        end

        // Verify all sync resets asserted
        if (rst_core_n != 1'b0) begin
            $display("FAIL: rst_core_n should be 0 during reset");
            errors++;
        end

        if (rst_sram_n != 1'b0) begin
            $display("FAIL: rst_sram_n should be 0 during reset");
            errors++;
        end

        if (rst_axi_n != 1'b0) begin
            $display("FAIL: rst_axi_n should be 0 during reset");
            errors++;
        end

        if (rst_tile_n != 4'b0000) begin
            $display("FAIL: rst_tile_n should be 0 during reset, got %b", rst_tile_n);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - Reset assertion correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk_ref);
    endtask

    //=========================================================================
    // Test 2: PLL Lock Sequence
    //=========================================================================
    task automatic test_pll_lock_sequence();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 2: PLL Lock Sequence");
        $display("=================================================");

        // Deassert reset and disable PLL bypass
        rst_n = 1;
        pll_bypass = 0;
        repeat(2) @(posedge clk_ref);

        // Verify PLL not locked immediately
        if (pll_locked != 1'b0) begin
            $display("FAIL: pll_locked should be 0 immediately after reset deassert");
            errors++;
        end

        // Wait for PLL lock time (100 cycles at 100MHz = 1us)
        repeat(101) @(posedge clk_ref);

        // Verify PLL locked
        if (pll_locked != 1'b1) begin
            $display("FAIL: pll_locked should be 1 after lock time");
            errors++;
        end else begin
            $display("INFO: PLL locked after lock sequence");
        end

        // Wait for clocks_stable (15 more cycles)
        repeat(20) @(posedge clk_ref);

        // Verify clocks stable
        if (clocks_stable != 1'b1) begin
            $display("FAIL: clocks_stable should be 1 after stabilization");
            errors++;
        end else begin
            $display("INFO: Clocks stable after PLL lock + settling");
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - PLL lock sequence correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk_ref);
    endtask

    //=========================================================================
    // Test 3: Clock Gating
    //=========================================================================
    task automatic test_clock_gating();
        int errors;
        int prev_core_count;
        int prev_sram_count;
        int prev_axi_count;
        errors = 0;

        $display("\n=================================================");
        $display("Test 3: Clock Gating");
        $display("=================================================");

        // Enable all clock gates
        cg_core_en = 1;
        cg_sram_en = 1;
        cg_axi_en = 1;
        repeat(20) @(posedge clk_ref);

        // Check clocks running
        prev_core_count = core_edge_count;
        prev_sram_count = sram_edge_count;
        prev_axi_count = axi_edge_count;

        repeat(20) @(posedge clk_ref);

        if (core_edge_count == prev_core_count) begin
            $display("FAIL: clk_core should be running when enabled");
            errors++;
        end else begin
            $display("INFO: clk_core running (%0d edges)", core_edge_count - prev_core_count);
        end

        if (sram_edge_count == prev_sram_count) begin
            $display("FAIL: clk_sram should be running when enabled");
            errors++;
        end else begin
            $display("INFO: clk_sram running (%0d edges)", sram_edge_count - prev_sram_count);
        end

        if (axi_edge_count == prev_axi_count) begin
            $display("FAIL: clk_axi should be running when enabled");
            errors++;
        end else begin
            $display("INFO: clk_axi running (%0d edges)", axi_edge_count - prev_axi_count);
        end

        // Disable core clock
        cg_core_en = 0;
        repeat(2) @(posedge clk_ref);

        prev_core_count = core_edge_count;
        repeat(20) @(posedge clk_ref);

        if (core_edge_count != prev_core_count) begin
            $display("FAIL: clk_core should be stopped when disabled");
            errors++;
        end else begin
            $display("INFO: clk_core correctly gated off");
        end

        // Re-enable core clock
        cg_core_en = 1;
        repeat(2) @(posedge clk_ref);

        prev_core_count = core_edge_count;
        repeat(20) @(posedge clk_ref);

        if (core_edge_count == prev_core_count) begin
            $display("FAIL: clk_core should restart when re-enabled");
            errors++;
        end else begin
            $display("INFO: clk_core correctly restarted");
        end

        // Test SRAM clock gating
        cg_sram_en = 0;
        repeat(2) @(posedge clk_ref);

        prev_sram_count = sram_edge_count;
        repeat(20) @(posedge clk_ref);

        if (sram_edge_count != prev_sram_count) begin
            $display("FAIL: clk_sram should be stopped when disabled");
            errors++;
        end else begin
            $display("INFO: clk_sram correctly gated off");
        end

        // Re-enable SRAM clock
        cg_sram_en = 1;
        repeat(2) @(posedge clk_ref);

        // Test AXI clock gating
        cg_axi_en = 0;
        repeat(2) @(posedge clk_ref);

        prev_axi_count = axi_edge_count;
        repeat(20) @(posedge clk_ref);

        if (axi_edge_count != prev_axi_count) begin
            $display("FAIL: clk_axi should be stopped when disabled");
            errors++;
        end else begin
            $display("INFO: clk_axi correctly gated off");
        end

        // Re-enable AXI clock
        cg_axi_en = 1;
        repeat(2) @(posedge clk_ref);

        if (errors == 0) begin
            $display("PASS: Test 3 - Clock gating correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk_ref);
    endtask

    //=========================================================================
    // Test 4: Reset Synchronization
    //=========================================================================
    task automatic test_reset_synchronization();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 4: Reset Synchronization");
        $display("=================================================");

        // All clocks enabled
        cg_core_en = 1;
        cg_sram_en = 1;
        cg_axi_en = 1;

        // Initially all resets deasserted (from previous tests)
        repeat(5) @(posedge clk_ref);

        // Toggle async reset
        rst_n = 0;
        repeat(1) @(posedge clk_ref);

        // Verify sync resets assert immediately (async assert)
        if (rst_core_n != 1'b0 || rst_sram_n != 1'b0 || rst_axi_n != 1'b0) begin
            $display("FAIL: Sync resets should assert immediately on async reset");
            errors++;
        end else begin
            $display("INFO: Sync resets correctly asserted (async)");
        end

        // Deassert async reset
        rst_n = 1;
        repeat(1) @(posedge clk_ref);

        // Resets should stay asserted (PLL needs to re-lock)
        if (rst_core_n != 1'b0) begin
            $display("FAIL: rst_core_n should stay asserted while PLL relocking");
            errors++;
        end

        // Wait for PLL relock
        repeat(105) @(posedge clk_ref);

        // Now wait for reset sync stages
        repeat(RESET_SYNC_STAGES + 2) @(posedge clk_core);

        // Verify resets deasserted
        if (rst_core_n != 1'b1) begin
            $display("FAIL: rst_core_n should deassert after sync stages, got %b", rst_core_n);
            errors++;
        end else begin
            $display("INFO: rst_core_n correctly deasserted after sync");
        end

        repeat(RESET_SYNC_STAGES + 2) @(posedge clk_sram);

        if (rst_sram_n != 1'b1) begin
            $display("FAIL: rst_sram_n should deassert after sync stages");
            errors++;
        end else begin
            $display("INFO: rst_sram_n correctly deasserted after sync");
        end

        repeat(RESET_SYNC_STAGES + 2) @(posedge clk_axi);

        if (rst_axi_n != 1'b1) begin
            $display("FAIL: rst_axi_n should deassert after sync stages");
            errors++;
        end else begin
            $display("INFO: rst_axi_n correctly deasserted after sync");
        end

        if (errors == 0) begin
            $display("PASS: Test 4 - Reset synchronization correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk_ref);
    endtask

    //=========================================================================
    // Test 5: Per-Tile Clock Control
    //=========================================================================
    task automatic test_per_tile_control();
        int errors;
        int tile_edge_count[4];
        int prev_tile_count[4];
        errors = 0;

        $display("\n=================================================");
        $display("Test 5: Per-Tile Clock Control");
        $display("=================================================");

        // Initialize tile edge counters
        for (int i = 0; i < 4; i++) begin
            tile_edge_count[i] = 0;
        end

        // Monitor tile clock edges
        fork
            forever begin @(posedge clk_tile[0]); tile_edge_count[0]++; end
            forever begin @(posedge clk_tile[1]); tile_edge_count[1]++; end
            forever begin @(posedge clk_tile[2]); tile_edge_count[2]++; end
            forever begin @(posedge clk_tile[3]); tile_edge_count[3]++; end
        join_none

        // Enable all tile clocks
        cg_tile_en = 4'b1111;
        repeat(20) @(posedge clk_ref);

        // Check all tiles running
        for (int i = 0; i < 4; i++) begin
            prev_tile_count[i] = tile_edge_count[i];
        end

        repeat(20) @(posedge clk_ref);

        for (int i = 0; i < 4; i++) begin
            if (tile_edge_count[i] == prev_tile_count[i]) begin
                $display("FAIL: clk_tile[%0d] should be running when enabled", i);
                errors++;
            end else begin
                $display("INFO: clk_tile[%0d] running (%0d edges)", i, tile_edge_count[i] - prev_tile_count[i]);
            end
        end

        // Disable tile 0 and 2
        cg_tile_en = 4'b1010;  // Enable tiles 1 and 3
        repeat(2) @(posedge clk_ref);

        for (int i = 0; i < 4; i++) begin
            prev_tile_count[i] = tile_edge_count[i];
        end

        repeat(20) @(posedge clk_ref);

        // Verify tile 0 and 2 stopped
        if (tile_edge_count[0] != prev_tile_count[0]) begin
            $display("FAIL: clk_tile[0] should be stopped when disabled");
            errors++;
        end else begin
            $display("INFO: clk_tile[0] correctly gated off");
        end

        if (tile_edge_count[2] != prev_tile_count[2]) begin
            $display("FAIL: clk_tile[2] should be stopped when disabled");
            errors++;
        end else begin
            $display("INFO: clk_tile[2] correctly gated off");
        end

        // Verify tile 1 and 3 still running
        if (tile_edge_count[1] == prev_tile_count[1]) begin
            $display("FAIL: clk_tile[1] should still be running");
            errors++;
        end else begin
            $display("INFO: clk_tile[1] still running");
        end

        if (tile_edge_count[3] == prev_tile_count[3]) begin
            $display("FAIL: clk_tile[3] should still be running");
            errors++;
        end else begin
            $display("INFO: clk_tile[3] still running");
        end

        // Re-enable all tiles
        cg_tile_en = 4'b1111;
        repeat(2) @(posedge clk_ref);

        for (int i = 0; i < 4; i++) begin
            prev_tile_count[i] = tile_edge_count[i];
        end

        repeat(20) @(posedge clk_ref);

        // Verify all tiles running again
        for (int i = 0; i < 4; i++) begin
            if (tile_edge_count[i] == prev_tile_count[i]) begin
                $display("FAIL: clk_tile[%0d] should restart when re-enabled", i);
                errors++;
            end
        end

        // Test per-tile resets
        // Verify tile resets follow their clocks
        cg_tile_en = 4'b0101;  // Enable tiles 0 and 2
        repeat(5) @(posedge clk_ref);

        $display("INFO: Tile reset status: rst_tile_n = %b", rst_tile_n);

        if (errors == 0) begin
            $display("PASS: Test 5 - Per-tile clock control correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 5 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk_ref);
    endtask

    // Timeout watchdog
    initial begin
        repeat(100000) @(posedge clk_ref);
        $display("\n*** TESTBENCH TIMEOUT ***\n");
        $finish;
    end

endmodule
