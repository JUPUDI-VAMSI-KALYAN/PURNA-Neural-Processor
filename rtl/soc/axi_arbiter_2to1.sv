//-----------------------------------------------------------------------------
// File: axi_arbiter_2to1.sv
// Description: Fixed Priority AXI4 Arbiter (2 Masters -> 1 Slave)
//              - Master 0 (Priority High): Traffic Gen / CPU
//              - Master 1 (Priority Low): NPU
//-----------------------------------------------------------------------------

module axi_arbiter_2to1 #(
    parameter int DATA_WIDTH = 512,
    parameter int ADDR_WIDTH = 40,
    parameter int ID_WIDTH   = 4,
    parameter int USER_WIDTH = 1
)(
    input  logic                    clk,
    input  logic                    rst_n,

    //-------------------------------------------------------------------------
    // Slave Ports (Connect to Masters)
    //-------------------------------------------------------------------------
    // S0 (CPU/Traffic Gen)
    input  logic [ID_WIDTH-1:0]     s0_awid,
    input  logic [ADDR_WIDTH-1:0]   s0_awaddr,
    input  logic [7:0]              s0_awlen,
    input  logic [2:0]              s0_awsize,
    input  logic [1:0]              s0_awburst,
    input  logic                    s0_awvalid,
    output logic                    s0_awready,
    input  logic [DATA_WIDTH-1:0]   s0_wdata,
    input  logic [DATA_WIDTH/8-1:0] s0_wstrb,
    input  logic                    s0_wlast,
    input  logic                    s0_wvalid,
    output logic                    s0_wready,
    output logic [ID_WIDTH-1:0]     s0_bid,
    output logic [1:0]              s0_bresp,
    output logic                    s0_bvalid,
    input  logic                    s0_bready,
    input  logic [ID_WIDTH-1:0]     s0_arid,
    input  logic [ADDR_WIDTH-1:0]   s0_araddr,
    input  logic [7:0]              s0_arlen,
    input  logic [2:0]              s0_arsize,
    input  logic [1:0]              s0_arburst,
    input  logic                    s0_arvalid,
    output logic                    s0_arready,
    output logic [ID_WIDTH-1:0]     s0_rid,
    output logic [DATA_WIDTH-1:0]   s0_rdata,
    output logic [1:0]              s0_rresp,
    output logic                    s0_rlast,
    output logic                    s0_rvalid,
    input  logic                    s0_rready,

    // S1 (NPU)
    input  logic [ID_WIDTH-1:0]     s1_awid,
    input  logic [ADDR_WIDTH-1:0]   s1_awaddr,
    input  logic [7:0]              s1_awlen,
    input  logic [2:0]              s1_awsize,
    input  logic [1:0]              s1_awburst,
    input  logic                    s1_awvalid,
    output logic                    s1_awready,
    input  logic [DATA_WIDTH-1:0]   s1_wdata,
    input  logic [DATA_WIDTH/8-1:0] s1_wstrb,
    input  logic                    s1_wlast,
    input  logic                    s1_wvalid,
    output logic                    s1_wready,
    output logic [ID_WIDTH-1:0]     s1_bid,
    output logic [1:0]              s1_bresp,
    output logic                    s1_bvalid,
    input  logic                    s1_bready,
    input  logic [ID_WIDTH-1:0]     s1_arid,
    input  logic [ADDR_WIDTH-1:0]   s1_araddr,
    input  logic [7:0]              s1_arlen,
    input  logic [2:0]              s1_arsize,
    input  logic [1:0]              s1_arburst,
    input  logic                    s1_arvalid,
    output logic                    s1_arready,
    output logic [ID_WIDTH-1:0]     s1_rid,
    output logic [DATA_WIDTH-1:0]   s1_rdata,
    output logic [1:0]              s1_rresp,
    output logic                    s1_rlast,
    output logic                    s1_rvalid,
    input  logic                    s1_rready,

    //-------------------------------------------------------------------------
    // Master Port (Connect to DRAM Slave)
    //-------------------------------------------------------------------------
    output logic [ID_WIDTH:0]       m_awid, // +1 bit for Master ID
    output logic [ADDR_WIDTH-1:0]   m_awaddr,
    output logic [7:0]              m_awlen,
    output logic [2:0]              m_awsize,
    output logic [1:0]              m_awburst,
    output logic                    m_awvalid,
    input  logic                    m_awready,
    output logic [DATA_WIDTH-1:0]   m_wdata,
    output logic [DATA_WIDTH/8-1:0] m_wstrb,
    output logic                    m_wlast,
    output logic                    m_wvalid,
    input  logic                    m_wready,
    input  logic [ID_WIDTH:0]       m_bid,
    input  logic [1:0]              m_bresp,
    input  logic                    m_bvalid,
    output logic                    m_bready,
    output logic [ID_WIDTH:0]       m_arid,
    output logic [ADDR_WIDTH-1:0]   m_araddr,
    output logic [7:0]              m_arlen,
    output logic [2:0]              m_arsize,
    output logic [1:0]              m_arburst,
    output logic                    m_arvalid,
    input  logic                    m_arready,
    input  logic [ID_WIDTH:0]       m_rid,
    input  logic [DATA_WIDTH-1:0]   m_rdata,
    input  logic [1:0]              m_rresp,
    input  logic                    m_rlast,
    input  logic                    m_rvalid,
    output logic                    m_rready
);

    //=========================================================================
    // Write Channel Arbitration (AW)
    //=========================================================================
    logic grant_aw_s0, grant_aw_s1;
    logic aw_busy;
    
    // Priority: S0 > S1
    // If we are not busy, check requests
    always_comb begin
        grant_aw_s0 = 0;
        grant_aw_s1 = 0;
        if (!aw_busy) begin // Only grant if channel free
            if (s0_awvalid)     grant_aw_s0 = 1;
            else if (s1_awvalid) grant_aw_s1 = 1;
        end
    end

    // Sticky Busy Logic: Hold grant until handshake complete (AWREADY=1)
    // Actually, AXI valid/ready handshake logic:
    // We simply mux. The "busy" concept is implied by the handshake.
    
    // Mux AW Channel
    // Driven by always_comb below
    // assign m_awid    = grant_aw_s0 ? {1'b0, s0_awid} : {1'b1, s1_awid};
    // assign m_awaddr  = grant_aw_s0 ? s0_awaddr : s1_awaddr;
    // assign m_awlen   = grant_aw_s0 ? s0_awlen : s1_awlen;
    // assign m_awsize  = grant_aw_s0 ? s0_awsize : s1_awsize;
    // assign m_awburst = grant_aw_s0 ? s0_awburst : s1_awburst;
    
    // Valid Mux
    // We need to lock the selection until transaction completes??
    // No, combinational priority is fine for AW channel as long as we hold it consistent during a cycle.
    // However, AXI requires Valid signal to not deassert once asserted until ready.
    // If S0 asserts valid, we select S0. S0 must hold valid. 
    // If S0 deasserts (illegal unless ready), we might switch to S1.
    
    // Better: State machine for Grant
    enum logic [1:0] {IDLE_AW, GNT_S0_AW, GNT_S1_AW} state_aw;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) state_aw <= IDLE_AW;
        else begin
            case (state_aw)
                IDLE_AW: begin
                    if (s0_awvalid) state_aw <= GNT_S0_AW;
                    else if (s1_awvalid) state_aw <= GNT_S1_AW;
                end
                GNT_S0_AW: begin
                    if (m_awready) state_aw <= IDLE_AW;
                end
                GNT_S1_AW: begin
                    if (m_awready) state_aw <= IDLE_AW;
                end
            endcase
        end
    end

    // Output Muxing based on State
    always_comb begin
        m_awvalid = 0;
        s0_awready = 0;
        s1_awready = 0;
        
        // Default assignments to avoid latches
        m_awid = {1'b0, s0_awid}; 
        m_awaddr = s0_awaddr;
        m_awlen = s0_awlen;
        m_awsize = s0_awsize;
        m_awburst = s0_awburst;

        case(state_aw)
            GNT_S0_AW: begin
                m_awvalid = s0_awvalid;
                s0_awready = m_awready;
                m_awid = {1'b0, s0_awid};
                m_awaddr = s0_awaddr;
                m_awlen = s0_awlen;
                m_awsize = s0_awsize;
                m_awburst = s0_awburst;
            end
            GNT_S1_AW: begin
                m_awvalid = s1_awvalid;
                s1_awready = m_awready;
                m_awid = {1'b1, s1_awid};
                m_awaddr = s1_awaddr;
                m_awlen = s1_awlen;
                m_awsize = s1_awsize;
                m_awburst = s1_awburst;
            end
            IDLE_AW: begin
               // Combinational lookahead for 0-latency grant
               if (s0_awvalid) begin
                   m_awvalid = 1;
                    // Note: We don't drive ready high combinatorially usually to avoid comb loops,
                    // but for AW channel it's safer to register. 
                    // Let's stick to state machine delay (1 cycle latency).
               end else if (s1_awvalid) begin
                   m_awvalid = 1;
               end
            end
        endcase
    end
    
    //=========================================================================
    // Write Data (W) Channel - Must Follow AW Grant
    //=========================================================================
    // Simplified: We assume W follows AW in order.
    // Or we use a separate arbiter for W? AXI4 allows interleaving but typically we avoid it.
    // For simplicity, let's use a similar priority arbiter for W.
    
    enum logic [1:0] {IDLE_W, GNT_S0_W, GNT_S1_W} state_w;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) state_w <= IDLE_W;
        else begin
            case(state_w)
                IDLE_W: begin
                    if (s0_wvalid) state_w <= GNT_S0_W;
                    else if (s1_wvalid) state_w <= GNT_S1_W;
                end
                GNT_S0_W: if (m_wready && s0_wlast) state_w <= IDLE_W;
                GNT_S1_W: if (m_wready && s1_wlast) state_w <= IDLE_W;
            endcase
        end
    end
    
    always_comb begin
        m_wvalid = 0; s0_wready = 0; s1_wready = 0;
        m_wdata = s0_wdata; m_wstrb = s0_wstrb; m_wlast = s0_wlast;
        
        case(state_w)
            GNT_S0_W: begin
                m_wvalid = s0_wvalid;
                s0_wready = m_wready;
                m_wdata = s0_wdata;
                m_wstrb = s0_wstrb;
                m_wlast = s0_wlast;
            end
            GNT_S1_W: begin
                m_wvalid = s1_wvalid;
                s1_wready = m_wready;
                m_wdata = s1_wdata;
                m_wstrb = s1_wstrb;
                m_wlast = s1_wlast;
            end
        endcase
    end
    
    //=========================================================================
    // Read Address (AR) Channel
    //=========================================================================
    enum logic [1:0] {IDLE_AR, GNT_S0_AR, GNT_S1_AR} state_ar;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) state_ar <= IDLE_AR;
        else begin
            case (state_ar)
                IDLE_AR: begin
                    if (s0_arvalid) state_ar <= GNT_S0_AR;
                    else if (s1_arvalid) state_ar <= GNT_S1_AR;
                end
                GNT_S0_AR: begin
                    if (m_arready) state_ar <= IDLE_AR;
                end
                GNT_S1_AR: begin
                    if (m_arready) state_ar <= IDLE_AR;
                end
            endcase
        end
    end

    always_comb begin
        m_arvalid = 0;
        s0_arready = 0;
        s1_arready = 0;
        m_arid = {1'b0, s0_arid};
        m_araddr = s0_araddr;
        m_arlen = s0_arlen;
        m_arsize = s0_arsize;
        m_arburst = s0_arburst;

        case(state_ar)
            GNT_S0_AR: begin
                m_arvalid = s0_arvalid;
                s0_arready = m_arready;
                m_arid = {1'b0, s0_arid};
                m_araddr = s0_araddr;
                m_arlen = s0_arlen;
                m_arsize = s0_arsize;
                m_arburst = s0_arburst;
            end
            GNT_S1_AR: begin
                m_arvalid = s1_arvalid;
                s1_arready = m_arready;
                m_arid = {1'b1, s1_arid};
                m_araddr = s1_araddr;
                m_arlen = s1_arlen;
                m_arsize = s1_arsize;
                m_arburst = s1_arburst;
            end
        endcase
    end

    //=========================================================================
    // Response Channels (B, R) - Route based on Master ID MSB
    //=========================================================================
    
    // Write Response (B)
    assign s0_bvalid = m_bvalid && (m_bid[ID_WIDTH] == 0);
    assign s0_bid    = m_bid[ID_WIDTH-1:0];
    assign s0_bresp  = m_bresp;
    
    assign s1_bvalid = m_bvalid && (m_bid[ID_WIDTH] == 1);
    assign s1_bid    = m_bid[ID_WIDTH-1:0];
    assign s1_bresp  = m_bresp;
    
    assign m_bready  = (m_bid[ID_WIDTH] == 0) ? s0_bready : s1_bready;
    
    // Read Data (R)
    assign s0_rvalid = m_rvalid && (m_rid[ID_WIDTH] == 0);
    assign s0_rid    = m_rid[ID_WIDTH-1:0];
    assign s0_rdata  = m_rdata;
    assign s0_rresp  = m_rresp;
    assign s0_rlast  = m_rlast;

    assign s1_rvalid = m_rvalid && (m_rid[ID_WIDTH] == 1);
    assign s1_rid    = m_rid[ID_WIDTH-1:0];
    assign s1_rdata  = m_rdata;
    assign s1_rresp  = m_rresp;
    assign s1_rlast  = m_rlast;
    
    assign m_rready  = (m_rid[ID_WIDTH] == 0) ? s0_rready : s1_rready;

endmodule
