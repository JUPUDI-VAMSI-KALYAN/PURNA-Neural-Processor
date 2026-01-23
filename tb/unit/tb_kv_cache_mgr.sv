//-----------------------------------------------------------------------------
// File: tb_kv_cache_mgr.sv
// Description: Testbench for KV Cache Manager
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_kv_cache_mgr
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int MAX_SEQ_LEN = 512;
    parameter int NUM_HEADS = 8;
    parameter int HEAD_DIM = 64;
    parameter int SRAM_ADDR_W = 20;
    parameter int CACHE_BASE = 20'h40000;

    parameter int CLK_PERIOD = 10;  // 10ns = 100MHz

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                              clk;
    logic                              rst_n;
    logic                              new_sequence;
    logic                              new_token;
    logic [$clog2(NUM_HEADS)-1:0]      head_id;
    logic [$clog2(MAX_SEQ_LEN)-1:0]    query_pos;
    logic [$clog2(MAX_SEQ_LEN)-1:0]    cache_len;
    logic [SRAM_ADDR_W-1:0]            k_write_addr;
    logic [SRAM_ADDR_W-1:0]            v_write_addr;
    logic [SRAM_ADDR_W-1:0]            k_read_base;
    logic [SRAM_ADDR_W-1:0]            v_read_base;
    logic                              evict_valid;
    logic [$clog2(MAX_SEQ_LEN)-1:0]    evict_pos;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    kv_cache_mgr #(
        .MAX_SEQ_LEN(MAX_SEQ_LEN),
        .NUM_HEADS(NUM_HEADS),
        .HEAD_DIM(HEAD_DIM),
        .SRAM_ADDR_W(SRAM_ADDR_W),
        .CACHE_BASE(CACHE_BASE)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .new_sequence(new_sequence),
        .new_token(new_token),
        .head_id(head_id),
        .query_pos(query_pos),
        .cache_len(cache_len),
        .k_write_addr(k_write_addr),
        .v_write_addr(v_write_addr),
        .k_read_base(k_read_base),
        .v_read_base(v_read_base),
        .evict_valid(evict_valid),
        .evict_pos(evict_pos)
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
        $display("KV Cache Manager Testbench");
        $display("=================================================");

        // Initialize
        rst_n = 0;
        new_sequence = 0;
        new_token = 0;
        head_id = 0;
        query_pos = 0;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        // Run tests
        test_new_sequence_init();
        test_token_growth();
        test_multi_head();
        test_cache_full();
        test_address_alignment();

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
    // Test 1: New Sequence Initialization
    //=========================================================================
    task automatic test_new_sequence_init();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 1: New Sequence Initialization");
        $display("=================================================");

        // Assert new_sequence
        @(posedge clk);
        new_sequence = 1;
        head_id = 0;
        @(posedge clk);
        new_sequence = 0;

        // Check cache_len = 0
        @(posedge clk);
        if (cache_len != 0) begin
            $display("FAIL: cache_len should be 0, got %0d", cache_len);
            errors++;
        end

        // Check addresses at base
        if (k_read_base != CACHE_BASE) begin
            $display("FAIL: k_read_base should be %h, got %h", CACHE_BASE, k_read_base);
            errors++;
        end

        if (k_write_addr != CACHE_BASE) begin
            $display("FAIL: k_write_addr should be %h, got %h", CACHE_BASE, k_write_addr);
            errors++;
        end

        // V base should be at K base + (MAX_SEQ_LEN * HEAD_DIM)
        begin
            automatic logic [SRAM_ADDR_W-1:0] expected_v_base;
            expected_v_base = CACHE_BASE + (MAX_SEQ_LEN * HEAD_DIM);

        if (v_read_base != expected_v_base) begin
            $display("FAIL: v_read_base should be %h, got %h", expected_v_base, v_read_base);
            errors++;
        end

        if (v_write_addr != expected_v_base) begin
            $display("FAIL: v_write_addr should be %h, got %h", expected_v_base, v_write_addr);
            errors++;
        end
        end  // End of begin block for expected_v_base

        if (errors == 0) begin
            $display("PASS: Test 1 - New sequence initialized correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Token-by-Token Growth
    //=========================================================================
    task automatic test_token_growth();
        int errors;
        logic [SRAM_ADDR_W-1:0] expected_k_write, expected_v_write;
        errors = 0;

        $display("\n=================================================");
        $display("Test 2: Token-by-Token Growth");
        $display("=================================================");

        // Start new sequence
        @(posedge clk);
        new_sequence = 1;
        head_id = 0;
        @(posedge clk);
        new_sequence = 0;
        @(posedge clk);

        // Add 10 tokens sequentially
        for (int i = 0; i < 10; i++) begin
            // Before adding token
            if (cache_len != i) begin
                $display("FAIL: Token %0d - cache_len should be %0d, got %0d", i, i, cache_len);
                errors++;
            end

            // Expected write addresses
            expected_k_write = CACHE_BASE + (i * HEAD_DIM);
            expected_v_write = CACHE_BASE + (MAX_SEQ_LEN * HEAD_DIM) + (i * HEAD_DIM);

            if (k_write_addr != expected_k_write) begin
                $display("FAIL: Token %0d - k_write_addr should be %h, got %h",
                         i, expected_k_write, k_write_addr);
                errors++;
            end

            if (v_write_addr != expected_v_write) begin
                $display("FAIL: Token %0d - v_write_addr should be %h, got %h",
                         i, expected_v_write, v_write_addr);
                errors++;
            end

            // Add token
            @(posedge clk);
            new_token = 1;
            @(posedge clk);
            new_token = 0;
            @(posedge clk);
        end

        // Final check
        if (cache_len != 10) begin
            $display("FAIL: Final cache_len should be 10, got %0d", cache_len);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - Token growth correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: Multi-Head Addressing
    //=========================================================================
    task automatic test_multi_head();
        int errors;
        logic [SRAM_ADDR_W-1:0] expected_base;
        logic [SRAM_ADDR_W-1:0] expected_k_base, expected_v_base;
        errors = 0;

        $display("\n=================================================");
        $display("Test 3: Multi-Head Addressing");
        $display("=================================================");

        // Start new sequence
        @(posedge clk);
        new_sequence = 1;
        head_id = 0;
        @(posedge clk);
        new_sequence = 0;

        // Add a few tokens
        repeat(5) begin
            @(posedge clk);
            new_token = 1;
            @(posedge clk);
            new_token = 0;
        end

        @(posedge clk);

        // Test each head
        for (int h = 0; h < NUM_HEADS; h++) begin
            @(posedge clk);
            head_id = h;
            @(posedge clk);

            // Calculate expected base addresses
            // Each head has: MAX_SEQ_LEN * HEAD_DIM * 2 (K+V) bytes
            expected_base = CACHE_BASE + (h * MAX_SEQ_LEN * HEAD_DIM * 2);
            expected_k_base = expected_base;
            expected_v_base = expected_base + (MAX_SEQ_LEN * HEAD_DIM);

            if (k_read_base != expected_k_base) begin
                $display("FAIL: Head %0d - k_read_base should be %h, got %h",
                         h, expected_k_base, k_read_base);
                errors++;
            end

            if (v_read_base != expected_v_base) begin
                $display("FAIL: Head %0d - v_read_base should be %h, got %h",
                         h, expected_v_base, v_read_base);
                errors++;
            end

            // Verify K/V separation (V base should be exactly MAX_SEQ_LEN * HEAD_DIM bytes after K base)
            if ((v_read_base - k_read_base) != (MAX_SEQ_LEN * HEAD_DIM)) begin
                $display("FAIL: Head %0d - K/V separation incorrect", h);
                errors++;
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 3 - Multi-head addressing correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: Cache Full Condition
    //=========================================================================
    task automatic test_cache_full();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 4: Cache Full Condition");
        $display("=================================================");

        // Start new sequence
        @(posedge clk);
        new_sequence = 1;
        head_id = 0;
        @(posedge clk);
        new_sequence = 0;

        // Fill cache to MAX_SEQ_LEN - 1
        $display("  Filling cache to %0d tokens...", MAX_SEQ_LEN - 1);
        for (int i = 0; i < MAX_SEQ_LEN - 1; i++) begin
            @(posedge clk);
            new_token = 1;
            @(posedge clk);
            new_token = 0;

            // Verify no eviction before full
            if (evict_valid) begin
                $display("FAIL: evict_valid should not be set at token %0d", i);
                errors++;
            end
        end

        @(posedge clk);

        if (cache_len != MAX_SEQ_LEN - 1) begin
            $display("FAIL: cache_len should be %0d, got %0d", MAX_SEQ_LEN - 1, cache_len);
            errors++;
        end

        // Add one more token to trigger eviction
        $display("  Adding final token to trigger eviction...");
        @(posedge clk);
        new_token = 1;
        @(posedge clk);
        new_token = 0;
        @(posedge clk);

        // Eviction should have been signaled
        // Note: evict_valid is only asserted for one cycle during new_token
        // So we need to check during the new_token cycle
        // Let's re-test with proper timing

        // Reset and try again with proper observation
        @(posedge clk);
        new_sequence = 1;
        @(posedge clk);
        new_sequence = 0;

        // Fill to MAX_SEQ_LEN - 1
        for (int i = 0; i < MAX_SEQ_LEN - 1; i++) begin
            @(posedge clk);
            new_token = 1;
            @(posedge clk);
            new_token = 0;
        end

        // Now add final token and check eviction
        @(posedge clk);
        new_token = 1;

        // Check on next cycle (when eviction logic evaluates)
        @(posedge clk);
        if (!evict_valid) begin
            $display("FAIL: evict_valid should be asserted when cache full");
            errors++;
        end else begin
            // Check evict_pos
            automatic logic [$clog2(MAX_SEQ_LEN)-1:0] expected_evict;
            expected_evict = (MAX_SEQ_LEN - 1) - MAX_SEQ_LEN + 1;  // Should be 0
            if (evict_pos != expected_evict) begin
                $display("FAIL: evict_pos should be %0d, got %0d", expected_evict, evict_pos);
                errors++;
            end
        end

        new_token = 0;
        @(posedge clk);

        // evict_valid should be deasserted now
        if (evict_valid) begin
            $display("FAIL: evict_valid should be deasserted after one cycle");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 4 - Cache full condition handled correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Address Alignment
    //=========================================================================
    task automatic test_address_alignment();
        int errors;
        logic [SRAM_ADDR_W-1:0] head_start_addr [0:NUM_HEADS-1];
        logic [SRAM_ADDR_W-1:0] head_end_addr [0:NUM_HEADS-1];

        errors = 0;

        $display("\n=================================================");
        $display("Test 5: Address Alignment");
        $display("=================================================");

        // Start new sequence
        @(posedge clk);
        new_sequence = 1;
        head_id = 0;
        @(posedge clk);
        new_sequence = 0;

        // Add several tokens and check alignment
        for (int i = 0; i < 20; i++) begin
            @(posedge clk);

            // All addresses should be 64-byte aligned (HEAD_DIM = 64)
            if ((k_write_addr % 64) != 0) begin
                $display("FAIL: Token %0d - k_write_addr %h not 64-byte aligned", i, k_write_addr);
                errors++;
            end

            if ((v_write_addr % 64) != 0) begin
                $display("FAIL: Token %0d - v_write_addr %h not 64-byte aligned", i, v_write_addr);
                errors++;
            end

            if ((k_read_base % 64) != 0) begin
                $display("FAIL: Token %0d - k_read_base %h not 64-byte aligned", i, k_read_base);
                errors++;
            end

            if ((v_read_base % 64) != 0) begin
                $display("FAIL: Token %0d - v_read_base %h not 64-byte aligned", i, v_read_base);
                errors++;
            end

            new_token = 1;
            @(posedge clk);
            new_token = 0;
        end

        // Check all heads don't overlap
        for (int h = 0; h < NUM_HEADS; h++) begin
            head_id = h;
            @(posedge clk);

            head_start_addr[h] = k_read_base;  // Start
            head_end_addr[h] = v_read_base + (MAX_SEQ_LEN * HEAD_DIM);  // End
        end

        // Verify no overlap
        for (int h1 = 0; h1 < NUM_HEADS; h1++) begin
            for (int h2 = h1 + 1; h2 < NUM_HEADS; h2++) begin
                // Check if ranges overlap
                if ((head_start_addr[h1] < head_end_addr[h2]) &&
                    (head_start_addr[h2] < head_end_addr[h1])) begin
                    $display("FAIL: Head %0d and Head %0d address ranges overlap", h1, h2);
                    $display("  Head %0d: %h - %h", h1, head_start_addr[h1], head_end_addr[h1]);
                    $display("  Head %0d: %h - %h", h2, head_start_addr[h2], head_end_addr[h2]);
                    errors++;
                end
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 5 - Address alignment correct");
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
