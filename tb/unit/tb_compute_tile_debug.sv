//-----------------------------------------------------------------------------
// File: tb_compute_tile_debug.sv
// Description: Debug testbench for compute tile to trace data flow
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_compute_tile_debug
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int ARRAY_SIZE = 4;  // Small array for debugging
    localparam int CLK_PERIOD = 10;

    //=========================================================================
    // Signals
    //=========================================================================
    logic                        clk;
    logic                        rst_n;
    logic                        start;
    precision_mode_t             precision_mode;
    logic [15:0]                 matrix_m, matrix_k, matrix_n;
    logic                        busy, done;

    // Weight buffer interface
    logic                        weight_wr_en;
    logic [$clog2(64)-1:0]       weight_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0]  weight_wr_data;

    // Activation buffer interface
    logic                        act_wr_en;
    logic [$clog2(64)-1:0]       act_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0]  act_wr_data;

    // Partial sum interface
    logic [ARRAY_SIZE-1:0][31:0] psum_in;
    logic                        psum_in_valid;
    logic [ARRAY_SIZE-1:0][31:0] psum_out;
    logic                        psum_out_valid;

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
        .clk            (clk),
        .rst_n          (rst_n),
        .start          (start),
        .precision_mode (precision_mode),
        .matrix_m       (matrix_m),
        .matrix_k       (matrix_k),
        .matrix_n       (matrix_n),
        .busy           (busy),
        .done           (done),
        .weight_wr_en   (weight_wr_en),
        .weight_wr_addr (weight_wr_addr),
        .weight_wr_data (weight_wr_data),
        .act_wr_en      (act_wr_en),
        .act_wr_addr    (act_wr_addr),
        .act_wr_data    (act_wr_data),
        .psum_in        (psum_in),
        .psum_in_valid  (psum_in_valid),
        .psum_out       (psum_out),
        .psum_out_valid (psum_out_valid)
    );

    //=========================================================================
    // Test Sequence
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

        $display("=== Compute Tile Debug Test ===");

        // Load identity matrix as weights
        $display("Loading identity weights...");
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_wr_addr = i;
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                weight_wr_data[j] = (j == i) ? 8'd1 : 8'd0;
            end
            weight_wr_en = 1;
            @(posedge clk);
            weight_wr_en = 0;
            $display("  Weight row %0d: [%0d,%0d,%0d,%0d]", i, 
                     weight_wr_data[0], weight_wr_data[1], weight_wr_data[2], weight_wr_data[3]);
        end

        // Load sequential activations
        $display("Loading sequential activations...");
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            act_wr_addr = i;
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                act_wr_data[j] = i * ARRAY_SIZE + j + 1;  // 1,2,3,4 then 5,6,7,8 etc
            end
            act_wr_en = 1;
            @(posedge clk);
            act_wr_en = 0;
            $display("  Act row %0d: [%0d,%0d,%0d,%0d]", i,
                     act_wr_data[0], act_wr_data[1], act_wr_data[2], act_wr_data[3]);
        end

        // Start computation
        $display("Starting computation...");
        start = 1;
        @(posedge clk);
        start = 0;

        // Monitor progress
        fork
            begin
                // Monitor state changes
                while (!done) begin
                    @(posedge clk);
                    if (dut.state != dut.next_state) begin
                        $display("  [Cycle %0d] State: %0d -> %0d", $time/CLK_PERIOD, dut.state, dut.next_state);
                    end
                end
            end

            begin
                // Monitor outputs
                while (!done) begin
                    @(posedge clk);
                    if (psum_out_valid) begin
                        $display("  [Cycle %0d] Results: [%0d,%0d,%0d,%0d]", $time/CLK_PERIOD,
                                 psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
                    end
                end
            end

            begin
                // Timeout
                repeat(1000) @(posedge clk);
                if (!done) begin
                    $display("ERROR: Timeout waiting for completion");
                    $finish;
                end
            end
        join

        $display("Computation completed");
        
        // Check final results
        if (psum_out_valid) begin
            $display("Final results: [%0d,%0d,%0d,%0d]", 
                     psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
            
            // For identity matrix, results should match input activations
            // Row 0: [1,2,3,4] * I = [1,2,3,4]
            if (psum_out[0] == 1 && psum_out[1] == 2 && psum_out[2] == 3 && psum_out[3] == 4) begin
                $display("PASS: Results match expected values");
            end else begin
                $display("FAIL: Results don't match expected values");
            end
        end else begin
            $display("ERROR: No valid output received");
        end

        repeat(10) @(posedge clk);
        $finish;
    end

    // Dump waveforms
    initial begin
        $dumpfile("tb_compute_tile_debug.vcd");
        $dumpvars(0, tb_compute_tile_debug);
    end

endmodule