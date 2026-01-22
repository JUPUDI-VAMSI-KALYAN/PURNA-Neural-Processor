//-----------------------------------------------------------------------------
// File: noc_link.sv
// Description: Point-to-Point NoC Link
//              Bidirectional link with optional pipeline registers
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module noc_link
    import npu_pkg::*;
#(
    parameter int PIPELINE_STAGES = 1                       // Pipeline depth (0 = combinational)
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Forward Direction (A -> B)
    //-------------------------------------------------------------------------
    input  noc_flit_t                   fwd_in,
    input  logic                        fwd_in_valid,
    output logic                        fwd_in_ready,

    output noc_flit_t                   fwd_out,
    output logic                        fwd_out_valid,
    input  logic                        fwd_out_ready,

    //-------------------------------------------------------------------------
    // Reverse Direction (B -> A)
    //-------------------------------------------------------------------------
    input  noc_flit_t                   rev_in,
    input  logic                        rev_in_valid,
    output logic                        rev_in_ready,

    output noc_flit_t                   rev_out,
    output logic                        rev_out_valid,
    input  logic                        rev_out_ready
);

    //=========================================================================
    // Pipeline Registers
    //=========================================================================

    // TODO: Generate pipeline stages based on parameter
    // generate
    //     if (PIPELINE_STAGES == 0) begin
    //         // Combinational pass-through
    //         assign fwd_out = fwd_in;
    //         assign fwd_out_valid = fwd_in_valid;
    //         assign fwd_in_ready = fwd_out_ready;
    //     end else begin
    //         // Pipelined with skid buffers for full throughput
    //         // ...
    //     end
    // endgenerate

    //=========================================================================
    // Implementation
    //=========================================================================

    // TODO: Forward path pipeline
    // TODO: Reverse path pipeline
    // TODO: Flow control (valid/ready) propagation

    //=========================================================================
    // Placeholder (remove after implementation)
    //=========================================================================
    assign fwd_in_ready  = fwd_out_ready;
    assign fwd_out       = fwd_in;
    assign fwd_out_valid = fwd_in_valid;

    assign rev_in_ready  = rev_out_ready;
    assign rev_out       = rev_in;
    assign rev_out_valid = rev_in_valid;

endmodule
