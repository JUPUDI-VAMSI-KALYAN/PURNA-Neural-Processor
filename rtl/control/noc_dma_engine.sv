//-----------------------------------------------------------------------------
// File: noc_dma_engine.sv
// Description: Native Access Memory Engine (DMA)
//              - Reads from AXI4 Memory (64-bit width for V0 SoC)
//              - Streams to NoC (256-bit flits)
//              - Performs width adaption (Gather 4x64b -> 1x256b)
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module noc_dma_engine import npu_pkg::*; #(
    parameter int AXI_ADDR_WIDTH = 32,
    parameter int AXI_DATA_WIDTH = 64  // System Bus Width
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control Interface (Registers)
    //-------------------------------------------------------------------------
    input  logic                        start,
    input  logic [AXI_ADDR_WIDTH-1:0]   src_addr,
    input  logic [31:0]                 length_bytes,
    input  logic [3:0]                  dst_x,
    input  logic [3:0]                  dst_y,
    output logic                        done,
    output logic                        busy,

    //-------------------------------------------------------------------------
    // AXI4 Master Interface (Read Only)
    //-------------------------------------------------------------------------
    output logic [3:0]                  m_axi_arid,
    output logic [AXI_ADDR_WIDTH-1:0]   m_axi_araddr,
    output logic [7:0]                  m_axi_arlen,
    output logic [2:0]                  m_axi_arsize,
    output logic [1:0]                  m_axi_arburst,
    output logic                        m_axi_arvalid,
    input  logic                        m_axi_arready,
    
    input  logic [3:0]                  m_axi_rid,
    input  logic [AXI_DATA_WIDTH-1:0]   m_axi_rdata,
    input  logic [1:0]                  m_axi_rresp,
    input  logic                        m_axi_rlast,
    input  logic                        m_axi_rvalid,
    output logic                        m_axi_rready,

    //-------------------------------------------------------------------------
    // NoC Interface (TX Only)
    //-------------------------------------------------------------------------
    output logic                        noc_out_valid,
    output noc_flit_t                   noc_out_flit,
    input  logic                        noc_out_ready
);

    //=========================================================================
    // Constants & Types
    //=========================================================================
    // NoC Data Width assumed 256
    // AXI Data Width 64
    // Ratio: 4:1
    
    typedef enum logic [2:0] {
        IDLE,
        REQ_ADDR,   // Issue AR command
        READ_DATA,  // Read AXI data, Accumulate
        SEND_FLIT,  // Send NoC Flit
        DONE_STATE
    } state_t;

    state_t state;
    
    logic [AXI_ADDR_WIDTH-1:0] current_addr;
    logic [31:0]               bytes_left;
    logic [1:0]                accum_cnt; // 0..3
    logic [255:0]              data_accum;
    
    // AXI specific properties
    // We will use bursts of length 4 (32 bytes) to match 1 Flit perfectly?
    // Or longer bursts? 
    // Simplest: Request 32 bytes (Len=3). Accumulate 4 beats. Send 1 flit.
    // Repeat.
    
    logic [7:0] burst_len; // 3 (4 beats)

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            m_axi_arvalid <= 0;
            m_axi_rready <= 0;
            noc_out_valid <= 0;
            done <= 0;
            busy <= 0;
            current_addr <= 0;
            bytes_left <= 0;
            accum_cnt <= 0;
            data_accum <= 0;
            noc_out_flit <= '0;
        end else begin
            // Pulse cleanup
            done <= 0;
            
            case (state)
                IDLE: begin
                    busy <= 0;
                    if (start) begin
                        state <= REQ_ADDR;
                        current_addr <= src_addr;
                        bytes_left <= length_bytes;
                        busy <= 1;
                    end
                end
                
                REQ_ADDR: begin
                    // Issue AXI Read
                    // We request 32 bytes (4x64b)
                    // If bytes_left < 32, we still request 32 (padding) or handle partials?
                    // V0 limitation: Aligned 32-byte chunks only for now.
                    
                    if (bytes_left == 0) begin
                        state <= DONE_STATE;
                    end else begin
                        m_axi_arvalid <= 1;
                        m_axi_araddr <= current_addr;
                        m_axi_arlen <= 8'd3; // 4 beats
                        m_axi_arsize <= 3'b011; // 8 bytes (64 bit)
                        m_axi_arburst <= 2'b01; // INCR
                        
                        if (m_axi_arready && m_axi_arvalid) begin
                            m_axi_arvalid <= 0;
                            state <= READ_DATA;
                            accum_cnt <= 0;
                            m_axi_rready <= 1;
                        end
                    end
                end
                
                READ_DATA: begin
                    if (m_axi_rvalid) begin
                        // Shift in data. Little Endian? 
                        // data_accum = {new, old} or {old, new}?
                        // Assuming LSByte at lowest addr. 
                        // Beat 0 (Addr 0) -> bits [63:0]
                        // Beat 1 (Addr 8) -> bits [127:64]
                        case (accum_cnt)
                            0: data_accum[63:0]    <= m_axi_rdata;
                            1: data_accum[127:64]  <= m_axi_rdata;
                            2: data_accum[191:128] <= m_axi_rdata;
                            3: data_accum[255:192] <= m_axi_rdata;
                        endcase
                        
                        if (accum_cnt == 3) begin
                            // Burst complete
                            m_axi_rready <= 0; // Pause AXI
                            state <= SEND_FLIT;
                        end else begin
                            accum_cnt <= accum_cnt + 1;
                        end
                    end
                end
                
                SEND_FLIT: begin
                    noc_out_valid <= 1;
                    noc_out_flit.dst_x <= dst_x;
                    noc_out_flit.dst_y <= dst_y;
                    noc_out_flit.src_x <= 0; // Coord X
                    noc_out_flit.src_y <= 2; // Coord Y
                    noc_out_flit.pkt_type <= NOC_DATA;
                    noc_out_flit.payload <= data_accum; // Full 256 bits
                    
                    if (noc_out_ready) begin
                        noc_out_valid <= 0;
                        // Update tracking
                        current_addr <= current_addr + 32;
                        if (bytes_left >= 32) bytes_left <= bytes_left - 32;
                        else bytes_left <= 0;
                        
                        state <= REQ_ADDR; // Loop
                    end
                end
                
                DONE_STATE: begin
                    done <= 1;
                    busy <= 0;
                    state <= IDLE;
                end
            endcase
        end
    end
    
    // Constant assignments
    assign m_axi_arid = 4'd0;

    // Unused Write Channel
    // (This module is Read-Only Master) 
    // We don't output write signals. 
    // Higher level interconnect will tie them off or we can expose them as 0 here.

endmodule
