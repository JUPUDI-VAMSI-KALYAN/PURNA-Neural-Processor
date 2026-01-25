//-----------------------------------------------------------------------------
// File: traffic_gen_cpu.sv
// Description: Traffic Generator / Virtual CPU
//              - Acts as AXI4-Lite Master (Control Plane)
//              - Acts as AXI4 Master (Memory Plane - "Noise Generator")
//-----------------------------------------------------------------------------

module traffic_gen_cpu #(
    parameter int AXIL_DATA_W = 32,
    parameter int AXIL_ADDR_W = 32,
    parameter int AXI_DATA_W  = 512,
    parameter int AXI_ADDR_W  = 40
)(
    input  logic                    clk,
    input  logic                    rst_n,
    
    // Control Interface (AXI-Lite Master)
    output logic [AXIL_ADDR_W-1:0]  m_axil_awaddr,
    output logic                    m_axil_awvalid,
    input  logic                    m_axil_awready,
    output logic [AXIL_DATA_W-1:0]  m_axil_wdata,
    output logic                    m_axil_wvalid,
    input  logic                    m_axil_wready,
    input  logic [1:0]              m_axil_bresp,
    input  logic                    m_axil_bvalid,
    output logic                    m_axil_bready,
    
    output logic [AXIL_ADDR_W-1:0]  m_axil_araddr,
    output logic                    m_axil_arvalid,
    input  logic                    m_axil_arready,
    input  logic [AXIL_DATA_W-1:0]  m_axil_rdata,
    input  logic [1:0]              m_axil_rresp,
    input  logic                    m_axil_rvalid,
    output logic                    m_axil_rready,
    
    // Memory Interface (AXI4 Master - Noise)
    output logic [3:0]              m_axi_awid,
    output logic [AXI_ADDR_W-1:0]   m_axi_awaddr,
    output logic [7:0]              m_axi_awlen,
    output logic [2:0]              m_axi_awsize,
    output logic [1:0]              m_axi_awburst,
    output logic                    m_axi_awvalid,
    input  logic                    m_axi_awready,
    output logic [AXI_DATA_W-1:0]   m_axi_wdata,
    output logic [AXI_DATA_W/8-1:0] m_axi_wstrb,
    output logic                    m_axi_wlast,
    output logic                    m_axi_wvalid,
    input  logic                    m_axi_wready,
    input  logic [3:0]              m_axi_bid,
    input  logic [1:0]              m_axi_bresp,
    input  logic                    m_axi_bvalid,
    output logic                    m_axi_bready,
    
    output logic [3:0]              m_axi_arid,
    output logic [AXI_ADDR_W-1:0]   m_axi_araddr,
    output logic [7:0]              m_axi_arlen,
    output logic [2:0]              m_axi_arsize,
    output logic [1:0]              m_axi_arburst,
    output logic                    m_axi_arvalid,
    input  logic                    m_axi_arready,
    input  logic [3:0]              m_axi_rid,
    input  logic [AXI_DATA_W-1:0]   m_axi_rdata,
    input  logic [1:0]              m_axi_rresp,
    input  logic                    m_axi_rlast,
    input  logic                    m_axi_rvalid,
    output logic                    m_axi_rready,

    // Test Control
    input  logic                    enable_noise, // Enable random traffic
    output logic                    test_done
);

    //=========================================================================
    // Configuration Sequence (AXI-Lite)
    //=========================================================================
    // Simple state machine to program a few registers
    typedef enum logic [2:0] {
        S_RESET,
        S_WRITE_ADDR,
        S_WRITE_DATA,
        S_WAIT_RESP,
        S_POLL_STATUS,
        S_DONE
    } state_t;
    
    state_t state;
    logic [31:0] reg_addr;
    logic [31:0] reg_data;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_RESET;
            m_axil_awvalid <= 0;
            m_axil_wvalid <= 0;
            m_axil_bready <= 0;
            test_done <= 0;
        end else begin
            case(state)
                S_RESET: begin
                    state <= S_WRITE_ADDR;
                    reg_addr <= 32'h00; // CFG_SEQ_LEN
                    reg_data <= 32'd64;
                end
                
                S_WRITE_ADDR: begin
                    m_axil_awaddr <= reg_addr;
                    m_axil_awvalid <= 1;
                    if (m_axil_awready && m_axil_awvalid) begin
                        m_axil_awvalid <= 0;
                        state <= S_WRITE_DATA;
                    end
                end
                
                S_WRITE_DATA: begin
                    m_axil_wdata <= reg_data;
                    m_axil_wvalid <= 1;
                    if (m_axil_wready && m_axil_wvalid) begin
                        m_axil_wvalid <= 0;
                        m_axil_bready <= 1; // Ready for response
                        state <= S_WAIT_RESP;
                    end
                end
                
                S_WAIT_RESP: begin
                    if (m_axil_bvalid) begin
                        m_axil_bready <= 0;
                        // Next step? simplified: just done
                        if (reg_addr == 32'h00) begin
                             // Program Start?
                             state <= S_DONE;
                        end else begin
                             state <= S_DONE;
                        end
                    end
                end
                
                S_DONE: test_done <= 1;
            endcase
        end
    end

    //=========================================================================
    // Noise Generator (AXI4)
    //=========================================================================
    // Generate valid random reads/writes when enable_noise is high
    
    // Constant tie-offs for simplicity
    assign m_axi_awid = 4'hA;
    assign m_axi_awlen = 8'd0; // Single beat
    assign m_axi_awsize = 3'b110; // 64 bytes (512 bit)
    assign m_axi_awburst = 2'b01; // INCR
    assign m_axi_wstrb = '1;
    assign m_axi_wlast = 1'b1;
    
    // Simple LFSR for randomness
    logic [31:0] lfsr;
    always_ff @(posedge clk) begin
        if (!rst_n) lfsr <= 32'hDEADBEEF;
        else lfsr <= {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
    end
    
    // Random Write Request
    assign m_axi_awvalid = enable_noise && lfsr[0];
    assign m_axi_awaddr = {8'h00, lfsr};
    assign m_axi_wvalid = m_axi_awvalid; // Simplified: Valid data with address
    assign m_axi_wdata = {16{lfsr}};
    assign m_axi_bready = 1'b1; // Always accept response
    
    // Read Request
    assign m_axi_arvalid = 0; // Disable reads for now to reduce complexity of stub
    assign m_axi_rready = 1;

endmodule
