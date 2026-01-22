//-----------------------------------------------------------------------------
// File: stream_to_vec.sv
// Description: Stream-to-vector adapter for collecting scalar streams
//              Converts scalar stream to 64-element parallel vectors
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module stream_to_vec
    import npu_pkg::*;
#(
    parameter int VECTOR_LEN = 64,
    parameter int DATA_WIDTH = 8
)(
    input  logic                                  clk,
    input  logic                                  rst_n,

    // Scalar stream input interface
    input  logic                                  stream_valid,
    input  logic [DATA_WIDTH-1:0]                 stream_data,
    input  logic                                  stream_last,  // Indicates last element in sequence
    output logic                                  stream_ready,

    // Vector output interface
    output logic                                  vec_valid,
    output logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] vec_data,
    output logic                                  vec_last,     // Indicates this is the last vector
    input  logic                                  vec_ready
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Buffer to accumulate stream elements into a vector
    logic [VECTOR_LEN-1:0][DATA_WIDTH-1:0] buffer_data;

    // Counter for number of elements collected
    logic [$clog2(VECTOR_LEN)-1:0] count;

    // Flag indicating we have a complete vector to output
    logic output_valid;

    // Flag indicating this is the last vector in the sequence
    logic output_last;

    //=========================================================================
    // Collection and Output Logic
    //=========================================================================

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            buffer_data  <= '0;
            count        <= '0;
            output_valid <= 1'b0;
            output_last  <= 1'b0;
        end else begin
            // If we have an output vector and downstream accepts it
            if (output_valid && vec_ready) begin
                // Clear output flag
                output_valid <= 1'b0;
                output_last  <= 1'b0;
                count        <= '0;
            end
            // If we're collecting and stream provides data
            else if (!output_valid && stream_valid && stream_ready) begin
                // Store the incoming data
                buffer_data[count] <= stream_data;
                count <= count + 1'b1;

                // Check if we've completed a vector or reached end of sequence
                if ((count == (VECTOR_LEN - 1)) || stream_last) begin
                    // Zero-pad remaining elements if stream_last and vector not full
                    if (stream_last && (count < (VECTOR_LEN - 1))) begin
                        for (int i = count + 1; i < VECTOR_LEN; i++) begin
                            buffer_data[i] <= '0;
                        end
                    end

                    // Mark vector as ready to output
                    output_valid <= 1'b1;
                    output_last  <= stream_last;
                end
            end
        end
    end

    //=========================================================================
    // Output Assignment
    //=========================================================================

    // Vector output is valid when we have a complete/partial vector ready
    assign vec_valid = output_valid;

    // Output the buffered vector
    assign vec_data = buffer_data;

    // Propagate last flag
    assign vec_last = output_last;

    // Ready to accept stream when not holding an output vector
    assign stream_ready = !output_valid;

endmodule
