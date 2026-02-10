//-----------------------------------------------------------------------------
// File: sram_dp.sv
// Description: Dual-Port SRAM Wrapper
//              Independent read and write ports for high bandwidth
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module sram_dp
    import npu_pkg::*;
#(
    parameter int DEPTH      = 1024,                        // Number of entries
    parameter int DATA_WIDTH = 256,                         // Data width in bits
    parameter int ADDR_WIDTH = $clog2(DEPTH)                // Address width
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Port A (Read/Write)
    //-------------------------------------------------------------------------
    input  logic                        ce_a,               // Chip enable A
    input  logic                        we_a,               // Write enable A
    input  logic [ADDR_WIDTH-1:0]       addr_a,             // Address A
    input  logic [DATA_WIDTH-1:0]       din_a,              // Data input A
    output logic [DATA_WIDTH-1:0]       dout_a,             // Data output A

    //-------------------------------------------------------------------------
    // Port B (Read/Write)
    //-------------------------------------------------------------------------
    input  logic                        ce_b,               // Chip enable B
    input  logic                        we_b,               // Write enable B
    input  logic [ADDR_WIDTH-1:0]       addr_b,             // Address B
    input  logic [DATA_WIDTH-1:0]       din_b,              // Data input B
    output logic [DATA_WIDTH-1:0]       dout_b              // Data output B
);

    //=========================================================================
    // Memory Array
    //=========================================================================
    logic [DATA_WIDTH-1:0] mem [DEPTH];

    //=========================================================================
    // Implementation
    //=========================================================================
    // True dual-port SRAM with independent read/write on both ports
    // Write collision handling: When both ports write to same address,
    // port A takes precedence (deterministic behavior for synthesis)

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dout_a <= '0;
            dout_b <= '0;
        end else begin
            // Port A operation
            if (ce_a) begin
                if (we_a) begin
                    // Port A write
                    mem[addr_a] <= din_a;
                end else begin
                    // Port A read
                    dout_a <= mem[addr_a];
                end
            end
            
            // Port B operation
            if (ce_b) begin
                if (we_b) begin
                    // Port B write
                    // Write collision: If both ports write to same address,
                    // port A data takes precedence
                    if (!(ce_a && we_a && (addr_a == addr_b))) begin
                        mem[addr_b] <= din_b;
                    end
                end else begin
                    // Port B read
                    dout_b <= mem[addr_b];
                end
            end
        end
    end

    //=========================================================================
    // Assertions for verification (synthesis tool will ignore)
    //=========================================================================
    `ifdef SIMULATION
    // Check for write collision and warn in simulation
    always_ff @(posedge clk) begin
        if (ce_a && we_a && ce_b && we_b && (addr_a == addr_b) && (din_a != din_b)) begin
            $warning("SRAM dual-port write collision at address 0x%h: Port A=0x%h, Port B=0x%h (Port A takes precedence)",
                     addr_a, din_a, din_b);
        end
    end
    `endif

endmodule
