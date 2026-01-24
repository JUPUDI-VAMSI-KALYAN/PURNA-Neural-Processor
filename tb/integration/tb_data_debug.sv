//-----------------------------------------------------------------------------
// File: tb_data_debug.sv
// Description: Debug test to compare compute tile data streams with unit test
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_data_debug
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

        $display("\n=== Data Debug Test ===");

        // Load all-ones weights
        $display("Loading all-ones weights...");
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_wr_addr = i;
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                weight_wr_data[j] = 8'd1;
            end
            weight_wr_en = 1'b1;
            @(posedge clk);
            weight_wr_en = 1'b0;
            $display("  weight_buf[%0d] = [%0d, %0d, %0d, %0d]", i, 
                     weight_wr_data[0], weight_wr_data[1], weight_wr_data[2], weight_wr_data[3]);
        end

        // Load all-ones activations
        $display("Loading all-ones activations...");
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            act_wr_addr = i;
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                act_wr_data[j] = 8'd1;
            end
            act_wr_en = 1'b1;
            @(posedge clk);
            act_wr_en = 1'b0;
            $display("  act_buf[%0d] = [%0d, %0d, %0d, %0d]", i, 
                     act_wr_data[0], act_wr_data[1], act_wr_data[2], act_wr_data[3]);
        end

        repeat(5) @(posedge clk);

        // Start computation and monitor data streams
        $display("Starting computation...");
        start = 1'b1;
        @(posedge clk);
        start = 1'b0;

        // Monitor the data streams to systolic array
        fork
            begin
                // Monitor weight and activation data to array
                int cycle = 0;
                while (!done) begin
                    @(posedge clk);
                    if (dut.array_load_weight || dut.array_enable) begin
                        $display("[Cycle %0d] State=%s, load_weight=%b, enable=%b", 
                                 cycle, dut.state.name(), dut.array_load_weight, dut.array_enable);
                        $display("  weight_to_array = [%0d, %0d, %0d, %0d]", 
                                 dut.weight_to_array[0], dut.weight_to_array[1], 
                                 dut.weight_to_array[2], dut.weight_to_array[3]);
                        $display("  act_to_array = [%0d, %0d, %0d, %0d]", 
                                 dut.act_to_array[0], dut.act_to_array[1], 
                                 dut.act_to_array[2], dut.act_to_array[3]);
                        if (psum_out_valid) begin
                            $display("  Results: [%0d, %0d, %0d, %0d]", 
                                     psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
                        end
                    end
                    cycle++;
                end
                $display("Computation completed");
            end
            
            begin
                // Timeout
                repeat(2000) @(posedge clk);
                $display("ERROR: Timeout!");
                $finish;
            end
        join_any

        // Check final results
        $display("\nFinal Results:");
        $display("  [%0d, %0d, %0d, %0d]", psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
        $display("Expected: [4, 4, 4, 4] (all-ones × all-ones = 4 for 4×4)");

        $finish;
    end

    // Timeout watchdog
    initial begin
        #100000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule