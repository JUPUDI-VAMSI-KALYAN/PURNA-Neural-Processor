//-----------------------------------------------------------------------------
// File: debug_jtag.sv
// Description: JTAG TAP Controller for Chip Bring-up and Debug Access
//              IEEE 1149.1 compliant TAP with debug register interface
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module debug_jtag
    import npu_pkg::*;
#(
    parameter logic [31:0] IDCODE = 32'h12345001  // Manufacturer ID + version
)(
    // JTAG interface (TCK domain)
    input  logic        tck,            // JTAG test clock
    input  logic        tms,            // Test mode select
    input  logic        tdi,            // Test data in
    output logic        tdo,            // Test data out
    output logic        tdo_en,         // TDO output enable

    input  logic        trst_n,         // JTAG reset (async, active low)

    // System clock domain
    input  logic        sys_clk,
    input  logic        sys_rst_n,

    // Debug interface (sys_clk domain)
    output logic        dbg_valid,      // Debug transaction valid
    output logic        dbg_write,      // 1=write, 0=read
    output logic [7:0]  dbg_addr,       // Debug register address
    output logic [31:0] dbg_wdata,      // Write data
    input  logic [31:0] dbg_rdata,      // Read data
    input  logic        dbg_ready       // Transaction complete
);

    //=========================================================================
    // TAP Controller State Machine (IEEE 1149.1)
    //=========================================================================
    typedef enum logic [3:0] {
        TEST_LOGIC_RESET = 4'h0,
        RUN_TEST_IDLE    = 4'h1,
        SELECT_DR_SCAN   = 4'h2,
        CAPTURE_DR       = 4'h3,
        SHIFT_DR         = 4'h4,
        EXIT1_DR         = 4'h5,
        PAUSE_DR         = 4'h6,
        EXIT2_DR         = 4'h7,
        UPDATE_DR        = 4'h8,
        SELECT_IR_SCAN   = 4'h9,
        CAPTURE_IR       = 4'hA,
        SHIFT_IR         = 4'hB,
        EXIT1_IR         = 4'hC,
        PAUSE_IR         = 4'hD,
        EXIT2_IR         = 4'hE,
        UPDATE_IR        = 4'hF
    } tap_state_t;

    tap_state_t tap_state, tap_next;

    //=========================================================================
    // Instruction Register
    //=========================================================================
    typedef enum logic [3:0] {
        IR_IDCODE    = 4'b0001,  // Read chip ID
        IR_BYPASS    = 4'b1111,  // Single-bit bypass
        IR_DEBUG_RD  = 4'b0010,  // Debug register read
        IR_DEBUG_WR  = 4'b0011   // Debug register write
    } ir_opcode_t;

    logic [3:0] ir_reg;           // Current instruction
    logic [3:0] ir_shift;         // Shift register for IR

    //=========================================================================
    // Data Registers
    //=========================================================================
    logic [31:0] dr_idcode;       // IDCODE data register
    logic        dr_bypass;       // BYPASS data register (1-bit)
    logic [39:0] dr_debug;        // Debug DR: [39:32]=addr, [31:0]=data
    logic [39:0] dr_shift;        // Generic shift register

    //=========================================================================
    // TAP FSM State Transitions
    //=========================================================================
    always_ff @(posedge tck or negedge trst_n) begin
        if (!trst_n)
            tap_state <= TEST_LOGIC_RESET;
        else
            tap_state <= tap_next;
    end

    // Next state logic (IEEE 1149.1 state diagram)
    always_comb begin
        case (tap_state)
            TEST_LOGIC_RESET: tap_next = tms ? TEST_LOGIC_RESET : RUN_TEST_IDLE;
            RUN_TEST_IDLE:    tap_next = tms ? SELECT_DR_SCAN   : RUN_TEST_IDLE;

            // DR path
            SELECT_DR_SCAN:   tap_next = tms ? SELECT_IR_SCAN   : CAPTURE_DR;
            CAPTURE_DR:       tap_next = tms ? EXIT1_DR         : SHIFT_DR;
            SHIFT_DR:         tap_next = tms ? EXIT1_DR         : SHIFT_DR;
            EXIT1_DR:         tap_next = tms ? UPDATE_DR        : PAUSE_DR;
            PAUSE_DR:         tap_next = tms ? EXIT2_DR         : PAUSE_DR;
            EXIT2_DR:         tap_next = tms ? UPDATE_DR        : SHIFT_DR;
            UPDATE_DR:        tap_next = tms ? SELECT_DR_SCAN   : RUN_TEST_IDLE;

            // IR path
            SELECT_IR_SCAN:   tap_next = tms ? TEST_LOGIC_RESET : CAPTURE_IR;
            CAPTURE_IR:       tap_next = tms ? EXIT1_IR         : SHIFT_IR;
            SHIFT_IR:         tap_next = tms ? EXIT1_IR         : SHIFT_IR;
            EXIT1_IR:         tap_next = tms ? UPDATE_IR        : PAUSE_IR;
            PAUSE_IR:         tap_next = tms ? EXIT2_IR         : PAUSE_IR;
            EXIT2_IR:         tap_next = tms ? UPDATE_IR        : SHIFT_IR;
            UPDATE_IR:        tap_next = tms ? SELECT_DR_SCAN   : RUN_TEST_IDLE;

            default:          tap_next = TEST_LOGIC_RESET;
        endcase
    end

    //=========================================================================
    // Instruction Register Logic
    //=========================================================================
    always_ff @(posedge tck or negedge trst_n) begin
        if (!trst_n) begin
            ir_reg <= IR_IDCODE;  // Default to IDCODE after reset
            ir_shift <= IR_IDCODE;
        end else begin
            case (tap_state)
                TEST_LOGIC_RESET: begin
                    ir_reg <= IR_IDCODE;
                    ir_shift <= IR_IDCODE;
                end

                CAPTURE_IR: begin
                    ir_shift <= 4'b0001;  // Fixed pattern for IR capture
                end

                SHIFT_IR: begin
                    ir_shift <= {tdi, ir_shift[3:1]};  // Shift in from TDI
                end

                UPDATE_IR: begin
                    ir_reg <= ir_shift;  // Update IR from shift register
                end
            endcase
        end
    end

    //=========================================================================
    // Data Register Selection and Operations
    //=========================================================================
    always_ff @(posedge tck or negedge trst_n) begin
        if (!trst_n) begin
            dr_idcode <= IDCODE;
            dr_bypass <= 1'b0;
            dr_debug <= '0;
            dr_shift <= '0;
        end else begin
            case (tap_state)
                CAPTURE_DR: begin
                    // Load appropriate DR based on current instruction
                    case (ir_reg)
                        IR_IDCODE:   dr_shift <= {8'h00, IDCODE};
                        IR_BYPASS:   dr_shift <= {39'h0, 1'b0};
                        IR_DEBUG_RD: dr_shift <= dr_debug;
                        IR_DEBUG_WR: dr_shift <= dr_debug;
                        default:     dr_shift <= {39'h0, 1'b0};
                    endcase
                end

                SHIFT_DR: begin
                    // Shift operation depends on instruction
                    case (ir_reg)
                        IR_IDCODE:   dr_shift <= {tdi, dr_shift[39:1]};
                        IR_BYPASS:   dr_shift[0] <= tdi;  // 1-bit bypass
                        IR_DEBUG_RD: dr_shift <= {tdi, dr_shift[39:1]};
                        IR_DEBUG_WR: dr_shift <= {tdi, dr_shift[39:1]};
                        default:     dr_shift[0] <= tdi;
                    endcase
                end

                UPDATE_DR: begin
                    // Update DR from shift register
                    case (ir_reg)
                        IR_IDCODE:   dr_idcode <= dr_shift[31:0];
                        IR_BYPASS:   dr_bypass <= dr_shift[0];
                        IR_DEBUG_RD: dr_debug <= dr_shift;
                        IR_DEBUG_WR: dr_debug <= dr_shift;
                    endcase
                end
            endcase
        end
    end

    //=========================================================================
    // TDO Output Mux
    //=========================================================================
    logic tdo_data;

    always_comb begin
        // TDO is enabled during shift states
        tdo_en = (tap_state == SHIFT_DR) || (tap_state == SHIFT_IR);

        // TDO data selection
        if (tap_state == SHIFT_IR) begin
            tdo_data = ir_shift[0];  // Shift out IR LSB
        end else if (tap_state == SHIFT_DR) begin
            case (ir_reg)
                IR_BYPASS:   tdo_data = dr_shift[0];
                default:     tdo_data = dr_shift[0];
            endcase
        end else begin
            tdo_data = 1'b0;
        end
    end

    // TDO output register (to avoid glitches)
    always_ff @(negedge tck or negedge trst_n) begin
        if (!trst_n)
            tdo <= 1'b0;
        else
            tdo <= tdo_data;
    end

    //=========================================================================
    // Clock Domain Crossing: TCK -> sys_clk
    //=========================================================================
    // Use toggle-based CDC for reliable crossing
    logic update_dr_toggle_tck;
    logic update_dr_pulse;

    // Toggle in TCK domain on UPDATE_DR with debug instruction
    // Use explicit bit patterns instead of enum for reliable comparison
    always_ff @(posedge tck or negedge trst_n) begin
        if (!trst_n)
            update_dr_toggle_tck <= 1'b0;
        else if ((tap_state == UPDATE_DR) &&
                 ((ir_reg == 4'b0010) || (ir_reg == 4'b0011)))  // DEBUG_RD or DEBUG_WR
            update_dr_toggle_tck <= ~update_dr_toggle_tck;
    end

    // Synchronize toggle to sys_clk domain (3-stage synchronizer for metastability)
    logic [2:0] update_sync;
    logic update_sync_prev;

    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            update_sync <= 3'b000;
            update_sync_prev <= 1'b0;
        end else begin
            update_sync <= {update_sync[1:0], update_dr_toggle_tck};
            update_sync_prev <= update_sync[2];
        end
    end

    // Detect toggle edge to generate pulse
    assign update_dr_pulse = update_sync[2] ^ update_sync_prev;

    //=========================================================================
    // Debug Interface Logic (sys_clk domain)
    //=========================================================================
    // Latch command info in TCK domain first (before CDC)
    // Capture from dr_shift which has the shifted-in data
    logic        cmd_write_tck;
    logic [7:0]  cmd_addr_tck;
    logic [31:0] cmd_data_tck;

    always_ff @(posedge tck or negedge trst_n) begin
        if (!trst_n) begin
            cmd_write_tck <= 1'b0;
            cmd_addr_tck <= '0;
            cmd_data_tck <= '0;
        end else if ((tap_state == UPDATE_DR) &&
                     ((ir_reg == 4'b0010) || (ir_reg == 4'b0011))) begin  // DEBUG_RD or DEBUG_WR
            cmd_write_tck <= (ir_reg == 4'b0011);  // 1 if DEBUG_WR
            cmd_addr_tck <= dr_shift[39:32];   // Capture from shift register
            cmd_data_tck <= dr_shift[31:0];    // Capture from shift register
        end
    end

    // Synchronize command data to sys_clk (multi-cycle path, stable during transaction)
    logic        dbg_write_cmd;
    logic [7:0]  dbg_addr_cmd;
    logic [31:0] dbg_wdata_cmd;

    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            dbg_write_cmd <= 1'b0;
            dbg_addr_cmd <= '0;
            dbg_wdata_cmd <= '0;
        end else if (update_dr_pulse) begin
            // Capture the stable TCK-domain command values
            dbg_write_cmd <= cmd_write_tck;
            dbg_addr_cmd <= cmd_addr_tck;
            dbg_wdata_cmd <= cmd_data_tck;
        end
    end

    // Debug transaction state machine
    typedef enum logic [1:0] {
        DBG_IDLE,
        DBG_REQ,
        DBG_WAIT,
        DBG_DONE
    } dbg_state_t;

    dbg_state_t dbg_state;

    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            dbg_state <= DBG_IDLE;
            dbg_valid <= 1'b0;
            dbg_write <= 1'b0;
            dbg_addr <= '0;
            dbg_wdata <= '0;
        end else begin
            case (dbg_state)
                DBG_IDLE: begin
                    dbg_valid <= 1'b0;
                    if (update_dr_pulse) begin
                        dbg_state <= DBG_REQ;
                    end
                end

                DBG_REQ: begin
                    dbg_valid <= 1'b1;
                    dbg_write <= dbg_write_cmd;
                    dbg_addr <= dbg_addr_cmd;
                    dbg_wdata <= dbg_wdata_cmd;
                    dbg_state <= DBG_WAIT;
                end

                DBG_WAIT: begin
                    if (dbg_ready) begin
                        dbg_valid <= 1'b0;
                        dbg_state <= DBG_DONE;
                    end
                end

                DBG_DONE: begin
                    dbg_state <= DBG_IDLE;
                end
            endcase
        end
    end

    //=========================================================================
    // Capture read data back to JTAG domain
    //=========================================================================
    // When read completes, latch data for next CAPTURE_DR
    // This stays stable until next read
    logic [31:0] dbg_rdata_latched;

    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n)
            dbg_rdata_latched <= '0;
        else if (dbg_state == DBG_WAIT && dbg_ready && !dbg_write)
            dbg_rdata_latched <= dbg_rdata;
    end

    // Synchronize read data back to TCK domain (multi-cycle path, data is stable)
    // This is safe because dbg_rdata_latched is held stable between transactions
    logic [31:0] dbg_rdata_sync [1:0];

    always_ff @(posedge tck or negedge trst_n) begin
        if (!trst_n) begin
            dbg_rdata_sync[0] <= '0;
            dbg_rdata_sync[1] <= '0;
        end else begin
            dbg_rdata_sync[0] <= dbg_rdata_latched;
            dbg_rdata_sync[1] <= dbg_rdata_sync[0];
        end
    end

    // Update dr_debug with synchronized read data when capturing DR for read
    always_ff @(posedge tck or negedge trst_n) begin
        if (!trst_n)
            dr_debug <= '0;
        else if (tap_state == CAPTURE_DR && ir_reg == 4'b0010)  // DEBUG_RD
            dr_debug <= {8'h00, dbg_rdata_sync[1]};
    end

endmodule
