//-----------------------------------------------------------------------------
// File: tb_dma_engine.sv
// Description: Testbench for DMA Engine
//              Tests AXI4 interface, descriptor processing, and SRAM interface
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_dma_engine
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int AXI_DATA_WIDTH  = 512;
    parameter int AXI_ADDR_WIDTH  = 40;
    parameter int SRAM_DATA_WIDTH = 512;
    parameter int SRAM_ADDR_WIDTH = 20;
    parameter int DESC_FIFO_DEPTH = 16;

    parameter int CLK_PERIOD = 10;  // 100 MHz

    //=========================================================================
    // Signals
    //=========================================================================
    logic clk;
    logic rst_n;

    // Descriptor interface
    logic desc_valid;
    dma_desc_t desc_data;
    logic desc_ready;

    // Completion interface
    logic done_valid;
    logic [7:0] done_tag;
    logic done_error;

    // AXI4 Write Address Channel
    logic m_axi_awvalid;
    logic [AXI_ADDR_WIDTH-1:0] m_axi_awaddr;
    logic [7:0] m_axi_awlen;
    logic [2:0] m_axi_awsize;
    logic [1:0] m_axi_awburst;
    logic m_axi_awready;

    // AXI4 Write Data Channel
    logic m_axi_wvalid;
    logic [AXI_DATA_WIDTH-1:0] m_axi_wdata;
    logic [AXI_DATA_WIDTH/8-1:0] m_axi_wstrb;
    logic m_axi_wlast;
    logic m_axi_wready;

    // AXI4 Write Response Channel
    logic m_axi_bvalid;
    logic [1:0] m_axi_bresp;
    logic m_axi_bready;

    // AXI4 Read Address Channel
    logic m_axi_arvalid;
    logic [AXI_ADDR_WIDTH-1:0] m_axi_araddr;
    logic [7:0] m_axi_arlen;
    logic [2:0] m_axi_arsize;
    logic [1:0] m_axi_arburst;
    logic m_axi_arready;

    // AXI4 Read Data Channel
    logic m_axi_rvalid;
    logic [AXI_DATA_WIDTH-1:0] m_axi_rdata;
    logic [1:0] m_axi_rresp;
    logic m_axi_rlast;
    logic m_axi_rready;

    // SRAM interface
    logic sram_req;
    logic sram_wen;
    logic [SRAM_ADDR_WIDTH-1:0] sram_addr;
    logic [SRAM_DATA_WIDTH-1:0] sram_wdata;
    logic [SRAM_DATA_WIDTH-1:0] sram_rdata;
    logic sram_valid;

    //=========================================================================
    // Memory Models
    //=========================================================================
    // DRAM model (simplified, using associative array)
    logic [AXI_DATA_WIDTH-1:0] dram_mem [logic [AXI_ADDR_WIDTH-1:0]];

    // SRAM model
    logic [SRAM_DATA_WIDTH-1:0] sram_mem [logic [SRAM_ADDR_WIDTH-1:0]];

    //=========================================================================
    // Test Control
    //=========================================================================
    int tests_passed;
    int tests_failed;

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
    dma_engine #(
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .SRAM_DATA_WIDTH(SRAM_DATA_WIDTH),
        .SRAM_ADDR_WIDTH(SRAM_ADDR_WIDTH),
        .DESC_FIFO_DEPTH(DESC_FIFO_DEPTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .desc_valid(desc_valid),
        .desc_data(desc_data),
        .desc_ready(desc_ready),
        .done_valid(done_valid),
        .done_tag(done_tag),
        .done_error(done_error),
        .m_axi_awvalid(m_axi_awvalid),
        .m_axi_awaddr(m_axi_awaddr),
        .m_axi_awlen(m_axi_awlen),
        .m_axi_awsize(m_axi_awsize),
        .m_axi_awburst(m_axi_awburst),
        .m_axi_awready(m_axi_awready),
        .m_axi_wvalid(m_axi_wvalid),
        .m_axi_wdata(m_axi_wdata),
        .m_axi_wstrb(m_axi_wstrb),
        .m_axi_wlast(m_axi_wlast),
        .m_axi_wready(m_axi_wready),
        .m_axi_bvalid(m_axi_bvalid),
        .m_axi_bresp(m_axi_bresp),
        .m_axi_bready(m_axi_bready),
        .m_axi_arvalid(m_axi_arvalid),
        .m_axi_araddr(m_axi_araddr),
        .m_axi_arlen(m_axi_arlen),
        .m_axi_arsize(m_axi_arsize),
        .m_axi_arburst(m_axi_arburst),
        .m_axi_arready(m_axi_arready),
        .m_axi_rvalid(m_axi_rvalid),
        .m_axi_rdata(m_axi_rdata),
        .m_axi_rresp(m_axi_rresp),
        .m_axi_rlast(m_axi_rlast),
        .m_axi_rready(m_axi_rready),
        .sram_req(sram_req),
        .sram_wen(sram_wen),
        .sram_addr(sram_addr),
        .sram_wdata(sram_wdata),
        .sram_rdata(sram_rdata),
        .sram_valid(sram_valid)
    );

    //=========================================================================
    // AXI4 Read Channel BFM
    //=========================================================================
    initial begin
        m_axi_arready = 1;
        m_axi_rvalid = 0;
        m_axi_rdata = '0;
        m_axi_rresp = 2'b00;  // OKAY
        m_axi_rlast = 0;

        forever begin
            @(posedge clk);
            if (m_axi_arvalid && m_axi_arready) begin
                // Read request accepted
                automatic logic [AXI_ADDR_WIDTH-1:0] addr = m_axi_araddr;
                automatic int beat_count = m_axi_arlen + 1;

                $display("[BFM] AXI Read: arlen=%0d, beat_count=%0d, addr=%h", m_axi_arlen, beat_count, addr);

                // Send read data beats
                for (int i = 0; i < beat_count; i++) begin
                    m_axi_rvalid = 1;
                    m_axi_rdata = dram_mem.exists(addr) ? dram_mem[addr] : '0;
                    m_axi_rresp = 2'b00;  // OKAY
                    m_axi_rlast = (i == beat_count - 1);

                    if (i < 3 || i >= beat_count - 2)
                        $display("[BFM] Beat i=%0d, rlast=%0b, addr=%h", i, m_axi_rlast, addr);

                    @(posedge clk);
                    while (!m_axi_rready) @(posedge clk);

                    addr = addr + 64;  // Next beat address
                end

                $display("[BFM] Read burst complete, sent %0d beats", beat_count);

                m_axi_rvalid = 0;
                m_axi_rlast = 0;
            end
        end
    end

    //=========================================================================
    // AXI4 Write Channel BFM
    //=========================================================================
    initial begin
        m_axi_awready = 1;
        m_axi_wready = 1;
        m_axi_bvalid = 0;
        m_axi_bresp = 2'b00;  // OKAY

        forever begin
            @(posedge clk);
            if (m_axi_awvalid && m_axi_awready) begin
                // Write address accepted
                automatic logic [AXI_ADDR_WIDTH-1:0] addr = m_axi_awaddr;
                automatic int beat_count = m_axi_awlen + 1;

                // Receive write data beats
                for (int i = 0; i < beat_count; i++) begin
                    @(posedge clk);
                    while (!m_axi_wvalid) @(posedge clk);

                    // Store data
                    dram_mem[addr] = m_axi_wdata;
                    addr = addr + 64;

                    if (m_axi_wlast) break;
                end

                // Send write response
                @(posedge clk);
                m_axi_bvalid = 1;
                m_axi_bresp = 2'b00;  // OKAY

                while (!m_axi_bready) @(posedge clk);
                @(posedge clk);
                m_axi_bvalid = 0;
            end
        end
    end

    //=========================================================================
    // SRAM Model
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sram_valid <= 1'b0;
            sram_rdata <= '0;
        end else begin
            sram_valid <= 1'b0;

            if (sram_req) begin
                if (sram_wen) begin
                    // Write to SRAM
                    sram_mem[sram_addr] = sram_wdata;
                end else begin
                    // Read from SRAM (1 cycle latency)
                    sram_valid <= 1'b1;
                    sram_rdata <= sram_mem.exists(sram_addr) ? sram_mem[sram_addr] : '0;
                end
            end
        end
    end

    //=========================================================================
    // Helper Tasks
    //=========================================================================
    task automatic reset_dut();
        rst_n = 0;
        desc_valid = 0;
        desc_data = '0;
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);
    endtask

    task automatic send_descriptor(input dma_desc_t desc);
        @(posedge clk);
        desc_valid = 1;
        desc_data = desc;
        @(posedge clk);
        while (!desc_ready) @(posedge clk);
        desc_valid = 0;
    endtask

    task automatic wait_for_completion(output logic error);
        while (!done_valid) @(posedge clk);
        error = done_error;
        @(posedge clk);
    endtask

    //=========================================================================
    // Test 1: Single Read Transfer (DRAM → SRAM)
    //=========================================================================
    task automatic test_single_read();
        dma_desc_t desc;
        logic error;
        int errors;
        logic [AXI_ADDR_WIDTH-1:0] dram_base;
        logic [SRAM_ADDR_WIDTH-1:0] sram_base;
        int transfer_size;

        errors = 0;
        dram_base = 40'h1000;
        sram_base = 20'h0;
        transfer_size = 4096;  // 4 KB = 64 beats

        $display("\n=================================================");
        $display("Test 1: Single Read Transfer (DRAM → SRAM)");
        $display("=================================================");

        // Initialize DRAM with test data
        for (int i = 0; i < 64; i++) begin
            dram_mem[dram_base + i*64] = 512'(i) << 64 | 512'hDEAD_BEEF_0000 + i;
        end

        // Create descriptor
        desc.tag = 8'h01;
        desc.direction = 1'b0;  // DRAM → SRAM
        desc.dram_addr = dram_base;
        desc.sram_addr = sram_base;
        desc.length = transfer_size;
        desc.last = 1'b1;

        // Send descriptor
        send_descriptor(desc);

        // Wait for completion
        wait_for_completion(error);

        if (error) begin
            $display("FAIL: Transfer completed with error");
            errors++;
        end

        // Verify SRAM data
        for (int i = 0; i < 64; i++) begin
            automatic logic [511:0] expected = 512'(i) << 64 | 512'hDEAD_BEEF_0000 + i;
            if (!sram_mem.exists(sram_base + i) || sram_mem[sram_base + i] !== expected) begin
                $display("FAIL: SRAM[%0d] mismatch - expected %h, got %h",
                         i, expected, sram_mem[sram_base + i]);
                errors++;
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - Single read transfer");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Single Write Transfer (SRAM → DRAM)
    //=========================================================================
    task automatic test_single_write();
        dma_desc_t desc;
        logic error;
        int errors;
        logic [AXI_ADDR_WIDTH-1:0] dram_base;
        logic [SRAM_ADDR_WIDTH-1:0] sram_base;
        int transfer_size;

        errors = 0;
        dram_base = 40'h2000;
        sram_base = 20'h100;
        transfer_size = 4096;  // 4 KB

        $display("\n=================================================");
        $display("Test 2: Single Write Transfer (SRAM → DRAM)");
        $display("=================================================");

        // Initialize SRAM with test data
        for (int i = 0; i < 64; i++) begin
            sram_mem[sram_base + i] = 512'(i) << 64 | 512'hCAFE_BABE_0000 + i;
        end

        // Create descriptor
        desc.tag = 8'h02;
        desc.direction = 1'b1;  // SRAM → DRAM
        desc.dram_addr = dram_base;
        desc.sram_addr = sram_base;
        desc.length = transfer_size;
        desc.last = 1'b1;

        // Send descriptor
        send_descriptor(desc);

        // Wait for completion
        wait_for_completion(error);

        if (error) begin
            $display("FAIL: Transfer completed with error");
            errors++;
        end

        // Verify DRAM data
        for (int i = 0; i < 64; i++) begin
            automatic logic [511:0] expected = 512'(i) << 64 | 512'hCAFE_BABE_0000 + i;
            automatic logic [AXI_ADDR_WIDTH-1:0] addr = dram_base + i*64;
            if (!dram_mem.exists(addr) || dram_mem[addr] !== expected) begin
                $display("FAIL: DRAM[%h] mismatch - expected %h, got %h",
                         addr, expected, dram_mem[addr]);
                errors++;
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - Single write transfer");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: Large Burst Transfer
    //=========================================================================
    task automatic test_large_burst();
        dma_desc_t desc;
        logic error;
        int errors;
        logic [AXI_ADDR_WIDTH-1:0] dram_base;
        logic [SRAM_ADDR_WIDTH-1:0] sram_base;
        int transfer_size;
        int num_beats;

        errors = 0;
        dram_base = 40'h10000;
        sram_base = 20'h200;
        transfer_size = 1024 * 1024;  // 1 MB (requires multiple bursts)
        num_beats = transfer_size / 64;

        $display("\n=================================================");
        $display("Test 3: Large Burst Transfer (1 MB)");
        $display("=================================================");

        // Initialize DRAM with test pattern
        for (int i = 0; i < 256; i++) begin  // Test first 256 beats
            dram_mem[dram_base + i*64] = 512'(i) << 64 | 512'h5555_0000 + i;
        end

        // Create descriptor
        desc.tag = 8'h03;
        desc.direction = 1'b0;  // DRAM → SRAM
        desc.dram_addr = dram_base;
        desc.sram_addr = sram_base;
        desc.length = transfer_size;
        desc.last = 1'b1;

        // Send descriptor
        send_descriptor(desc);

        // Wait for completion
        wait_for_completion(error);

        if (error) begin
            $display("FAIL: Transfer completed with error");
            errors++;
        end

        // Verify first 256 beats in SRAM
        for (int i = 0; i < 256; i++) begin
            automatic logic [511:0] expected = 512'(i) << 64 | 512'h5555_0000 + i;
            if (!sram_mem.exists(sram_base + i) || sram_mem[sram_base + i] !== expected) begin
                $display("FAIL: SRAM[%0d] mismatch", i);
                errors++;
                if (errors > 10) break;  // Limit error output
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 3 - Large burst transfer");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: Descriptor Chaining
    //=========================================================================
    task automatic test_descriptor_chaining();
        dma_desc_t desc[4];
        logic error;
        int errors;
        int completions;

        errors = 0;
        completions = 0;

        $display("\n=================================================");
        $display("Test 4: Descriptor Chaining");
        $display("=================================================");

        // Create 4 descriptors
        for (int i = 0; i < 4; i++) begin
            desc[i].tag = 8'h10 + i;
            desc[i].direction = (i % 2);  // Alternate read/write
            desc[i].dram_addr = 40'h20000 + i * 4096;
            desc[i].sram_addr = 20'h400 + i * 64;
            desc[i].length = 4096;
            desc[i].last = (i == 3);

            // Initialize memory
            if (desc[i].direction == 1'b0) begin
                // Read: init DRAM
                for (int j = 0; j < 64; j++) begin
                    dram_mem[desc[i].dram_addr + j*64] = 512'(i*100 + j);
                end
            end else begin
                // Write: init SRAM
                for (int j = 0; j < 64; j++) begin
                    sram_mem[desc[i].sram_addr + j] = 512'(i*100 + j);
                end
            end
        end

        // Send all descriptors
        for (int i = 0; i < 4; i++) begin
            send_descriptor(desc[i]);
        end

        // Wait for all completions
        fork
            begin
                for (int i = 0; i < 4; i++) begin
                    wait_for_completion(error);
                    if (error) errors++;
                    completions++;
                end
            end
            begin
                repeat(10000) @(posedge clk);
                $display("FAIL: Timeout waiting for completions");
                errors++;
            end
        join_any
        disable fork;

        if (completions != 4) begin
            $display("FAIL: Expected 4 completions, got %0d", completions);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 4 - Descriptor chaining");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Backpressure Handling
    //=========================================================================
    task automatic test_backpressure();
        dma_desc_t desc;
        logic error;
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 5: Backpressure Handling");
        $display("=================================================");

        // Initialize DRAM
        for (int i = 0; i < 64; i++) begin
            dram_mem[40'h30000 + i*64] = 512'hAAAA_0000 + i;
        end

        // Create descriptor
        desc.tag = 8'h05;
        desc.direction = 1'b0;
        desc.dram_addr = 40'h30000;
        desc.sram_addr = 20'h600;
        desc.length = 4096;
        desc.last = 1'b1;

        // Apply backpressure intermittently
        fork
            begin
                send_descriptor(desc);
                wait_for_completion(error);
                if (error) errors++;
            end
            begin
                // Toggle AXI ready signals
                for (int i = 0; i < 200; i++) begin
                    @(posedge clk);
                    m_axi_arready = (i % 3 != 0);
                end
                m_axi_arready = 1;
            end
        join

        // Verify data still transferred correctly
        for (int i = 0; i < 64; i++) begin
            automatic logic [511:0] expected = 512'hAAAA_0000 + i;
            if (!sram_mem.exists(20'h600 + i) || sram_mem[20'h600 + i] !== expected) begin
                $display("FAIL: SRAM[%0d] mismatch with backpressure", i);
                errors++;
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 5 - Backpressure handling");
            tests_passed++;
        end else begin
            $display("FAIL: Test 5 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Test 6: Error Handling
    //=========================================================================
    task automatic test_error_handling();
        dma_desc_t desc;
        logic error;
        int errors;

        errors = 0;

        $display("\n=================================================");
        $display("Test 6: Error Handling");
        $display("=================================================");

        // Create descriptor
        desc.tag = 8'h06;
        desc.direction = 1'b0;
        desc.dram_addr = 40'h40000;
        desc.sram_addr = 20'h700;
        desc.length = 4096;
        desc.last = 1'b1;

        // Inject error response
        fork
            begin
                send_descriptor(desc);
                wait_for_completion(error);
            end
            begin
                // Wait for AXI read transaction and inject error
                @(posedge clk);
                wait(m_axi_arvalid && m_axi_arready);
                m_axi_rresp = 2'b10;  // SLVERR
                @(posedge clk);
                m_axi_rresp = 2'b00;  // Back to OKAY
            end
        join

        if (!error) begin
            $display("FAIL: Error not reported in completion");
            errors++;
        end else begin
            $display("  Error correctly detected and reported");
        end

        if (errors == 0) begin
            $display("PASS: Test 6 - Error handling");
            tests_passed++;
        end else begin
            $display("FAIL: Test 6 - %0d errors", errors);
            tests_failed++;
        end

        repeat(10) @(posedge clk);
    endtask

    //=========================================================================
    // Main Test Sequence
    //=========================================================================
    initial begin
        tests_passed = 0;
        tests_failed = 0;

        $display("=================================================");
        $display("DMA Engine Testbench");
        $display("=================================================");

        reset_dut();

        test_single_read();
        test_single_write();
        test_large_burst();
        test_descriptor_chaining();
        test_backpressure();
        test_error_handling();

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

    // Timeout watchdog
    initial begin
        repeat(100000) @(posedge clk);
        $display("\n*** TESTBENCH TIMEOUT ***\n");
        $finish;
    end

endmodule
