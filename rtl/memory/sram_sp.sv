//-----------------------------------------------------------------------------
// File: sram_sp.sv
// Description: Single-Port SRAM Wrapper
//              Configurable depth and width, synthesis-friendly
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module sram_sp
    import npu_pkg::*;
#(
    parameter int DEPTH      = 1024,                        // Number of entries
    parameter int DATA_WIDTH = 256,                         // Data width in bits
    parameter int ADDR_WIDTH = $clog2(DEPTH)                // Address width
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Memory Interface
    //-------------------------------------------------------------------------
    input  logic                        ce,                 // Chip enable
    input  logic                        we,                 // Write enable
    input  logic [ADDR_WIDTH-1:0]       addr,               // Address
    input  logic [DATA_WIDTH-1:0]       din,                // Data input
    output logic [DATA_WIDTH-1:0]       dout                // Data output
);

    //=========================================================================
    // Memory Array
    //=========================================================================
    logic [DATA_WIDTH-1:0] mem [DEPTH];

    //=========================================================================
    // Implementation
    //=========================================================================
    // Synchronous single-port SRAM
    // - Write has priority over read when both ce and we are asserted
    // - Read-during-write behavior: read returns old data

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dout <= '0;
        end else begin
            if (ce) begin
                if (we) begin
                    // Write operation
                    mem[addr] <= din;
                end else begin
                    // Read operation
                    dout <= mem[addr];
                end
            end
        end
    end

endmodule
