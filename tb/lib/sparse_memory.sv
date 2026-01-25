//-----------------------------------------------------------------------------
// File: sparse_memory.sv
// Description: Sparse Memory Model for System Simulation
//              Simulates a large physical memory (e.g. 4GB LPDDR5X) using
//              a SystemVerilog associative array to save simulation memory.
//              Provides backdoor access methods for loading/checking data.
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module sparse_memory #(
    parameter int DATA_WIDTH = 512,  // AXI Data Width
    parameter int ADDR_WIDTH = 40    // AXI Address Width
)(
    input  logic                    clk,
    input  logic                    rst_n,

    // AXI4 Slave Interface (Simplified Writer/Reader)
    input  logic                    awvalid,
    input  logic [ADDR_WIDTH-1:0]   awaddr,
    input  logic [7:0]              awlen,
    output logic                    awready,

    input  logic                    wvalid,
    input  logic [DATA_WIDTH-1:0]   wdata,
    input  logic                    wlast,
    output logic                    wready,
    
    output logic                    bvalid,
    input  logic                    bready,

    input  logic                    arvalid,
    input  logic [ADDR_WIDTH-1:0]   araddr,
    input  logic [7:0]              arlen,
    output logic                    arready,

    output logic                    rvalid,
    output logic [DATA_WIDTH-1:0]   rdata,
    output logic                    rlast,
    input  logic                    rready
);

    // Storage: Associative Array (Key: Byte Address, Value: Byte)
    // Using byte-granularity for flexibility, though slower than word-granularity.
    logic [7:0] mem [longint];

    // Internal State for Burst Handling
    logic [ADDR_WIDTH-1:0] current_wr_addr;
    logic [7:0]            wr_count;
    logic [7:0]            wr_len;
    logic                  wr_active;

    logic [ADDR_WIDTH-1:0] current_rd_addr;
    logic [7:0]            rd_count;
    logic [7:0]            rd_len;
    logic                  rd_active;
    
    //-------------------------------------------------------------------------
    // Backdoor Methods (DPI-C style access)
    //-------------------------------------------------------------------------
    function automatic void write_byte(input longint addr, input logic [7:0] data);
        mem[addr] = data;
    endfunction

    function automatic logic [7:0] read_byte(input longint addr);
        if (mem.exists(addr)) begin
            return mem[addr];
        end else begin
            return 8'h00; // Uninitialized/Zero
        end
    endfunction
    
    function automatic void load_file(input string filename, input longint base_addr);
        int fd;
        logic [7:0] byte_in;
        longint addr;
        int status;
        
        fd = $fopen(filename, "rb");
        if (fd == 0) begin
            $display("[MEM] Error: Could not open file %s", filename);
            return;
        end
        
        addr = base_addr;
        status = $fread(byte_in, fd);
        while (status != 0) begin
            mem[addr] = byte_in;
            addr++;
            status = $fread(byte_in, fd);
        end
        $fclose(fd);
        $display("[MEM] Loaded %0d bytes from %s to 0x%h", addr-base_addr, filename, base_addr);
    endfunction

    //-------------------------------------------------------------------------
    // AXI Write Channel
    //-------------------------------------------------------------------------
    assign awready = !wr_active;
    assign wready  = wr_active;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_active <= 0;
            bvalid <= 0;
        end else begin
            // Address Phase
            if (awvalid && awready) begin
                wr_active <= 1;
                current_wr_addr <= awaddr;
                wr_len <= awlen;
                wr_count <= 0;
            end
            
            // Data Phase
            if (wvalid && wready) begin
                // Write data to sparse array (Byte loops)
                for (int i=0; i<(DATA_WIDTH/8); i++) begin
                    mem[current_wr_addr + i] = wdata[i*8 +: 8];
                end
                
                current_wr_addr <= current_wr_addr + (DATA_WIDTH/8);
                wr_count <= wr_count + 1;
                
                if (wlast || (wr_count == wr_len)) begin
                    wr_active <= 0;
                    bvalid <= 1;
                end
            end
            
            // Response Latch
            if (bvalid && bready) begin
                bvalid <= 0;
            end
        end
    end

    //-------------------------------------------------------------------------
    // AXI Read Channel
    //-------------------------------------------------------------------------
    assign arready = !rd_active;
    
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_active <= 0;
            rvalid <= 0;
        end else begin
            // Address Phase
            if (arvalid && arready) begin
                rd_active <= 1;
                current_rd_addr <= araddr;
                rd_len <= arlen;
                rd_count <= 0;
            end
            
            // Data Phase
            if (rd_active && !rvalid) begin
                rvalid <= 1;
                // Construct read word
                for (int i=0; i<(DATA_WIDTH/8); i++) begin
                    if (mem.exists(current_rd_addr + i))
                        rdata[i*8 +: 8] <= mem[current_rd_addr + i];
                    else
                        rdata[i*8 +: 8] <= 8'h00;
                end
                rlast <= (rd_count == rd_len);
                
                current_rd_addr <= current_rd_addr + (DATA_WIDTH/8);
                rd_count <= rd_count + 1;
            end
            
            // Handshake
            if (rvalid && rready) begin
                if (rlast) begin
                    rd_active <= 0;
                    rvalid <= 0;
                end else begin
                    // Trigger next beat
                    // For simplicity in this model, one beat per cycle if ready
                    // Re-arming for next cycle (pipelined) logic would be here
                    // Current simplified flow: wait for ready effectively bubbles one cycle
                     rvalid <= 0; // Force fetching new data next cycle
                end
            end
        end
    end

endmodule
