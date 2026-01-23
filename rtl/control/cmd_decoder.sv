//-----------------------------------------------------------------------------
// File: cmd_decoder.sv
// Description: Command Decoder for NPU V0
//              Decodes instruction words from control processor into tile operations
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module cmd_decoder
    import npu_pkg::*;
#(
    parameter int NUM_TILES = 4
)(
    input  logic                      clk,
    input  logic                      rst_n,

    // Command input (from Shakti/RISC-V)
    input  logic                      cmd_valid,
    input  logic [31:0]               cmd_data,
    output logic                      cmd_ready,

    // Tile control outputs
    output logic [NUM_TILES-1:0]      tile_start,
    output logic [2:0]                tile_op_mode,
    output logic [1:0]                tile_activation,  // GELU/SiLU/ReLU
    output logic                      tile_accumulate,

    // DMA control outputs
    output logic                      dma_start,
    output logic                      dma_direction,    // 0=read, 1=write
    output logic [19:0]               dma_length,

    // Configuration outputs
    output logic                      cfg_valid,
    output logic [7:0]                cfg_addr,
    output logic [19:0]               cfg_data,

    // Status inputs
    input  logic [NUM_TILES-1:0]      tile_done,
    input  logic                      dma_done,

    // Sync/fence
    output logic                      sync_req,
    input  logic                      sync_ack
);

    //=========================================================================
    // Opcode Definitions
    //=========================================================================
    typedef enum logic [3:0] {
        OP_NOP      = 4'h0,  // No operation
        OP_MATMUL   = 4'h1,  // Matrix multiply
        OP_SOFTMAX  = 4'h2,  // Softmax attention
        OP_RMSNORM  = 4'h3,  // RMSNorm
        OP_ACTIVATE = 4'h4,  // Activation function
        OP_DMA_RD   = 4'h5,  // DMA read (DRAM→SRAM)
        OP_DMA_WR   = 4'h6,  // DMA write (SRAM→DRAM)
        OP_SYNC     = 4'h7,  // Barrier/sync
        OP_CONFIG   = 4'h8,  // Configuration write
        OP_FENCE    = 4'h9   // Memory fence
    } opcode_t;

    //=========================================================================
    // FSM States
    //=========================================================================
    typedef enum logic [2:0] {
        S_IDLE,
        S_DECODE,
        S_EXECUTE,
        S_WAIT_TILE,
        S_WAIT_DMA,
        S_WAIT_SYNC
    } state_t;

    state_t state, next_state;

    //=========================================================================
    // Instruction Decode
    //=========================================================================
    // Extract fields from command
    wire [3:0]  opcode    = cmd_data[31:28];
    wire [1:0]  tile_sel  = cmd_data[27:26];
    wire [2:0]  mode      = cmd_data[25:23];
    wire [2:0]  flags     = cmd_data[22:20];
    wire [19:0] immediate = cmd_data[19:0];

    // Decode tile select to one-hot
    logic [NUM_TILES-1:0] tile_mask;

    always_comb begin
        tile_mask = '0;
        if (tile_sel == 2'b11)
            tile_mask = '1;  // All tiles
        else
            tile_mask[tile_sel] = 1'b1;
    end

    //=========================================================================
    // Latched command fields
    //=========================================================================
    logic [NUM_TILES-1:0] latched_tile_mask;
    logic [3:0] latched_opcode;

    //=========================================================================
    // Main FSM
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
            tile_start <= '0;
            tile_op_mode <= '0;
            tile_activation <= '0;
            tile_accumulate <= 1'b0;
            dma_start <= 1'b0;
            dma_direction <= 1'b0;
            dma_length <= '0;
            cfg_valid <= 1'b0;
            cfg_addr <= '0;
            cfg_data <= '0;
            sync_req <= 1'b0;
            latched_tile_mask <= '0;
            latched_opcode <= '0;
        end else begin
            // Default: clear one-shot signals
            tile_start <= '0;
            dma_start <= 1'b0;
            cfg_valid <= 1'b0;

            case (state)
                S_IDLE: begin
                    if (cmd_valid && cmd_ready) begin
                        state <= S_DECODE;
                    end
                end

                S_DECODE: begin
                    latched_opcode <= opcode;
                    latched_tile_mask <= tile_mask;

                    case (opcode)
                        OP_NOP: begin
                            state <= S_IDLE;
                        end

                        OP_MATMUL, OP_SOFTMAX, OP_RMSNORM, OP_ACTIVATE: begin
                            tile_start <= tile_mask;
                            tile_op_mode <= mode;
                            tile_activation <= flags[1:0];
                            tile_accumulate <= flags[2];
                            state <= S_WAIT_TILE;
                        end

                        OP_DMA_RD, OP_DMA_WR: begin
                            dma_start <= 1'b1;
                            dma_direction <= (opcode == OP_DMA_WR);
                            dma_length <= immediate;
                            state <= S_WAIT_DMA;
                        end

                        OP_SYNC: begin
                            sync_req <= 1'b1;
                            state <= S_WAIT_SYNC;
                        end

                        OP_CONFIG: begin
                            cfg_valid <= 1'b1;
                            cfg_addr <= immediate[19:12];
                            cfg_data <= immediate;
                            state <= S_IDLE;  // Config is instant
                        end

                        OP_FENCE: begin
                            // Wait for all pending ops
                            if (tile_done == '1 && dma_done) begin
                                state <= S_IDLE;
                            end else begin
                                state <= S_EXECUTE;
                            end
                        end

                        default: begin
                            state <= S_IDLE;
                        end
                    endcase
                end

                S_EXECUTE: begin
                    // Used for FENCE waiting
                    if (latched_opcode == OP_FENCE) begin
                        if (tile_done == '1 && dma_done) begin
                            state <= S_IDLE;
                        end
                    end else begin
                        state <= S_IDLE;
                    end
                end

                S_WAIT_TILE: begin
                    // Wait for all selected tiles to complete
                    if ((tile_done & latched_tile_mask) == latched_tile_mask) begin
                        state <= S_IDLE;
                    end
                end

                S_WAIT_DMA: begin
                    if (dma_done) begin
                        state <= S_IDLE;
                    end
                end

                S_WAIT_SYNC: begin
                    if (sync_ack) begin
                        sync_req <= 1'b0;
                        state <= S_IDLE;
                    end
                end

                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

    //=========================================================================
    // Output Assignments
    //=========================================================================
    assign cmd_ready = (state == S_IDLE);

endmodule
