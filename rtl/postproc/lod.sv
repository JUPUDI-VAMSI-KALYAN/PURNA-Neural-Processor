//-----------------------------------------------------------------------------
// File: lod.sv
// Description: Leading One Detector (LOD)
//              Finds the position of the most significant '1' bit
//              Used for fast rsqrt approximation in RMSNorm
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module lod #(
    parameter int WIDTH = 32
)(
    input  logic [WIDTH-1:0]          in,
    output logic [$clog2(WIDTH)-1:0]  pos,
    output logic                      valid    // High if any bit is set
);

    //=========================================================================
    // Leading One Detection
    // Scans from MSB to LSB, returns position of first '1'
    //=========================================================================
    always_comb begin
        pos = '0;
        valid = 1'b0;

        for (int i = WIDTH-1; i >= 0; i--) begin
            if (in[i] && !valid) begin
                pos = i[$clog2(WIDTH)-1:0];
                valid = 1'b1;
            end
        end
    end

endmodule
