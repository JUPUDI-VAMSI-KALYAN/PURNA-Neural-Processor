//-----------------------------------------------------------------------------
// File: tb_compute_tile_allones.sv
// Description: Test compute tile with all-ones matrix to verify fix
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_compute_tile_allones
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int ARRAY_SIZE = 4;
    localparam int CLK_PERIOD = 10;

    //=========================================================================
    // Signals
    //=========================================================================
    logic clk;
    logic rst_n;

    // Compute tile signals
    logic start;
    precision_mode_t precision_mode;
    logic [15:0] matrix_m, matrix_k, matrix_n;
    logic busy;
    logic done;

    // Weight buffer interface
    logic weight_wr_en;
    logic [$clog2(ARRAY_SIZE)-1:0] weight_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0] weight_wr_data;

    // Activation buffer interface
    logic act_wr_en;
    logic [$clog2(ARRAY_SIZE)-1:0] act_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0] act_wr_data;

    // Partial sum interface
    logic [ARRAY_SIZE-1:0][31:0] psum_in;
    logic psum_in_valid;
    logic [ARRAY_SIZE-1:0][31:0] psum_out;
    logic psum_out_valid;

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
    compute_tile #(
        .ARRAY_SIZE(ARRAY_SIZE)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .precision_mode(precision_mode),
        .matrix_m(matrix_m),
        .matrix_k(matrix_k),
        .matrix_n(matrix_n),
        .busy(busy),
        .done(done),
        .weight_wr_en(weight_wr_en),
        .weight_wr_addr(weight_wr_addr),
        .weight_wr_data(weight_wr_data),
        .act_wr_en(act_wr_en),
        .act_wr_addr(act_wr_addr),
        .act_wr_data(act_wr_data),
        .psum_in(psum_in),
        .psum_in_valid(psum_in_valid),
        .psum_out(psum_out),
        .psum_out_valid(psum_out_valid)
    );

    //=========================================================================
    // Test
    //=========================================================================
    initial begin
        // Initialize
        rst_n = 0;
        start = 0;
        precision_mode = PREC_INT8;
        matrix_m = ARRAY_SIZE;
        matrix_k = ARRAY_SIZE;
        matrix_n = ARRAY_SIZE;
        weight_wr_en = 0;
        weight_wr_addr = 0;
        weight_wr_data = '0;
        act_wr_en = 0;
        act_wr_addr = 0;
        act_wr_data = '0;
        psum_in = '0;
        psum_in_valid = 0;

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n=== Compute Tile All-Ones Test ===");

        // Load all-ones weight matrix
        $display("Loading all-ones weight matrix...");
        for (int row = 0; row < ARRAY_SIZE; row++) begin
            weight_wr_en = 1;
            weight_wr_addr = row;
            for (int col = 0; col < ARRAY_SIZE; col++) begin
                weight_wr_data[col] = 8'd1;  // All ones
            end
            @(posedge clk);
            $display("  Loaded weight row %0d: [%0d, %0d, %0d, %0d]", row,
                     weight_wr_data[0], weight_wr_data[1], weight_wr_data[2], weight_wr_data[3]);
        end
        weight_wr_en = 0;

        // Load all-ones activation matrix
        $display("Loading all-ones activation matrix...");
        for (int col = 0; col < ARRAY_SIZE; col++) begin
            act_wr_en = 1;
            act_wr_addr = col;
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_wr_data[row] = 8'd1;  // All ones
            end
            @(posedge clk);
        end
        act_wr_en = 0;

        // Start computation
        $display("Starting computation...");
        start = 1;
        @(posedge clk);
        start = 0;

        // Wait for completion
        while (!done) begin
            @(posedge clk);
            if (dut.u_systolic_array.result_valid) begin
                $display("  [DEBUG] result_valid asserted, results: [%0d, %0d, %0d, %0d]", 
                         psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
            end
        end

        $display("Computation complete!");
        
        // Wait a few more cycles for results to stabilize
        repeat(10) @(posedge clk);
        
        $display("Results: [%0d, %0d, %0d, %0d]", 
                 psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
        $display("Expected: [4, 4, 4, 4]");

        // Check results
        if (psum_out[0] == 4 && psum_out[1] == 4 && 
            psum_out[2] == 4 && psum_out[3] == 4) begin
            $display("*** TEST PASSED ***");
        end else begin
            $display("*** TEST FAILED ***");
        end

        $finish;
    end

    // Timeout watchdog
    initial begin
        #100000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule