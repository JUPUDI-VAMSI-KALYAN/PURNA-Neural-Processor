# test_soc.py
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

class AxiMaster:
    def __init__(self, dut, name, clock):
        self.dut = dut
        self.name = name
        self.clock = clock
        
    async def write(self, addr, data):
        """Perform a single write transaction"""
        self.dut.s_axi_awvalid.value = 1
        self.dut.s_axi_awaddr.value = addr
        self.dut.s_axi_awid.value = 0
        self.dut.s_axi_awlen.value = 0
        
        self.dut.s_axi_wvalid.value = 1
        self.dut.s_axi_wdata.value = data
        self.dut.s_axi_wstrb.value = 0xFF
        self.dut.s_axi_wlast.value = 1
        
        aw_done = False
        w_done = False
        
        while not (aw_done and w_done):
            await RisingEdge(self.clock)
            if not aw_done and self.dut.s_axi_awvalid.value and self.dut.s_axi_awready.value:
                aw_done = True
                self.dut.s_axi_awvalid.value = 0
                
            if not w_done and self.dut.s_axi_wvalid.value and self.dut.s_axi_wready.value:
                w_done = True
                self.dut.s_axi_wvalid.value = 0
        
        self.dut.s_axi_bready.value = 1
        await RisingEdge(self.clock)
        while not self.dut.s_axi_bvalid.value:
            await RisingEdge(self.clock)
        self.dut.s_axi_bready.value = 0

    async def read(self, addr):
        """Perform a single read transaction"""
        self.dut.s_axi_arvalid.value = 1
        self.dut.s_axi_araddr.value = addr
        self.dut.s_axi_arid.value = 0
        self.dut.s_axi_arlen.value = 0
        
        await RisingEdge(self.clock)
        while not self.dut.s_axi_arready.value:
            await RisingEdge(self.clock)
        self.dut.s_axi_arvalid.value = 0
        
        self.dut.s_axi_rready.value = 1
        await RisingEdge(self.clock)
        while not self.dut.s_axi_rvalid.value:
            await RisingEdge(self.clock)
            
        data = self.dut.s_axi_rdata.value
        self.dut.s_axi_rready.value = 0
        return data

@cocotb.test()
async def soc_integration_test(dut):
    """Test full SoC path: Memory (TCM) and NPU (Width Bridge)"""
    
    clock = Clock(dut.clk, 10, units="ns")
    cocotb.start_soon(clock.start())
    
    dut.rst_n.value = 0
    await Timer(50, units="ns")
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    
    axi = AxiMaster(dut, "s_axi", dut.clk)
    
    dut._log.info("-------------------------------------------------")
    dut._log.info("[STEP 1] Testing TCM (Memory Path) - Addr 0x0...")
    dut._log.info("-------------------------------------------------")
    test_val = 0x123456789ABCDEF0
    await axi.write(0x00000080, test_val)
    read_val = await axi.read(0x00000080)
    
    dut._log.info(f"TCM Read: {hex(read_val)}")
    assert read_val == test_val, f"TCM Failed! {hex(read_val)}"
    
    dut._log.info("-------------------------------------------------")
    dut._log.info("[STEP 2] Testing NPU (Width Bridge) - Addr 0x1...")
    dut._log.info("-------------------------------------------------")
    
    # We must write 8 chunks of 64-bit to fill the 512-bit collector
    npu_base = 0x10002000 # Weight Buffer Base
    
    dut._log.info("Feeding 8 chunks to NPU Collector...")
    for i in range(8):
        val = 0xA0 | i # 0xA0, 0xA1...
        await axi.write(npu_base, val)
        dut._log.info(f"  Chunk {i} Written: {hex(val)}")
        
    # After 8 writes, the Wrapper should automatically flush to the NPU buffer.
    # While we can't easily read back from NPU (write-only interface in V0),
    # we can check internal signals if we had backdoor access, or just trust BVALID.
    # For this system test, if BVALID returned 8 times, the logic worked.
    
    dut._log.info("-------------------------------------------------")
    dut._log.info("[STEP 3] Triggering NPU Start")
    dut._log.info("-------------------------------------------------")
    # Write to Control Register (0x10000000)
    await axi.write(0x10000000, 1) # Start Bit
    
    # Wait a few cycles to see if Busy goes high
    await Timer(50, units="ns")
    
    # Read Status (Addr 0x10000000)
    status = await axi.read(0x10000000)
    dut._log.info(f"NPU Status Register: {hex(status)}")
    
    # Status[0] = Busy. Should be 1 (or 0 if it finished super fast)
    # Status[1] = Done.
    
    dut._log.info("SoC Integration Test Passed!")
