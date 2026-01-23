//-----------------------------------------------------------------------------
// File: clk_rst_tree.sv
// Description: Clock and Reset Tree with Multi-Domain Support
//              PLL stub, clock dividers, clock gating, reset synchronizers
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module clk_rst_tree
    import npu_pkg::*;
#(
    parameter int RESET_SYNC_STAGES = 3
)(
    // Reference inputs
    input  logic        clk_ref,        // 100 MHz reference
    input  logic        rst_n,          // Async reset (active low)
    input  logic        pll_bypass,     // Bypass PLL (use clk_ref directly)

    // Clock gating controls
    input  logic        cg_core_en,     // Core clock enable
    input  logic        cg_sram_en,     // SRAM clock enable
    input  logic        cg_axi_en,      // AXI clock enable
    input  logic [3:0]  cg_tile_en,     // Per-tile clock enable

    // Generated clocks
    output logic        clk_core,       // 800 MHz (or ref if bypass)
    output logic        clk_sram,       // 400 MHz
    output logic        clk_axi,        // 200 MHz
    output logic [3:0]  clk_tile,       // Per-tile gated clocks

    // Synchronized resets (all active low)
    output logic        rst_core_n,
    output logic        rst_sram_n,
    output logic        rst_axi_n,
    output logic [3:0]  rst_tile_n,

    // Status
    output logic        pll_locked,
    output logic        clocks_stable
);

    //=========================================================================
    // Internal Signals
    //=========================================================================
    logic clk_core_ungated;
    logic clk_sram_ungated;
    logic clk_axi_ungated;

    logic pll_clk_800;
    logic [7:0] pll_lock_cnt;

    //=========================================================================
    // PLL Stub (Behavioral Model)
    //=========================================================================
    // Note: In real tapeout, replace with foundry PLL IP

    // Simulate PLL lock time
    always_ff @(posedge clk_ref or negedge rst_n) begin
        if (!rst_n) begin
            pll_locked <= 1'b0;
            pll_lock_cnt <= '0;
        end else if (!pll_locked) begin
            pll_lock_cnt <= pll_lock_cnt + 1;
            if (pll_lock_cnt == 8'd100)  // 1us lock time at 100MHz
                pll_locked <= 1'b1;
        end
    end

    // Clock generation (behavioral)
    // In simulation, this creates 800 MHz clock
    initial begin
        pll_clk_800 = 0;
        forever #0.625 pll_clk_800 = ~pll_clk_800;  // 800 MHz (period = 1.25ns)
    end

    // Bypass mux - use reference clock or PLL output
    assign clk_core_ungated = pll_bypass ? clk_ref : pll_clk_800;

    //=========================================================================
    // Clock Dividers
    //=========================================================================

    // Divide-by-2 for SRAM clock (400 MHz)
    logic clk_div2;

    always_ff @(posedge clk_core_ungated or negedge rst_n) begin
        if (!rst_n)
            clk_div2 <= 1'b0;
        else
            clk_div2 <= ~clk_div2;
    end

    assign clk_sram_ungated = clk_div2;

    // Divide-by-4 for AXI clock (200 MHz)
    logic [1:0] clk_div4_cnt;
    logic clk_div4;

    always_ff @(posedge clk_core_ungated or negedge rst_n) begin
        if (!rst_n)
            clk_div4_cnt <= '0;
        else
            clk_div4_cnt <= clk_div4_cnt + 1;
    end

    assign clk_div4 = clk_div4_cnt[1];
    assign clk_axi_ungated = clk_div4;

    //=========================================================================
    // Clock Gating Instances
    //=========================================================================
    // Note: In real tapeout, use library ICG cells for proper timing

    clk_gate u_cg_core (
        .clk_in  (clk_core_ungated),
        .enable  (cg_core_en),
        .clk_out (clk_core)
    );

    clk_gate u_cg_sram (
        .clk_in  (clk_sram_ungated),
        .enable  (cg_sram_en),
        .clk_out (clk_sram)
    );

    clk_gate u_cg_axi (
        .clk_in  (clk_axi_ungated),
        .enable  (cg_axi_en),
        .clk_out (clk_axi)
    );

    // Per-tile clock gates
    genvar t;
    generate
        for (t = 0; t < 4; t++) begin : gen_tile_cg
            clk_gate u_cg_tile (
                .clk_in  (clk_core),
                .enable  (cg_tile_en[t]),
                .clk_out (clk_tile[t])
            );
        end
    endgenerate

    //=========================================================================
    // Reset Synchronizers
    //=========================================================================

    // Core domain reset
    reset_sync #(
        .STAGES(RESET_SYNC_STAGES)
    ) u_rst_core (
        .clk          (clk_core),
        .rst_async_n  (rst_n && pll_locked),
        .rst_sync_n   (rst_core_n)
    );

    // SRAM domain reset
    reset_sync #(
        .STAGES(RESET_SYNC_STAGES)
    ) u_rst_sram (
        .clk          (clk_sram),
        .rst_async_n  (rst_n && pll_locked),
        .rst_sync_n   (rst_sram_n)
    );

    // AXI domain reset
    reset_sync #(
        .STAGES(RESET_SYNC_STAGES)
    ) u_rst_axi (
        .clk          (clk_axi),
        .rst_async_n  (rst_n && pll_locked),
        .rst_sync_n   (rst_axi_n)
    );

    // Per-tile resets
    generate
        for (t = 0; t < 4; t++) begin : gen_tile_rst
            reset_sync #(
                .STAGES(RESET_SYNC_STAGES)
            ) u_rst_tile (
                .clk          (clk_tile[t]),
                .rst_async_n  (rst_n && pll_locked),
                .rst_sync_n   (rst_tile_n[t])
            );
        end
    endgenerate

    //=========================================================================
    // Stability Detection
    //=========================================================================
    // Clocks are stable after PLL locks and some settling time

    logic [3:0] stable_cnt;

    always_ff @(posedge clk_ref or negedge rst_n) begin
        if (!rst_n) begin
            clocks_stable <= 1'b0;
            stable_cnt <= '0;
        end else if (pll_locked && !clocks_stable) begin
            stable_cnt <= stable_cnt + 1;
            if (stable_cnt == 4'hF)
                clocks_stable <= 1'b1;
        end
    end

endmodule

//=============================================================================
// Clock Gating Cell - Latch-Based for Glitch-Free Operation
//=============================================================================
module clk_gate (
    input  logic clk_in,
    input  logic enable,
    output logic clk_out
);

    logic enable_latched;

    // Negative-edge latch to avoid glitches
    always_latch begin
        if (!clk_in)
            enable_latched = enable;
    end

    assign clk_out = clk_in & enable_latched;

endmodule

//=============================================================================
// Reset Synchronizer - Async Assert, Sync Deassert
//=============================================================================
module reset_sync #(
    parameter int STAGES = 3
)(
    input  logic clk,
    input  logic rst_async_n,
    output logic rst_sync_n
);

    (* ASYNC_REG = "TRUE" *) logic [STAGES-1:0] sync_reg;

    always_ff @(posedge clk or negedge rst_async_n) begin
        if (!rst_async_n)
            sync_reg <= '0;
        else
            sync_reg <= {sync_reg[STAGES-2:0], 1'b1};
    end

    assign rst_sync_n = sync_reg[STAGES-1];

endmodule
