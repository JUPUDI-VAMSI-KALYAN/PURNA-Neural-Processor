//-----------------------------------------------------------------------------
// File: layer_sequencer.sv
// Description: NPU Layer Sequencer (The "Brain")
//              Orchestrates the execution of neural network layers by:
//              1. Fetching layer descriptors
//              2. Managing data movement (DMA) for Weights and Activations
//              3. Triggering Compute Tiles when dependencies are met
//              4. Handling Write-Back of results
//
//              Implements a simplified Scoreboard for dependency tracking.
//
// Author: ThinkArc (Chip Expert Mode)
// Date: 2026-01
//-----------------------------------------------------------------------------

module layer_sequencer
    import npu_pkg::*;
(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control Interface (from Host/Firmware)
    //-------------------------------------------------------------------------
    input  logic                        start_sequence,     // Trigger sequence execution
    input  layer_desc_t                 layer_desc_in,      // Descriptor input port
    input  logic                        layer_desc_valid,   // Descriptor write valid
    output logic                        sequencer_busy,     // Busy executing layers
    output logic                        sequencer_done,     // Sequence complete

    //-------------------------------------------------------------------------
    // Interface to Compute Tiles
    //-------------------------------------------------------------------------
    output logic [NUM_TILES-1:0]        tile_start,         // Trigger start per tile
    output tile_config_t                tile_config,        // Shared configuration
    output logic [SRAM_CTRL_ADDR_W-1:0] tile_base_addr,     // Dynamic base address for tile
    input  logic [NUM_TILES-1:0]        tile_done,          // Done signal from tiles

    //-------------------------------------------------------------------------
    // Interface to DMA Engine
    //-------------------------------------------------------------------------
    output logic                        dma_start,
    output logic                        dma_direction,      // 0=Read(DRAM->SRAM), 1=Write(SRAM->DRAM)
    output logic [AXI_ADDR_WIDTH-1:0]   dma_dram_addr,
    output logic [SRAM_CTRL_ADDR_W-1:0] dma_sram_addr,
    output logic [23:0]                 dma_length,
    input  logic                        dma_done,
    input  logic                        dma_busy
);

    //=========================================================================
    // Internal State
    //=========================================================================
    
    // Command FIFO (Tiny instruction queue)
    // We store up to 4 layers to allow some pipelining/queueing from host
    layer_desc_t layer_queue [3:0];
    logic [1:0]  wr_ptr, rd_ptr;
    logic [2:0]  queue_count;
    
    layer_desc_t current_layer;
    
    // Resource Scoreboard
    // Valid bits for resources. 1 = Available/Done, 0 = Busy/Not Ready
    logic rsrc_weight_loaded;   // Weights are in SRAM
    logic rsrc_act_loaded;      // Activations are in SRAM
    logic rsrc_compute_done;    // Computation finished
    logic rsrc_store_done;      // Results written back
    
    // Main FSM
    seq_state_t state, next_state;

    //=========================================================================
    // Layer Queue (FIFO)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
            queue_count <= '0;
        end else begin
            // Enqueue from Host
            if (layer_desc_valid && queue_count < 4) begin
                layer_queue[wr_ptr] <= layer_desc_in;
                wr_ptr <= wr_ptr + 1;
                queue_count <= queue_count + 1;
            end
            
            // Dequeue when FSM completes a layer
            if (state == SEQ_DONE && next_state == SEQ_IDLE && queue_count > 0) begin
                rd_ptr <= rd_ptr + 1;
                queue_count <= queue_count - 1;
            end
        end
    end

    // Use current layer from read pointer
    assign current_layer = layer_queue[rd_ptr];
    logic queue_empty;
    assign queue_empty = (queue_count == 0);

    //=========================================================================
    // Main FSM
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= SEQ_IDLE;
        end else begin
            state <= next_state;
        end
    end

    always_comb begin
        next_state = state;
        
        case (state)
            SEQ_IDLE: begin
                // Wait for commands in queue and start signal
                if (!queue_empty && start_sequence) begin
                    next_state = SEQ_LOAD_W;
                end
            end
            
            SEQ_LOAD_W: begin
                // Load Weights Phase
                // Trigger DMA for weights. Transition when DMA done.
                // Optimization: Skip if weight_base_addr is same as previous (Weight Stationary)
                // For V0, we keep it simple: always load.
                if (dma_done) begin
                   next_state = SEQ_LOAD_A; 
                end
            end
            
            SEQ_LOAD_A: begin
                // Load Activations Phase
                if (dma_done) begin
                    next_state = SEQ_COMPUTE;
                end
            end
            
            SEQ_COMPUTE: begin
                // Compute Phase
                // Trigger Tiles. Transition when all tiles done.
                if (&tile_done) begin
                    next_state = SEQ_STORE;
                end
            end
            
            SEQ_STORE: begin
                // Store Result Phase
                // Trigger DMA Write-Back. 
                if (dma_done) begin
                    // If this was the last layer in a sequence, we might be done-done.
                    // But effectively we defined the "Unit of work" as one layer here.
                    next_state = SEQ_DONE;
                end
            end
            
            SEQ_DONE: begin
                // Terminal state for this layer
                next_state = SEQ_IDLE;
            end
            
            default: next_state = SEQ_IDLE;
        endcase
    end

    //=========================================================================
    // Output Generation Logic
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dma_start <= 0;
            tile_start <= 0;
            sequencer_busy <= 0;
            sequencer_done <= 0;
        end else begin
            // Default Pulses
            dma_start <= 0;
            tile_start <= 0;
            sequencer_done <= 0;
            
            // Note: Use next_state to catch transitions "on entry"
            case (next_state)
                SEQ_IDLE: begin
                    sequencer_busy <= !queue_empty;
                end
                
                SEQ_LOAD_W: begin
                    sequencer_busy <= 1;
                    // Pulse DMA start on entry
                    if (state != SEQ_LOAD_W) begin
                        dma_start <= 1;
                        dma_direction <= 0; // Read
                        dma_dram_addr <= current_layer.weight_base_addr;
                        dma_sram_addr <= current_layer.sram_weight_base;
                        dma_length <= current_layer.m_dim * current_layer.k_dim; 
                    end
                end
                
                SEQ_LOAD_A: begin
                    if (state != SEQ_LOAD_A) begin
                        dma_start <= 1;
                        dma_direction <= 0; // Read
                        dma_dram_addr <= current_layer.act_base_addr;
                        dma_sram_addr <= current_layer.sram_act_base;
                        dma_length <= current_layer.m_dim * current_layer.k_dim; 
                    end
                end
                
                SEQ_COMPUTE: begin
                    if (state != SEQ_COMPUTE) begin
                        tile_start <= {NUM_TILES{1'b1}}; // Broadcast start to all tiles
                        
                        // Set Tile Config
                        tile_config.precision <= current_layer.precision;
                        tile_config.operation <= current_layer.op_type;
                        tile_config.m_dim <= current_layer.m_dim;
                        tile_config.n_dim <= current_layer.n_dim;
                        tile_config.k_dim <= current_layer.k_dim;
                        
                        tile_base_addr <= current_layer.sram_act_base;
                    end
                end
                
                SEQ_STORE: begin
                     if (state != SEQ_STORE) begin
                        dma_start <= 1;
                        dma_direction <= 1; // Write
                        dma_dram_addr <= current_layer.output_base_addr;
                        dma_sram_addr <= current_layer.sram_output_base;
                        dma_length <= current_layer.m_dim * current_layer.n_dim; 
                    end
                end
                
                SEQ_DONE: begin
                    sequencer_done <= 1;
                end
                
                default: ;
            endcase
        end
    end

endmodule
