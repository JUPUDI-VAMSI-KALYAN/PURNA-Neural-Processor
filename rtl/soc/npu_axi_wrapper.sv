//-----------------------------------------------------------------------------
// File: npu_axi_wrapper.sv
// Description: AXI4 Slave Wrapper for NPU Compute Tile
//              - Implements "Width Bridge" (64-bit AXI -> 512-bit NPU)
//              - Maps AXI addresses to NPU Control/Buffers
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module npu_axi_wrapper import npu_pkg::*; #(
    parameter int C_S_AXI_DATA_WIDTH = 64,      // CPU Bus Width (Shakti)
    parameter int C_S_AXI_ADDR_WIDTH = 32,
    parameter int NPU_DATA_WIDTH     = TILE_SIZE * 8 // 512 bits
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // AXI4 Slave Interface (CPU Side)
    //-------------------------------------------------------------------------
    // Write Address
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] s_axi_awaddr,
    input  logic                        s_axi_awvalid,
    output logic                        s_axi_awready,
    
    // Write Data
    input  logic [C_S_AXI_DATA_WIDTH-1:0] s_axi_wdata,
    input  logic [C_S_AXI_DATA_WIDTH/8-1:0] s_axi_wstrb, // Ignored for buffer writes (assume full word)
    input  logic                        s_axi_wvalid,
    output logic                        s_axi_wready,
    
    // Write Response
    output logic [1:0]                  s_axi_bresp,
    output logic                        s_axi_bvalid,
    input  logic                        s_axi_bready,
    
    // Read Address
    input  logic [C_S_AXI_ADDR_WIDTH-1:0] s_axi_araddr,
    input  logic                        s_axi_arvalid,
    output logic                        s_axi_arready,
    
    // Read Data
    output logic [C_S_AXI_DATA_WIDTH-1:0] s_axi_rdata,
    output logic [1:0]                  s_axi_rresp,
    output logic                        s_axi_rvalid,
    input  logic                        s_axi_rready,

    //-------------------------------------------------------------------------
    // NPU Interface (Compute Tile Side)
    //-------------------------------------------------------------------------
    output logic                        npu_start,
    input  logic                        npu_busy,
    input  logic                        npu_done,
    
    // Weight Buffer Port
    output logic                        weight_wr_en,
    output logic [WEIGHT_ADDR_WIDTH-1:0] weight_wr_addr,
    output logic [NPU_DATA_WIDTH-1:0]   weight_wr_data,
    
    // Activation Buffer Port
    output logic                        act_wr_en,
    output logic [ACT_ADDR_WIDTH-1:0]   act_wr_addr,
    output logic [NPU_DATA_WIDTH-1:0]   act_wr_data
);

    //=========================================================================
    // Local Parameters
    //=========================================================================
    // Width Ratio: 512 / 64 = 8 chunks
    localparam int CHUNKS_PER_WORD = NPU_DATA_WIDTH / C_S_AXI_DATA_WIDTH;
    localparam int CHUNK_CNT_W     = $clog2(CHUNKS_PER_WORD);
    
    // Address Map
    localparam logic [15:0] ADDR_CTRL_BASE = 16'h0000;
    localparam logic [15:0] ADDR_ACT_BASE  = 16'h1000;
    localparam logic [15:0] ADDR_WGT_BASE  = 16'h2000;

    //=========================================================================
    // Internal Signals
    //=========================================================================
    // "The Collector" Register
    logic [NPU_DATA_WIDTH-1:0] collector_reg;
    logic [CHUNK_CNT_W-1:0]    chunk_cnt;
    
    // Write State Machine
    enum logic [1:0] {
        IDLE,
        COLLECTING,
        FLUSH_TO_NPU
    } state;

    logic [C_S_AXI_ADDR_WIDTH-1:0] captured_addr;
    logic is_weight_target;
    logic is_act_target;
    logic is_ctrl_target;

    // Control Registers
    logic start_reg;

    //=========================================================================
    // Implementation: Write Channel (With Width Bridge)
    //=========================================================================
    
    // Simple Handshakes
    assign s_axi_awready = (state == IDLE);
    assign s_axi_wready  = (state == COLLECTING);
    assign s_axi_bvalid  = (state == FLUSH_TO_NPU);
    assign s_axi_bresp   = 2'b00; // OKAY

    // Address Decoding
    assign is_ctrl_target = (captured_addr[15:0] == ADDR_CTRL_BASE);
    assign is_act_target  = (captured_addr[15:12] == ADDR_ACT_BASE[15:12]);
    assign is_weight_target = (captured_addr[15:12] == ADDR_WGT_BASE[15:12]);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            chunk_cnt <= '0;
            collector_reg <= '0;
            captured_addr <= '0;
            
            // Outputs
            weight_wr_en <= 1'b0;
            act_wr_en    <= 1'b0;
            start_reg    <= 1'b0;
            
            weight_wr_addr <= '0;
            act_wr_addr    <= '0;
            
        end else begin
            // Default Pulses
            weight_wr_en <= 1'b0;
            act_wr_en    <= 1'b0;
            start_reg    <= 1'b0; // Pulse start logic handled below if needed, or level

            case (state)
                IDLE: begin
                    if (s_axi_awvalid) begin
                        captured_addr <= s_axi_awaddr;
                        state <= COLLECTING;
                        chunk_cnt <= '0;
                    end
                end

                COLLECTING: begin
                    if (s_axi_wvalid) begin
                        // 1. Control Register (Single Beat, 64-bit is enough)
                        if (is_ctrl_target) begin
                            if (s_axi_wdata[0]) start_reg <= 1'b1; // Bit 0 is START
                            state <= FLUSH_TO_NPU;
                        end
                        // 2. Buffer Writes (Collect Chunks)
                        else begin
                            // Store chunk in the correct slice
                            // Little Endian: Chunk 0 goes to [63:0]
                            collector_reg[chunk_cnt * C_S_AXI_DATA_WIDTH +: C_S_AXI_DATA_WIDTH] <= s_axi_wdata;
                            
                            if (chunk_cnt == CHUNKS_PER_WORD - 1) begin
                                // Full NPU word collected!
                                state <= FLUSH_TO_NPU;
                            end else begin
                                chunk_cnt <= chunk_cnt + 1;
                                // Stay in COLLECTING
                            end
                        end
                    end
                end

                FLUSH_TO_NPU: begin
                    // Push to NPU if buffer target
                    if (is_weight_target) begin
                        weight_wr_en <= 1'b1;
                        // Calculate Index: Addr offset / 64 bytes (assume aligned 64-byte writes from CPU perspective)
                        // AXI Addr: 0x2000, 0x2008, ... 0x2038 (8 writes) -> 1 NPU Write to Index 0.
                        // We use the Base capture addr.
                        // NPU Addr = (AXI_Addr - Base) / 64 (bytes per 512-bit word)
                        weight_wr_addr <= (captured_addr - ADDR_WGT_BASE) >> 6; 
                    end else if (is_act_target) begin
                        act_wr_en <= 1'b1;
                        act_wr_addr <= (captured_addr - ADDR_ACT_BASE) >> 6;
                    end

                    // Handshake BVALID/BREADY
                    if (s_axi_bready) begin
                        state <= IDLE;
                    end
                end
            endcase
        end
    end

    //=========================================================================
    // Implementation: Read Channel (Simplified - Status Only)
    //=========================================================================
    assign s_axi_arready = 1'b1; // Always accept
    assign s_axi_rvalid  = s_axi_arvalid; // Comb loop response (1 cycle latency) - simplified
    assign s_axi_rresp   = 2'b00;

    always_comb begin
        s_axi_rdata = '0;
        if (s_axi_araddr[15:0] == ADDR_CTRL_BASE) begin
            // Return status
            s_axi_rdata[0] = npu_busy;
            s_axi_rdata[1] = npu_done;
        end
    end

    //=========================================================================
    // Outputs
    //=========================================================================
    assign npu_start = start_reg; // Pulse generated in FSM
    assign weight_wr_data = collector_reg;
    assign act_wr_data    = collector_reg;

endmodule
