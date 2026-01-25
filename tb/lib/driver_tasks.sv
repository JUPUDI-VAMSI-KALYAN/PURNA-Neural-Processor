//-----------------------------------------------------------------------------
// File: driver_tasks.sv
// Description: Driver Tasks and Interface for NPU System Verification
//              Provides helper tasks to mimic Firmware behavior:
//              - Writing/Reading Control Registers
//              - Checking DRAM contents
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

interface npu_driver_if (
    input logic clk,
    input logic rst_n
);
    // AXI-Lite Master Signals (to NPU Slave)
    logic        awvalid;
    logic [31:0] awaddr;
    logic        awready;
    logic        wvalid;
    logic [31:0] wdata;
    logic        wready;
    logic        bvalid;
    logic        bready;
    
    logic        arvalid;
    logic [31:0] araddr;
    logic        arready;
    logic        rvalid;
    logic [31:0] rdata;
    logic        rready;

    //-------------------------------------------------------------------------
    // Task: Write Register (AXI-Lite)
    //-------------------------------------------------------------------------
    task automatic reg_write(input logic [31:0] addr, input logic [31:0] data);
        // Address Phase
        awvalid <= 1;
        awaddr  <= addr;
        wvalid  <= 1;
        wdata   <= data;
        bready  <= 1;
        
        // Wait for handshake
        fork
            begin : wait_aw
                wait(awready);
                @(posedge clk);
                awvalid <= 0;
            end
            begin : wait_w
                wait(wready);
                @(posedge clk);
                wvalid <= 0;
            end
        join
        
        // Response Phase
        wait(bvalid);
        @(posedge clk);
        bready <= 0;
        
        $display("[DRV] Write Reg: Addr=0x%h Data=0x%h", addr, data);
    endtask

    //-------------------------------------------------------------------------
    // Task: Read Register (AXI-Lite)
    //-------------------------------------------------------------------------
    task automatic reg_read(input logic [31:0] addr, output logic [31:0] data);
        // Address Phase
        arvalid <= 1;
        araddr  <= addr;
        rready  <= 1;
        
        wait(arready);
        @(posedge clk);
        arvalid <= 0;
        
        // Data Phase
        wait(rvalid);
        data = rdata;
        @(posedge clk);
        rready <= 0;
        
        $display("[DRV] Read Reg:  Addr=0x%h Data=0x%h", addr, data);
    endtask

    //-------------------------------------------------------------------------
    // Task: Program Layer
    // Encodes layer_desc_t into register writes
    //-------------------------------------------------------------------------
    // Note: This relies on how the firmware packer works. 
    // Ideally we would map the struct to an address range.
    // For this simulation, we'll assume a "Command Packet" mechanism or 
    // writing to a specific SRAM region that the sequencer reads.
    
    // Simplification for V0: The Sequencer reads descriptors from *DRAM* (Ring Buffer).
    // So the driver task should actually write to SPARSE MEMORY, not Registers.
    // The Registers are just to say "New Descriptor Available at Pointer X".
    
endinterface
