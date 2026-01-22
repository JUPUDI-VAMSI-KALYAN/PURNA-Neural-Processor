//-----------------------------------------------------------------------------
// File: compute_tile.sv
// Description: Compute Tile wrapper containing systolic array, local buffers,
//              and post-processing units
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module compute_tile
    import npu_pkg::*;
#(
    parameter int TILE_ID = 0                               // Tile identifier
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Configuration Interface
    //-------------------------------------------------------------------------
    input  tile_config_t                tile_cfg,           // Tile configuration
    input  logic                        cfg_valid,          // Configuration valid
    output logic                        cfg_ready,          // Ready to accept config

    //-------------------------------------------------------------------------
    // Weight Buffer Interface
    //-------------------------------------------------------------------------
    input  logic [NOC_DATA_WIDTH-1:0]   weight_data,        // Weight data from NoC
    input  logic                        weight_valid,
    output logic                        weight_ready,

    //-------------------------------------------------------------------------
    // Activation Buffer Interface
    //-------------------------------------------------------------------------
    input  logic [NOC_DATA_WIDTH-1:0]   act_data,           // Activation data from NoC
    input  logic                        act_valid,
    output logic                        act_ready,

    //-------------------------------------------------------------------------
    // Result Output Interface
    //-------------------------------------------------------------------------
    output logic [NOC_DATA_WIDTH-1:0]   result_data,        // Result data to NoC
    output logic                        result_valid,
    input  logic                        result_ready,

    //-------------------------------------------------------------------------
    // NoC Interface (for multi-tile communication)
    //-------------------------------------------------------------------------
    input  noc_flit_t                   noc_in,             // NoC input flit
    input  logic                        noc_in_valid,
    output logic                        noc_in_ready,

    output noc_flit_t                   noc_out,            // NoC output flit
    output logic                        noc_out_valid,
    input  logic                        noc_out_ready,

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        busy,               // Tile is busy
    output logic                        done,               // Operation complete
    output logic                        error               // Error flag
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Systolic array interface
    logic [DATA_WIDTH_INT8-1:0] sa_weight_in [TILE_SIZE];
    logic [DATA_WIDTH_INT8-1:0] sa_act_in    [TILE_SIZE];
    logic [ACC_WIDTH-1:0]       sa_result    [TILE_SIZE];
    logic                       sa_busy, sa_done;

    // Post-processing control
    logic                       postproc_enable;
    logic [ACC_WIDTH-1:0]       postproc_in;
    logic [DATA_WIDTH_INT8-1:0] postproc_out;

    //=========================================================================
    // Submodule Instances
    //=========================================================================

    // TODO: Instantiate systolic_array
    // systolic_array #(
    //     .ARRAY_SIZE(TILE_SIZE)
    // ) u_systolic_array (
    //     ...
    // );

    // TODO: Instantiate local weight buffer
    // TODO: Instantiate local activation buffer
    // TODO: Instantiate post-processing units (softmax, rmsnorm, requant)

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Configuration handling
    // - Parse tile_config_t and set up operation

    // TODO: Weight loading FSM
    // - Stream weights from NoC to local buffer
    // - Feed weights to systolic array

    // TODO: Activation streaming
    // - Stream activations with proper skew timing

    // TODO: Result collection and post-processing
    // - Collect results from systolic array
    // - Apply configured post-processing
    // - Stream results to NoC

    // TODO: NoC packet handling for multi-tile operations

    //=========================================================================
    // Placeholder assignments (remove after implementation)
    //=========================================================================
    assign cfg_ready     = 1'b1;
    assign weight_ready  = 1'b1;
    assign act_ready     = 1'b1;
    assign result_data   = '0;
    assign result_valid  = 1'b0;
    assign noc_in_ready  = 1'b1;
    assign noc_out       = '0;
    assign noc_out_valid = 1'b0;
    assign busy          = 1'b0;
    assign done          = 1'b0;
    assign error         = 1'b0;

endmodule
