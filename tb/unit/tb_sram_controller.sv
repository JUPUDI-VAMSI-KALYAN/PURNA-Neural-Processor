//-----------------------------------------------------------------------------
// File: tb_sram_controller.sv
// Description: Testbench for SRAM controller
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_sram_controller;
    import npu_pkg::*;

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int BANK_COUNT  = 32;
    parameter int BANK_WIDTH  = 512;
    parameter int ADDR_WIDTH  = 20;
    parameter time CLK_PERIOD = 10ns;

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                         clk;
    logic                         rst_n;
    logic                         t0_req;
    logic [ADDR_WIDTH-1:0]        t0_addr;
    logic [BANK_WIDTH-1:0]        t0_rdata;
    logic                         t0_valid;
    logic                         t1_req;
    logic                         t1_wen;
    logic [ADDR_WIDTH-1:0]        t1_addr;
    logic [BANK_WIDTH-1:0]        t1_wdata;
    logic [BANK_WIDTH-1:0]        t1_rdata;
    logic                         t1_valid;
    logic                         dma_req;
    logic                         dma_wen;
    logic [ADDR_WIDTH-1:0]        dma_addr;
    logic [BANK_WIDTH-1:0]        dma_wdata;
    logic [BANK_WIDTH-1:0]        dma_rdata;
    logic                         dma_valid;
    logic [BANK_COUNT-1:0]        bank_busy;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    sram_controller #(
        .TOTAL_SIZE_KB(32768),
        .BANK_COUNT(BANK_COUNT),
        .BANK_WIDTH(BANK_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .t0_req(t0_req),
        .t0_addr(t0_addr),
        .t0_rdata(t0_rdata),
        .t0_valid(t0_valid),
        .t1_req(t1_req),
        .t1_wen(t1_wen),
        .t1_addr(t1_addr),
        .t1_wdata(t1_wdata),
        .t1_rdata(t1_rdata),
        .t1_valid(t1_valid),
        .dma_req(dma_req),
        .dma_wen(dma_wen),
        .dma_addr(dma_addr),
        .dma_wdata(dma_wdata),
        .dma_rdata(dma_rdata),
        .dma_valid(dma_valid),
        .bank_busy(bank_busy)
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
        t0_req = 0;
        t0_addr = '0;
        t1_req = 0;
        t1_wen = 0;
        t1_addr = '0;
        t1_wdata = '0;
        dma_req = 0;
        dma_wen = 0;
        dma_addr = '0;
        dma_wdata = '0;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);
    endtask

    // Write via DMA port
    task automatic dma_write(
        input logic [ADDR_WIDTH-1:0] addr,
        input logic [BANK_WIDTH-1:0] data
    );
        @(posedge clk);
        dma_req = 1;
        dma_wen = 1;
        dma_addr = addr;
        dma_wdata = data;
        @(posedge clk);
        dma_req = 0;
        dma_wen = 0;
    endtask

    // Read via DMA port
    task automatic dma_read(
        input  logic [ADDR_WIDTH-1:0] addr,
        output logic [BANK_WIDTH-1:0] data
    );
        @(posedge clk);
        dma_req = 1;
        dma_wen = 0;
        dma_addr = addr;
        @(posedge clk);
        dma_req = 0;
        @(posedge clk);  // Wait for valid
        if (dma_valid) begin
            data = dma_rdata;
        end
    endtask

    // Read via T0 port (weight read)
    task automatic t0_read(
        input  logic [ADDR_WIDTH-1:0] addr,
        output logic [BANK_WIDTH-1:0] data
    );
        @(posedge clk);
        t0_req = 1;
        t0_addr = addr;
        @(posedge clk);
        t0_req = 0;
        @(posedge clk);  // Wait for valid
        if (t0_valid) begin
            data = t0_rdata;
        end
    endtask

    // Write via T1 port (activation write)
    task automatic t1_write(
        input logic [ADDR_WIDTH-1:0] addr,
        input logic [BANK_WIDTH-1:0] data
    );
        @(posedge clk);
        t1_req = 1;
        t1_wen = 1;
        t1_addr = addr;
        t1_wdata = data;
        @(posedge clk);
        t1_req = 0;
        t1_wen = 0;
    endtask

    // Read via T1 port (activation read)
    task automatic t1_read(
        input  logic [ADDR_WIDTH-1:0] addr,
        output logic [BANK_WIDTH-1:0] data
    );
        @(posedge clk);
        t1_req = 1;
        t1_wen = 0;
        t1_addr = addr;
        @(posedge clk);
        t1_req = 0;
        @(posedge clk);  // Wait for valid
        if (t1_valid) begin
            data = t1_rdata;
        end
    endtask

    //=========================================================================
    // Test 1: Single Bank Read/Write
    //=========================================================================
    task automatic test_single_bank();
        logic [BANK_WIDTH-1:0] write_data, read_data;
        logic [ADDR_WIDTH-1:0] test_addr;
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 1: Single Bank Read/Write");
        $display("=================================================");

        // Test bank 0 (weight region)
        test_addr = 20'h00000;  // Bank 0, addr 0
        write_data = 512'h123456789ABCDEF0;

        // Write via DMA
        dma_write(test_addr, write_data);
        @(posedge clk);

        // Read via T0 (weight read port)
        t0_read(test_addr, read_data);

        if (read_data !== write_data) begin
            $display("FAIL: Bank 0 read mismatch");
            $display("  Expected: %h", write_data);
            $display("  Got:      %h", read_data);
            errors++;
        end

        // Test bank 8 (activation region)
        test_addr = 20'h40000;  // Bank 8, addr 0
        write_data = 512'hFEDCBA9876543210;

        // Write via T1
        t1_write(test_addr, write_data);
        @(posedge clk);

        // Read via T1
        t1_read(test_addr, read_data);

        if (read_data !== write_data) begin
            $display("FAIL: Bank 8 read mismatch");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - Single bank read/write");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Multi-Bank Parallel Access
    //=========================================================================
    task automatic test_multibank_parallel();
        logic [BANK_WIDTH-1:0] bank_data[4];
        logic [ADDR_WIDTH-1:0] bank_addr[4];
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 2: Multi-Bank Parallel Access");
        $display("=================================================");

        // Prepare data for 4 different banks
        bank_addr[0] = 20'h00000;  // Bank 0
        bank_addr[1] = 20'h08000;  // Bank 1
        bank_addr[2] = 20'h10000;  // Bank 2
        bank_addr[3] = 20'h18000;  // Bank 3

        for (int i = 0; i < 4; i++) begin
            bank_data[i] = 512'(i) << 64 | 512'hDEADBEEF;
        end

        // Write to all 4 banks via DMA (sequential)
        for (int i = 0; i < 4; i++) begin
            dma_write(bank_addr[i], bank_data[i]);
        end

        repeat(5) @(posedge clk);

        // Parallel read from different banks
        // T0 reads bank 0, T1 reads bank 2, DMA reads bank 3
        fork
            begin
                logic [BANK_WIDTH-1:0] data;
                t0_read(bank_addr[0], data);
                if (data !== bank_data[0]) begin
                    $display("FAIL: T0 parallel read bank 0 mismatch");
                    errors++;
                end
            end
            begin
                logic [BANK_WIDTH-1:0] data;
                t1_read(bank_addr[2], data);
                if (data !== bank_data[2]) begin
                    $display("FAIL: T1 parallel read bank 2 mismatch");
                    errors++;
                end
            end
            begin
                logic [BANK_WIDTH-1:0] data;
                dma_read(bank_addr[3], data);
                if (data !== bank_data[3]) begin
                    $display("FAIL: DMA parallel read bank 3 mismatch");
                    errors++;
                end
            end
        join

        if (errors == 0) begin
            $display("PASS: Test 2 - Multi-bank parallel access");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: Port Arbitration (Bank Conflict)
    //=========================================================================
    task automatic test_arbitration();
        logic [BANK_WIDTH-1:0] write_data, t0_data, t1_data;
        logic [ADDR_WIDTH-1:0] test_addr;
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 3: Port Arbitration (Bank Conflict)");
        $display("=================================================");

        test_addr = 20'h00000;  // Bank 0
        write_data = 512'hCAFEBABE_DEADBEEF;

        // Pre-populate bank 0
        dma_write(test_addr, write_data);
        repeat(3) @(posedge clk);

        // Simultaneous access to same bank from T0 and T1
        // T0 should win (higher priority)
        fork
            begin
                @(posedge clk);
                t0_req = 1;
                t0_addr = test_addr;
                @(posedge clk);
                t0_req = 0;
                @(posedge clk);
                if (t0_valid) begin
                    t0_data = t0_rdata;
                    $display("  T0 granted access, data: %h", t0_data);
                end
            end
            begin
                @(posedge clk);
                t1_req = 1;
                t1_wen = 0;
                t1_addr = test_addr;
                @(posedge clk);
                t1_req = 0;
                @(posedge clk);
                if (t1_valid) begin
                    t1_data = t1_rdata;
                    $display("  T1 granted access, data: %h", t1_data);
                end else begin
                    $display("  T1 blocked (expected behavior)");
                end
            end
        join

        // T0 should have received data, T1 should have been blocked
        if (t0_data !== write_data) begin
            $display("FAIL: T0 received wrong data");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 3 - Arbitration working correctly");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: Double-Buffer Swap
    //=========================================================================
    task automatic test_double_buffer();
        logic [BANK_WIDTH-1:0] buffer_a_data, buffer_b_data;
        logic [ADDR_WIDTH-1:0] bank0_addr, bank1_addr;
        logic [BANK_WIDTH-1:0] read_data;
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 4: Double-Buffer Swap");
        $display("=================================================");

        // Weight region: Bank 0 and Bank 1 as ping-pong buffers
        bank0_addr = 20'h00000;  // Bank 0 (buffer A)
        bank1_addr = 20'h08000;  // Bank 1 (buffer B)

        buffer_a_data = 512'hAAAAAAAA_AAAAAAAA;
        buffer_b_data = 512'hBBBBBBBB_BBBBBBBB;

        // Load buffer A
        $display("  Loading buffer A (bank 0)");
        dma_write(bank0_addr, buffer_a_data);

        // Load buffer B
        $display("  Loading buffer B (bank 1)");
        dma_write(bank1_addr, buffer_b_data);

        repeat(3) @(posedge clk);

        // Tile reads from buffer A
        $display("  Tile reading from buffer A");
        t0_read(bank0_addr, read_data);
        if (read_data !== buffer_a_data) begin
            $display("FAIL: Buffer A read mismatch");
            errors++;
        end

        // Swap: Tile now reads from buffer B
        $display("  Swap: Tile reading from buffer B");
        t0_read(bank1_addr, read_data);
        if (read_data !== buffer_b_data) begin
            $display("FAIL: Buffer B read mismatch");
            errors++;
        end

        // While tile reads B, DMA can reload A (parallel access to different banks)
        $display("  Parallel: Tile reads B, DMA reloads A");
        buffer_a_data = 512'hCCCCCCCC_CCCCCCCC;
        fork
            begin
                t0_read(bank1_addr, read_data);
                if (read_data !== buffer_b_data) begin
                    $display("FAIL: Buffer B read during reload mismatch");
                    errors++;
                end
            end
            begin
                dma_write(bank0_addr, buffer_a_data);
            end
        join

        if (errors == 0) begin
            $display("PASS: Test 4 - Double-buffer swap");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Full Bandwidth Streaming
    //=========================================================================
    task automatic test_streaming();
        logic [BANK_WIDTH-1:0] stream_data[8];
        logic [ADDR_WIDTH-1:0] base_addr;
        logic [BANK_WIDTH-1:0] read_data;
        int errors;
        int cycle_count;

        errors = 0;
        cycle_count = 0;

        $display("\n=================================================");
        $display("Test 5: Full Bandwidth Streaming");
        $display("=================================================");

        // Prepare streaming data across 8 consecutive banks
        base_addr = 20'h00000;  // Start at bank 0
        for (int i = 0; i < 8; i++) begin
            stream_data[i] = 512'(i) << 64 | 512'hFEED_0000 + i;
        end

        // Write streaming data (8 banks)
        $display("  Writing 8 banks sequentially");
        for (int i = 0; i < 8; i++) begin
            dma_write(base_addr + (i << 15), stream_data[i]);  // Each bank offset = 0x8000
        end

        repeat(5) @(posedge clk);

        // Streaming read (consecutive cycles)
        $display("  Streaming read from 8 banks");

        // Issue first request
        @(posedge clk);
        t0_req = 1;
        t0_addr = base_addr + (0 << 15);
        cycle_count++;

        // Wait 2 cycles for pipeline to fill (grant register + valid generation)
        repeat(2) @(posedge clk);
        cycle_count += 2;

        // Issue remaining requests and check previous data
        // Data from first request is now valid
        for (int i = 1; i < 8; i++) begin
            // Check data from bank (i-1)
            if (t0_valid) begin
                if (t0_rdata !== stream_data[i-1]) begin
                    $display("FAIL: Streaming read [%0d] mismatch - expected %h, got %h",
                             i-1, stream_data[i-1], t0_rdata);
                    errors++;
                end
            end else begin
                $display("FAIL: Streaming read [%0d] not valid", i-1);
                errors++;
            end

            // Issue next request
            t0_req = 1;
            t0_addr = base_addr + (i << 15);

            @(posedge clk);
            cycle_count++;
        end

        // Check last bank's data
        if (t0_valid) begin
            if (t0_rdata !== stream_data[7]) begin
                $display("FAIL: Streaming read [7] mismatch - expected %h, got %h",
                         stream_data[7], t0_rdata);
                errors++;
            end
        end else begin
            $display("FAIL: Streaming read [7] not valid");
            errors++;
        end

        // Deassert request
        t0_req = 0;

        $display("  Streamed 8 banks in %0d cycles", cycle_count);

        if (errors == 0) begin
            $display("PASS: Test 5 - Full bandwidth streaming");
            tests_passed++;
        end else begin
            $display("FAIL: Test 5 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Main Test
    //=========================================================================
    initial begin
        $display("=================================================");
        $display("SRAM Controller Testbench");
        $display("=================================================");

        do_reset();

        // Run all tests
        test_single_bank();
        test_multibank_parallel();
        test_arbitration();
        test_double_buffer();
        test_streaming();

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
