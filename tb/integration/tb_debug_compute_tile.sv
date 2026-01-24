//-----------------------------------------------------------------------------
// File: tb_debug_compute_tile.sv
// Description: Debug testbench to isolate compute tile data flow issues
//              Tests compute tile directly with simple 4x4 data
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_debug_compute_tile
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int ARRAY_SIZE = 4;  // Small array for debugging
    localparam int DATA_WIDTH = 8;
    localparam int ACC_WIDTH = 32;
    localparam int CLK_PERIOD = 10;

    //=========================================================================
    // Signals
    //=========================================================================
    logic                          clk;
    logic                          rst_n;

    // Control
    logic                          start;
    precision_mode_t               precision_mode;
    logic [15:0]                   matrix_m, matrix_k, matrix_n;
    logic                          busy;
    logic                          done;

    // Weight buffer interface
    logic                          weight_wr_en;
    logic [$clog2(64)-1:0]         weight_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0]    weight_wr_data;

    // Activation buffer interface
    logic                          act_wr_en;
    logic [$clog2(64)-1:0]         act_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0]    act_wr_data;

    // Partial sum interface
    logic [ARRAY_SIZE-1:0][ACC_WIDTH-1:0] psum_in;
    logic                          psum_in_valid;
    logic [ARRAY_SIZE-1:0][ACC_WIDTH-1:0] psum_out;
    logic                          psum_out_valid;

    // Test control
    int errors = 0;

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
    // Helper Tasks
    //=========================================================================

    // Load 4x4 identity matrix as weights
    task automatic load_identity_weights();
        integer i, j;
        $display("Loading 4x4 identity weights...");

        for (i = 0; i < ARRAY_SIZE; i++) begin
            weight_wr_addr = i;
            for (j = 0; j < ARRAY_SIZE; j++) begin
                if (j == i)
                    weight_wr_data[j] = 8'd1;
                else
                    weight_wr_data[j] = 8'd0;
            end
            weight_wr_en = 1'b1;
            @(posedge clk);
            weight_wr_en = 1'b0;
            
            $display("  Weight row %0d: [%0d, %0d, %0d, %0d]", 
                     i, weight_wr_data[0], weight_wr_data[1], weight_wr_data[2], weight_wr_data[3]);
        end
        $display("Identity weights loaded");
    endtask

    // Load 4x4 sequential activations
    task automatic load_sequential_activations();
        integer i, j;
        $display("Loading 4x4 activations to match unit test pattern...");

        // Load activations to match unit test: each column has same values
        // Column 0: [1,2,3,4], Column 1: [1,2,3,4], etc.
        for (i = 0; i < ARRAY_SIZE; i++) begin
            act_wr_addr = i;
            for (j = 0; j < ARRAY_SIZE; j++) begin
                // Each row gets its row number + 1, same for all columns
                // This matches the unit test pattern where act_in[row] = row+1
                act_wr_data[j] = i + 1;
            end
            act_wr_en = 1'b1;
            @(posedge clk);
            act_wr_en = 1'b0;
            
            $display("  Activation row %0d: [%0d, %0d, %0d, %0d]", 
                     i, act_wr_data[0], act_wr_data[1], act_wr_data[2], act_wr_data[3]);
        end
        $display("Unit test pattern activations loaded");
        $display("Expected matrix multiplication result:");
        $display("  Identity × UnitTest = UnitTest");
        $display("  [1 0 0 0]   [1 1 1 1]   [1 1 1 1]");
        $display("  [0 1 0 0] × [2 2 2 2] = [2 2 2 2]");
        $display("  [0 0 1 0]   [3 3 3 3]   [3 3 3 3]");
        $display("  [0 0 0 1]   [4 4 4 4]   [4 4 4 4]");
        $display("  So result should be: row 0=[1,1,1,1], row 1=[2,2,2,2], etc.");
    endtask

    // Monitor and capture results
    task automatic monitor_results();
        integer cycle_count = 0;
        integer result_count = 0;
        logic [ACC_WIDTH-1:0] captured_results [ARRAY_SIZE][ARRAY_SIZE];
        
        $display("Monitoring results...");
        
        // Monitor for up to 1000 cycles
        while (cycle_count < 1000 && result_count < ARRAY_SIZE) begin
            @(posedge clk);
            cycle_count++;
            
            // Debug state every 10 cycles
            if (cycle_count % 10 == 0) begin
                $display("  [Cycle %0d] State=%0d, busy=%b, done=%b, psum_valid=%b", 
                         cycle_count, dut.state, busy, done, psum_out_valid);
                if (psum_out_valid) begin
                    $display("    psum_out: [%0d, %0d, %0d, %0d]", 
                             psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
                end
            end
            
            // Capture results when valid
            if (psum_out_valid) begin
                for (int col = 0; col < ARRAY_SIZE; col++) begin
                    captured_results[result_count][col] = psum_out[col];
                end
                $display("  Result row %0d: [%0d, %0d, %0d, %0d]", 
                         result_count, psum_out[0], psum_out[1], psum_out[2], psum_out[3]);
                result_count++;
            end
            
            // Exit when done
            if (done) begin
                $display("  Compute tile signaled done at cycle %0d", cycle_count);
                break;
            end
        end
        
        if (cycle_count >= 1000) begin
            $display("  ERROR: Timeout waiting for results");
            errors++;
        end
        
        // Check results (identity * simple should equal simple)
        $display("Checking results...");
        for (int row = 0; row < ARRAY_SIZE; row++) begin
            for (int col = 0; col < ARRAY_SIZE; col++) begin
                logic [7:0] expected = row + 1;  // Each row should have value row+1
                logic [7:0] actual = captured_results[row][col][7:0];
                if (actual != expected) begin
                    $display("  MISMATCH at [%0d][%0d]: expected=%0d, got=%0d", 
                             row, col, expected, actual);
                    errors++;
                end
            end
        end
        
        if (errors == 0) begin
            $display("  All results PASSED!");
        end else begin
            $display("  Results FAILED with %0d errors", errors);
        end
    endtask

    //=========================================================================
    // Main Test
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

        $display("\n=== Debug Compute Tile Test ===");

        // Load data
        load_identity_weights();
        repeat(5) @(posedge clk);
        
        load_sequential_activations();
        repeat(5) @(posedge clk);

        // Start computation and monitor
        fork
            begin
                start = 1'b1;
                @(posedge clk);
                start = 1'b0;
                $display("Started computation");
            end
            
            begin
                monitor_results();
            end
        join

        // Summary
        $display("\n=== Test Summary ===");
        if (errors == 0) begin
            $display("*** TEST PASSED ***");
        end else begin
            $display("*** TEST FAILED with %0d errors ***", errors);
        end

        $finish;
    end

    // Timeout watchdog
    initial begin
        #50000;  // 50us timeout
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule