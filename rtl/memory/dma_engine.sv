//-----------------------------------------------------------------------------
// File: dma_engine.sv
// Description: DMA Engine for NPU V0
//              High-performance data mover between LPDDR5X and on-chip SRAM
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module dma_engine
    import npu_pkg::*;
#(
    parameter int AXI_DATA_WIDTH  = 512,
    parameter int AXI_ADDR_WIDTH  = 40,
    parameter int SRAM_DATA_WIDTH = 512,
    parameter int SRAM_ADDR_WIDTH = 20,
    parameter int DESC_FIFO_DEPTH = 16,
    parameter int MAX_BURST_LEN   = 256
)(
    input  logic                          clk,
    input  logic                          rst_n,

    // Descriptor Interface
    input  logic                          desc_valid,
    input  dma_desc_t                     desc_data,
    output logic                          desc_ready,

    // Completion
    output logic                          done_valid,
    output logic [7:0]                    done_tag,
    output logic                          done_error,

    // AXI4 Master - Write Address
    output logic                          m_axi_awvalid,
    output logic [AXI_ADDR_WIDTH-1:0]     m_axi_awaddr,
    output logic [7:0]                    m_axi_awlen,
    output logic [2:0]                    m_axi_awsize,
    output logic [1:0]                    m_axi_awburst,
    input  logic                          m_axi_awready,

    // AXI4 Master - Write Data
    output logic                          m_axi_wvalid,
    output logic [AXI_DATA_WIDTH-1:0]     m_axi_wdata,
    output logic [AXI_DATA_WIDTH/8-1:0]   m_axi_wstrb,
    output logic                          m_axi_wlast,
    input  logic                          m_axi_wready,

    // AXI4 Master - Write Response
    input  logic                          m_axi_bvalid,
    input  logic [1:0]                    m_axi_bresp,
    output logic                          m_axi_bready,

    // AXI4 Master - Read Address
    output logic                          m_axi_arvalid,
    output logic [AXI_ADDR_WIDTH-1:0]     m_axi_araddr,
    output logic [7:0]                    m_axi_arlen,
    output logic [2:0]                    m_axi_arsize,
    output logic [1:0]                    m_axi_arburst,
    input  logic                          m_axi_arready,

    // AXI4 Master - Read Data
    input  logic                          m_axi_rvalid,
    input  logic [AXI_DATA_WIDTH-1:0]     m_axi_rdata,
    input  logic [1:0]                    m_axi_rresp,
    input  logic                          m_axi_rlast,
    output logic                          m_axi_rready,

    // SRAM Interface
    output logic                          sram_req,
    output logic                          sram_wen,
    output logic [SRAM_ADDR_WIDTH-1:0]    sram_addr,
    output logic [SRAM_DATA_WIDTH-1:0]    sram_wdata,
    input  logic [SRAM_DATA_WIDTH-1:0]    sram_rdata,
    input  logic                          sram_valid
);

    //=========================================================================
    // Constants
    //=========================================================================
    localparam int BYTES_PER_BEAT = AXI_DATA_WIDTH / 8;  // 64 bytes
    localparam int MAX_BURST_BYTES = MAX_BURST_LEN * BYTES_PER_BEAT;  // 16 KB

    //=========================================================================
    // FSM States
    //=========================================================================
    typedef enum logic [2:0] {
        S_IDLE,
        S_READ_ADDR,
        S_READ_DATA,
        S_WRITE_PREFETCH,  // New: prefetch first SRAM data
        S_WRITE_ADDR,
        S_WRITE_DATA,
        S_WRITE_RESP,
        S_DONE
    } state_t;

    state_t state, next_state;

    //=========================================================================
    // Descriptor FIFO
    //=========================================================================
    dma_desc_t desc_fifo [DESC_FIFO_DEPTH-1:0];
    logic [DESC_FIFO_DEPTH-1:0] desc_fifo_valid;
    logic [$clog2(DESC_FIFO_DEPTH)-1:0] desc_wr_ptr, desc_rd_ptr;

    wire fifo_empty = !desc_fifo_valid[desc_rd_ptr];
    wire fifo_full  = desc_fifo_valid[desc_wr_ptr];

    assign desc_ready = !fifo_full;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            desc_wr_ptr <= '0;
            desc_fifo_valid <= '0;
        end else if (desc_valid && desc_ready) begin
            desc_fifo[desc_wr_ptr] <= desc_data;
            desc_fifo_valid[desc_wr_ptr] <= 1'b1;
            desc_wr_ptr <= desc_wr_ptr + 1;
        end
    end

    //=========================================================================
    // Current Transfer State
    //=========================================================================
    dma_desc_t current_desc;
    logic [AXI_ADDR_WIDTH-1:0]  current_dram_addr;
    logic [SRAM_ADDR_WIDTH-1:0] current_sram_addr;
    logic [23:0] bytes_remaining;
    logic [7:0]  beat_count;        // Beats in current burst
    logic [7:0]  current_burst_len; // awlen/arlen for current burst
    logic        error_flag;

    //=========================================================================
    // Burst Calculation (combinational)
    //=========================================================================
    logic [23:0] burst_bytes;
    logic [7:0]  calc_burst_len;

    always_comb begin
        // Clamp to max burst size with proper width handling
        automatic logic [31:0] burst_bytes_32;
        burst_bytes_32 = ({8'b0, bytes_remaining} > MAX_BURST_BYTES) ?
                        MAX_BURST_BYTES : {8'b0, bytes_remaining};
        burst_bytes = burst_bytes_32[23:0];
        // AXI len = beats - 1
        calc_burst_len = 8'(({8'b0, burst_bytes} >> $clog2(BYTES_PER_BEAT)) - 1);
    end

    //=========================================================================
    // Next-value calculations (for proper zero detection)
    //=========================================================================
    logic [23:0] bytes_after_beat;
    logic [7:0]  beat_count_next;
    logic        is_last_beat;

    assign bytes_after_beat = 24'(({8'b0, bytes_remaining} - BYTES_PER_BEAT));
    assign beat_count_next  = beat_count + 1;
    assign is_last_beat     = (beat_count == current_burst_len);

    //=========================================================================
    // SRAM Read Pipeline (for writes: SRAM → DRAM)
    //=========================================================================
    logic sram_read_issued;
    logic sram_read_pending;  // Track pending SRAM read
    logic sram_data_ready;
    logic [SRAM_DATA_WIDTH-1:0] sram_read_buffer;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sram_read_pending <= 1'b0;
            sram_data_ready <= 1'b0;
            sram_read_buffer <= '0;
        end else begin
            // Handle pending read tracking
            if (sram_read_issued && !(sram_read_pending && sram_valid)) begin
                sram_read_pending <= 1'b1;
            end else if (sram_read_pending && sram_valid && !sram_read_issued) begin
                sram_read_pending <= 1'b0;
            end

            // Capture data when valid comes back
            if (sram_read_pending && sram_valid) begin
                sram_read_buffer <= sram_rdata;
                sram_data_ready <= 1'b1;
            end else if (m_axi_wvalid && m_axi_wready && !(sram_read_pending && sram_valid)) begin
                sram_data_ready <= 1'b0;  // Consumed
            end
        end
    end

    //=========================================================================
    // Main FSM
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
            current_desc <= '0;
            current_dram_addr <= '0;
            current_sram_addr <= '0;
            bytes_remaining <= '0;
            beat_count <= '0;
            current_burst_len <= '0;
            error_flag <= 1'b0;
            desc_rd_ptr <= '0;
            done_valid <= 1'b0;
            done_tag <= '0;
            done_error <= 1'b0;
            sram_read_issued <= 1'b0;
        end else begin
            // Default: clear one-cycle signals
            done_valid <= 1'b0;
            sram_read_issued <= 1'b0;

            case (state)
                //=============================================================
                S_IDLE: begin
                    if (!fifo_empty) begin
                        // Load descriptor
                        current_desc <= desc_fifo[desc_rd_ptr];
                        current_dram_addr <= desc_fifo[desc_rd_ptr].dram_addr;
                        current_sram_addr <= desc_fifo[desc_rd_ptr].sram_addr;
                        bytes_remaining <= desc_fifo[desc_rd_ptr].length;
                        beat_count <= '0;
                        error_flag <= 1'b0;

                        if (desc_fifo[desc_rd_ptr].direction == 1'b0) begin
                            state <= S_READ_ADDR;   // DRAM → SRAM
                            $display("[DMA] IDLE->READ_ADDR: bytes=%0d", desc_fifo[desc_rd_ptr].length);
                        end else begin
                            state <= S_WRITE_PREFETCH;  // SRAM → DRAM
                            $display("[DMA] IDLE->WRITE_PREFETCH: bytes=%0d", desc_fifo[desc_rd_ptr].length);
                        end
                    end
                end

                //=============================================================
                // READ PATH: DRAM → SRAM
                //=============================================================
                S_READ_ADDR: begin
                    current_burst_len <= calc_burst_len;
                    beat_count <= '0;

                    // Handle early data arrival (before address handshake completes)
                    if (m_axi_rvalid && m_axi_rready) begin
                        // Process beat
                        current_dram_addr <= current_dram_addr + AXI_ADDR_WIDTH'(BYTES_PER_BEAT);
                        current_sram_addr <= current_sram_addr + 1;
                        bytes_remaining <= bytes_after_beat;
                        beat_count <= beat_count_next;

                        if (m_axi_rresp != 2'b00) error_flag <= 1'b1;

                        $display("[DMA] READ_ADDR: Early beat, count=%0d, bytes_rem=%0d", beat_count, bytes_remaining);

                        // Transition to READ_DATA
                        state <= S_READ_DATA;
                        current_burst_len <= calc_burst_len;
                    end else if (m_axi_arvalid && m_axi_arready) begin
                        state <= S_READ_DATA;
                        $display("[DMA] READ_ADDR->READ_DATA: burst_len=%0d, bytes_rem=%0d", calc_burst_len, bytes_remaining);
                    end
                end

                S_READ_DATA: begin
                    if (m_axi_rvalid && m_axi_rready) begin
                        // Update addresses
                        current_dram_addr <= current_dram_addr + AXI_ADDR_WIDTH'(BYTES_PER_BEAT);
                        current_sram_addr <= current_sram_addr + 1;
                        bytes_remaining <= bytes_after_beat;
                        beat_count <= beat_count_next;

                        // Check for errors
                        if (m_axi_rresp != 2'b00) error_flag <= 1'b1;

                        $display("[DMA] READ_DATA beat: count=%0d, bytes_rem=%0d, bytes_after=%0d, rlast=%0b",
                                 beat_count, bytes_remaining, bytes_after_beat, m_axi_rlast);

                        // State transition
                        if (m_axi_rlast) begin
                            if (bytes_after_beat == 0) begin
                                state <= S_DONE;
                                $display("[DMA] READ_DATA->DONE");
                            end else begin
                                state <= S_READ_ADDR;  // Next burst
                                $display("[DMA] READ_DATA->READ_ADDR (next burst)");
                            end
                        end
                    end
                end

                //=============================================================
                // WRITE PATH: SRAM → DRAM
                //=============================================================
                S_WRITE_PREFETCH: begin
                    // Issue first SRAM read
                    sram_read_issued <= 1'b1;
                    // Wait for data to be ready in buffer
                    if (sram_data_ready) begin
                        state <= S_WRITE_ADDR;
                        $display("[DMA] WRITE_PREFETCH->WRITE_ADDR: data ready");
                    end else begin
                        $display("[DMA] WRITE_PREFETCH: waiting, pending=%0b, valid=%0b, ready=%0b",
                                 sram_read_pending, sram_valid, sram_data_ready);
                    end
                end

                S_WRITE_ADDR: begin
                    current_burst_len <= calc_burst_len;
                    beat_count <= '0;
                    $display("[DMA] WRITE_ADDR: awvalid=%0b, awready=%0b, burst_len=%0d, bytes_rem=%0d",
                             m_axi_awvalid, m_axi_awready, calc_burst_len, bytes_remaining);
                    if (m_axi_awvalid && m_axi_awready) begin
                        state <= S_WRITE_DATA;
                        $display("[DMA] WRITE_ADDR->WRITE_DATA");
                    end
                end

                S_WRITE_DATA: begin
                    if (m_axi_wvalid && m_axi_wready) begin
                        $display("[DMA] WRITE_DATA beat: count=%0d, bytes_rem=%0d, wlast=%0b",
                                 beat_count, bytes_remaining, m_axi_wlast);

                        // Prefetch next SRAM data BEFORE incrementing address
                        if (!is_last_beat && bytes_after_beat > 0) begin
                            sram_read_issued <= 1'b1;
                        end

                        // Update addresses AFTER prefetch
                        current_dram_addr <= current_dram_addr + AXI_ADDR_WIDTH'(BYTES_PER_BEAT);
                        current_sram_addr <= current_sram_addr + 1;
                        bytes_remaining <= bytes_after_beat;
                        beat_count <= beat_count_next;

                        // State transition
                        if (m_axi_wlast) begin
                            state <= S_WRITE_RESP;
                            $display("[DMA] WRITE_DATA->WRITE_RESP");
                        end
                    end else begin
                        if (beat_count == 0)  // Only print once per stall
                            $display("[DMA] WRITE_DATA: waiting, wvalid=%0b, wready=%0b, data_ready=%0b",
                                     m_axi_wvalid, m_axi_wready, sram_data_ready);
                    end
                end

                S_WRITE_RESP: begin
                    if (m_axi_bvalid && m_axi_bready) begin
                        if (m_axi_bresp != 2'b00) error_flag <= 1'b1;

                        if (bytes_remaining == 0) begin
                            state <= S_DONE;
                            $display("[DMA] WRITE_RESP->DONE");
                        end else begin
                            // Next burst - prefetch SRAM data
                            sram_read_issued <= 1'b1;
                            state <= S_WRITE_ADDR;
                            $display("[DMA] WRITE_RESP->WRITE_ADDR, bytes_rem=%0d", bytes_remaining);
                        end
                    end
                end

                //=============================================================
                S_DONE: begin
                    // Signal completion
                    done_valid <= 1'b1;
                    done_tag <= current_desc.tag;
                    done_error <= error_flag;

                    // Release descriptor
                    desc_fifo_valid[desc_rd_ptr] <= 1'b0;
                    desc_rd_ptr <= desc_rd_ptr + 1;

                    state <= S_IDLE;
                    $display("[DMA] DONE->IDLE: tag=%0d, error=%0b", current_desc.tag, error_flag);
                end
            endcase
        end
    end

    //=========================================================================
    // AXI Output Assignments
    //=========================================================================
    // Read address channel
    assign m_axi_arvalid = (state == S_READ_ADDR);
    assign m_axi_araddr  = current_dram_addr;
    assign m_axi_arlen   = calc_burst_len;
    assign m_axi_arsize  = 3'b110;  // 64 bytes
    assign m_axi_arburst = 2'b01;   // INCR

    // Read data channel
    assign m_axi_rready  = (state == S_READ_DATA) ||
                           ((state == S_READ_ADDR) && (current_desc.direction == 1'b0));

    // Write address channel
    assign m_axi_awvalid = (state == S_WRITE_ADDR);
    assign m_axi_awaddr  = current_dram_addr;
    assign m_axi_awlen   = calc_burst_len;
    assign m_axi_awsize  = 3'b110;  // 64 bytes
    assign m_axi_awburst = 2'b01;   // INCR

    // Write data channel
    assign m_axi_wvalid  = (state == S_WRITE_DATA) && sram_data_ready;
    assign m_axi_wdata   = sram_read_buffer;
    assign m_axi_wstrb   = '1;  // All bytes valid
    assign m_axi_wlast   = is_last_beat;

    // Write response channel
    assign m_axi_bready  = (state == S_WRITE_RESP);

    //=========================================================================
    // SRAM Output Assignments
    //=========================================================================
    always_comb begin
        sram_req   = 1'b0;
        sram_wen   = 1'b0;
        sram_addr  = current_sram_addr;
        sram_wdata = m_axi_rdata;

        if (((state == S_READ_DATA) || (state == S_READ_ADDR)) && m_axi_rvalid && m_axi_rready) begin
            // Write AXI data to SRAM (in READ_DATA or early in READ_ADDR)
            sram_req = 1'b1;
            sram_wen = 1'b1;
        end else if (state == S_WRITE_PREFETCH) begin
            // Initial prefetch in WRITE_PREFETCH: use current address
            sram_req = 1'b1;
            sram_wen = 1'b0;
        end else if (sram_read_issued) begin
            // Prefetch read during WRITE_DATA: use next address
            sram_req = 1'b1;
            sram_wen = 1'b0;
            sram_addr = current_sram_addr + 1;
        end
    end

endmodule
