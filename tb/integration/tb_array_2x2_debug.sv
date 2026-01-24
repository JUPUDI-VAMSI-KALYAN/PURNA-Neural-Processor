//-----------------------------------------------------------------------------
// File: tb_array_2x2_debug.sv
// Description: Debug 2x2 systolic array to isolate PE interconnection issue
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_array_2x2_debug
    import npu_pkg::*;
();

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam int CLK_PERIOD = 10;
    localparam int ARRAY_SIZE = 2;

    //=========================================================================
    // Signals
    //=========================================================================
    logic clk;
    logic rst_n;

    // Control signals
    precision_mode_t precision_mode;
    logic enable;
    logic load_weight;
    logic clear_acc;
    logic start_compute;

    // Array inputs
    logic [DATA_WIDTH_INT8-1:0] weight_in [ARRAY_SIZE];
    logic weight_valid;
    logic [DATA_WIDTH_INT8-1:0] act_in [ARRAY_SIZE];
    logic act_valid;
    logic [ACC_WIDTH-1:0] psum_in [ARRAY_SIZE];

    // Array outputs
    logic [ACC_WIDTH-1:0] result_out [ARRAY_SIZE];
    logic result_valid;
    logic busy;
    logic done;

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=========================================================================
    // DUT: 2x2 Systolic Array
    //=========================================================================
    systolic_array #(
        .ARRAY_SIZE(ARRAY_SIZE)
    ) u_array (
        .clk(clk),
        .rst_n(rst_n),
        .precision_mode(precision_mode),
        .enable(enable),
        .load_weight(load_weight),
        .clear_acc(clear_acc),
        .start_compute(start_compute),
        .weight_in(weight_in),
        .weight_valid(weight_valid),
        .act_in(act_in),
        .act_valid(act_valid),
        .psum_in(psum_in),
        .result_out(result_out),
        .result_valid(result_valid),
        .busy(busy),
        .done(done)
    );

    //=========================================================================
    // Test
    //=========================================================================
    initial begin
        // Initialize
        rst_n = 0;
        precision_mode = PREC_INT8;
        enable = 0;
        load_weight = 0;
        clear_acc = 0;
        start_compute = 0;
        weight_valid = 0;
        act_valid = 0;
        
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_in[i] = '0;
            act_in[i] = '0;
            psum_in[i] = '0;
        end

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n=== 2x2 Array Debug ===");
        $display("Testing PE interconnection in 2x2 array");

        // Clear accumulators
        clear_acc = 1;
        @(posedge clk);
        clear_acc = 0;
        @(posedge clk);

        // Load identity matrix weights
        $display("\n--- Loading Identity Matrix ---");
        load_weight = 1;
        weight_valid = 1;
        
        // Cycle 0: Load row 0 weights
        weight_in[0] = 8'd1;  // PE[0,0] = 1
        weight_in[1] = 8'd0;  // PE[1,0] = 0
        $display("  Cycle 0: Loading row 0 weights: [%0d, %0d]", weight_in[0], weight_in[1]);
        @(posedge clk);
        
        // Cycle 1: Load row 1 weights  
        weight_in[0] = 8'd0;  // PE[0,1] = 0
        weight_in[1] = 8'd1;  // PE[1,1] = 1
        $display("  Cycle 1: Loading row 1 weights: [%0d, %0d]", weight_in[0], weight_in[1]);
        @(posedge clk);
        
        load_weight = 0;
        weight_valid = 0;
        repeat(3) @(posedge clk);

        // Stream activations
        $display("\n--- Streaming Activations ---");
        enable = 1;
        act_valid = 1;
        
        // Stream pattern: [1, 2] then [0, 0]
        for (int cycle = 0; cycle < 6; cycle++) begin
            if (cycle == 0) begin
                act_in[0] = 8'd1;  // Row 0 gets 1
                act_in[1] = 8'd2;  // Row 1 gets 2
            end else begin
                act_in[0] = 8'd0;
                act_in[1] = 8'd0;
            end
            
            $display("  Cycle %0d: act_in=[%0d, %0d]", cycle, act_in[0], act_in[1]);
            
            // Monitor PE activation inputs
            $display("    act_skewed[0]=%0d, act_skewed[1]=%0d", 
                     u_array.act_skewed[0], u_array.act_skewed[1]);
            $display("    act_h[0][0]=%0d, act_h[1][0]=%0d", 
                     u_array.act_h[0][0], u_array.act_h[1][0]);
            
            @(posedge clk);
        end
        
        enable = 0;
        act_valid = 0;
        
        // Wait for results
        repeat(10) @(posedge clk);
        
        $display("\n--- Results ---");
        $display("  result_out[0] = %0d (expected: 1)", result_out[0]);
        $display("  result_out[1] = %0d (expected: 2)", result_out[1]);
        $display("  result_valid = %0d", result_valid);

        if (result_out[0] == 1 && result_out[1] == 2) begin
            $display("\n✓ TEST PASSED: 2x2 array produces correct results");
        end else begin
            $display("\n✗ TEST FAILED: 2x2 array produces incorrect results");
        end

        $finish;
    end

    // Timeout watchdog
    initial begin
        #10000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule