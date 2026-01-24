//-----------------------------------------------------------------------------
// File: tb_compare_debug.sv
// Description: Compare compute tile vs direct systolic array driving
//              to identify the exact difference causing activation propagation failure
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

`timescale 1ns/1ps

module tb_compare_debug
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

    // Direct systolic array signals (working case)
    precision_mode_t precision_mode_direct;
    logic enable_direct;
    logic load_weight_direct;
    logic clear_acc_direct;
    logic start_compute_direct;
    logic [DATA_WIDTH_INT8-1:0] weight_in_direct [ARRAY_SIZE];
    logic weight_valid_direct;
    logic [DATA_WIDTH_INT8-1:0] act_in_direct [ARRAY_SIZE];
    logic act_valid_direct;
    logic [ACC_WIDTH-1:0] psum_in_direct [ARRAY_SIZE];
    logic [ACC_WIDTH-1:0] result_out_direct [ARRAY_SIZE];
    logic result_valid_direct;
    logic busy_direct;
    logic done_direct;

    // Compute tile signals (failing case)
    logic start_tile;
    precision_mode_t precision_mode_tile;
    logic [15:0] matrix_m, matrix_k, matrix_n;
    logic busy_tile;
    logic done_tile;
    logic weight_wr_en;
    logic [$clog2(64)-1:0] weight_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0] weight_wr_data;
    logic act_wr_en;
    logic [$clog2(64)-1:0] act_wr_addr;
    logic [ARRAY_SIZE-1:0][7:0] act_wr_data;
    logic [ARRAY_SIZE-1:0][ACC_WIDTH-1:0] psum_in_tile;
    logic psum_in_valid_tile;
    logic [ARRAY_SIZE-1:0][ACC_WIDTH-1:0] psum_out_tile;
    logic psum_out_valid_tile;

    //=========================================================================
    // Clock Generation
    //=========================================================================
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //=========================================================================
    // DUT Instantiations
    //=========================================================================
    
    // Direct systolic array (working)
    systolic_array #(
        .ARRAY_SIZE(ARRAY_SIZE)
    ) u_direct_array (
        .clk(clk),
        .rst_n(rst_n),
        .precision_mode(precision_mode_direct),
        .enable(enable_direct),
        .load_weight(load_weight_direct),
        .clear_acc(clear_acc_direct),
        .start_compute(start_compute_direct),
        .weight_in(weight_in_direct),
        .weight_valid(weight_valid_direct),
        .act_in(act_in_direct),
        .act_valid(act_valid_direct),
        .psum_in(psum_in_direct),
        .result_out(result_out_direct),
        .result_valid(result_valid_direct),
        .busy(busy_direct),
        .done(done_direct)
    );

    // Compute tile (failing)
    compute_tile #(
        .ARRAY_SIZE(ARRAY_SIZE)
    ) u_compute_tile (
        .clk(clk),
        .rst_n(rst_n),
        .start(start_tile),
        .precision_mode(precision_mode_tile),
        .matrix_m(matrix_m),
        .matrix_k(matrix_k),
        .matrix_n(matrix_n),
        .busy(busy_tile),
        .done(done_tile),
        .weight_wr_en(weight_wr_en),
        .weight_wr_addr(weight_wr_addr),
        .weight_wr_data(weight_wr_data),
        .act_wr_en(act_wr_en),
        .act_wr_addr(act_wr_addr),
        .act_wr_data(act_wr_data),
        .psum_in(psum_in_tile),
        .psum_in_valid(psum_in_valid_tile),
        .psum_out(psum_out_tile),
        .psum_out_valid(psum_out_valid_tile)
    );

    //=========================================================================
    // Test Tasks
    //=========================================================================

    // Load all-ones weights into compute tile
    task automatic load_tile_weights();
        $display("Loading all-ones weights into compute tile...");
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_wr_addr = i;
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                weight_wr_data[j] = 8'd1;
            end
            weight_wr_en = 1'b1;
            @(posedge clk);
            weight_wr_en = 1'b0;
        end
    endtask

    // Load all-ones activations into compute tile
    task automatic load_tile_activations();
        $display("Loading all-ones activations into compute tile...");
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            act_wr_addr = i;
            for (int j = 0; j < ARRAY_SIZE; j++) begin
                act_wr_data[j] = 8'd1;
            end
            act_wr_en = 1'b1;
            @(posedge clk);
            act_wr_en = 1'b0;
        end
    endtask

    // Drive direct systolic array (working pattern from unit test)
    task automatic drive_direct_array();
        $display("Driving direct systolic array with working pattern...");
        
        // Clear accumulators
        clear_acc_direct = 1'b1;
        @(posedge clk);
        clear_acc_direct = 1'b0;

        // Load all-ones weights
        load_weight_direct = 1'b1;
        weight_valid_direct = 1'b1;
        for (int cycle = 0; cycle < ARRAY_SIZE + ARRAY_SIZE - 1; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                weight_in_direct[row] = 8'd1;
            end
            @(posedge clk);
        end
        load_weight_direct = 1'b0;
        weight_valid_direct = 1'b0;

        // Clear accumulators again
        clear_acc_direct = 1'b1;
        @(posedge clk);
        clear_acc_direct = 1'b0;

        // Stream all-ones activations
        enable_direct = 1'b1;
        act_valid_direct = 1'b1;
        for (int cycle = 0; cycle < ARRAY_SIZE + ARRAY_SIZE + 5; cycle++) begin
            for (int row = 0; row < ARRAY_SIZE; row++) begin
                act_in_direct[row] = 8'd1;
            end
            @(posedge clk);
        end
        
        enable_direct = 1'b0;
        act_valid_direct = 1'b0;
    endtask

    //=========================================================================
    // Main Test
    //=========================================================================
    initial begin
        // Initialize
        rst_n = 0;
        
        // Direct array signals
        precision_mode_direct = PREC_INT8;
        enable_direct = 0;
        load_weight_direct = 0;
        clear_acc_direct = 0;
        start_compute_direct = 0;
        weight_valid_direct = 0;
        act_valid_direct = 0;
        for (int i = 0; i < ARRAY_SIZE; i++) begin
            weight_in_direct[i] = '0;
            act_in_direct[i] = '0;
            psum_in_direct[i] = '0;
        end

        // Compute tile signals
        start_tile = 0;
        precision_mode_tile = PREC_INT8;
        matrix_m = 16'd4;
        matrix_k = 16'd4;
        matrix_n = 16'd4;
        weight_wr_en = 0;
        weight_wr_addr = 0;
        weight_wr_data = '0;
        act_wr_en = 0;
        act_wr_addr = 0;
        act_wr_data = '0;
        psum_in_tile = '0;
        psum_in_valid_tile = 0;

        // Reset
        repeat(10) @(posedge clk);
        rst_n = 1;
        repeat(5) @(posedge clk);

        $display("\n=== Comparison Debug Test ===");

        // Test 1: Direct systolic array (should work)
        $display("\n--- Test 1: Direct Systolic Array ---");
        fork
            begin
                drive_direct_array();
            end
            begin
                // Monitor direct array results
                integer cycle = 0;
                while (cycle < 50) begin
                    @(posedge clk);
                    cycle++;
                    if (result_valid_direct) begin
                        $display("  Direct [Cycle %0d]: [%0d, %0d, %0d, %0d]", 
                                 cycle, result_out_direct[0], result_out_direct[1], 
                                 result_out_direct[2], result_out_direct[3]);
                    end
                end
            end
        join

        repeat(10) @(posedge clk);

        // Test 2: Compute tile (currently failing)
        $display("\n--- Test 2: Compute Tile ---");
        load_tile_weights();
        repeat(5) @(posedge clk);
        load_tile_activations();
        repeat(5) @(posedge clk);

        fork
            begin
                start_tile = 1'b1;
                @(posedge clk);
                start_tile = 1'b0;
            end
            begin
                // Monitor compute tile results
                integer cycle = 0;
                while (cycle < 100 && !done_tile) begin
                    @(posedge clk);
                    cycle++;
                    if (psum_out_valid_tile) begin
                        $display("  Tile [Cycle %0d]: [%0d, %0d, %0d, %0d]", 
                                 cycle, psum_out_tile[0], psum_out_tile[1], 
                                 psum_out_tile[2], psum_out_tile[3]);
                    end
                    
                    // Debug internal signals every 10 cycles
                    if (cycle % 10 == 0) begin
                        $display("    [Debug] State=%0d, array_enable=%b, array_act_valid=%b", 
                                 u_compute_tile.state, u_compute_tile.array_enable, u_compute_tile.array_act_valid);
                        $display("    [Debug] act_to_array: [%0d, %0d, %0d, %0d]",
                                 u_compute_tile.act_to_array[0], u_compute_tile.act_to_array[1],
                                 u_compute_tile.act_to_array[2], u_compute_tile.act_to_array[3]);
                    end
                end
            end
        join

        $display("\n=== Comparison Summary ===");
        $display("Direct array should show: [4, 4, 4, 4]");
        $display("Compute tile should show: [4, 4, 4, 4] but currently shows: [0, 0, 0, 4]");
        $display("The issue is in how the compute tile drives the systolic array.");

        $finish;
    end

    // Timeout watchdog
    initial begin
        #100000;
        $display("\nERROR: Testbench timeout!");
        $finish;
    end

endmodule