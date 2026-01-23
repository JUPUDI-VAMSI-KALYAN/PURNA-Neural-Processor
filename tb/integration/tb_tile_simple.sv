//-----------------------------------------------------------------------------
// File: tb_tile_simple.sv
// Description: Simple diagnostic test for npu_tile
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_tile_simple
    import npu_pkg::*;
();

    localparam int TILE_SIZE = 64;
    localparam int CLK_PERIOD = 10;

    logic clk;
    logic rst_n;
    logic [2:0] op_mode;
    logic op_start;
    logic op_done;
    logic op_busy;
    logic [15:0] cfg_seq_len;
    logic [15:0] cfg_head_dim;
    logic [1:0] cfg_activation;
    logic cfg_accumulate;
    logic weight_valid;
    logic [TILE_SIZE-1:0][7:0] weight_row;
    logic weight_ready;
    logic act_valid;
    logic [TILE_SIZE-1:0][7:0] act_row;
    logic act_ready;
    logic result_valid;
    logic [TILE_SIZE-1:0][7:0] result_row;
    logic result_ready;

    // Clock generation
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // DUT
    npu_tile #(
        .TILE_SIZE(TILE_SIZE),
        .DATA_WIDTH(8),
        .ACC_WIDTH(32),
        .SRAM_DEPTH(4096)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .op_mode(op_mode),
        .op_start(op_start),
        .op_done(op_done),
        .op_busy(op_busy),
        .cfg_seq_len(cfg_seq_len),
        .cfg_head_dim(cfg_head_dim),
        .cfg_activation(cfg_activation),
        .cfg_accumulate(cfg_accumulate),
        .weight_valid(weight_valid),
        .weight_row(weight_row),
        .weight_ready(weight_ready),
        .act_valid(act_valid),
        .act_row(act_row),
        .act_ready(act_ready),
        .result_valid(result_valid),
        .result_row(result_row),
        .result_ready(result_ready),
        .accum_write_en(1'b0),
        .accum_addr(12'h0),
        .accum_wdata('0),
        .accum_rdata()
    );

    // Test
    initial begin
        $display("\n=== Simple NPU Tile Diagnostic ===\n");

        // Initialize
        rst_n = 0;
        op_start = 0;
        op_mode = 3'b0;
        cfg_seq_len = 16'd64;
        cfg_head_dim = 16'd64;
        cfg_activation = 2'b0;
        cfg_accumulate = 0;
        weight_valid = 0;
        weight_row = '0;
        act_valid = 0;
        act_row = '0;
        result_ready = 1;

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("After reset:");
        $display("  op_busy = %b", op_busy);
        $display("  weight_ready = %b", weight_ready);
        $display("  act_ready = %b", act_ready);

        // Start matmul operation
        $display("\nStarting MATMUL operation...");
        op_mode = OP_MATMUL;
        op_start = 1;
        @(posedge clk);
        op_start = 0;

        repeat(10) @(posedge clk);

        $display("After op_start:");
        $display("  op_busy = %b", op_busy);
        $display("  weight_ready = %b", weight_ready);
        $display("  act_ready = %b", act_ready);
        $display("  compute_start = %b", dut.compute_start);
        $display("  weight_wr_count = %0d", dut.weight_wr_count);
        $display("  act_wr_count = %0d", dut.act_wr_count);
        $display("  state = %0d", dut.state);

        // Try feeding one row of weights
        $display("\nFeeding one row of weights...");
        for (int i = 0; i < TILE_SIZE; i++) begin
            weight_row[i] = i;
        end
        weight_valid = 1;
        @(posedge clk);
        $display("  weight_ready = %b (should have transferred)", weight_ready);
        $display("  weight_wr_count = %0d", dut.weight_wr_count);
        weight_valid = 0;

        repeat(10) @(posedge clk);

        $display("\n=== Test Complete ===\n");
        $finish;
    end

    // Timeout
    initial begin
        #100000;
        $display("\nERROR: Test timeout!");
        $finish;
    end

endmodule
