# test_tcm.py
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer


# Simple AXI Master Driver (Lite version for TCM testing)
class AxiMaster:
    def __init__(self, dut, name, clock):
        self.dut = dut
        self.name = name
        self.clock = clock
        
    async def write(self, addr, data):
        """Perform a single write transaction"""
        # Address Phase
        self.dut.s_axi_awvalid.value = 1
        self.dut.s_axi_awaddr.value = addr
        self.dut.s_axi_awid.value = 0
        self.dut.s_axi_awlen.value = 0 # Single beat
        
        # Data Phase
        self.dut.s_axi_wvalid.value = 1
        self.dut.s_axi_wdata.value = data
        self.dut.s_axi_wstrb.value = 0xFF # Full write (assume 64-bit)
        self.dut.s_axi_wlast.value = 1
        
        # Wait for handshakes
        aw_done = False
        w_done = False
        
        while not (aw_done and w_done):
            await RisingEdge(self.clock)
            # Check AW handshake
            if not aw_done and self.dut.s_axi_awvalid.value and self.dut.s_axi_awready.value:
                aw_done = True
                self.dut.s_axi_awvalid.value = 0 # Deassert once accepted
                
            # Check W handshake
            if not w_done and self.dut.s_axi_wvalid.value and self.dut.s_axi_wready.value:
                w_done = True
                self.dut.s_axi_wvalid.value = 0 # Deassert once accepted
        
        # Response Phase
        self.dut.s_axi_bready.value = 1
        await RisingEdge(self.clock)
        while not self.dut.s_axi_bvalid.value:
            await RisingEdge(self.clock)
        self.dut.s_axi_bready.value = 0

    async def read(self, addr):
        """Perform a single read transaction"""
        # Address Phase
        self.dut.s_axi_arvalid.value = 1
        self.dut.s_axi_araddr.value = addr
        self.dut.s_axi_arid.value = 0
        self.dut.s_axi_arlen.value = 0
        
        await RisingEdge(self.clock)
        while not self.dut.s_axi_arready.value:
            await RisingEdge(self.clock)
        self.dut.s_axi_arvalid.value = 0
        
        # Data Phase
        self.dut.s_axi_rready.value = 1
        await RisingEdge(self.clock)
        while not self.dut.s_axi_rvalid.value:
            await RisingEdge(self.clock)
            
        data = self.dut.s_axi_rdata.value
        self.dut.s_axi_rready.value = 0
        return data

@cocotb.test()
async def tcm_basic_rw_test(dut):
    """Test basic Read/Write functionality of TCM"""
    
    # Initialize Clo k
    clock = Clock(dut.clk, 10, units="ns")
    cocotb.start_soon(clock.start())
    
    # Reset
    dut.rst_n.value = 0
    await Timer(20, units="ns")
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    
    axi = AxiMaster(dut, "s_axi", dut.clk)
    
    dut._log.info("Starting TCM Write...")
    test_val1 = 0xDEADBEEFCAFEBABE
    test_addr1 = 0x00000080
    await axi.write(test_addr1, test_val1)
    
    dut._log.info("Starting TCM Read...")
    read_val1 = await axi.read(test_addr1)
    
    dut._log.info(f"Wrote: {hex(test_val1)}, Read: {hex(read_val1)}")
    
    assert read_val1 == test_val1, f"Mismatch! Expected {hex(test_val1)}, got {hex(read_val1)}"
    dut._log.info("Test Passed!")
