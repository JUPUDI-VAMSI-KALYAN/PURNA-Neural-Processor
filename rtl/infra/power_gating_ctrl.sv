//-----------------------------------------------------------------------------
// File: power_gating_ctrl.sv
// Description: Power Gating Controller for Tile-Level Power Management
//              Safe power-up/down sequences to reduce idle power
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module power_gating_ctrl
    import npu_pkg::*;
#(
    parameter int NUM_TILES = 4,
    parameter int POWER_STABLE_CYCLES = 16,  // Power switch settling time
    parameter int RESET_CYCLES = 8           // Reset hold time
)(
    input  logic                      clk,
    input  logic                      rst_n,

    // Control inputs
    input  logic [NUM_TILES-1:0]      tile_enable,     // Request tile ON
    input  logic                      force_all_on,    // Override: all tiles ON
    input  logic                      emergency_off,   // Override: all tiles OFF

    // Power switch outputs (active high = powered)
    output logic [NUM_TILES-1:0]      pwr_switch,

    // Isolation outputs (active high = isolated)
    output logic [NUM_TILES-1:0]      iso_enable,

    // Reset request outputs (active high = reset asserted)
    output logic [NUM_TILES-1:0]      rst_request,

    // Status outputs
    output logic [NUM_TILES-1:0]      tile_powered,    // Tile fully ON
    output logic [NUM_TILES-1:0]      tile_ready,      // Tile ready to use
    output logic                      all_stable,      // No transitions in progress

    // Acknowledge inputs (from tiles) - not used in this stub
    input  logic [NUM_TILES-1:0]      tile_ack
);

    //=========================================================================
    // FSM States
    //=========================================================================
    typedef enum logic [2:0] {
        PG_OFF,           // Powered off, isolated
        PG_POWERING_ON,   // Power switch enabled, waiting for stable
        PG_RESETTING,     // Power stable, reset asserted
        PG_DEISOLATING,   // Reset complete, removing isolation
        PG_ON,            // Fully powered and operational
        PG_ISOLATING,     // Isolation enabled before power-off
        PG_POWERING_OFF   // Power switch disabling
    } pg_state_t;

    //=========================================================================
    // Per-Tile State and Counters
    //=========================================================================
    pg_state_t tile_state [NUM_TILES-1:0];
    logic [$clog2(POWER_STABLE_CYCLES+1)-1:0] wait_cnt [NUM_TILES-1:0];

    //=========================================================================
    // Per-Tile State Machines
    //=========================================================================
    genvar t;
    generate
        for (t = 0; t < NUM_TILES; t++) begin : gen_tile_fsm

            logic tile_req;

            // Tile request logic: enable requested unless emergency off
            assign tile_req = (tile_enable[t] || force_all_on) && !emergency_off;

            always_ff @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    tile_state[t] <= PG_OFF;
                    pwr_switch[t] <= 1'b0;
                    iso_enable[t] <= 1'b1;  // Isolated by default
                    rst_request[t] <= 1'b1; // Reset asserted by default
                    wait_cnt[t] <= '0;
                end else begin
                    case (tile_state[t])
                        //=====================================================
                        // PG_OFF: Tile is powered off and isolated
                        //=====================================================
                        PG_OFF: begin
                            pwr_switch[t] <= 1'b0;
                            iso_enable[t] <= 1'b1;
                            rst_request[t] <= 1'b1;

                            // Stay off until requested
                            if (tile_req) begin
                                tile_state[t] <= PG_POWERING_ON;
                                wait_cnt[t] <= '0;
                            end
                        end

                        //=====================================================
                        // PG_POWERING_ON: Enable power switch, wait for stable
                        //=====================================================
                        PG_POWERING_ON: begin
                            // Step 1: Enable power switch
                            pwr_switch[t] <= 1'b1;
                            iso_enable[t] <= 1'b1;  // Keep isolated
                            rst_request[t] <= 1'b1; // Keep reset asserted

                            wait_cnt[t] <= wait_cnt[t] + 1;

                            // Wait for power to stabilize
                            if (wait_cnt[t] >= POWER_STABLE_CYCLES) begin
                                tile_state[t] <= PG_RESETTING;
                                wait_cnt[t] <= '0;
                            end

                            // Abort if request removed
                            if (!tile_req) begin
                                tile_state[t] <= PG_ISOLATING;
                                wait_cnt[t] <= '0;
                            end
                        end

                        //=====================================================
                        // PG_RESETTING: Hold reset while power stabilizes
                        //=====================================================
                        PG_RESETTING: begin
                            pwr_switch[t] <= 1'b1;  // Keep power on
                            iso_enable[t] <= 1'b1;  // Keep isolated
                            rst_request[t] <= 1'b1; // Hold reset

                            wait_cnt[t] <= wait_cnt[t] + 1;

                            // Hold reset for specified cycles
                            if (wait_cnt[t] >= RESET_CYCLES) begin
                                rst_request[t] <= 1'b0; // Deassert reset
                                tile_state[t] <= PG_DEISOLATING;
                                wait_cnt[t] <= '0;
                            end

                            // Abort if request removed
                            if (!tile_req) begin
                                tile_state[t] <= PG_ISOLATING;
                                wait_cnt[t] <= '0;
                            end
                        end

                        //=====================================================
                        // PG_DEISOLATING: Remove isolation after reset
                        //=====================================================
                        PG_DEISOLATING: begin
                            pwr_switch[t] <= 1'b1;  // Keep power on
                            iso_enable[t] <= 1'b0;  // Remove isolation
                            rst_request[t] <= 1'b0; // Keep reset deasserted

                            wait_cnt[t] <= wait_cnt[t] + 1;

                            // Short delay for deisolation
                            if (wait_cnt[t] >= 4) begin
                                tile_state[t] <= PG_ON;
                            end

                            // Abort if request removed
                            if (!tile_req) begin
                                iso_enable[t] <= 1'b1;  // Re-isolate
                                tile_state[t] <= PG_ISOLATING;
                                wait_cnt[t] <= '0;
                            end
                        end

                        //=====================================================
                        // PG_ON: Fully operational
                        //=====================================================
                        PG_ON: begin
                            pwr_switch[t] <= 1'b1;
                            iso_enable[t] <= 1'b0;
                            rst_request[t] <= 1'b0;

                            // Power down if request removed
                            if (!tile_req) begin
                                iso_enable[t] <= 1'b1;  // Isolate first
                                tile_state[t] <= PG_ISOLATING;
                                wait_cnt[t] <= '0;
                            end
                        end

                        //=====================================================
                        // PG_ISOLATING: Isolate before power-off
                        //=====================================================
                        PG_ISOLATING: begin
                            pwr_switch[t] <= 1'b1;  // Keep power on temporarily
                            iso_enable[t] <= 1'b1;  // Isolate
                            rst_request[t] <= 1'b1; // Assert reset

                            wait_cnt[t] <= wait_cnt[t] + 1;

                            // Short delay for isolation
                            if (wait_cnt[t] >= 4) begin
                                tile_state[t] <= PG_POWERING_OFF;
                                wait_cnt[t] <= '0;
                            end

                            // Can restart if requested
                            if (tile_req) begin
                                tile_state[t] <= PG_POWERING_ON;
                                wait_cnt[t] <= '0;
                            end
                        end

                        //=====================================================
                        // PG_POWERING_OFF: Disable power switch
                        //=====================================================
                        PG_POWERING_OFF: begin
                            pwr_switch[t] <= 1'b0;  // Turn off power
                            iso_enable[t] <= 1'b1;  // Keep isolated
                            rst_request[t] <= 1'b1; // Keep reset asserted

                            wait_cnt[t] <= wait_cnt[t] + 1;

                            // Wait for power to collapse
                            if (wait_cnt[t] >= POWER_STABLE_CYCLES) begin
                                tile_state[t] <= PG_OFF;
                            end

                            // Can restart if requested
                            if (tile_req) begin
                                tile_state[t] <= PG_POWERING_ON;
                                wait_cnt[t] <= '0;
                            end
                        end

                        default: begin
                            tile_state[t] <= PG_OFF;
                        end
                    endcase
                end
            end

            //=================================================================
            // Per-Tile Status Outputs
            //=================================================================
            assign tile_powered[t] = (tile_state[t] == PG_ON);
            assign tile_ready[t] = (tile_state[t] == PG_ON) && !iso_enable[t];

        end
    endgenerate

    //=========================================================================
    // Global Status
    //=========================================================================
    // All tiles stable when they're either fully ON or fully OFF
    always_comb begin
        all_stable = 1'b1;
        for (int i = 0; i < NUM_TILES; i++) begin
            if (tile_state[i] != PG_ON && tile_state[i] != PG_OFF) begin
                all_stable = 1'b0;
            end
        end
    end

endmodule
