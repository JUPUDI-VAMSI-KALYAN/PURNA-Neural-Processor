//-----------------------------------------------------------------------------
// File: tb_simple_compute_debug.sv
// Description: Minimal debug test to isolate systolic array integration issue
//              Tests compute tile with exact same pattern as unit test
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_simple_compute_debug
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

    // Control
    logic start;
    precision_mode_t precision_mode;
    logic [15:0] matrix_m, matrix_k, matrix_n;
    logic busy;
    logic done;

    // Weight buffer interface
    logic weight_wr_en;
    logic [$clog2(64)-1:0] weight_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0] weight_wr_data;

    // Activation buffer interface
    logic act_wr_en;
    logic [$clog2(64)-1:0] act_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0] act_wr_data;

    // Partial sum interface
    logic [ARRAY_SIZE-1:0][ACC_WIDTH-1:0] psum_in;
    logic psum_in_valid;
    logic [ARRAY_SIZE-1:0][ACC_WIDTH-1:0] psum_out;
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
        matrix_m = 16'd4;
        matrix_k = 16'd4;
        matrix_n = 16'd4;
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

        $display("\n=== Simple Compute Debug Test ===");

        // Load simple weights: all 1s (like unit test all-ones)
        $display("Loading all-ones weights...");
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_wr_addr = i;
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                weight_wr_data[j] = 8'd1;
            end
            weight_wr_en = 1'b1;
            @(posedge clk);
            weight_wr_en = 1'b0;
        end

        // Load simple activations: all 1s (like unit test all-ones)
        $display("Loading all-ones activations...");
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            act_wr_addr = i;
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                act_wr_data[j] = 8'd1;
            end
            act_wr_en = 1'b1;
            @(posedge clk);
            act_wr_en = 1'b0;
        end

        repeat(5) @(posedge clk);

        // Start computation
        $display("Starting computation...");
        start = 1'b1;
        @(posedge clk);
        start = 1'b0;

        // Wait for completion and monitor
        fork
            begin
                // Monitor progress
                while (!done) begin
                    @(posedge clk);
                    if (psum_out_valid) begin
                        $display("  Results: [%0d, %0d, %0d, %0d]", 
                                 psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
                    end
                end
                $display("Computation completed");
            end
            
            begin
                // Timeout
                repeat(1000) @(posedge clk);
                $display("ERROR: Timeout!");
                $finish;
            end
        join_any

        // Check results
        $display("\nFinal Results:");
        $display("  [%0d, %0d, %0d, %0d]", psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
        $display("Expected: [4, 4, 4, 4] (all-ones × all-ones = 4 for 4×4)");
        
        if (psum_out[0] == 4 && psum_out[1] == 4 && psum_out[2] == 4 && psum_out[3] == 4) begin
            $display("*** TEST PASSED ***");
        end else begin
            $display("*** TEST FAILED ***");
        end

        $finish;
    end

    // Timeout watchdog
    initial begin
        #50000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule