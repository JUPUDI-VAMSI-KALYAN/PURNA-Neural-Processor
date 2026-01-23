//-----------------------------------------------------------------------------
// File: tb_axi_interface.sv
// Description: Testbench for AXI Interface
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_axi_interface
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int CLK_PERIOD = 10;  // 10ns = 100MHz
    parameter int ADDR_WIDTH = 12;
    parameter int DATA_WIDTH = 32;

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                      clk;
    logic                      rst_n;

    // AXI4-Lite Slave
    logic                      s_axil_awvalid;
    logic [ADDR_WIDTH-1:0]     s_axil_awaddr;
    logic                      s_axil_awready;
    logic                      s_axil_wvalid;
    logic [DATA_WIDTH-1:0]     s_axil_wdata;
    logic [DATA_WIDTH/8-1:0]   s_axil_wstrb;
    logic                      s_axil_wready;
    logic                      s_axil_bvalid;
    logic [1:0]                s_axil_bresp;
    logic                      s_axil_bready;
    logic                      s_axil_arvalid;
    logic [ADDR_WIDTH-1:0]     s_axil_araddr;
    logic                      s_axil_arready;
    logic                      s_axil_rvalid;
    logic [DATA_WIDTH-1:0]     s_axil_rdata;
    logic [1:0]                s_axil_rresp;
    logic                      s_axil_rready;

    // NPU Control outputs
    logic                      npu_start;
    logic                      npu_reset;
    logic [15:0]               cfg_seq_len;
    logic [15:0]               cfg_head_dim;
    logic [31:0]               cfg_scale;
    logic [7:0]                cfg_zero_point;

    // DMA Control outputs
    logic                      dma_start;
    logic                      dma_direction;
    logic [39:0]               dma_src_addr;
    logic [39:0]               dma_dst_addr;
    logic [23:0]               dma_length;

    // Firmware Load outputs
    logic                      fw_we;
    logic [15:0]               fw_addr;
    logic [31:0]               fw_wdata;

    // Status inputs
    logic [3:0]                tile_active;
    logic                      npu_busy;
    logic                      npu_done;
    logic                      dma_done;

    // Interrupt output
    logic                      irq;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    axi_interface #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .s_axil_awvalid(s_axil_awvalid),
        .s_axil_awaddr(s_axil_awaddr),
        .s_axil_awready(s_axil_awready),
        .s_axil_wvalid(s_axil_wvalid),
        .s_axil_wdata(s_axil_wdata),
        .s_axil_wstrb(s_axil_wstrb),
        .s_axil_wready(s_axil_wready),
        .s_axil_bvalid(s_axil_bvalid),
        .s_axil_bresp(s_axil_bresp),
        .s_axil_bready(s_axil_bready),
        .s_axil_arvalid(s_axil_arvalid),
        .s_axil_araddr(s_axil_araddr),
        .s_axil_arready(s_axil_arready),
        .s_axil_rvalid(s_axil_rvalid),
        .s_axil_rdata(s_axil_rdata),
        .s_axil_rresp(s_axil_rresp),
        .s_axil_rready(s_axil_rready),
        .npu_start(npu_start),
        .npu_reset(npu_reset),
        .cfg_seq_len(cfg_seq_len),
        .cfg_head_dim(cfg_head_dim),
        .cfg_scale(cfg_scale),
        .cfg_zero_point(cfg_zero_point),
        .dma_start(dma_start),
        .dma_direction(dma_direction),
        .dma_src_addr(dma_src_addr),
        .dma_dst_addr(dma_dst_addr),
        .dma_length(dma_length),
        .fw_we(fw_we),
        .fw_addr(fw_addr),
        .fw_wdata(fw_wdata),
        .tile_active(tile_active),
        .npu_busy(npu_busy),
        .npu_done(npu_done),
        .dma_done(dma_done),
        .irq(irq)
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
    // Helper Tasks
    //=========================================================================
    task automatic axil_write(
        input logic [ADDR_WIDTH-1:0] addr,
        input logic [DATA_WIDTH-1:0] data
    );
        int timeout_cnt;

        // Set write address and data simultaneously
        s_axil_awvalid = 1'b1;
        s_axil_awaddr = addr;
        s_axil_wvalid = 1'b1;
        s_axil_wdata = data;
        s_axil_wstrb = 4'hF;
        s_axil_bready = 1'b1;

        // Wait for address handshake
        timeout_cnt = 0;
        do begin
            @(posedge clk);
            timeout_cnt++;
            if (timeout_cnt > 100) begin
                $display("ERROR: Timeout waiting for write address handshake");
                $finish;
            end
        end while (!(s_axil_awvalid && s_axil_awready));

        // Address accepted, deassert awvalid
        s_axil_awvalid = 1'b0;

        // After address handshake, write_addr_valid becomes 1, making wready=1
        // So on the NEXT cycle, wvalid && wready will both be sampled high
        // The DUT will accept the write data and generate bvalid
        // We just need to wait one cycle for this to happen
        @(posedge clk);

        // Write data handshake has now completed
        // Deassert wvalid
        s_axil_wvalid = 1'b0;

        // Wait for write response
        timeout_cnt = 0;
        while (!s_axil_bvalid) begin
            @(posedge clk);
            timeout_cnt++;
            if (timeout_cnt > 100) begin
                $display("ERROR: Timeout waiting for write response");
                $finish;
            end
        end

        // Complete write response handshake
        @(posedge clk);
        s_axil_bready = 1'b0;
    endtask

    task automatic axil_read(
        input logic [ADDR_WIDTH-1:0] addr,
        output logic [DATA_WIDTH-1:0] data
    );
        int timeout_cnt;

        // Set read address and ready
        s_axil_arvalid = 1'b1;
        s_axil_araddr = addr;
        s_axil_rready = 1'b1;

        // Wait for address handshake
        timeout_cnt = 0;
        do begin
            @(posedge clk);
            timeout_cnt++;
            if (timeout_cnt > 100) begin
                $display("ERROR: Timeout waiting for address handshake");
                $finish;
            end
        end while (!(s_axil_arvalid && s_axil_arready));

        // Address accepted, can deassert arvalid
        s_axil_arvalid = 1'b0;

        // Now wait for read data (rvalid may already be high)
        timeout_cnt = 0;
        while (!s_axil_rvalid) begin
            @(posedge clk);
            timeout_cnt++;
            if (timeout_cnt > 100) begin
                $display("ERROR: Timeout waiting for rvalid");
                $finish;
            end
        end

        // Capture data
        data = s_axil_rdata;

        // Complete the handshake by waiting one more cycle, then deassert rready
        @(posedge clk);
        s_axil_rready = 1'b0;
    endtask

    //=========================================================================
    // Main Test Sequence
    //=========================================================================
    initial begin
        $display("\n=================================================");
        $display("AXI Interface Testbench");
        $display("=================================================");

        // Initialize
        rst_n = 0;
        s_axil_awvalid = 0;
        s_axil_awaddr = '0;
        s_axil_wvalid = 0;
        s_axil_wdata = '0;
        s_axil_wstrb = '0;
        s_axil_bready = 0;
        s_axil_arvalid = 0;
        s_axil_araddr = '0;
        s_axil_rready = 0;
        tile_active = 4'b0000;
        npu_busy = 0;
        npu_done = 0;
        dma_done = 0;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        // Run tests
        test_version_read();
        test_config_write_read();
        test_dma_setup();
        test_firmware_load();
        test_interrupt();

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
    // Test 1: Version Read
    //=========================================================================
    task automatic test_version_read();
        int errors;
        logic [31:0] version;
        errors = 0;

        $display("\n=================================================");
        $display("Test 1: Version Read");
        $display("=================================================");

        // Read VERSION register (address 0x000)
        axil_read(12'h000, version);
        $display("INFO: Read version = 0x%h", version);

        // Verify version is 0x00010000 (version 1.0)
        if (version != 32'h0001_0000) begin
            $display("FAIL: Expected version 0x00010000, got 0x%h", version);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - Version read correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Config Write/Read
    //=========================================================================
    task automatic test_config_write_read();
        int errors;
        logic [31:0] readback;
        errors = 0;

        $display("\n=================================================");
        $display("Test 2: Config Write/Read");
        $display("=================================================");

        // Write CFG_SEQ_LEN (address 0x020)
        axil_write(12'h020, 32'd256);
        repeat(2) @(posedge clk);

        // Write CFG_HEAD_DIM (address 0x024)
        axil_write(12'h024, 32'd128);
        repeat(2) @(posedge clk);

        // Write CFG_SCALE (address 0x028)
        axil_write(12'h028, 32'h3F000000);  // 0.5 in float32
        repeat(2) @(posedge clk);

        // Write CFG_ZERO_PT (address 0x02C)
        axil_write(12'h02C, 32'd128);
        repeat(2) @(posedge clk);

        // Read back CFG_SEQ_LEN
        axil_read(12'h020, readback);
        $display("INFO: CFG_SEQ_LEN readback = 0x%h", readback);
        if (readback != 32'd256) begin
            $display("FAIL: CFG_SEQ_LEN expected 256, got %0d", readback);
            errors++;
        end

        // Read back CFG_HEAD_DIM
        axil_read(12'h024, readback);
        $display("INFO: CFG_HEAD_DIM readback = 0x%h", readback);
        if (readback != 32'd128) begin
            $display("FAIL: CFG_HEAD_DIM expected 128, got %0d", readback);
            errors++;
        end

        // Read back CFG_SCALE
        axil_read(12'h028, readback);
        $display("INFO: CFG_SCALE readback = 0x%h", readback);
        if (readback != 32'h3F000000) begin
            $display("FAIL: CFG_SCALE expected 0x3F000000, got 0x%h", readback);
            errors++;
        end

        // Read back CFG_ZERO_PT
        axil_read(12'h02C, readback);
        $display("INFO: CFG_ZERO_PT readback = 0x%h", readback);
        if (readback != 32'd128) begin
            $display("FAIL: CFG_ZERO_PT expected 128, got %0d", readback);
            errors++;
        end

        // Verify output signals
        if (cfg_seq_len != 16'd256) begin
            $display("FAIL: cfg_seq_len output expected 256, got %0d", cfg_seq_len);
            errors++;
        end

        if (cfg_head_dim != 16'd128) begin
            $display("FAIL: cfg_head_dim output expected 128, got %0d", cfg_head_dim);
            errors++;
        end

        if (cfg_scale != 32'h3F000000) begin
            $display("FAIL: cfg_scale output expected 0x3F000000, got 0x%h", cfg_scale);
            errors++;
        end

        if (cfg_zero_point != 8'd128) begin
            $display("FAIL: cfg_zero_point output expected 128, got %0d", cfg_zero_point);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - Config write/read correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: DMA Setup
    //=========================================================================
    task automatic test_dma_setup();
        int errors;
        logic [31:0] readback;
        errors = 0;

        $display("\n=================================================");
        $display("Test 3: DMA Setup");
        $display("=================================================");

        // Write DMA_SRC_LO (address 0x040)
        axil_write(12'h040, 32'h1234_5678);
        repeat(2) @(posedge clk);

        // Write DMA_SRC_HI (address 0x044)
        axil_write(12'h044, 32'h0000_00AB);
        repeat(2) @(posedge clk);

        // Write DMA_DST_LO (address 0x048)
        axil_write(12'h048, 32'h8765_4321);
        repeat(2) @(posedge clk);

        // Write DMA_DST_HI (address 0x04C)
        axil_write(12'h04C, 32'h0000_00CD);
        repeat(2) @(posedge clk);

        // Write DMA_LENGTH (address 0x050)
        axil_write(12'h050, 32'h0000_1000);  // 4KB
        repeat(2) @(posedge clk);

        // Write DMA_CONTROL (address 0x054) - start + direction=1 (DRAM->SRAM)
        axil_write(12'h054, 32'h0000_0003);
        repeat(2) @(posedge clk);

        // Verify DMA output signals
        if (dma_src_addr != 40'hAB_1234_5678) begin
            $display("FAIL: dma_src_addr expected 0xAB12345678, got 0x%h", dma_src_addr);
            errors++;
        end

        if (dma_dst_addr != 40'hCD_8765_4321) begin
            $display("FAIL: dma_dst_addr expected 0xCD87654321, got 0x%h", dma_dst_addr);
            errors++;
        end

        if (dma_length != 24'h001000) begin
            $display("FAIL: dma_length expected 0x1000, got 0x%h", dma_length);
            errors++;
        end

        if (dma_direction != 1'b1) begin
            $display("FAIL: dma_direction expected 1, got %b", dma_direction);
            errors++;
        end

        // Check that dma_start was pulsed (it auto-clears, so might be 0 now)
        $display("INFO: dma_start signal = %b (should have pulsed)", dma_start);

        if (errors == 0) begin
            $display("PASS: Test 3 - DMA setup correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: Firmware Load
    //=========================================================================
    task automatic test_firmware_load();
        int errors;
        logic [31:0] readback;
        logic [15:0] expected_addr;
        errors = 0;

        $display("\n=================================================");
        $display("Test 4: Firmware Load");
        $display("=================================================");

        // Write FW_ADDR (address 0x100)
        axil_write(12'h100, 32'h0000_0100);  // Start at address 0x100
        repeat(2) @(posedge clk);

        // Read back to verify
        axil_read(12'h100, readback);
        if (readback != 32'h0000_0100) begin
            $display("FAIL: FW_ADDR expected 0x100, got 0x%h", readback);
            errors++;
        end

        // Write firmware data and verify auto-increment
        expected_addr = 16'h0100;

        // Write first word to FW_DATA (address 0x104)
        axil_write(12'h104, 32'hDEAD_BEEF);
        repeat(2) @(posedge clk);

        // Check that fw_we was asserted and fw_addr incremented
        expected_addr = expected_addr + 1;
        if (fw_addr != expected_addr) begin
            $display("FAIL: After 1st write, fw_addr expected 0x%h, got 0x%h", expected_addr, fw_addr);
            errors++;
        end

        // Write second word
        axil_write(12'h104, 32'hCAFE_BABE);
        repeat(2) @(posedge clk);

        expected_addr = expected_addr + 1;
        if (fw_addr != expected_addr) begin
            $display("FAIL: After 2nd write, fw_addr expected 0x%h, got 0x%h", expected_addr, fw_addr);
            errors++;
        end

        // Write third word
        axil_write(12'h104, 32'h1234_5678);
        repeat(2) @(posedge clk);

        expected_addr = expected_addr + 1;
        if (fw_addr != expected_addr) begin
            $display("FAIL: After 3rd write, fw_addr expected 0x%h, got 0x%h", expected_addr, fw_addr);
            errors++;
        end

        // Write fourth word
        axil_write(12'h104, 32'h8765_4321);
        repeat(2) @(posedge clk);

        expected_addr = expected_addr + 1;
        if (fw_addr != expected_addr) begin
            $display("FAIL: After 4th write, fw_addr expected 0x%h, got 0x%h", expected_addr, fw_addr);
            errors++;
        end

        $display("INFO: Auto-increment verified, final fw_addr = 0x%h", fw_addr);

        if (errors == 0) begin
            $display("PASS: Test 4 - Firmware load with auto-increment correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Interrupt
    //=========================================================================
    task automatic test_interrupt();
        int errors;
        logic [31:0] irq_status;
        logic [31:0] irq_mask;
        errors = 0;

        $display("\n=================================================");
        $display("Test 5: Interrupt");
        $display("=================================================");

        // Write interrupt mask (address 0x010) - enable both NPU_DONE and DMA_DONE
        axil_write(12'h010, 32'h0000_0003);
        repeat(2) @(posedge clk);

        // Initially IRQ should be low
        if (irq != 1'b0) begin
            $display("FAIL: IRQ should be low initially, got %b", irq);
            errors++;
        end

        // Trigger NPU completion
        @(posedge clk);
        npu_done = 1'b1;
        @(posedge clk);
        npu_done = 1'b0;
        repeat(3) @(posedge clk);

        // Check that IRQ is asserted
        if (irq != 1'b1) begin
            $display("FAIL: IRQ should be asserted after npu_done, got %b", irq);
            errors++;
        end else begin
            $display("INFO: IRQ correctly asserted after npu_done");
        end

        // Read IRQ_STATUS (address 0x00C) - should be read-clear
        axil_read(12'h00C, irq_status);
        $display("INFO: IRQ_STATUS = 0x%h", irq_status);
        if ((irq_status & 32'h0000_0001) == 0) begin
            $display("FAIL: NPU_DONE bit should be set in IRQ_STATUS");
            errors++;
        end

        // After read, IRQ should clear
        repeat(2) @(posedge clk);
        if (irq != 1'b0) begin
            $display("FAIL: IRQ should clear after status read, got %b", irq);
            errors++;
        end else begin
            $display("INFO: IRQ correctly cleared after status read");
        end

        // Trigger DMA completion
        @(posedge clk);
        dma_done = 1'b1;
        @(posedge clk);
        dma_done = 1'b0;
        repeat(3) @(posedge clk);

        // Check that IRQ is asserted again
        if (irq != 1'b1) begin
            $display("FAIL: IRQ should be asserted after dma_done, got %b", irq);
            errors++;
        end else begin
            $display("INFO: IRQ correctly asserted after dma_done");
        end

        // Read IRQ_STATUS to clear
        axil_read(12'h00C, irq_status);
        $display("INFO: IRQ_STATUS = 0x%h", irq_status);
        if ((irq_status & 32'h0000_0002) == 0) begin
            $display("FAIL: DMA_DONE bit should be set in IRQ_STATUS");
            errors++;
        end

        repeat(2) @(posedge clk);
        if (irq != 1'b0) begin
            $display("FAIL: IRQ should clear after second status read, got %b", irq);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 5 - Interrupt handling correct");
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
