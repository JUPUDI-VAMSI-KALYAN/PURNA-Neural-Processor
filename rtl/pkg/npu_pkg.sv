//-----------------------------------------------------------------------------
// File: npu_pkg.sv
// Description: NPU V0 global parameters, types, and enumerations
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

package npu_pkg;

    //=========================================================================
    // Array Dimensions
    //=========================================================================
    parameter int TILE_SIZE  = 64;                              // 64x64 systolic array per tile
    parameter int NUM_TILES  = 4;                               // 4 tiles total (2x2 mesh)
    parameter int TOTAL_MACS = TILE_SIZE * TILE_SIZE * NUM_TILES; // 16,384 MACs

    //=========================================================================
    // Data Widths
    //=========================================================================
    parameter int DATA_WIDTH_INT8 = 8;                          // INT8 operand width
    parameter int DATA_WIDTH_INT4 = 4;                          // INT4 operand width
    parameter int ACC_WIDTH       = 32;                         // Accumulator width
    parameter int WEIGHT_WIDTH    = 8;                          // Weight width (INT8)
    parameter int ACT_WIDTH       = 8;                          // Activation width (INT8)

    //=========================================================================
    // Memory Sizes (in bytes)
    //=========================================================================
    parameter int WEIGHT_BUF_SIZE = 12 * 1024 * 1024;           // 12MB weight buffer
    parameter int ACT_BUF_SIZE    = 8  * 1024 * 1024;           // 8MB activation buffer
    parameter int KV_CACHE_SIZE   = 12 * 1024 * 1024;           // 12MB KV cache
    parameter int TOTAL_SRAM      = 32 * 1024 * 1024;           // 32MB total on-chip SRAM

    //=========================================================================
    // Memory Address Widths
    //=========================================================================
    parameter int WEIGHT_ADDR_WIDTH = $clog2(WEIGHT_BUF_SIZE);  // Address width for weight buffer
    parameter int ACT_ADDR_WIDTH    = $clog2(ACT_BUF_SIZE);     // Address width for activation buffer
    parameter int KV_ADDR_WIDTH     = $clog2(KV_CACHE_SIZE);    // Address width for KV cache

    //=========================================================================
    // NoC Parameters
    //=========================================================================
    parameter int NOC_DATA_WIDTH = 256;                         // NoC flit width (bits)
    parameter int NOC_LINK_BW    = 128;                         // Link bandwidth (GB/s)
    parameter int NOC_X_DIM      = 2;                           // Mesh X dimension
    parameter int NOC_Y_DIM      = 2;                           // Mesh Y dimension
    parameter int NOC_ADDR_WIDTH = 4;                           // Router address width

    //=========================================================================
    // Clock and Timing
    //=========================================================================
    parameter int TARGET_FREQ_MHZ = 1000;                       // Target frequency: 1 GHz
    parameter int PIPELINE_STAGES = 4;                          // Pipeline depth in PE

    //=========================================================================
    // DMA Parameters
    //=========================================================================
    parameter int DMA_BURST_LEN    = 16;                        // Burst length
    parameter int DMA_ADDR_WIDTH   = 32;                        // Legacy DMA address width
    parameter int DMA_DATA_WIDTH   = 256;                       // Legacy DMA data width
    parameter int AXI_DATA_WIDTH   = 512;                       // AXI4 data width (64 bytes per beat)
    parameter int AXI_ADDR_WIDTH   = 40;                        // AXI4 address width (1 TB space)
    parameter int SRAM_CTRL_ADDR_W = 20;                        // SRAM controller address width
    parameter int DESC_FIFO_DEPTH  = 16;                        // DMA descriptor FIFO depth

    //=========================================================================
    // Precision Mode Enumeration
    //=========================================================================
    typedef enum logic [1:0] {
        PREC_INT8  = 2'b00,                                     // INT8 precision (1x throughput)
        PREC_INT4  = 2'b01,                                     // INT4 precision (2x throughput)
        PREC_FP16  = 2'b10,                                     // FP16 (future, reserved)
        PREC_RSVD  = 2'b11                                      // Reserved
    } precision_mode_t;

    //=========================================================================
    // Operation Types
    //=========================================================================
    typedef enum logic [3:0] {
        OP_NOP      = 4'b0000,                                  // No operation
        OP_MATMUL   = 4'b0001,                                  // Matrix multiply
        OP_CONV     = 4'b0010,                                  // Convolution
        OP_SOFTMAX  = 4'b0011,                                  // Softmax
        OP_RMSNORM  = 4'b0100,                                  // RMSNorm
        OP_GELU     = 4'b0101,                                  // GELU activation
        OP_SILU     = 4'b0110,                                  // SiLU activation
        OP_REQUANT  = 4'b0111,                                  // Requantization
        OP_DMA_RD   = 4'b1000,                                  // DMA read
        OP_DMA_WR   = 4'b1001                                   // DMA write
    } op_type_t;

    //=========================================================================
    // FSM States for Layer Sequencer
    //=========================================================================
    typedef enum logic [2:0] {
        SEQ_IDLE     = 3'b000,
        SEQ_LOAD_W   = 3'b001,
        SEQ_LOAD_A   = 3'b010,
        SEQ_COMPUTE  = 3'b011,
        SEQ_STORE    = 3'b100,
        SEQ_POSTPROC = 3'b101,
        SEQ_DONE     = 3'b110
    } seq_state_t;

    //=========================================================================
    // Layer Status for Scoreboard
    //=========================================================================
    typedef enum logic [2:0] {
        LAYER_IDLE      = 3'b000,   // Slot empty / Ready for new layer
        LAYER_QUEUED    = 3'b001,   // Layer in queue, waiting for resources
        LAYER_LOADING   = 3'b010,   // DMA is loading weights/activations
        LAYER_LOADED    = 3'b011,   // Data in SRAM, ready for compute
        LAYER_COMPUTING = 3'b100,   // Tiles are processing
        LAYER_COMPUTED  = 3'b101,   // Result in output buffer
        LAYER_STORING   = 3'b110,   // DMA is writing back result
        LAYER_DONE      = 3'b111    // Finished, slot can be freed
    } layer_status_t;

    //=========================================================================
    // NoC Packet Types
    //=========================================================================
    typedef enum logic [1:0] {
        NOC_DATA    = 2'b00,                                    // Data packet
        NOC_REQ     = 2'b01,                                    // Request packet
        NOC_ACK     = 2'b10,                                    // Acknowledge packet
        NOC_CTRL    = 2'b11                                     // Control packet
    } noc_pkt_type_t;

    //=========================================================================
    // NoC Flit Structure
    //=========================================================================
    typedef struct packed {
        logic [NOC_ADDR_WIDTH-1:0]  src_x;                      // Source X coordinate
        logic [NOC_ADDR_WIDTH-1:0]  src_y;                      // Source Y coordinate
        logic [NOC_ADDR_WIDTH-1:0]  dst_x;                      // Destination X coordinate
        logic [NOC_ADDR_WIDTH-1:0]  dst_y;                      // Destination Y coordinate
        noc_pkt_type_t              pkt_type;                   // Packet type
        logic [NOC_DATA_WIDTH-19:0] payload;                    // Payload data
    } noc_flit_t;

    //=========================================================================
    // DMA Descriptor (for DMA Engine)
    //=========================================================================
    typedef struct packed {
        logic [7:0]                  tag;        // Completion tag
        logic                        direction;  // 0=DRAM→SRAM, 1=SRAM→DRAM
        logic [AXI_ADDR_WIDTH-1:0]   dram_addr;  // External memory address
        logic [SRAM_CTRL_ADDR_W-1:0] sram_addr;  // On-chip SRAM address
        logic [23:0]                 length;     // Transfer length in bytes
        logic                        last;       // Last descriptor in chain
    } dma_desc_t;

    //=========================================================================
    // Compute Tile Configuration
    //=========================================================================
    typedef struct packed {
        precision_mode_t            precision;                  // Precision mode
        op_type_t                   operation;                  // Operation type
        logic [15:0]                m_dim;                      // M dimension
        logic [15:0]                n_dim;                      // N dimension
        logic [15:0]                k_dim;                      // K dimension
    } tile_config_t;

    //=========================================================================
    // Layer Descriptor (for Layer Sequencer)
    //=========================================================================
    typedef struct packed {
        // ID and Dependencies
        logic [7:0]                 layer_id;                   // Unique ID for this layer
        logic [7:0]                 dependency_id;              // Layer ID to wait for (none=0xFF)
        
        // Operation
        op_type_t                   op_type;                    // Main operation type
        precision_mode_t            precision;                  // Precision
        
        // Dimensions
        logic [15:0]                m_dim;                      // Batch * Seq Len
        logic [15:0]                n_dim;                      // Output channels
        logic [15:0]                k_dim;                      // Input channels
        
        // Memory Addresses (Global DRAM)
        logic [AXI_ADDR_WIDTH-1:0]  weight_base_addr;           // Weights in DRAM
        logic [AXI_ADDR_WIDTH-1:0]  act_base_addr;              // Input activations in DRAM
        logic [AXI_ADDR_WIDTH-1:0]  output_base_addr;           // Output activations in DRAM
        
        // On-Chip Memory Management (SRAM)
        logic [SRAM_CTRL_ADDR_W-1:0] sram_weight_base;          // Weight buffer base
        logic [SRAM_CTRL_ADDR_W-1:0] sram_act_base;             // Input buffer base
        logic [SRAM_CTRL_ADDR_W-1:0] sram_output_base;          // Output buffer base
        
        // Post-Processing
        logic                       apply_relu;                 // Fuse ReLU
        logic                       apply_gelu;                 // Fuse GELU
        logic                       accumulate_output;          // Add to existing output
        
        // Control
        logic                       last_layer;                 // End of sequence
    } layer_desc_t;

    //=========================================================================
    // Helper Functions
    //=========================================================================

    // Calculate number of INT4 MACs per INT8 MAC cycle
    function automatic int get_throughput_mult(precision_mode_t mode);
        case (mode)
            PREC_INT8: return 1;
            PREC_INT4: return 2;
            default:   return 1;
        endcase
    endfunction

endpackage
