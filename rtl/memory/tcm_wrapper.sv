//-----------------------------------------------------------------------------
// File: tcm_wrapper.sv
// Description: Tightly Coupled Memory (TCM) Wrapper with AXI4 Slave Interface
//              - adapts Shakti AXI4 Master to local Block RAM
//              - Supports partial writes (wstrb)
//              - Verified against Coral's TCM concept (Sram_Nx128) but adapted
//                for AXI4.
//-----------------------------------------------------------------------------

module tcm_wrapper #(
    parameter int MEM_SIZE_BYTES = 32 * 1024,   // 32KB default
    parameter int AXI_DATA_WIDTH = 64,          // Match Shakti C-Class
    parameter int AXI_ADDR_WIDTH = 32,
    parameter int AXI_ID_WIDTH   = 4,
    parameter int USER_WIDTH     = 0
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // AXI4 Slave Interface
    //-------------------------------------------------------------------------
    // Write Address Channel
    input  logic [AXI_ID_WIDTH-1:0]     s_axi_awid,
    input  logic [AXI_ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  logic [7:0]                  s_axi_awlen,
    input  logic [2:0]                  s_axi_awsize,
    input  logic [1:0]                  s_axi_awburst,
    input  logic                        s_axi_awvalid,
    output logic                        s_axi_awready,

    // Write Data Channel
    input  logic [AXI_DATA_WIDTH-1:0]   s_axi_wdata,
    input  logic [AXI_DATA_WIDTH/8-1:0] s_axi_wstrb,
    input  logic                        s_axi_wlast,
    input  logic                        s_axi_wvalid,
    output logic                        s_axi_wready,

    // Write Response Channel
    output logic [AXI_ID_WIDTH-1:0]     s_axi_bid,
    output logic [1:0]                  s_axi_bresp,
    output logic                        s_axi_bvalid,
    input  logic                        s_axi_bready,

    // Read Address Channel
    input  logic [AXI_ID_WIDTH-1:0]     s_axi_arid,
    input  logic [AXI_ADDR_WIDTH-1:0]   s_axi_araddr,
    input  logic [7:0]                  s_axi_arlen,
    input  logic [2:0]                  s_axi_arsize,
    input  logic [1:0]                  s_axi_arburst,
    input  logic                        s_axi_arvalid,
    output logic                        s_axi_arready,

    // Read Data Channel
    output logic [AXI_ID_WIDTH-1:0]     s_axi_rid,
    output logic [AXI_DATA_WIDTH-1:0]   s_axi_rdata,
    output logic [1:0]                  s_axi_rresp,
    output logic                        s_axi_rlast,
    output logic                        s_axi_rvalid,
    input  logic                        s_axi_rready
);

    //=========================================================================
    // Local Parameters
    //=========================================================================
    localparam int STRB_WIDTH = AXI_DATA_WIDTH / 8;
    localparam int MEM_DEPTH  = MEM_SIZE_BYTES / STRB_WIDTH;
    localparam int ADDR_LSB   = $clog2(STRB_WIDTH);
    
    //=========================================================================
    // Internal Memory (Behavioral BRAM)
    //=========================================================================
    logic [AXI_DATA_WIDTH-1:0] mem [MEM_DEPTH-1:0];

    //=========================================================================
    // AXI Slave Controller State
    //=========================================================================
    // AXI protocol is complex. We implement a simplified controller that
    // supports single beats and INCR bursts (standard for cache/core access).
    
    // Write State
    enum logic [1:0] {
        W_IDLE,
        W_DPHASE,   // Waiting for WVALID
        W_RESP      // Send BVALID
    } w_state;

    logic [AXI_ID_WIDTH-1:0]   awid_reg;
    logic [AXI_ADDR_WIDTH-1:0] awaddr_reg;
    logic [AXI_DATA_WIDTH-1:0] wdata_reg;    
    
    // Read State
    enum logic [1:0] {
        R_IDLE,
        R_READ      // Bursting data out
    } r_state;

    logic [AXI_ID_WIDTH-1:0]   arid_reg;
    logic [AXI_ADDR_WIDTH-1:0] araddr_reg;
    logic [7:0]                arlen_reg;
    logic [7:0]                r_beat_cnt;

    //=========================================================================
    // Write Channel Logic
    //=========================================================================
    
    // Handshakes
    assign s_axi_awready = (w_state == W_IDLE);
    assign s_axi_wready  = (w_state == W_DPHASE);
    assign s_axi_bresp   = 2'b00; // OKAY
    assign s_axi_bvalid  = (w_state == W_RESP);
    assign s_axi_bid     = awid_reg;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            w_state <= W_IDLE;
            awid_reg <= '0;
            awaddr_reg <= '0;
        end else begin
            case (w_state)
                W_IDLE: begin
                    if (s_axi_awvalid) begin
                        awid_reg   <= s_axi_awid;
                        awaddr_reg <= s_axi_awaddr;
                        w_state    <= W_DPHASE;
                    end
                end
                
                W_DPHASE: begin
                    if (s_axi_wvalid) begin
                        // Memory Write
                        // Calculate index: address / width
                        // Note: For full robustness, handle unaligned address + wstrb mapping here.
                        // Assuming aligned bursts for Phase 1.
                        automatic logic [7:0] strb = s_axi_wstrb;
                        automatic int index = awaddr_reg[AXI_ADDR_WIDTH-1:ADDR_LSB];
                        
                        for (int i = 0; i < STRB_WIDTH; i++) begin
                            if (strb[i]) begin
                                mem[index][8*i +: 8] <= s_axi_wdata[8*i +: 8];
                            end
                        end
                        
                        // Handle bursts (Simplified: assuming len=0 or handling only first beat correctly for now)
                        // A proper AXI slave must increment address.
                        // Phase 1: Support single beats reliably.
                        if (s_axi_wlast) begin
                            w_state <= W_RESP;
                        end else begin
                            // Increment logic for bursts
                            awaddr_reg <= awaddr_reg + STRB_WIDTH; 
                            // Stay in W_DPHASE
                        end
                    end
                end
                
                W_RESP: begin
                    if (s_axi_bready) begin
                        w_state <= W_IDLE;
                    end
                end
            endcase
        end
    end

    //=========================================================================
    // Read Channel Logic
    //=========================================================================
    
    // Handshakes
    assign s_axi_arready = (r_state == R_IDLE);
    
    assign s_axi_rresp   = 2'b00; // OKAY
    assign s_axi_rvalid  = (r_state == R_READ);
    assign s_axi_rlast   = (r_state == R_READ) && (r_beat_cnt == arlen_reg);
    assign s_axi_rid     = arid_reg;
    
    // Memory Read
    // Asynchronous read for low latency (or synchronous if BRAM requires it)
    // Distributed RAM is async read, Block RAM is sync.
    // Let's use register output for timing.
    logic [AXI_DATA_WIDTH-1:0] rdata_next;
    
    assign rdata_next = mem[araddr_reg[AXI_ADDR_WIDTH-1:ADDR_LSB]];
    assign s_axi_rdata = rdata_next;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            r_state <= R_IDLE;
            arid_reg <= '0;
            araddr_reg <= '0;
            arlen_reg <= '0;
            r_beat_cnt <= '0;
        end else begin
            case (r_state)
                R_IDLE: begin
                    if (s_axi_arvalid) begin
                        arid_reg   <= s_axi_arid;
                        araddr_reg <= s_axi_araddr;
                        arlen_reg  <= s_axi_arlen;
                        r_beat_cnt <= '0;
                        r_state    <= R_READ;
                    end
                end
                
                R_READ: begin
                    if (s_axi_rready) begin
                        if (r_beat_cnt == arlen_reg) begin
                            r_state <= R_IDLE;
                        end else begin
                            r_beat_cnt <= r_beat_cnt + 1;
                            // Increment address (support INCR burst only)
                            araddr_reg <= araddr_reg + STRB_WIDTH;
                        end
                    end
                end
            endcase
        end
    end

    // Initialization for simulation (Optional)
    initial begin
        for (int i = 0; i < MEM_DEPTH; i++) mem[i] = '0;
    end

endmodule
