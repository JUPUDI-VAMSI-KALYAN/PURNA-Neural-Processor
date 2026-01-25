//-----------------------------------------------------------------------------
// File: tb_sequencer_integration.sv
// Description: Testbench for Layer Sequencer Integration
//              Verifies:
//              1. Sequencer can be triggered
//              2. DMA loads weights/acts
//              3. Tile executes with correct config
//              4. DMA stores results
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_sequencer_integration;
    import npu_pkg::*;

    // Signals
    logic clk;
    logic rst_n;
    
    // Sequencer Inteface
    logic start_sequence;
    layer_desc_t layer_desc;
    logic layer_valid;
    logic seq_busy;
    logic seq_done;
    
    // Mock Tile & DMA Interfaces
    logic [NUM_TILES-1:0] tile_start;
    tile_config_t tile_config;
    logic [19:0] tile_base_addr;
    logic [NUM_TILES-1:0] tile_done;
    
    logic dma_start;
    logic dma_direction;
    logic [AXI_ADDR_WIDTH-1:0] dma_dram_addr;
    logic [SRAM_CTRL_ADDR_W-1:0] dma_sram_addr;
    logic [23:0] dma_length;
    logic dma_done;
    logic dma_busy;

    // Clock Generation
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // DUT Instantiation
    layer_sequencer u_dut (
        .clk(clk),
        .rst_n(rst_n),
        .start_sequence(start_sequence),
        .layer_desc_in(layer_desc),
        .layer_desc_valid(layer_valid),
        .sequencer_busy(seq_busy),
        .sequencer_done(seq_done),
        
        .tile_start(tile_start),
        .tile_config(tile_config),
        .tile_base_addr(tile_base_addr),
        .tile_done(tile_done),
        
        .dma_start(dma_start),
        .dma_direction(dma_direction),
        .dma_dram_addr(dma_dram_addr),
        .dma_sram_addr(dma_sram_addr),
        .dma_length(dma_length),
        .dma_done(dma_done),
        .dma_busy(dma_busy)
    );

    // Test Sequence
    initial begin
        $display("=================================================");
        $display("   TEST: Layer Sequencer Integration             ");
        $display("=================================================");
        
        // Initialize
        rst_n = 0;
        start_sequence = 0;
        layer_valid = 0;
        tile_done = 0;
        dma_done = 0;
        dma_busy = 0;
        layer_desc = '0;
        
        #20 rst_n = 1;
        #20;
        
        // 1. Program a Layer Descriptor
        $display("[INFO] Programming Layer Descriptor...");
        layer_desc.layer_id = 8'h01;
        layer_desc.op_type = OP_MATMUL;
        layer_desc.precision = PREC_INT8;
        layer_desc.m_dim = 16'd64;  // 1 Tile Row
        layer_desc.n_dim = 16'd64;  // 1 Tile Col
        layer_desc.k_dim = 16'd64;
        
        layer_desc.weight_base_addr = 40'h1000_0000;
        layer_desc.act_base_addr    = 40'h2000_0000;
        layer_desc.output_base_addr = 40'h3000_0000;
        
        layer_desc.sram_weight_base = 20'h0_1000; // Offset 4KB
        layer_desc.sram_act_base    = 20'h0_2000; // Offset 8KB
        layer_desc.sram_output_base = 20'h0_3000; // Offset 12KB
        
        layer_valid = 1;
        #10;
        layer_valid = 0;
        
        // 2. Start Sequence
        $display("[INFO] Starting Sequence...");
        start_sequence = 1;
        #10;
        start_sequence = 0;
        
        // 3. Monitor Execution
        
        // Expect LOAD_WEIGHT
        wait(dma_start);
        $display("[INFO] DMA Start Triggered (Direction=%0d, Addr=0x%h)", dma_direction, dma_dram_addr);
        if (dma_direction !== 0 || dma_dram_addr !== 40'h1000_0000) $error("DMA Load Weight Failed!");
        
        #50 dma_done = 1; #10 dma_done = 0; // Simulate completion
        
        // Expect LOAD_ACT
        wait(dma_start);
        $display("[INFO] DMA Start Triggered (Direction=%0d, Addr=0x%h)", dma_direction, dma_dram_addr);
        if (dma_direction !== 0 || dma_dram_addr !== 40'h2000_0000) $error("DMA Load Act Failed!");
        
        #50 dma_done = 1; #10 dma_done = 0;
        
        // Expect COMPUTE
        wait(|tile_start);
        $display("[INFO] Tile Start Triggered. Base Addr: 0x%h", tile_base_addr);
        if (tile_base_addr !== 20'h0_2000) $error("Tile Base Address mismatch! Hardcoded reset issue?");
        
        #100 tile_done = 4'b1111; #10 tile_done = 0;
        
        // Expect STORE
        wait(dma_start);
        $display("[INFO] DMA Start Triggered (Direction=%0d, Addr=0x%h)", dma_direction, dma_dram_addr);
        if (dma_direction !== 1 || dma_dram_addr !== 40'h3000_0000) $error("DMA Store Failed!");
        
        #50 dma_done = 1; #10 dma_done = 0;
        
        // Expect DONE
        wait(seq_done);
        $display("[PASS] Sequence Completed Successfully!");
        
        $finish;
    end

endmodule
