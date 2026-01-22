//-----------------------------------------------------------------------------
// File: tb_compute_tile.sv
// Description: Integration testbench for Compute Tile
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_compute_tile;

    import npu_pkg::*;
    import tb_pkg::*;

    //=========================================================================
    // Signals
    //=========================================================================
    logic                       clk;
    logic                       rst_n;

    // Configuration
    tile_config_t               tile_cfg;
    logic                       cfg_valid;
    logic                       cfg_ready;

    // Weight interface
    logic [NOC_DATA_WIDTH-1:0]  weight_data;
    logic                       weight_valid;
    logic                       weight_ready;

    // Activation interface
    logic [NOC_DATA_WIDTH-1:0]  act_data;
    logic                       act_valid;
    logic                       act_ready;

    // Result interface
    logic [NOC_DATA_WIDTH-1:0]  result_data;
    logic                       result_valid;
    logic                       result_ready;

    // NoC interface
    noc_flit_t                  noc_in;
    logic                       noc_in_valid;
    logic                       noc_in_ready;
    noc_flit_t                  noc_out;
    logic                       noc_out_valid;
    logic                       noc_out_ready;

    // Status
    logic                       busy;
    logic                       done;
    logic                       error;

    //=========================================================================
    // Clock and Reset
    //=========================================================================
    clk_rst_gen u_clk_rst (
        .clk   (clk),
        .rst_n (rst_n)
    );

    //=========================================================================
    // DUT
    //=========================================================================
    compute_tile #(
        .TILE_ID(0)
    ) u_dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .tile_cfg       (tile_cfg),
        .cfg_valid      (cfg_valid),
        .cfg_ready      (cfg_ready),
        .weight_data    (weight_data),
        .weight_valid   (weight_valid),
        .weight_ready   (weight_ready),
        .act_data       (act_data),
        .act_valid      (act_valid),
        .act_ready      (act_ready),
        .result_data    (result_data),
        .result_valid   (result_valid),
        .result_ready   (result_ready),
        .noc_in         (noc_in),
        .noc_in_valid   (noc_in_valid),
        .noc_in_ready   (noc_in_ready),
        .noc_out        (noc_out),
        .noc_out_valid  (noc_out_valid),
        .noc_out_ready  (noc_out_ready),
        .busy           (busy),
        .done           (done),
        .error          (error)
    );

    //=========================================================================
    // Test Stimulus
    //=========================================================================
    initial begin
        // Initialize
        tile_cfg = '0;
        cfg_valid = 1'b0;
        weight_data = '0;
        weight_valid = 1'b0;
        act_data = '0;
        act_valid = 1'b0;
        result_ready = 1'b1;
        noc_in = '0;
        noc_in_valid = 1'b0;
        noc_out_ready = 1'b1;

        // Wait for reset
        @(posedge rst_n);
        repeat (5) @(posedge clk);

        // Test 1: Configure tile for small matmul
        log_info("Test 1: Configure tile");
        tile_cfg.precision = PREC_INT8;
        tile_cfg.operation = OP_MATMUL;
        tile_cfg.m_dim = 16'd64;
        tile_cfg.n_dim = 16'd64;
        tile_cfg.k_dim = 16'd64;
        cfg_valid = 1'b1;
        @(posedge clk);
        while (!cfg_ready) @(posedge clk);
        cfg_valid = 1'b0;

        // Test 2: Stream weights
        log_info("Test 2: Stream weights");
        weight_valid = 1'b1;
        for (int i = 0; i < 100; i++) begin
            weight_data = i;
            @(posedge clk);
            while (!weight_ready) @(posedge clk);
        end
        weight_valid = 1'b0;

        // Test 3: Stream activations
        log_info("Test 3: Stream activations");
        act_valid = 1'b1;
        for (int i = 0; i < 100; i++) begin
            act_data = i * 2;
            @(posedge clk);
            while (!act_ready) @(posedge clk);
        end
        act_valid = 1'b0;

        // Test 4: Wait for completion
        log_info("Test 4: Wait for completion");
        while (!done && !error) @(posedge clk);

        if (error) begin
            log_fail("Compute tile", "Error flag set");
        end else begin
            log_pass("Compute tile basic operation");
        end

        // Collect results
        log_info("Collecting results...");
        while (result_valid) begin
            $display("  Result: 0x%h", result_data);
            @(posedge clk);
        end

        repeat (10) @(posedge clk);

        log_info("Compute tile tests complete");
        $finish;
    end

    //=========================================================================
    // Waveform Dump
    //=========================================================================
    initial begin
        $dumpfile("tb_compute_tile.vcd");
        $dumpvars(0, tb_compute_tile);
    end

endmodule
