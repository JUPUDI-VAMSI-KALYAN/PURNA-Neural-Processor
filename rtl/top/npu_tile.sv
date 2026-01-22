//-----------------------------------------------------------------------------
// File: npu_tile.sv
// Description: Single NPU Tile (Phase 1 Target)
//              Complete tile with compute, memory, and control
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module npu_tile
    import npu_pkg::*;
#(
    parameter int TILE_ID = 0                               // Tile identifier
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Host/CPU Configuration Interface (APB-like)
    //-------------------------------------------------------------------------
    input  logic [31:0]                 cfg_addr,           // Configuration address
    input  logic [31:0]                 cfg_wdata,          // Configuration write data
    output logic [31:0]                 cfg_rdata,          // Configuration read data
    input  logic                        cfg_we,             // Write enable
    input  logic                        cfg_re,             // Read enable
    output logic                        cfg_ready,          // Ready signal

    //-------------------------------------------------------------------------
    // External Memory Interface (to LPDDR5X controller)
    //-------------------------------------------------------------------------
    output logic [DMA_ADDR_WIDTH-1:0]   mem_addr,
    output logic [DMA_DATA_WIDTH-1:0]   mem_wdata,
    input  logic [DMA_DATA_WIDTH-1:0]   mem_rdata,
    output logic                        mem_we,
    output logic                        mem_re,
    output logic [7:0]                  mem_burst_len,
    input  logic                        mem_ready,
    input  logic                        mem_rvalid,

    //-------------------------------------------------------------------------
    // NoC Interface (for multi-tile, active in Phase 2)
    //-------------------------------------------------------------------------
    input  noc_flit_t                   noc_in,
    input  logic                        noc_in_valid,
    output logic                        noc_in_ready,

    output noc_flit_t                   noc_out,
    output logic                        noc_out_valid,
    input  logic                        noc_out_ready,

    //-------------------------------------------------------------------------
    // Interrupt Interface
    //-------------------------------------------------------------------------
    output logic                        irq_done,           // Operation complete
    output logic                        irq_error,          // Error occurred

    //-------------------------------------------------------------------------
    // Debug Interface
    //-------------------------------------------------------------------------
    output logic [31:0]                 debug_status,       // Debug status register
    output logic [31:0]                 debug_pc            // Debug program counter
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Configuration registers
    tile_config_t tile_config;
    logic         start_op;

    // Compute tile signals
    logic compute_busy, compute_done;

    // DMA signals
    dma_desc_t dma_desc;
    logic dma_desc_valid, dma_desc_ready;
    logic dma_busy, dma_done;

    // Sequencer signals
    logic seq_idle, seq_done;

    //=========================================================================
    // Submodule Instances
    //=========================================================================

    // TODO: Instantiate layer_sequencer
    // layer_sequencer u_sequencer (...);

    // TODO: Instantiate dma_engine
    // dma_engine u_dma (...);

    // TODO: Instantiate compute_tile
    // compute_tile #(.TILE_ID(TILE_ID)) u_compute (...);

    // TODO: Instantiate weight_buffer
    // weight_buffer u_weight_buf (...);

    // TODO: Instantiate activation_buffer
    // activation_buffer u_act_buf (...);

    // TODO: Instantiate kv_cache (optional for Phase 1)
    // kv_cache u_kv_cache (...);

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Configuration register file
    // - Parse APB-like writes to configuration registers
    // - Expose status via reads

    // TODO: Control flow
    // - Host writes configuration
    // - Host triggers start
    // - Sequencer orchestrates operation
    // - Interrupt on completion

    // TODO: Memory interface arbitration
    // - DMA read/write to external memory
    // - Handle outstanding transactions

    // TODO: NoC interface (stub for Phase 1)
    // - Accept/generate NoC flits for multi-tile

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign cfg_rdata     = '0;
    assign cfg_ready     = 1'b1;
    assign mem_addr      = '0;
    assign mem_wdata     = '0;
    assign mem_we        = 1'b0;
    assign mem_re        = 1'b0;
    assign mem_burst_len = '0;
    assign noc_in_ready  = 1'b1;
    assign noc_out       = '0;
    assign noc_out_valid = 1'b0;
    assign irq_done      = 1'b0;
    assign irq_error     = 1'b0;
    assign debug_status  = '0;
    assign debug_pc      = '0;

endmodule
