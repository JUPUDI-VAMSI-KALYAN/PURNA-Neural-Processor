//-----------------------------------------------------------------------------
// File: mac_unit.sv
// Description: INT8/INT4 Multiply-Accumulate Unit
//              Supports weight-stationary dataflow with configurable precision
//              INT8: 8b × 8b → 16b product, accumulated to 32b
//              INT4: Two parallel 4b × 4b operations (2× throughput)
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module mac_unit
    import npu_pkg::*;
(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control Interface
    //-------------------------------------------------------------------------
    input  precision_mode_t             precision_mode,     // PREC_INT8 or PREC_INT4
    input  logic                        enable,             // Enable accumulation
    input  logic                        clear_acc,          // Clear accumulator
    input  logic                        load_weight,        // Load new weight

    //-------------------------------------------------------------------------
    // Data Inputs
    //-------------------------------------------------------------------------
    input  logic [DATA_WIDTH_INT8-1:0]  weight_in,          // Weight value
    input  logic [DATA_WIDTH_INT8-1:0]  act_in,             // Activation value

    //-------------------------------------------------------------------------
    // Accumulator Interface
    //-------------------------------------------------------------------------
    input  logic [ACC_WIDTH-1:0]        acc_in,             // Partial sum from neighbor
    output logic [ACC_WIDTH-1:0]        acc_out,            // Result to neighbor

    //-------------------------------------------------------------------------
    // Status
    //-------------------------------------------------------------------------
    output logic                        valid_out           // Output valid
);

    //=========================================================================
    // Internal Signals
    //=========================================================================

    // Weight register (stationary)
    logic [DATA_WIDTH_INT8-1:0] weight_reg;

    // INT8 multiplication
    logic signed [DATA_WIDTH_INT8-1:0]  weight_signed;
    logic signed [DATA_WIDTH_INT8-1:0]  act_signed;
    logic signed [2*DATA_WIDTH_INT8-1:0] product_int8;

    // INT4 multiplication (dual)
    logic signed [DATA_WIDTH_INT4-1:0]  weight_hi, weight_lo;
    logic signed [DATA_WIDTH_INT4-1:0]  act_hi, act_lo;
    logic signed [2*DATA_WIDTH_INT4-1:0] product_hi, product_lo;

    // Combined product (sign-extended to ACC_WIDTH)
    logic signed [ACC_WIDTH-1:0] product_extended;

    // Accumulator
    logic [ACC_WIDTH-1:0] acc_reg;
    logic [ACC_WIDTH-1:0] acc_next;

    // Valid pipeline
    logic valid_reg;

    //=========================================================================
    // Weight Register (Stationary)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            weight_reg <= '0;
        end else if (load_weight) begin
            weight_reg <= weight_in;
            // Debug: Monitor weight loading in MAC unit
            $display("    [MAC DEBUG] load_weight=1, weight_in=%0d, weight_reg=%0d", weight_in, weight_in);
        end
    end

    //=========================================================================
    // INT8 Multiplication
    //=========================================================================
    // Cast to signed for proper signed multiplication
    assign weight_signed = $signed(weight_reg);
    assign act_signed    = $signed(act_in);

    // 8-bit × 8-bit = 16-bit signed product
    assign product_int8 = weight_signed * act_signed;

    //=========================================================================
    // INT4 Multiplication (Dual - 2× throughput)
    //=========================================================================
    // Unpack INT4 values from INT8 container
    // Upper nibble and lower nibble are treated as separate signed INT4 values
    assign weight_hi = $signed(weight_reg[7:4]);
    assign weight_lo = $signed(weight_reg[3:0]);
    assign act_hi    = $signed(act_in[7:4]);
    assign act_lo    = $signed(act_in[3:0]);

    // 4-bit × 4-bit = 8-bit signed products
    assign product_hi = weight_hi * act_hi;
    assign product_lo = weight_lo * act_lo;

    //=========================================================================
    // Product Selection and Sign Extension
    //=========================================================================
    always_comb begin
        case (precision_mode)
            PREC_INT8: begin
                // Sign-extend 16-bit product to 32-bit
                product_extended = {{(ACC_WIDTH-2*DATA_WIDTH_INT8){product_int8[2*DATA_WIDTH_INT8-1]}},
                                    product_int8};
            end
            PREC_INT4: begin
                // Sum of two INT4 products, sign-extended to ACC_WIDTH
                // Each product is 8 bits, sign-extend each to 32 bits before adding
                product_extended = {{(ACC_WIDTH-2*DATA_WIDTH_INT4){product_hi[2*DATA_WIDTH_INT4-1]}}, product_hi} +
                                   {{(ACC_WIDTH-2*DATA_WIDTH_INT4){product_lo[2*DATA_WIDTH_INT4-1]}}, product_lo};
            end
            default: begin
                product_extended = '0;
            end
        endcase
    end

    //=========================================================================
    // Accumulator Logic
    //=========================================================================
    // Compute next accumulator value
    always_comb begin
        if (clear_acc) begin
            acc_next = '0;
        end else if (enable) begin
            // Add partial sum from neighbor (systolic) and current product
            acc_next = $signed(acc_in) + product_extended;
        end else begin
            acc_next = acc_reg;
        end
    end

    // Register accumulator
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_reg <= '0;
        end else begin
            acc_reg <= acc_next;
            // Debug: Monitor accumulation when enabled
            if (enable) begin
                //$display("    [MAC DEBUG] enable=1, weight_reg=%0d, act_in=%0d, product=%0d, acc_in=%0d, acc_out=%0d", 
                //         weight_reg, act_in, product_extended, acc_in, acc_next);
            end
        end
    end

    //=========================================================================
    // Output Valid Pipeline
    //=========================================================================
    // Valid is asserted 1 cycle after enable
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_reg <= 1'b0;
        end else begin
            valid_reg <= enable;
        end
    end

    //=========================================================================
    // Output Assignments
    //=========================================================================
    assign acc_out   = acc_reg;
    assign valid_out = valid_reg;

endmodule
