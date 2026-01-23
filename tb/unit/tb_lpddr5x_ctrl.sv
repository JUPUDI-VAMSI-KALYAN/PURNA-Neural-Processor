//-----------------------------------------------------------------------------
// File: tb_lpddr5x_ctrl.sv
// Description: Testbench for LPDDR5X Controller
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_lpddr5x_ctrl
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    parameter int AXI_DATA_WIDTH = 512;
    parameter int AXI_ADDR_WIDTH = 40;
    parameter int READ_LATENCY = 20;
    parameter int WRITE_LATENCY = 10;

    parameter int CLK_PERIOD = 10;  // 10ns = 100MHz

    //=========================================================================
    // DUT Signals
    //=========================================================================
    logic                              clk;
    logic                              rst_n;

    // Write address channel
    logic                              s_axi_awvalid;
    logic [AXI_ADDR_WIDTH-1:0]         s_axi_awaddr;
    logic [7:0]                        s_axi_awlen;
    logic [2:0]                        s_axi_awsize;
    logic [1:0]                        s_axi_awburst;
    logic                              s_axi_awready;

    // Write data channel
    logic                              s_axi_wvalid;
    logic [AXI_DATA_WIDTH-1:0]         s_axi_wdata;
    logic [AXI_DATA_WIDTH/8-1:0]       s_axi_wstrb;
    logic                              s_axi_wlast;
    logic                              s_axi_wready;

    // Write response channel
    logic                              s_axi_bvalid;
    logic [1:0]                        s_axi_bresp;
    logic                              s_axi_bready;

    // Read address channel
    logic                              s_axi_arvalid;
    logic [AXI_ADDR_WIDTH-1:0]         s_axi_araddr;
    logic [7:0]                        s_axi_arlen;
    logic [2:0]                        s_axi_arsize;
    logic [1:0]                        s_axi_arburst;
    logic                              s_axi_arready;

    // Read data channel
    logic                              s_axi_rvalid;
    logic [AXI_DATA_WIDTH-1:0]         s_axi_rdata;
    logic [1:0]                        s_axi_rresp;
    logic                              s_axi_rlast;
    logic                              s_axi_rready;

    // Status
    logic                              init_done;
    logic                              error_flag;

    //=========================================================================
    // DUT Instantiation
    //=========================================================================
    lpddr5x_ctrl #(
        .AXI_DATA_WIDTH(AXI_DATA_WIDTH),
        .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .READ_LATENCY(READ_LATENCY),
        .WRITE_LATENCY(WRITE_LATENCY)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .s_axi_awvalid(s_axi_awvalid),
        .s_axi_awaddr(s_axi_awaddr),
        .s_axi_awlen(s_axi_awlen),
        .s_axi_awsize(s_axi_awsize),
        .s_axi_awburst(s_axi_awburst),
        .s_axi_awready(s_axi_awready),
        .s_axi_wvalid(s_axi_wvalid),
        .s_axi_wdata(s_axi_wdata),
        .s_axi_wstrb(s_axi_wstrb),
        .s_axi_wlast(s_axi_wlast),
        .s_axi_wready(s_axi_wready),
        .s_axi_bvalid(s_axi_bvalid),
        .s_axi_bresp(s_axi_bresp),
        .s_axi_bready(s_axi_bready),
        .s_axi_arvalid(s_axi_arvalid),
        .s_axi_araddr(s_axi_araddr),
        .s_axi_arlen(s_axi_arlen),
        .s_axi_arsize(s_axi_arsize),
        .s_axi_arburst(s_axi_arburst),
        .s_axi_arready(s_axi_arready),
        .s_axi_rvalid(s_axi_rvalid),
        .s_axi_rdata(s_axi_rdata),
        .s_axi_rresp(s_axi_rresp),
        .s_axi_rlast(s_axi_rlast),
        .s_axi_rready(s_axi_rready),
        .init_done(init_done),
        .error_flag(error_flag)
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
    // AXI Transaction Tasks
    //=========================================================================
    task automatic axi_write(
        input logic [AXI_ADDR_WIDTH-1:0] addr,
        input logic [7:0] len,  // Number of beats - 1
        input logic [AXI_DATA_WIDTH-1:0] data []
    );
        int beat;
        $display("  [AXI_WRITE] Starting write to addr=%h, len=%0d", addr, len);
        // Write address
        s_axi_awvalid = 1;
        s_axi_awaddr = addr;
        s_axi_awlen = len;
        s_axi_awsize = 3'b110;  // 64 bytes
        s_axi_awburst = 2'b01;  // INCR
        @(posedge clk);
        while (!s_axi_awready) @(posedge clk);
        s_axi_awvalid = 0;
        $display("  [AXI_WRITE] Address phase complete");

        // Write data
        for (beat = 0; beat <= len; beat++) begin
            s_axi_wvalid = 1;
            s_axi_wdata = data[beat];
            s_axi_wstrb = '1;  // All bytes valid
            s_axi_wlast = (beat == len);
            @(posedge clk);
            while (!s_axi_wready) begin
                $display("  [AXI_WRITE] Waiting for wready, beat=%0d", beat);
                @(posedge clk);
            end
        end
        s_axi_wvalid = 0;
        s_axi_wlast = 0;
        $display("  [AXI_WRITE] Data phase complete");

        // Wait for write response
        s_axi_bready = 1;
        $display("  [AXI_WRITE] Waiting for bvalid...");
        while (!s_axi_bvalid) begin
            $display("  [AXI_WRITE] Still waiting for bvalid");
            @(posedge clk);
        end
        @(posedge clk);
        s_axi_bready = 0;
        $display("  [AXI_WRITE] Write complete");

    endtask

    task automatic axi_read(
        input logic [AXI_ADDR_WIDTH-1:0] addr,
        input logic [7:0] len,  // Number of beats - 1
        ref logic [AXI_DATA_WIDTH-1:0] data []
    );
        int beat;
        // Read address
        s_axi_arvalid = 1;
        s_axi_araddr = addr;
        s_axi_arlen = len;
        s_axi_arsize = 3'b110;  // 64 bytes
        s_axi_arburst = 2'b01;  // INCR
        @(posedge clk);
        while (!s_axi_arready) @(posedge clk);
        s_axi_arvalid = 0;

        // Read data
        s_axi_rready = 1;
        for (beat = 0; beat <= len; beat++) begin
            while (!s_axi_rvalid) @(posedge clk);
            data[beat] = s_axi_rdata;
            @(posedge clk);
        end
        s_axi_rready = 0;
    endtask

    //=========================================================================
    // Main Test Sequence
    //=========================================================================
    initial begin
        $display("\n=================================================");
        $display("LPDDR5X Controller Testbench");
        $display("=================================================");

        // Initialize
        rst_n = 0;
        s_axi_awvalid = 0;
        s_axi_wvalid = 0;
        s_axi_bready = 0;
        s_axi_arvalid = 0;
        s_axi_rready = 0;

        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        // Run tests
        test_initialization();
        test_single_read();
        test_single_write();
        test_burst_transactions();
        test_back_to_back();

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
    // Test 1: Initialization
    //=========================================================================
    task automatic test_initialization();
        int errors;
        errors = 0;

        $display("\n=================================================");
        $display("Test 1: Initialization");
        $display("=================================================");

        // Wait for init_done
        @(posedge clk);
        while (!init_done) @(posedge clk);

        $display("  Init done asserted after initialization");

        // Wait one more cycle for registered ready signals to update
        @(posedge clk);

        // Verify ready signals are active after init
        if (!s_axi_arready) begin
            $display("FAIL: arready should be high after init");
            errors++;
        end

        if (!s_axi_awready) begin
            $display("FAIL: awready should be high after init");
            errors++;
        end

        if (error_flag) begin
            $display("FAIL: error_flag should be low");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 1 - Initialization correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 1 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 2: Single Read
    //=========================================================================
    task automatic test_single_read();
        logic [AXI_DATA_WIDTH-1:0] read_data[];
        logic [AXI_DATA_WIDTH-1:0] write_data[];
        int errors;

        errors = 0;
        read_data = new[1];
        write_data = new[1];

        $display("\n=================================================");
        $display("Test 2: Single Read");
        $display("=================================================");

        // Initialize memory location first with a write
        write_data[0] = 512'hDEADBEEF_CAFEBABE_12345678_ABCDEF00;

        axi_write(40'h1000, 0, write_data);

        // Now read it back
        axi_read(40'h1000, 0, read_data);

        // Verify
        if (read_data[0] !== write_data[0]) begin
            $display("FAIL: Read data mismatch");
            $display("  Expected: %h", write_data[0]);
            $display("  Got:      %h", read_data[0]);
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 2 - Single read correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 2 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 3: Single Write
    //=========================================================================
    task automatic test_single_write();
        logic [AXI_DATA_WIDTH-1:0] write_data[];
        logic [AXI_DATA_WIDTH-1:0] read_data[];
        int errors;

        errors = 0;
        write_data = new[1];
        read_data = new[1];

        $display("\n=================================================");
        $display("Test 3: Single Write");
        $display("=================================================");

        // Write data
        write_data[0] = 512'h0123456789ABCDEF_FEDCBA9876543210;

        axi_write(40'h2000, 0, write_data);

        // Read back
        axi_read(40'h2000, 0, read_data);

        // Verify
        if (read_data[0] !== write_data[0]) begin
            $display("FAIL: Write/read mismatch");
            errors++;
        end

        // Check response was OKAY
        if (s_axi_bresp != 2'b00) begin
            $display("FAIL: bresp should be OKAY");
            errors++;
        end

        if (errors == 0) begin
            $display("PASS: Test 3 - Single write correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 3 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 4: Burst Transactions
    //=========================================================================
    task automatic test_burst_transactions();
        logic [AXI_DATA_WIDTH-1:0] write_data[];
        logic [AXI_DATA_WIDTH-1:0] read_data[];
        int errors;

        errors = 0;
        write_data = new[64];
        read_data = new[64];

        $display("\n=================================================");
        $display("Test 4: Burst Transactions");
        $display("=================================================");

        // Generate test pattern
        for (int i = 0; i < 64; i++) begin
            write_data[i] = 512'(i) << 128 | 512'hCAFEBABE_DEADBEEF;
        end

        // Write burst
        $display("  Writing 64-beat burst...");
        axi_write(40'h10000, 63, write_data);

        // Read burst
        $display("  Reading 64-beat burst...");
        axi_read(40'h10000, 63, read_data);

        // Verify all data
        for (int i = 0; i < 64; i++) begin
            if (read_data[i] !== write_data[i]) begin
                $display("FAIL: Beat %0d mismatch", i);
                errors++;
                if (errors >= 5) break;  // Limit error output
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 4 - Burst transactions correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 4 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    //=========================================================================
    // Test 5: Back-to-Back Transactions
    //=========================================================================
    task automatic test_back_to_back();
        logic [AXI_DATA_WIDTH-1:0] write_data1[];
        logic [AXI_DATA_WIDTH-1:0] write_data2[];
        logic [AXI_DATA_WIDTH-1:0] read_data1[];
        logic [AXI_DATA_WIDTH-1:0] read_data2[];
        int errors;

        errors = 0;
        write_data1 = new[4];
        write_data2 = new[4];
        read_data1 = new[4];
        read_data2 = new[4];

        $display("\n=================================================");
        $display("Test 5: Back-to-Back Transactions");
        $display("=================================================");

        // Prepare data
        for (int i = 0; i < 4; i++) begin
            write_data1[i] = 512'(i * 100);
            write_data2[i] = 512'(i * 200);
        end

        // Issue back-to-back writes
        $display("  Issuing back-to-back writes...");
        axi_write(40'h20000, 3, write_data1);
        axi_write(40'h20100, 3, write_data2);

        // Issue back-to-back reads
        $display("  Issuing back-to-back reads...");
        axi_read(40'h20000, 3, read_data1);
        axi_read(40'h20100, 3, read_data2);

        // Verify both transactions
        for (int i = 0; i < 4; i++) begin
            if (read_data1[i] !== write_data1[i]) begin
                $display("FAIL: Transaction 1, beat %0d mismatch", i);
                errors++;
            end
            if (read_data2[i] !== write_data2[i]) begin
                $display("FAIL: Transaction 2, beat %0d mismatch", i);
                errors++;
            end
        end

        if (errors == 0) begin
            $display("PASS: Test 5 - Back-to-back transactions correct");
            tests_passed++;
        end else begin
            $display("FAIL: Test 5 - %0d errors", errors);
            tests_failed++;
        end

        repeat(5) @(posedge clk);
    endtask

    // Timeout watchdog
    initial begin
        repeat(50000) @(posedge clk);
        $display("\n*** TESTBENCH TIMEOUT ***\n");
        $finish;
    end

endmodule
