//-----------------------------------------------------------------------------
// File: tb_compute_tile_simple.sv
// Description: Simple testbench for compute_tile to debug integration issues
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_compute_tile_simple
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int ARRAY_SIZE = 4;  // Small for debugging
    localparam int CLK_PERIOD = 10;

    //=========================================================================
    // Signals
    //=========================================================================
    logic clk;
    logic rst_n;

    // Control
    logic start;
    logic busy;
    logic done;

    // Weight buffer interface
    logic weight_wr_en;
    logic [1:0] weight_wr_addr;  // 4 rows = 2 bits
    logic [ARRAY_SIZE-1:0][7:0] weight_wr_data;

    // Activation buffer interface
    logic act_wr_en;
    logic [1:0] act_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0] act_wr_data;

    // Result interface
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
        .precision_mode(PREC_INT8),
        .matrix_m(16'd4),
        .matrix_k(16'd4),
        .matrix_n(16'd4),
        .busy(busy),
        .done(done),
        .weight_wr_en(weight_wr_en),
        .weight_wr_addr(weight_wr_addr),
        .weight_wr_data(weight_wr_data),
        .act_wr_en(act_wr_en),
        .act_wr_addr(act_wr_addr),
        .act_wr_data(act_wr_data),
        .psum_in('0),
        .psum_in_valid(1'b0),
        .psum_out(psum_out),
        .psum_out_valid(psum_out_valid)
    );

    //=========================================================================
    // Test Sequence
    //=========================================================================
    initial begin
        $display("========================================");
        $display(" Compute Tile Simple Test");
        $display("========================================");

        // Initialize
        rst_n = 0;
        start = 0;
        weight_wr_en = 0;
        act_wr_en = 0;
        weight_wr_addr = 0;
        act_wr_addr = 0;
        weight_wr_data = '0;
        act_wr_data = '0;

        // Reset
        repeat(5) @(posedge clk);
        rst_n = 1;
        repeat(2) @(posedge clk);

        $display("=== Loading Identity Matrix (Weights) ===");
        // Load identity matrix as weights
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_wr_addr = i[1:0];
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                weight_wr_data[j] = (j == i) ? 8'd1 : 8'd0;
            end
            weight_wr_en = 1;
            @(posedge clk);
            weight_wr_en = 0;
            $display("  Loaded weight row %0d: [%0d,%0d,%0d,%0d]", 
                     i, weight_wr_data[0], weight_wr_data[1], weight_wr_data[2], weight_wr_data[3]);
        end

        $display("=== Loading Sequential Matrix (Activations) ===");
        // Load sequential matrix as activations
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            act_wr_addr = i[1:0];
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                act_wr_data[j] = (i * ARRAY_SIZE + j);
            end
            act_wr_en = 1;
            @(posedge clk);
            act_wr_en = 0;
            $display("  Loaded activation row %0d: [%0d,%0d,%0d,%0d]", 
                     i, act_wr_data[0], act_wr_data[1], act_wr_data[2], act_wr_data[3]);
        end

        $display("=== Starting Computation ===");
        start = 1;
        @(posedge clk);
        start = 0;

        // Wait for computation to complete
        $display("  Waiting for computation...");
        fork
            begin
                // Timeout
                repeat(1000) @(posedge clk);
                $display("  ERROR: Timeout waiting for computation");
                $finish;
            end
            begin
                // Wait for done
                wait(done);
                $display("  Computation completed!");
            end
        join_any
        disable fork;

        // Check results
        $display("=== Results ===");
        repeat(10) @(posedge clk);  // Let results settle
        
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            $display("  psum_out[%0d] = %0d", i, psum_out[i]);
        end

        if (psum_out_valid) begin
            $display("  psum_out_valid = 1 (GOOD)");
        end else begin
            $display("  psum_out_valid = 0 (BAD)");
        end

        $display("========================================");
        $display(" Test Complete");
        $display("========================================");
        $finish;
    end

    // Monitor key signals
    always @(posedge clk) begin
        if (start || busy || done || psum_out_valid) begin
            $display("[Cycle %0t] start=%b, busy=%b, done=%b, psum_valid=%b, state=%0d", 
                     $time/CLK_PERIOD, start, busy, done, psum_out_valid, dut.state);
        end
    end

endmodule