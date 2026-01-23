//-----------------------------------------------------------------------------
// File: tb_power_gating_ctrl.sv
// Description: Testbench for Power Gating Controller
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_power_gating_ctrl
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int CLK_PERIOD = 10;  // 10ns = 100MHz
    parameter int NUM_TILES = 4;
    parameter int POWER_STABLE_CYCLES = 16;
    parameter int RESET_CYCLES = 8;

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                      clk;
    logic                      rst_n;

    logic [NUM_TILES-1:0]      tile_enable;
    logic                      force_all_on;
    logic                      emergency_off;

    logic [NUM_TILES-1:0]      pwr_switch;
    logic [NUM_TILES-1:0]      iso_enable;
    logic [NUM_TILES-1:0]      rst_request;

    logic [NUM_TILES-1:0]      tile_powered;
    logic [NUM_TILES-1:0]      tile_ready;
    logic                      all_stable;

    logic [NUM_TILES-1:0]      tile_ack;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    power_gating_ctrl #(
        .NUM_TILES(NUM_TILES),
        .POWER_STABLE_CYCLES(POWER_STABLE_CYCLES),
        .RESET_CYCLES(RESET_CYCLES)
    ) dut (
        .clk           (clk),
        .rst_n         (rst_n),
        .tile_enable   (tile_enable),
        .force_all_on  (force_all_on),
        .emergency_off (emergency_off),
        .pwr_switch    (pwr_switch),
        .iso_enable    (iso_enable),
        .rst_request   (rst_request),
        .tile_powered  (tile_powered),
        .tile_ready    (tile_ready),
        .all_stable    (all_stable),
        .tile_ack      (tile_ack)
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
    // Main Test Sequence
    //=========================================================================
    initial begin
        $display("\n=================================================");
        $display("Power Gating Controller Testbench");
        $display("=================================================");

        // Initialize
        rst_n = 0;
        tile_enable = 4'b0000;
        force_all_on = 0;
        emergency_off = 0;
        tile_ack = 4'b0000;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        // Run tests
        test_power_on_sequence();
        test_power_off_sequence();
        test_emergency_off();
        test_force_all_on();
        test_abort_during_power_on();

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
    // Test 1: Power On Sequence
    //=========================================================================
    task automatic test_power_on_sequence();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 1: Power On Sequence");
        $display("=================================================");

        // Start with all tiles off
        tile_enable = 4'b0000;
        repeat(5) @(posedge clk);

        // Verify tile 0 is OFF
        if (pwr_switch[0] != 1'b0 || iso_enable[0] != 1'b1 || rst_request[0] != 1'b1) begin
            $display("FAIL: Tile 0 should be OFF initially");
            errors++;
        end

        // Request tile 0 enable
        $display("INFO: Requesting tile 0 enable");
        tile_enable[0] = 1'b1;
        @(posedge clk);

        // State should transition to POWERING_ON
        // Verify isolation is high, power switch goes high
        repeat(2) @(posedge clk);
        if (iso_enable[0] != 1'b1) begin
            $display("FAIL: Isolation should stay high during power-on");
            errors++;
        end
        if (pwr_switch[0] != 1'b1) begin
            $display("FAIL: Power switch should be enabled");
            errors++;
        end else begin
            $display("INFO: Power switch enabled");
        end

        // Wait for POWER_STABLE_CYCLES
        repeat(POWER_STABLE_CYCLES + 2) @(posedge clk);

        // Should be in RESETTING state
        if (rst_request[0] != 1'b1) begin
            $display("FAIL: Reset should be asserted during RESETTING state");
            errors++;
        end else begin
            $display("INFO: Reset asserted, waiting for reset cycles");
        end

        // Wait for RESET_CYCLES
        repeat(RESET_CYCLES + 2) @(posedge clk);

        // Should be in DEISOLATING or ON state
        // Isolation should be deasserted
        if (iso_enable[0] != 1'b0) begin
            $display("FAIL: Isolation should be deasserted");
            errors++;
        end else begin
            $display("INFO: Isolation removed");
        end

        // Wait for deisolation delay
        repeat(6) @(posedge clk);

        // Verify tile is fully ON
        if (tile_powered[0] != 1'b1) begin
            $display("FAIL: Tile should be powered");
            errors++;
        end else begin
            $display("INFO: Tile 0 powered ON");
        end

        if (tile_ready[0] != 1'b1) begin
            $display("FAIL: Tile should be ready");
            errors++;
        end else begin
            $display("INFO: Tile 0 ready");
        end

        // Verify final state
        if (pwr_switch[0] != 1'b1 || iso_enable[0] != 1'b0 || rst_request[0] != 1'b0) begin
            $display("FAIL: Final state incorrect - pwr=%b, iso=%b, rst=%b",
                     pwr_switch[0], iso_enable[0], rst_request[0]);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - Power on sequence correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Power Off Sequence
    //=========================================================================
    task automatic test_power_off_sequence();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 2: Power Off Sequence");
        $display("=================================================");

        // Tile 0 should still be ON from previous test
        if (tile_powered[0] != 1'b1) begin
            $display("INFO: Tile 0 not ON, enabling first");
            tile_enable[0] = 1'b1;
            repeat(POWER_STABLE_CYCLES + RESET_CYCLES + 10) @(posedge clk);
        end

        // Disable tile 0
        $display("INFO: Disabling tile 0");
        tile_enable[0] = 1'b0;
        @(posedge clk);

        // Should transition to ISOLATING
        // Isolation should go high immediately
        repeat(2) @(posedge clk);
        if (iso_enable[0] != 1'b1) begin
            $display("FAIL: Isolation should be asserted during power-off");
            errors++;
        end else begin
            $display("INFO: Isolation enabled");
        end

        if (rst_request[0] != 1'b1) begin
            $display("FAIL: Reset should be asserted");
            errors++;
        end else begin
            $display("INFO: Reset asserted");
        end

        // Wait for isolation delay
        repeat(6) @(posedge clk);

        // Should be in POWERING_OFF state
        // Power switch should go low
        if (pwr_switch[0] != 1'b0) begin
            $display("FAIL: Power switch should be disabled");
            errors++;
        end else begin
            $display("INFO: Power switch disabled");
        end

        // Wait for power collapse
        repeat(POWER_STABLE_CYCLES + 2) @(posedge clk);

        // Verify tile is fully OFF
        if (tile_powered[0] != 1'b0) begin
            $display("FAIL: Tile should be powered off");
            errors++;
        end else begin
            $display("INFO: Tile 0 powered OFF");
        end

        if (tile_ready[0] != 1'b0) begin
            $display("FAIL: Tile should not be ready");
            errors++;
        end

        // Verify final state
        if (pwr_switch[0] != 1'b0 || iso_enable[0] != 1'b1 || rst_request[0] != 1'b1) begin
            $display("FAIL: Final OFF state incorrect - pwr=%b, iso=%b, rst=%b",
                     pwr_switch[0], iso_enable[0], rst_request[0]);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - Power off sequence correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: Emergency Off
    //=========================================================================
    task automatic test_emergency_off();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 3: Emergency Off");
        $display("=================================================");

        // Enable all tiles
        $display("INFO: Enabling all tiles");
        tile_enable = 4'b1111;
        repeat(POWER_STABLE_CYCLES + RESET_CYCLES + 10) @(posedge clk);

        // Verify all tiles are ON
        if (tile_powered != 4'b1111) begin
            $display("FAIL: All tiles should be ON before emergency, got %b", tile_powered);
            errors++;
        end else begin
            $display("INFO: All tiles powered ON");
        end

        // Assert emergency_off
        $display("INFO: Asserting emergency_off");
        emergency_off = 1'b1;
        @(posedge clk);

        // Tiles should start isolating immediately
        repeat(2) @(posedge clk);
        if (iso_enable != 4'b1111) begin
            $display("FAIL: All tiles should be isolated, got %b", iso_enable);
            errors++;
        end else begin
            $display("INFO: All tiles isolated");
        end

        // Wait for full power-down sequence
        repeat(POWER_STABLE_CYCLES + 10) @(posedge clk);

        // Verify all tiles are OFF
        if (pwr_switch != 4'b0000) begin
            $display("FAIL: All power switches should be off, got %b", pwr_switch);
            errors++;
        end else begin
            $display("INFO: All power switches disabled");
        end

        if (tile_powered != 4'b0000) begin
            $display("FAIL: All tiles should be powered off, got %b", tile_powered);
            errors++;
        end

        // Deassert emergency_off
        emergency_off = 1'b0;
        repeat(2) @(posedge clk);

        if (errors == 0) begin
            $display("PASS: Test 3 - Emergency off correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: Force All On
    //=========================================================================
    task automatic test_force_all_on();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 4: Force All On");
        $display("=================================================");

        // Start with all tiles disabled
        tile_enable = 4'b0000;
        repeat(5) @(posedge clk);

        // Verify all tiles are OFF
        if (tile_powered != 4'b0000) begin
            $display("FAIL: All tiles should be OFF initially");
            errors++;
        end

        // Assert force_all_on
        $display("INFO: Asserting force_all_on");
        force_all_on = 1'b1;
        @(posedge clk);

        // Wait for all tiles to power up
        repeat(POWER_STABLE_CYCLES + RESET_CYCLES + 10) @(posedge clk);

        // Verify all tiles are ON
        if (tile_powered != 4'b1111) begin
            $display("FAIL: All tiles should be ON with force_all_on, got %b", tile_powered);
            errors++;
        end else begin
            $display("INFO: All tiles powered ON via force_all_on");
        end

        if (tile_ready != 4'b1111) begin
            $display("FAIL: All tiles should be ready, got %b", tile_ready);
            errors++;
        end

        // Deassert force_all_on
        $display("INFO: Deasserting force_all_on");
        force_all_on = 1'b0;
        @(posedge clk);

        // Without tile_enable, tiles should start powering down
        repeat(POWER_STABLE_CYCLES + 10) @(posedge clk);

        // Verify all tiles are OFF
        if (tile_powered != 4'b0000) begin
            $display("FAIL: All tiles should be OFF after force_all_on deassert, got %b", tile_powered);
            errors++;
        end else begin
            $display("INFO: All tiles powered OFF after force_all_on released");
        end

        // Now test with individual tile_enable
        $display("INFO: Enabling tile 1 only");
        tile_enable[1] = 1'b1;
        repeat(POWER_STABLE_CYCLES + RESET_CYCLES + 10) @(posedge clk);

        // Verify only tile 1 is ON
        if (tile_powered[1] != 1'b1 || tile_powered[0] != 1'b0 ||
            tile_powered[2] != 1'b0 || tile_powered[3] != 1'b0) begin
            $display("FAIL: Only tile 1 should be ON, got %b", tile_powered);
            errors++;
        end else begin
            $display("INFO: Tile 1 powered ON independently");
        end

        // Cleanup
        tile_enable = 4'b0000;
        repeat(POWER_STABLE_CYCLES + 10) @(posedge clk);

        if (errors == 0) begin
            $display("PASS: Test 4 - Force all on correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Abort During Power-On
    //=========================================================================
    task automatic test_abort_during_power_on();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 5: Abort During Power-On");
        $display("=================================================");

        // Start with tile 2 off
        tile_enable = 4'b0000;
        repeat(5) @(posedge clk);

        // Start power-on for tile 2
        $display("INFO: Starting power-on for tile 2");
        tile_enable[2] = 1'b1;
        repeat(5) @(posedge clk);

        // Verify power-on has started
        if (pwr_switch[2] != 1'b1) begin
            $display("FAIL: Power switch should be enabled");
            errors++;
        end

        // Abort by deasserting enable mid-sequence
        $display("INFO: Aborting power-on mid-sequence");
        tile_enable[2] = 1'b0;
        @(posedge clk);

        // Should start transitioning to power-off
        // Isolation should go/stay high
        repeat(2) @(posedge clk);
        if (iso_enable[2] != 1'b1) begin
            $display("FAIL: Isolation should be high during abort");
            errors++;
        end else begin
            $display("INFO: Isolation maintained during abort");
        end

        // Wait for clean transition to OFF
        repeat(POWER_STABLE_CYCLES + 10) @(posedge clk);

        // Verify tile is OFF
        if (tile_powered[2] != 1'b0) begin
            $display("FAIL: Tile should be OFF after abort, got powered=%b", tile_powered[2]);
            errors++;
        end else begin
            $display("INFO: Tile 2 cleanly transitioned to OFF");
        end

        if (pwr_switch[2] != 1'b0) begin
            $display("FAIL: Power switch should be off after abort");
            errors++;
        end

        // Test abort during RESETTING phase
        $display("INFO: Testing abort during RESETTING phase");
        tile_enable[2] = 1'b1;
        repeat(POWER_STABLE_CYCLES + 2) @(posedge clk);

        // Should be in RESETTING state
        if (rst_request[2] != 1'b1) begin
            $display("FAIL: Should be in RESETTING state");
            errors++;
        end

        // Abort
        tile_enable[2] = 1'b0;
        @(posedge clk);

        // Wait for clean power-off
        repeat(POWER_STABLE_CYCLES + 10) @(posedge clk);

        // Verify OFF state
        if (tile_powered[2] != 1'b0 || pwr_switch[2] != 1'b0) begin
            $display("FAIL: Tile should be cleanly OFF after RESETTING abort");
            errors++;
        end else begin
            $display("INFO: Clean transition to OFF from RESETTING");
        end

        if (errors == 0) begin
            $display("PASS: Test 5 - Abort during power-on correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 5 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    // Timeout watchdog
    initial begin
        repeat(100000) @(posedge clk);
        $display("\n*** TESTBENCH TIMEOUT ***\n");
        $finish;
    end

endmodule
