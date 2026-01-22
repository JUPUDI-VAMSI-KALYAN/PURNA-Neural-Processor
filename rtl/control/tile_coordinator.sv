//-----------------------------------------------------------------------------
// File: tile_coordinator.sv
// Description: Multi-Tile Synchronization Controller
//              Coordinates parallel execution across 4 tiles
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module tile_coordinator
    import npu_pkg::*;
#(
    parameter int NUM_TILES = 4                             // Number of tiles
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Global Control Interface
    //-------------------------------------------------------------------------
    input  logic                        global_start,       // Start all tiles
    input  logic [1:0]                  parallel_mode,      // Parallelization strategy
    output logic                        global_done,        // All tiles complete
    output logic                        global_busy,        // Any tile busy

    //-------------------------------------------------------------------------
    // Per-Tile Configuration
    //-------------------------------------------------------------------------
    input  tile_config_t                tile_configs [NUM_TILES], // Per-tile config
    output tile_config_t                tile_config_out [NUM_TILES],
    output logic [NUM_TILES-1:0]        tile_config_valid,

    //-------------------------------------------------------------------------
    // Per-Tile Status
    //-------------------------------------------------------------------------
    input  logic [NUM_TILES-1:0]        tile_busy,          // Tile busy flags
    input  logic [NUM_TILES-1:0]        tile_done,          // Tile done flags
    input  logic [NUM_TILES-1:0]        tile_error,         // Tile error flags

    //-------------------------------------------------------------------------
    // Synchronization Barriers
    //-------------------------------------------------------------------------
    output logic [NUM_TILES-1:0]        barrier_release,    // Release tiles from barrier
    input  logic [NUM_TILES-1:0]        barrier_wait,       // Tiles waiting at barrier

    //-------------------------------------------------------------------------
    // Partial Result Reduction (for distributed GEMM)
    //-------------------------------------------------------------------------
    output logic                        reduce_start,       // Start reduction
    output logic [1:0]                  reduce_op,          // 0: sum, 1: max
    input  logic                        reduce_done,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic [NUM_TILES-1:0]        tile_status,        // Per-tile status
    output logic                        error               // Coordination error
);

    //=========================================================================
    // Parallelization Modes
    //=========================================================================
    // 00: Independent - each tile runs separate workload
    // 01: Data parallel - same operation, different data
    // 10: Model parallel - tiles collaborate on single large matrix
    // 11: Pipeline parallel - tiles form pipeline stages

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Configuration distribution
    // - Broadcast common config to all tiles
    // - Set tile-specific parameters (data offsets, etc.)

    // TODO: Synchronization barrier management
    // - Wait for all tiles to reach barrier
    // - Release all tiles simultaneously

    // TODO: Partial result reduction
    // - Collect partial sums from tiles via NoC
    // - Perform reduction (sum for GEMM, max for attention)
    // - Distribute reduced result

    // TODO: Error handling
    // - Detect tile errors
    // - Graceful degradation or halt

    // TODO: Load balancing (optional)
    // - Monitor tile utilization
    // - Rebalance work if needed

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign global_done       = &tile_done;
    assign global_busy       = |tile_busy;
    assign tile_config_out   = tile_configs;
    assign tile_config_valid = '0;
    assign barrier_release   = '0;
    assign reduce_start      = 1'b0;
    assign reduce_op         = '0;
    assign tile_status       = '0;
    assign error             = |tile_error;

endmodule
