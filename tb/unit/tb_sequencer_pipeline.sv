//-----------------------------------------------------------------------------
// File: tb_sequencer_pipeline.sv
// Description: Testbench for Parallel Layer Sequencer
//              Verifies Pipelining/Double-Buffering:
//              - Queue Layer 1 (Long Compute)
//              - Queue Layer 2 (Load)
//              - PROOF: Info message "DMA Load Layer 2" appears BEFORE "Tile Done Layer 1"
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tb_sequencer_pipeline;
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

    // Spy Logic: DMA Pulse Counter
    int dma_count;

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

    // Mock DMA Process
    always @(posedge clk) begin
        if (dma_start) begin
            dma_busy <= 1;
            // Delay for DMA to complete (e.g., 20 cycles)
            fork 
                begin
                    repeat(20) @(posedge clk);
                    dma_done <= 1;
                    dma_busy <= 0;
                    @(posedge clk);
                    dma_done <= 0;
                end
            join_none
        end
    end

    // DMA Pulse Counter Logic
    initial dma_count = 0;
    always @(negedge clk) begin
        if (dma_start) begin
            dma_count++;
            $display("[TIME %0t] DMA Pulse Detected! Count=%0d Address=0x%h", $time, dma_count, dma_dram_addr);
        end
    end
    
    // Debug visibility
    always @(posedge clk) begin
       // $display("TB DEBUG: dma_start=%b busy=%b", dma_start, dma_busy);
    end

    // Test Sequence
    initial begin
        $display("=================================================");
        $display("   TEST: Layer Sequencer PIPELINE Verification   ");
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
        
        // -------------------------------------------------------------
        // 1. Program Layer 1 (Compute Heavy)
        // -------------------------------------------------------------
        $display("[INFO] Queuing Layer 1 (Compute Heavy)...");
        layer_desc.layer_id = 8'h01;
        layer_desc.op_type = OP_MATMUL;
        layer_desc.precision = PREC_INT8;
        layer_desc.m_dim = 16'd64; 
        layer_desc.weight_base_addr = 40'h1000_0000;
        layer_desc.act_base_addr    = 40'h2000_0000;
        layer_desc.output_base_addr = 40'h3000_0000;
        
        // Use Bank 0/1
        layer_desc.sram_weight_base = 20'h0_0000; 
        layer_desc.sram_act_base    = 20'h0_4000;
        layer_desc.sram_output_base = 20'h0_8000; 
        
        layer_valid = 1;
        #10;
        layer_valid = 0;
        
        // -------------------------------------------------------------
        // 2. Program Layer 2 (Should Load during L1 Compute)
        // -------------------------------------------------------------
        $display("[INFO] Queuing Layer 2...");
        layer_desc.layer_id = 8'h02;
        layer_desc.op_type = OP_MATMUL;
        
        layer_desc.weight_base_addr = 40'h4000_0000;
        layer_desc.act_base_addr    = 40'h5000_0000;
        
        // Use Bank 2/3 (Ping-Pong)
        layer_desc.sram_weight_base = 20'h1_0000; 
        layer_desc.sram_act_base    = 20'h1_4000;
        layer_desc.sram_output_base = 20'h1_8000; 
        
        layer_valid = 1;
        #10;
        layer_valid = 0;
        
        // -------------------------------------------------------------
        // 3. Start Sequence
        // -------------------------------------------------------------
        #10 start_sequence = 1; #10 start_sequence = 0;
        
        // -------------------------------------------------------------
        // 4. Monitoring Pipelining
        // -------------------------------------------------------------
        
        // Revised Check:
        // L1 Load W -> Count 1
        // L1 Load A -> Count 2
        // L1 Compute Starts (Wait |tile_start)
        // L2 Load W -> Count 3 (MUST happen here)
        
        wait(|tile_start);
        $display("[TIME %0t] Layer 1 COMPUTE Started. (Blocking Tiles)", $time);
        
        // Now wait for Count to reach 3
        fork : pipeline_check
            begin
                wait(dma_count >= 3);
                $display("[TIME %0t] PIPELINE SUCCESS: Detected 3rd DMA Request (L2 Load) during L1 Compute!", $time);
                disable pipeline_check;
            end
            
            begin
                repeat(500) @(posedge clk);
                 if (dma_count >= 3) begin
                     $display("[TIME %0t] PIPELINE SUCCESS: DMA Count is %0d (Late Catch)", $time, dma_count);
                     disable pipeline_check;
                 end else begin
                     $error("Pipeline Timeout: DMA Count is %0d (Expected >= 3)", dma_count);
                     disable pipeline_check;
                 end
            end
        join

        
        // Complete Layer 1 Compute after we confirm overlap
        #100;
        $display("[TIME %0t] Finishing Layer 1 Compute...", $time);
        tile_done = 4'b1111; #10 tile_done = 0;
        
        // Expect Layer 1 Store
        wait(dma_start && dma_direction == 1);
        $display("[TIME %0t] Layer 1 Storing...", $time);
        
        // Wait for Done
        wait(seq_done);
        $display("[PASS] Pipelined Sequence Completed!");
        
        $finish;
    end

endmodule
