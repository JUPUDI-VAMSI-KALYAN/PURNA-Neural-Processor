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

    // TODO: Implement dual-port SRAM behavior
    // Port A:
    // - Write: if (ce_a && we_a) mem[addr_a] <= din_a
    // - Read:  if (ce_a && !we_a) dout_a <= mem[addr_a]

    // Port B:
    // - Write: if (ce_b && we_b) mem[addr_b] <= din_b
    // - Read:  if (ce_b && !we_b) dout_b <= mem[addr_b]

    // TODO: Handle write collision (same address on both ports)
    // TODO: Add optional byte-enable support

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign dout_a = '0;
    assign dout_b = '0;

endmodule
