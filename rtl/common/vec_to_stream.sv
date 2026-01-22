//-----------------------------------------------------------------------------
// File: vec_to_stream.sv
// Description: Vector-to-stream adapter for serializing vectors
//              Converts 64-element parallel vectors to scalar stream
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module vec_to_stream
    import npu_pkg::*;
#(
    parameter int VECTOR_LEN = 64,
    parameter int DATA_WIDTH = 32
)(
    input  logic                                  clk,
    input  logic                                  rst_n,

    // Vector input interface
    input  logic                                  vec_valid,
    input  logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] vec_data,
    input  logic                                  vec_last,     // Indicates last vector in sequence
    output logic                                  vec_ready,

    // Scalar stream output interface
    output logic                                  stream_valid,
    output logic [DATA_WIDTH-1:0]                 stream_data,
    output logic                                  stream_last,  // Indicates last element of last vector
    input  logic                                  stream_ready
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Buffer to hold current vector being serialized
    logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] buffer_data;
    logic                                  buffer_valid;
    logic                                  buffer_last;

    // Index counter for serialization (0 to VECTOR_LEN-1)
    logic [$clog2(VECTOR_LEN)-1:0] idx;

    //=========================================================================
    // Buffer Load and Serialization Logic
    //=========================================================================

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            buffer_data  <= '0;
            buffer_valid <= 1'b0;
            buffer_last  <= 1'b0;
            idx          <= '0;
        end else begin
            // Load new vector when buffer is empty (or being emptied) and input valid
            if (!buffer_valid && vec_valid) begin
                buffer_data  <= vec_data;
                buffer_valid <= 1'b1;
                buffer_last  <= vec_last;
                idx          <= '0;
            end
            // Serialize: advance index when downstream accepts data
            else if (buffer_valid && stream_ready) begin
                // Clear buffer when last element is consumed
                if (idx == (VECTOR_LEN - 1)) begin
                    buffer_valid <= 1'b0;
                    idx          <= '0;
                end else begin
                    idx <= idx + 1'b1;
                end
            end
        end
    end

    //=========================================================================
    // Output Assignment
    //=========================================================================

    // Stream output is valid when buffer has data
    assign stream_valid = buffer_valid;

    // Stream data is current indexed element from buffer
    assign stream_data = buffer_data[idx];

    // Stream last asserted on final element of final vector
    assign stream_last = buffer_valid && buffer_last && (idx == (VECTOR_LEN - 1));

    // Ready to accept new vector when buffer is empty or being emptied on last element
    assign vec_ready = !buffer_valid || (stream_ready && (idx == (VECTOR_LEN - 1)));

endmodule
