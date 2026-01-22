//-----------------------------------------------------------------------------
// File: layer_sequencer.sv
// Description: Layer Execution FSM
//              Orchestrates weight loading, computation, and result storage
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module layer_sequencer
    import npu_pkg::*;
#(
    parameter int MAX_LAYERS = 128                          // Maximum layers in model
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Configuration Interface (from host/CPU)
    //-------------------------------------------------------------------------
    input  logic [15:0]                 num_layers,         // Total layers to execute
    input  logic                        start,              // Start execution
    output logic                        idle,               // Sequencer idle

    //-------------------------------------------------------------------------
    // Layer Descriptor Memory Interface
    //-------------------------------------------------------------------------
    output logic [$clog2(MAX_LAYERS)-1:0] layer_idx,        // Current layer index
    input  tile_config_t                layer_config,       // Layer configuration
    input  logic                        layer_config_valid,

    //-------------------------------------------------------------------------
    // DMA Control Interface
    //-------------------------------------------------------------------------
    output dma_desc_t                   dma_desc,           // DMA descriptor
    output logic                        dma_desc_valid,
    input  logic                        dma_desc_ready,
    input  logic                        dma_done,

    //-------------------------------------------------------------------------
    // Compute Tile Control Interface
    //-------------------------------------------------------------------------
    output tile_config_t                tile_config,        // Tile configuration
    output logic                        tile_start,         // Start tile computation
    input  logic                        tile_done,          // Tile computation done
    input  logic                        tile_busy,

    //-------------------------------------------------------------------------
    // Post-processing Control
    //-------------------------------------------------------------------------
    output op_type_t                    postproc_op,        // Post-processing operation
    output logic                        postproc_start,
    input  logic                        postproc_done,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output seq_state_t                  state,              // Current FSM state
    output logic [$clog2(MAX_LAYERS)-1:0] current_layer,    // Current layer number
    output logic                        done,               // All layers complete
    output logic                        error               // Error flag
);

    //=========================================================================
    // FSM State
    //=========================================================================
    seq_state_t current_state, next_state;

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: State machine implementation
    // SEQ_IDLE     -> Wait for start signal
    // SEQ_LOAD_W   -> Load weights for current layer
    // SEQ_LOAD_A   -> Load activations (if not already in buffer)
    // SEQ_COMPUTE  -> Execute systolic array computation
    // SEQ_STORE    -> Store results / swap buffers
    // SEQ_POSTPROC -> Apply post-processing (softmax, rmsnorm, etc.)
    // SEQ_DONE     -> Increment layer, loop or finish

    // TODO: Layer configuration fetch
    // - Read layer descriptor from memory
    // - Parse M, N, K dimensions
    // - Determine precision mode

    // TODO: DMA coordination
    // - Issue weight load descriptors
    // - Issue activation load descriptors
    // - Issue result store descriptors

    // TODO: Tiling for large matrices
    // - Break large GEMM into tile-sized chunks
    // - Manage accumulation across tiles

    // TODO: Pipeline between layers
    // - Double-buffer weights/activations
    // - Overlap load/compute/store phases

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign idle          = 1'b1;
    assign layer_idx     = '0;
    assign dma_desc      = '0;
    assign dma_desc_valid = 1'b0;
    assign tile_config   = '0;
    assign tile_start    = 1'b0;
    assign postproc_op   = OP_NOP;
    assign postproc_start = 1'b0;
    assign state         = SEQ_IDLE;
    assign current_layer = '0;
    assign done          = 1'b0;
    assign error         = 1'b0;

endmodule
