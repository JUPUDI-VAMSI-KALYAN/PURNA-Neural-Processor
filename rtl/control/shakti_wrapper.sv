//-----------------------------------------------------------------------------
// File: shakti_wrapper.sv
// Description: Shakti RISC-V Wrapper for NPU V0
//              Integrates Shakti C-class core as NPU control processor
//              (Uses stub core for initial development)
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module shakti_wrapper
    import npu_pkg::*;
#(
    parameter int IMEM_SIZE_KB = 64,     // Instruction memory
    parameter int DMEM_SIZE_KB = 64,     // Data memory
    parameter int MMIO_BASE    = 32'h0000_1000
)(
    input  logic                      clk,
    input  logic                      rst_n,

    // Boot control
    input  logic                      boot_valid,
    input  logic [31:0]               boot_addr,

    // NPU command output (directly drives cmd_decoder)
    output logic                      npu_cmd_valid,
    output logic [31:0]               npu_cmd_data,
    input  logic                      npu_cmd_ready,

    // Status inputs (directly from tiles/DMA)
    input  logic [3:0]                tile_done,
    input  logic                      dma_done,
    input  logic                      sync_ack,

    // Instruction memory interface (for firmware load)
    input  logic                      imem_we,
    input  logic [15:0]               imem_addr,
    input  logic [31:0]               imem_wdata,

    // Debug interface
    output logic                      halted,
    output logic [31:0]               pc_out
);

    //=========================================================================
    // Memory Map Constants
    //=========================================================================
    localparam int IMEM_WORDS = IMEM_SIZE_KB * 256;  // 64KB = 16K words
    localparam int DMEM_WORDS = DMEM_SIZE_KB * 256;  // 64KB = 16K words

    // MMIO register offsets
    localparam logic [31:0] REG_CMD      = MMIO_BASE + 32'h00;
    localparam logic [31:0] REG_STATUS   = MMIO_BASE + 32'h04;
    localparam logic [31:0] REG_CTRL     = MMIO_BASE + 32'h08;
    localparam logic [31:0] REG_IRQ_MASK = MMIO_BASE + 32'h0C;
    localparam logic [31:0] REG_IRQ_PEND = MMIO_BASE + 32'h10;
    localparam logic [31:0] REG_TILE_CFG = MMIO_BASE + 32'h14;
    localparam logic [31:0] REG_DMA_ADDR = MMIO_BASE + 32'h18;
    localparam logic [31:0] REG_DMA_LEN  = MMIO_BASE + 32'h1C;

    //=========================================================================
    // Instruction Memory
    //=========================================================================
    logic [31:0] imem [0:IMEM_WORDS-1];

    // External firmware loading
    always_ff @(posedge clk) begin
        if (imem_we) begin
            imem[imem_addr[13:0]] <= imem_wdata;
        end
    end

    //=========================================================================
    // Data Memory
    //=========================================================================
    logic [31:0] dmem [0:DMEM_WORDS-1];

    //=========================================================================
    // MMIO Registers
    //=========================================================================
    logic [31:0] mmio_cmd;
    logic [31:0] mmio_status;
    logic [31:0] mmio_ctrl;
    logic [31:0] mmio_irq_mask;
    logic [31:0] mmio_irq_pend;
    logic [31:0] mmio_tile_cfg;
    logic [31:0] mmio_dma_addr;
    logic [31:0] mmio_dma_len;

    // STATUS register reflects tile/DMA state
    assign mmio_status = {24'b0, dma_done, sync_ack, 2'b0, tile_done};

    //=========================================================================
    // Stub Shakti Core (Simple Fetch-Execute)
    //=========================================================================
    logic [31:0] pc;
    logic [31:0] instruction;
    logic [31:0] mem_addr;
    logic [31:0] mem_wdata;
    logic [31:0] mem_rdata;
    logic        mem_we;
    logic        mem_re;
    logic        execute_en;

    // PC register
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pc <= 32'h0;
            halted <= 1'b1;
            execute_en <= 1'b0;
        end else begin
            if (boot_valid) begin
                pc <= boot_addr;
                halted <= 1'b0;
                execute_en <= 1'b1;
            end else if (!halted && execute_en) begin
                // Simple sequential execution
                pc <= pc + 4;
            end
        end
    end

    assign pc_out = pc;

    // Instruction fetch
    always_comb begin
        if (pc[31:16] == 16'h0000) begin
            // Instruction memory space
            instruction = imem[pc[15:2]];
        end else begin
            instruction = 32'h0000_0013;  // NOP (addi x0, x0, 0)
        end
    end

    //=========================================================================
    // Simple Instruction Decoder (Stub)
    //=========================================================================
    // Decode basic load/store to MMIO region
    logic is_store;
    logic is_load;
    logic is_mmio;

    always_comb begin
        is_store = (instruction[6:0] == 7'b0100011);  // SW
        is_load  = (instruction[6:0] == 7'b0000011);  // LW
        is_mmio  = (mem_addr >= MMIO_BASE) && (mem_addr < (MMIO_BASE + 32'h100));
    end

    //=========================================================================
    // Memory Interface (Simplified)
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mem_we <= 1'b0;
            mem_re <= 1'b0;
            mem_addr <= '0;
            mem_wdata <= '0;
        end else if (!halted && execute_en) begin
            // Simplified: extract immediate and compute address
            if (is_store) begin
                mem_we <= 1'b1;
                mem_addr <= {20'b0, instruction[31:25], instruction[11:7]};  // Simplified immediate
                mem_wdata <= 32'hDEADBEEF;  // Placeholder
            end else if (is_load) begin
                mem_re <= 1'b1;
                mem_addr <= {20'b0, instruction[31:20]};  // Simplified immediate
            end else begin
                mem_we <= 1'b0;
                mem_re <= 1'b0;
            end
        end else begin
            mem_we <= 1'b0;
            mem_re <= 1'b0;
        end
    end

    //=========================================================================
    // MMIO Write Handler
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            npu_cmd_valid <= 1'b0;
            npu_cmd_data <= '0;
            mmio_ctrl <= '0;
            mmio_irq_mask <= '0;
            mmio_tile_cfg <= '0;
            mmio_dma_addr <= '0;
            mmio_dma_len <= '0;
        end else begin
            // Default: clear command valid after handshake
            if (npu_cmd_ready) begin
                npu_cmd_valid <= 1'b0;
            end

            // MMIO writes
            if (mem_we && is_mmio) begin
                case (mem_addr)
                    REG_CMD: begin
                        npu_cmd_data <= mem_wdata;
                        npu_cmd_valid <= 1'b1;
                    end
                    REG_CTRL: begin
                        mmio_ctrl <= mem_wdata;
                        if (mem_wdata[0]) halted <= 1'b1;  // Halt bit
                    end
                    REG_IRQ_MASK: begin
                        mmio_irq_mask <= mem_wdata;
                    end
                    REG_TILE_CFG: begin
                        mmio_tile_cfg <= mem_wdata;
                    end
                    REG_DMA_ADDR: begin
                        mmio_dma_addr <= mem_wdata;
                    end
                    REG_DMA_LEN: begin
                        mmio_dma_len <= mem_wdata;
                    end
                endcase
            end
        end
    end

    //=========================================================================
    // MMIO Read Handler
    //=========================================================================
    always_comb begin
        mem_rdata = 32'h0;
        if (mem_re && is_mmio) begin
            case (mem_addr)
                REG_STATUS:   mem_rdata = mmio_status;
                REG_CTRL:     mem_rdata = mmio_ctrl;
                REG_IRQ_MASK: mem_rdata = mmio_irq_mask;
                REG_IRQ_PEND: mem_rdata = mmio_irq_pend;
                REG_TILE_CFG: mem_rdata = mmio_tile_cfg;
                REG_DMA_ADDR: mem_rdata = mmio_dma_addr;
                REG_DMA_LEN:  mem_rdata = mmio_dma_len;
                default:      mem_rdata = 32'h0;
            endcase
        end else if (mem_re && (mem_addr[31:16] == 16'h0001)) begin
            // Data memory read - Fix width mismatch
            mem_rdata = dmem[mem_addr[15:2]];
        end
    end

    //=========================================================================
    // Interrupt Controller
    //=========================================================================
    logic [7:0] irq_mask;
    logic [7:0] irq_pending;
    logic [3:0] tile_done_prev;
    logic       dma_done_prev;

    assign irq_mask = mmio_irq_mask[7:0];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            irq_pending <= '0;
            tile_done_prev <= '0;
            dma_done_prev <= 1'b0;
        end else begin
            // Track previous values for edge detection
            tile_done_prev <= tile_done;
            dma_done_prev <= dma_done;

            // Set pending on rising edge of done signals
            if (tile_done[0] && !tile_done_prev[0]) irq_pending[0] <= 1'b1;
            if (tile_done[1] && !tile_done_prev[1]) irq_pending[1] <= 1'b1;
            if (tile_done[2] && !tile_done_prev[2]) irq_pending[2] <= 1'b1;
            if (tile_done[3] && !tile_done_prev[3]) irq_pending[3] <= 1'b1;
            if (dma_done && !dma_done_prev) irq_pending[4] <= 1'b1;

            // Clear on read of IRQ_PEND register
            if (mem_re && is_mmio && (mem_addr == REG_IRQ_PEND)) begin
                irq_pending <= '0;
            end
        end
    end

    assign mmio_irq_pend = {24'b0, irq_pending};

    // IRQ active signal (for future core integration)
    wire irq_active = |(irq_pending & irq_mask);

endmodule
