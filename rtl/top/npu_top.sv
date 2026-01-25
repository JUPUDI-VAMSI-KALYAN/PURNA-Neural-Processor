//-----------------------------------------------------------------------------
// File: npu_top.sv
// Description: NPU V0 Top-Level Integration
//              Integrates control, compute, and memory subsystems
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module npu_top
    import npu_pkg::*;
#(
    parameter int NUM_TILES     = 4,
    parameter int TILE_SIZE     = 64,
    parameter int SRAM_SIZE_MB  = 32,
    parameter int AXI_DATA_W    = 512,
    parameter int AXI_ADDR_W    = 40
)(
    input  logic                      clk,
    input  logic                      rst_n,

    // =========================================================================
    // Host AXI4-Lite Interface (configuration/status)
    // =========================================================================
    input  logic                      s_axil_awvalid,
    input  logic [31:0]               s_axil_awaddr,
    output logic                      s_axil_awready,

    input  logic                      s_axil_wvalid,
    input  logic [31:0]               s_axil_wdata,
    output logic                      s_axil_wready,

    output logic                      s_axil_bvalid,
    output logic [1:0]                s_axil_bresp,
    input  logic                      s_axil_bready,

    input  logic                      s_axil_arvalid,
    input  logic [31:0]               s_axil_araddr,
    output logic                      s_axil_arready,

    output logic                      s_axil_rvalid,
    output logic [31:0]               s_axil_rdata,
    output logic [1:0]                s_axil_rresp,
    input  logic                      s_axil_rready,

    // =========================================================================
    // External Memory AXI4 Interface (to LPDDR5X)
    // =========================================================================
    output logic                      m_axi_awvalid,
    output logic [AXI_ADDR_W-1:0]     m_axi_awaddr,
    output logic [7:0]                m_axi_awlen,
    input  logic                      m_axi_awready,

    output logic                      m_axi_wvalid,
    output logic [AXI_DATA_W-1:0]     m_axi_wdata,
    output logic                      m_axi_wlast,
    input  logic                      m_axi_wready,

    input  logic                      m_axi_bvalid,
    input  logic [1:0]                m_axi_bresp,
    output logic                      m_axi_bready,

    output logic                      m_axi_arvalid,
    output logic [AXI_ADDR_W-1:0]     m_axi_araddr,
    output logic [7:0]                m_axi_arlen,
    input  logic                      m_axi_arready,

    input  logic                      m_axi_rvalid,
    input  logic [AXI_DATA_W-1:0]     m_axi_rdata,
    input  logic                      m_axi_rlast,
    output logic                      m_axi_rready,

    // =========================================================================
    // Firmware Load Interface
    // =========================================================================
    input  logic                      fw_we,
    input  logic [15:0]               fw_addr,
    input  logic [31:0]               fw_wdata,

    // =========================================================================
    // Status/Debug
    // =========================================================================
    output logic                      npu_busy,
    output logic                      npu_done,
    output logic [NUM_TILES-1:0]      tile_active,
    output logic [31:0]               debug_pc
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Control signals
    logic                      boot_trigger;
    logic                      cpu_halted;
    logic                      cmd_valid;
    logic [31:0]               cmd_data;
    logic                      cmd_ready;

    // Command decoder outputs
    logic [NUM_TILES-1:0]      tile_start;
    logic [2:0]                tile_op_mode;
    logic [1:0]                tile_activation;
    logic                      tile_accumulate;
    logic [NUM_TILES-1:0]      tile_done;

    logic                      dma_start;
    logic                      dma_direction;
    logic [19:0]               dma_length;
    logic                      dma_done;
    logic                      dma_busy;

    logic                      cfg_valid;
    logic [7:0]                cfg_addr;
    logic [19:0]               cfg_data;

    logic                      sync_req;
    logic                      sync_ack;

    // Configuration registers
    logic [15:0]               cfg_seq_len;
    logic [15:0]               cfg_head_dim;
    logic [7:0]                cfg_scale;
    logic [7:0]                cfg_zero_point;
    logic [31:0]               cfg_dma_src_addr;
    logic [31:0]               cfg_dma_dst_addr;

    // Per-tile streaming interfaces
    logic [NUM_TILES-1:0]                        tile_weight_valid;
    logic [NUM_TILES-1:0]                        tile_weight_ready;
    logic [NUM_TILES-1:0][TILE_SIZE-1:0][7:0]    tile_weight_row;

    logic [NUM_TILES-1:0]                        tile_act_valid;
    logic [NUM_TILES-1:0]                        tile_act_ready;
    logic [NUM_TILES-1:0][TILE_SIZE-1:0][7:0]    tile_act_row;

    logic [NUM_TILES-1:0]                        tile_result_valid;
    logic [NUM_TILES-1:0]                        tile_result_ready;
    logic [NUM_TILES-1:0][TILE_SIZE-1:0][7:0]    tile_result_row;

    // DMA signals
    logic                      dma_desc_valid;
    dma_desc_t                 dma_desc;
    logic                      dma_desc_ready;
    logic                      dma_done_valid;
    logic [7:0]                dma_done_tag;
    logic                      dma_error;

    // Sequencer signals
    logic                      seq_busy;
    logic                      seq_done;
    logic                      seq_start;
    layer_desc_t               seq_layer_desc;
    logic                      seq_layer_valid;
    
    logic [NUM_TILES-1:0]      seq_tile_start;
    tile_config_t              seq_tile_config;
    logic [19:0]               seq_tile_base_addr;
    
    logic                      seq_dma_start;
    logic                      seq_dma_direction;
    logic [31:0]               seq_dma_dram_addr; // AXI width
    logic [19:0]               seq_dma_sram_addr;
    logic [23:0]               seq_dma_length;
    
    // Muxed control signals
    logic                      mux_dma_start;
    logic                      mux_dma_direction;
    logic [19:0]               mux_dma_length;


    // SRAM controller signals
    logic [19:0]               sram_t0_addr;
    logic                      sram_t0_req;
    logic [511:0]              sram_t0_rdata;
    logic                      sram_t0_valid;

    logic [19:0]               sram_t1_addr;
    logic                      sram_t1_req;
    logic                      sram_t1_wen;
    logic [511:0]              sram_t1_wdata;
    logic [511:0]              sram_t1_rdata;
    logic                      sram_t1_valid;

    logic [19:0]               sram_dma_addr;
    logic                      sram_dma_req;
    logic                      sram_dma_wen;
    logic [511:0]              sram_dma_wdata;
    logic [511:0]              sram_dma_rdata;
    logic                      sram_dma_valid;

    logic [31:0]               bank_busy;

    // KV cache signals
    logic                      new_seq;
    logic                      new_token;
    logic [3:0]                current_head;
    logic [15:0]               query_pos;
    logic [15:0]               cache_len;
    logic [15:0]               kv_k_write_addr;
    logic [15:0]               kv_v_write_addr;
    logic [15:0]               kv_k_read_base;
    logic [15:0]               kv_v_read_base;
    logic                      kv_evict_valid;
    logic [15:0]               kv_evict_pos;

    //=========================================================================
    // Boot Control
    //=========================================================================
    // Simple boot trigger on reset deassertion
    logic boot_trigger_ff;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            boot_trigger_ff <= 1'b0;
            boot_trigger <= 1'b0;
        end else begin
            if (!boot_trigger_ff && fw_we) begin
                // Trigger boot after first firmware write
                boot_trigger_ff <= 1'b1;
            end
            boot_trigger <= boot_trigger_ff && !cpu_halted;
        end
    end

    //=========================================================================
    // Configuration Register Bank
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cfg_seq_len <= 16'd128;
            cfg_head_dim <= 16'd64;
            cfg_scale <= 8'd1;
            cfg_zero_point <= 8'd0;
            cfg_dma_src_addr <= '0;
            cfg_dma_dst_addr <= '0;
        end else if (cfg_valid) begin
            case (cfg_addr)
                8'h00: cfg_seq_len <= cfg_data[15:0];
                8'h01: cfg_head_dim <= cfg_data[15:0];
                8'h02: cfg_scale <= cfg_data[7:0];
                8'h03: cfg_zero_point <= cfg_data[7:0];
                8'h10: cfg_dma_src_addr[19:0] <= cfg_data;
                8'h11: cfg_dma_dst_addr[19:0] <= cfg_data;
            endcase
        end
    end

    //=========================================================================
    // DMA Control Logic
    //=========================================================================
    // Convert command decoder DMA signals to descriptor
    logic dma_cmd_pending;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dma_desc_valid <= 1'b0;
            dma_cmd_pending <= 1'b0;
            dma_desc <= '0;
        end else begin
            if (mux_dma_start && !dma_cmd_pending) begin
                dma_cmd_pending <= 1'b1;
                dma_desc_valid <= 1'b1;
                // Support both legacy (manual) and sequencer paths
                if (seq_busy) begin
                    dma_desc.dram_addr <= seq_dma_dram_addr;
                    dma_desc.sram_addr <= seq_dma_sram_addr;
                    dma_desc.length <= {4'b0, seq_dma_length};
                    dma_desc.direction <= seq_dma_direction;
                end else begin
                    dma_desc.dram_addr <= (dma_direction) ? cfg_dma_dst_addr : cfg_dma_src_addr;
                    dma_desc.sram_addr <= (dma_direction) ? cfg_dma_src_addr[15:0] : cfg_dma_dst_addr[15:0];
                    dma_desc.length <= {4'b0, dma_length};
                    dma_desc.direction <= dma_direction;
                end
                dma_desc.tag <= 8'h00;
            end else if (dma_desc_valid && dma_desc_ready) begin
                dma_desc_valid <= 1'b0;
            end

            if (dma_done_valid) begin
                dma_cmd_pending <= 1'b0;
            end
        end
    end

    assign dma_done = dma_done_valid;
    assign dma_busy = dma_cmd_pending;

    //=========================================================================
    // Sync Control
    //=========================================================================
    // Simple sync acknowledgment
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_ack <= 1'b0;
        end else begin
            sync_ack <= sync_req;
        end
    end

    //=========================================================================
    // Control Subsystem
    //=========================================================================

    // Shakti RISC-V Wrapper
    shakti_wrapper #(
        .IMEM_SIZE_KB(64),
        .DMEM_SIZE_KB(64),
        .MMIO_BASE(32'h0000_1000)
    ) u_shakti (
        .clk            (clk),
        .rst_n          (rst_n),
        .boot_valid     (boot_trigger),
        .boot_addr      (32'h0000_0000),
        .npu_cmd_valid  (cmd_valid),
        .npu_cmd_data   (cmd_data),
        .npu_cmd_ready  (cmd_ready),
        .tile_done      (tile_done),
        .dma_done       (dma_done),
        .sync_ack       (sync_ack),
        .imem_we        (fw_we),
        .imem_addr      (fw_addr),
        .imem_wdata     (fw_wdata),
        .halted         (cpu_halted),
        .pc_out         (debug_pc)
    );

    // Command Decoder
    cmd_decoder #(
        .NUM_TILES(NUM_TILES)
    ) u_cmd_dec (
        .clk            (clk),
        .rst_n          (rst_n),
        .cmd_valid      (cmd_valid),
        .cmd_data       (cmd_data),
        .cmd_ready      (cmd_ready),
        .tile_start     (tile_start),
        .tile_op_mode   (tile_op_mode),
        .tile_activation(tile_activation),
        .tile_accumulate(tile_accumulate),
        .dma_start      (dma_start),
        .dma_direction  (dma_direction),
        .dma_length     (dma_length),
        .cfg_valid      (cfg_valid),
        .cfg_addr       (cfg_addr),
        .cfg_data       (cfg_data),
        .tile_done      (tile_done),
        .dma_done       (dma_done),
        .sync_req       (sync_req),
        .sync_ack       (sync_ack)
    );

    // Instantiate Layer Sequencer
    layer_sequencer u_sequencer (
        .clk                (clk),
        .rst_n              (rst_n),
        .start_sequence     (seq_start),    // TODO: Map to a command or register
        .layer_desc_in      (seq_layer_desc), // TODO: Map to register interface
        .layer_desc_valid   (seq_layer_valid),
        .sequencer_busy     (seq_busy),
        .sequencer_done     (seq_done),
        
        .tile_start         (seq_tile_start),
        .tile_config        (seq_tile_config),
        .tile_base_addr     (seq_tile_base_addr),
        .tile_done          (tile_done),
        
        .dma_start          (seq_dma_start),
        .dma_direction      (seq_dma_direction),
        .dma_dram_addr      (seq_dma_dram_addr),
        .dma_sram_addr      (seq_dma_sram_addr),
        .dma_length         (seq_dma_length),
        .dma_done           (dma_done),
        .dma_busy           (dma_busy)
    );

    // Mux Logic
    assign mux_dma_start = seq_busy ? seq_dma_start : dma_start;


    //=========================================================================
    // Compute Tiles (Real Implementation)
    //=========================================================================
    genvar t;
    generate
        for (t = 0; t < NUM_TILES; t++) begin : gen_tiles
            npu_tile #(
                .TILE_SIZE  (TILE_SIZE),
                .DATA_WIDTH (8),
                .ACC_WIDTH  (32),
                .SRAM_DEPTH (4096)
            ) u_tile (
                // Control
                .clk                (clk),
                .rst_n              (rst_n),
                .op_mode            (seq_busy ? seq_tile_config.operation : tile_op_mode),
                .op_start           (seq_busy ? seq_tile_start[t] : tile_start[t]),
                .op_done            (tile_done[t]),
                .op_busy            (tile_active[t]),

                // Configuration (broadcast to all tiles)
                .cfg_seq_len        (seq_busy ? seq_tile_config.m_dim : cfg_seq_len), // Reuse M dim for seq_len
                .cfg_head_dim       (seq_busy ? seq_tile_config.k_dim : cfg_head_dim), // Reuse K dim for head_dim
                .cfg_activation     (tile_activation), // Pending: Sequencer support for act type
                .cfg_accumulate     (tile_accumulate),

                // Weight input streaming
                .weight_valid       (tile_weight_valid[t]),
                .weight_row         (tile_weight_row[t]),
                .weight_ready       (tile_weight_ready[t]),

                // Activation input streaming
                .act_valid          (tile_act_valid[t]),
                .act_row            (tile_act_row[t]),
                .act_ready          (tile_act_ready[t]),

                // Result output streaming
                .result_valid       (tile_result_valid[t]),
                .result_row         (tile_result_row[t]),
                .result_ready       (tile_result_ready[t]),

                // Accumulator interface (tie off for now)
                .accum_write_en     (1'b0),
                .accum_addr         (12'h0),
                .accum_wdata        ('0),
                .accum_rdata        ()  // Leave unconnected
            );
        end
    endgenerate

    //=========================================================================
    // Memory Subsystem
    //=========================================================================

    // SRAM Controller
    sram_controller #(
        .TOTAL_SIZE_KB(SRAM_SIZE_MB * 1024),
        .BANK_COUNT(32),
        .BANK_WIDTH(512),
        .BANK_DEPTH(4096),
        .ADDR_WIDTH(20),
        .BANK_ADDR_W(12),
        .BANK_SEL_W(5)
    ) u_sram (
        .clk        (clk),
        .rst_n      (rst_n),

        // Tile 0 port (read-only for simplicity)
        .t0_req     (sram_t0_req),
        .t0_addr    (sram_t0_addr),
        .t0_rdata   (sram_t0_rdata),
        .t0_valid   (sram_t0_valid),

        // Tile 1 port (read-write)
        .t1_req     (sram_t1_req),
        .t1_wen     (sram_t1_wen),
        .t1_addr    (sram_t1_addr),
        .t1_wdata   (sram_t1_wdata),
        .t1_rdata   (sram_t1_rdata),
        .t1_valid   (sram_t1_valid),

        // DMA port
        .dma_req    (sram_dma_req),
        .dma_wen    (sram_dma_wen),
        .dma_addr   (sram_dma_addr),
        .dma_wdata  (sram_dma_wdata),
        .dma_rdata  (sram_dma_rdata),
        .dma_valid  (sram_dma_valid),

        .bank_busy  (bank_busy)
    );

    // DMA Engine
    dma_engine #(
        .AXI_ADDR_WIDTH(AXI_ADDR_W),
        .AXI_DATA_WIDTH(AXI_DATA_W),
        .SRAM_ADDR_WIDTH(20),
        .SRAM_DATA_WIDTH(512)
    ) u_dma (
        .clk            (clk),
        .rst_n          (rst_n),

        // Descriptor interface
        .desc_valid     (dma_desc_valid),
        .desc_data      (dma_desc),
        .desc_ready     (dma_desc_ready),

        // Completion interface
        .done_valid     (dma_done_valid),
        .done_tag       (dma_done_tag),
        .done_error     (dma_error),

        // AXI Master (to LPDDR5X)
        .m_axi_awvalid  (m_axi_awvalid),
        .m_axi_awaddr   (m_axi_awaddr),
        .m_axi_awlen    (m_axi_awlen),
        .m_axi_awsize   (),  // Unused
        .m_axi_awburst  (),  // Unused
        .m_axi_awready  (m_axi_awready),

        .m_axi_wvalid   (m_axi_wvalid),
        .m_axi_wdata    (m_axi_wdata),
        .m_axi_wstrb    (),  // Unused
        .m_axi_wlast    (m_axi_wlast),
        .m_axi_wready   (m_axi_wready),

        .m_axi_bvalid   (m_axi_bvalid),
        .m_axi_bresp    (m_axi_bresp),
        .m_axi_bready   (m_axi_bready),

        .m_axi_arvalid  (m_axi_arvalid),
        .m_axi_araddr   (m_axi_araddr),
        .m_axi_arlen    (m_axi_arlen),
        .m_axi_arsize   (),  // Unused
        .m_axi_arburst  (),  // Unused
        .m_axi_arready  (m_axi_arready),

        .m_axi_rvalid   (m_axi_rvalid),
        .m_axi_rdata    (m_axi_rdata),
        .m_axi_rresp    (2'b00),
        .m_axi_rlast    (m_axi_rlast),
        .m_axi_rready   (m_axi_rready),

        // SRAM interface
        .sram_req       (sram_dma_req),
        .sram_wen       (sram_dma_wen),
        .sram_addr      (sram_dma_addr),
        .sram_wdata     (sram_dma_wdata),
        .sram_rdata     (sram_dma_rdata),
        .sram_valid     (sram_dma_valid)
    );

    // KV Cache Manager
    kv_cache_mgr #(
        .NUM_HEADS(8),
        .HEAD_DIM(64),
        .MAX_SEQ_LEN(2048),
        .SRAM_ADDR_W(16),
        .CACHE_BASE(16'h4000)
    ) u_kv_cache (
        .clk            (clk),
        .rst_n          (rst_n),
        .new_sequence   (new_seq),
        .new_token      (new_token),
        .head_id        (current_head),
        .query_pos      (query_pos),
        .cache_len      (cache_len),
        .k_write_addr   (kv_k_write_addr),
        .v_write_addr   (kv_v_write_addr),
        .k_read_base    (kv_k_read_base),
        .v_read_base    (kv_v_read_base),
        .evict_valid    (kv_evict_valid),
        .evict_pos      (kv_evict_pos)
    );

    //=========================================================================
    // AXI-Lite Slave (Stub - for status/control registers)
    //=========================================================================
    // Simplified implementation - always ready, returns status
    assign s_axil_awready = 1'b1;
    assign s_axil_wready = 1'b1;
    assign s_axil_arready = 1'b1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axil_bvalid <= 1'b0;
            s_axil_rvalid <= 1'b0;
            s_axil_rdata <= '0;
        end else begin
            // Write response
            if (s_axil_awvalid && s_axil_wvalid) begin
                s_axil_bvalid <= 1'b1;
            end else if (s_axil_bvalid && s_axil_bready) begin
                s_axil_bvalid <= 1'b0;
            end

            // Read response
            if (s_axil_arvalid && s_axil_arready) begin
                s_axil_rvalid <= 1'b1;
                // Return status register
                s_axil_rdata <= {24'b0, npu_busy, npu_done, 2'b0, tile_active};
            end else if (s_axil_rvalid && s_axil_rready) begin
                s_axil_rvalid <= 1'b0;
            end
        end
    end

    assign s_axil_bresp = 2'b00;  // OKAY
    assign s_axil_rresp = 2'b00;  // OKAY

    //=========================================================================
    // Status Outputs
    //=========================================================================
    assign npu_busy = |tile_active || dma_busy;
    assign npu_done = &tile_done && !dma_busy;

    //=========================================================================
    //=========================================================================
    // Tile Memory Interface Logic
    //=========================================================================
    // Address generation for tile memory access
    logic [19:0] tile0_addr_counter, tile1_addr_counter;
    
    // Address counters for tiles
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tile0_addr_counter <= 20'h00000;
            tile1_addr_counter <= 20'h08000;
        end else begin
            // Increment address when tile requests data and SRAM responds
            if (sram_t0_req && sram_t0_valid) begin
                tile0_addr_counter <= tile0_addr_counter + 1;
            end
            if (sram_t1_req && sram_t1_valid) begin
                tile1_addr_counter <= tile1_addr_counter + 1;
            end
            
            // Reset counters when tiles start new operations
            // CRITICAL FIX: Load dynamic base address from sequencer if active
            if (tile_start[0] || (seq_busy && seq_tile_start[0])) begin
                tile0_addr_counter <= seq_busy ? seq_tile_base_addr : 20'h00000;
            end
            if (tile_start[1] || (seq_busy && seq_tile_start[1])) begin
                tile1_addr_counter <= seq_busy ? (seq_tile_base_addr + 20'h08000) : 20'h08000;
            end
        end
    end

    // Tile 0: Connect to SRAM T0 port (read-only)
    assign sram_t0_req = tile_weight_ready[0] | tile_act_ready[0];
    assign sram_t0_addr = tile0_addr_counter;

    // Route SRAM data to both weight and activation (mux based on operation mode)
    // Properly unpack 512-bit SRAM data into 64×8-bit tile format
    assign tile_weight_valid[0] = sram_t0_valid & (tile_op_mode == OP_MATMUL);
    assign tile_act_valid[0] = sram_t0_valid & (tile_op_mode != OP_MATMUL);
    
    // Unpack 512-bit data into 64×8-bit format (little-endian)
    genvar unpack_i;
    generate
        for (unpack_i = 0; unpack_i < TILE_SIZE; unpack_i++) begin : gen_unpack_t0
            assign tile_weight_row[0][unpack_i] = sram_t0_rdata[unpack_i*8 +: 8];
            assign tile_act_row[0][unpack_i] = sram_t0_rdata[unpack_i*8 +: 8];
        end
    endgenerate

    // Tile 1: Connect to SRAM T1 port (read-write, using read-only for now)
    assign sram_t1_req = tile_weight_ready[1] | tile_act_ready[1];
    assign sram_t1_wen = 1'b0;  // Read-only for now
    assign sram_t1_addr = tile1_addr_counter;
    assign sram_t1_wdata = '0;

    assign tile_weight_valid[1] = sram_t1_valid & (tile_op_mode == OP_MATMUL);
    assign tile_act_valid[1] = sram_t1_valid & (tile_op_mode != OP_MATMUL);
    
    // Unpack 512-bit data into 64×8-bit format (little-endian)
    generate
        for (unpack_i = 0; unpack_i < TILE_SIZE; unpack_i++) begin : gen_unpack_t1
            assign tile_weight_row[1][unpack_i] = sram_t1_rdata[unpack_i*8 +: 8];
            assign tile_act_row[1][unpack_i] = sram_t1_rdata[unpack_i*8 +: 8];
        end
    endgenerate

    // Tiles 2-3: Stubbed (no SRAM ports available)
    assign tile_weight_valid[3:2] = 2'b00;
    assign tile_act_valid[3:2] = 2'b00;
    assign tile_weight_row[3:2] = '0;
    assign tile_act_row[3:2] = '0;

    // Result outputs: Sink all results for now (no output staging yet)
    assign tile_result_ready = {NUM_TILES{1'b1}};

    //=========================================================================
    // Tie-offs for unused KV cache signals
    //=========================================================================
    assign new_seq = 1'b0;
    assign new_token = 1'b0;
    assign current_head = 4'b0;
    assign query_pos = 16'b0;

endmodule
