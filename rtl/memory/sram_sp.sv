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

    // TODO: Implement single-port SRAM behavior
    // - Synchronous read and write
    // - Write: if (ce && we) mem[addr] <= din
    // - Read:  if (ce && !we) dout <= mem[addr]

    // TODO: Add optional byte-enable support
    // TODO: Add optional read-during-write behavior selection

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign dout = '0;

endmodule
