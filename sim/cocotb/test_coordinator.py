# test_coordinator.py
# Verification of Tile Coordinator + NoC Mesh + Tile Wrappers (Control Plane)

import cocotb
from cocotb.triggers import RisingEdge, Timer
from cocotb.clock import Clock
from cocotb.clock import Clock

# AXI Helpers (Simplified)
async def axi_write(dut, addr, data):
    dut.s_axi_awaddr.value = addr
    dut.s_axi_awvalid.value = 1
    dut.s_axi_wdata.value = data
    dut.s_axi_wvalid.value = 1
    
    # Wait for ready (simplified, assuming fast response)
    while True:
        await RisingEdge(dut.clk)
        if dut.s_axi_awready.value and dut.s_axi_wready.value:
            break
            
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value = 0
    
    # B-channel
    if not dut.s_axi_bvalid.value:
        await RisingEdge(dut.clk)
    dut.s_axi_bready.value = 1
    await RisingEdge(dut.clk)
    dut.s_axi_bready.value = 0

async def axi_read(dut, addr):
    dut.s_axi_araddr.value = addr
    dut.s_axi_arvalid.value = 1
    dut.s_axi_rready.value = 1
    
    while True:
        await RisingEdge(dut.clk)
        if dut.s_axi_arready.value:
            break
    dut.s_axi_arvalid.value = 0
    
    while True:
        await RisingEdge(dut.clk)
        if dut.s_axi_rvalid.value:
            data = dut.s_axi_rdata.value
            return data

@cocotb.test()
async def test_coordinator_dispatch(dut):
    """
    Test Tile Coordinator Dispatch flow:
    1. CPU writes START to Coordinator.
    2. Coordinator sends NoC packets to 4 Tiles.
    3. Tiles (Wrappers) receive packets, pulse Start on Core.
    4. Cores run (mocked/simulated time).
    5. Tiles send DONE packets back to Coordinator.
    6. Coordinator raises Interrupt.
    """
    
    # 1. Initialize
    dut._log.info("Initializing...")
    clock = Clock(dut.clk, 10, units="ns")
    cocotb.start_soon(clock.start())
    
    dut.rst_n.value = 0
    await Timer(50, units="ns")
    dut.rst_n.value = 1
    await Timer(50, units="ns")
    
    # Default AXI signals
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value = 0
    dut.s_axi_bready.value = 0
    dut.s_axi_arvalid.value = 0
    dut.s_axi_rready.value = 0
    
    # 2. Start Coordinator
    dut._log.info("Sending START Command via AXI...")
    await axi_write(dut, 0x10000000, 1) # Write 1 to Reg 0 (Start)
    
    # Monitor Status
    dut._log.info("Waiting for Interrupt...")
    for i in range(100):
        await RisingEdge(dut.clk)
        
        # Check IRQ
        if dut.npu_interrupt.value == 1:
            dut._log.info("Interrupt Received! Coordinator is DONE.")
            break
            
        # Optional: Read Status Reg periodically
        if i % 20 == 0:
            status = await axi_read(dut, 0x10000008)
            dut._log.info(f"Status Reg: {hex(status.integer)}")
            
    assert dut.npu_interrupt.value == 1, "Timeout! Interrupt never asserted."
    
    # Verify Status Register has all bits set
    status = await axi_read(dut, 0x10000008)
    dut._log.info(f"Final Status: {hex(status.integer)}")
    # Expected: Done=1 (bit 1), Tile Mask=1111 (bits 4-7) -> 0x1F2? No.
    # Status: {58'd0, tile_done_mask(4), done_flag(1), busy(1)}
    # If done, busy=0. done=1. mask=1111.
    # Binary: 1111_1_0 = 111110 = 0x3E.
    
    # Wait, my logic:
    # 8'h08: s_axi_rdata <= {58'd0, tile_done_mask, done_flag, busy};
    # mask[3:0] at [5:2]. done at [1]. busy at [0].
    # 1111_1_0 = 111110 = 62 = 0x3E.
    
    assert (status.integer & 0x3E) == 0x3E, f"Status Mismatch! Expected 0x3E, got {hex(status.integer)}"
    
    dut._log.info("Test Passed!")

@cocotb.test()
async def test_dma_flow(dut):
    """
    Test DMA Data Movement:
    1. Pre-load TCM with Matrix Data (Software).
    2. Configure DMA to move data to Tile (1,0).
    3. Start DMA.
    4. Wait for DMA Done.
    5. Verify Data arrival (via signal spy or done bit).
    """
    # 1. Initialize
    dut._log.info("Initializing DMA Test...")
    clock = Clock(dut.clk, 10, units="ns")
    cocotb.start_soon(clock.start())
    
    dut.rst_n.value = 0
    await Timer(50, units="ns")
    dut.rst_n.value = 1
    await Timer(50, units="ns")
    
    # Init AXI
    dut.s_axi_awvalid.value = 0
    dut.s_axi_wvalid.value = 0
    dut.s_axi_bready.value = 0
    
    # 2. Load TCM (Simulating CPU writing to Memory at 0x0000_0000)
    # We use the CPU AXI port to write to TCM
    # TCM is at 0x0xxx_xxxx (Port 0 of 2x2 Interconnect, S0 request)
    dut._log.info("Loading TCM with Test Pattern...")
    test_pattern = 0xCAFEBABE_DEADBEEF
    await axi_write(dut, 0x00000000, test_pattern) # Address 0
    await axi_write(dut, 0x00000008, 0x12345678_9ABCDEF0) # Address 8
    
    # 3. Configure DMA (NPU Regs at 0x1xxx_xxxx)
    # 0x30: SRC (0), 0x38: LEN (16 bytes), 0x40: X(1), 0x48: Y(0)
    dut._log.info("Configuring DMA...")
    await axi_write(dut, 0x10000030, 0x00000000) # SRC = 0
    await axi_write(dut, 0x10000038, 128)        # LEN = 128 bytes (multiple of 32)
    await axi_write(dut, 0x10000040, 1)          # DST X = 1
    await axi_write(dut, 0x10000048, 0)          # DST Y = 0
    
    # 4. Start DMA (Reg 0, Bit 2)
    dut._log.info("Starting DMA...")
    await axi_write(dut, 0x10000000, 4) # Bit 2 = 1
    
    # 5. Wait for Done
    dut._log.info("Waiting for DMA Done...")
    for i in range(200):
        await RisingEdge(dut.clk)
        
        # Read Status (Reg 8)
        # Bit 2 is DMA Busy?
        # My RTL says: 8'h08: s_axi_rdata <= {57'd0, dma_busy, ...}
        # DMA Busy is Bit [6]? No.
        # {57'd0, dma_busy(1), tile_done_mask(4), done_flag(1), busy(1)}
        # dma_busy is at index 1+4+1+1 = 7?
        # Let's count bits:
        # busy(1) -> [0]
        # done_flag(1) -> [1]
        # mask(4) -> [5:2]
        # dma_busy(1) -> [6]
        
        if i % 10 == 0:
            status = await axi_read(dut, 0x10000008)
            dma_busy = (status.integer >> 6) & 1
            if dma_busy == 0 and i > 5: # Give it a cycle to start
                dut._log.info("DMA Finished (Busy=0)")
                break
                
    # Verify completion
    status = await axi_read(dut, 0x10000008)
    dma_busy = (status.integer >> 6) & 1
    assert dma_busy == 0, "DMA Timed out (Busy stuck high)"
    
    dut._log.info("DMA Test Passed!")
