# test_noc.py
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer

class NocDriver:
    def __init__(self, dut, tile_idx, clock):
        self.dut = dut
        self.idx = tile_idx
        self.clock = clock
        
    async def send_flit(self, dest_x, dest_y, payload):
        """Send a single flit from this tile"""
        # Read current valid vector
        current_valid = self.dut.tile_rx_valid.value.integer
        # Set bit
        new_valid = current_valid | (1 << self.idx)
        self.dut.tile_rx_valid.value = new_valid
        
        # Flit construction logic
        src_x = (self.idx % 2)
        src_y = (self.idx // 2)
        
        val = 0
        val = (val << 4) | src_x
        val = (val << 4) | src_y
        val = (val << 4) | dest_x
        val = (val << 4) | dest_y
        val = (val << 2) | 0 # NOC_DATA type
        val = (val << 238) | (payload & ((1<<238)-1))
        
        # For flit array, we can't index either if it's packed.
        # But we can try assuming Verilator exposes it as a list if flattened? 
        # Actually, if it's packed, it's one giant integer.
        # tile_rx_flit is 4 * 256 bits = 1024 bits.
        # We need to Shift and Mask.
        
        # Read current huge flit vector
        current_flits = self.dut.tile_rx_flit.value
        # If it's 0 (initial), it might be int. If x, BinaryValue.
        # Safest to assume 0 initially or handle existing.
        
        # Wait, Verilator with --public-flat-rw might flatten 1D arrays of structs? 
        # The error said "Packed objects, either arrays OR structs".
        # Let's try writing the specific slice manually using BinaryValue logic or simple bitwise if it acts as Int.
        
        # Construct the full 1024-bit value? That's heavy.
        # Strategy: Co-operative multitasking might race if multiple drivers? No, serialized here.
        # But just setting self index is safer.
        
        # Workaround: Use the fact that logic [3:0] is small.
        # For flits, logic [255:0] flit [4].
        # If declared as `input noc_flit_t tile_rx_flit [4]`, it is UNPACKED in SV usually, unless `packed` keyword used on array dimension.
        # My code: `input noc_flit_t tile_rx_flit [4]` -> Unpacked array of Packed Structs.
        # Cocotb handles Unpacked Arrays as lists.
        # Cocotb handles Packed Arrays as integers.
        # The error said "Packed objects...". So maybe it IS accessible if I didn't get the error on flit line yet?
        # The error was on `tile_rx_valid[self.idx]`. `tile_rx_valid` is `logic [3:0]`. That is PACKED.
        
        # So `tile_rx_valid` MUST be treated as integer.
        # `tile_rx_flit` is Unpacked Array of Packed Structs. It SHOULD be indexable!
        # Let's try indexing flit, but fix valid.
        
        self.dut.tile_rx_flit[self.idx].value = val
        
        while True:
            await RisingEdge(self.clock)
            # check ready bit
            ready_vec = self.dut.tile_rx_ready.value.integer
            if (ready_vec >> self.idx) & 1:
                # Clear valid bit
                curr = self.dut.tile_rx_valid.value.integer
                self.dut.tile_rx_valid.value = curr & ~(1 << self.idx)
                break

@cocotb.test()
async def noc_basic_test(dut):
    """Test 2x2 NoC Packet Routing"""
    
    clock = Clock(dut.clk, 1, units="ns")
    cocotb.start_soon(clock.start())
    
    dut.rst_n.value = 0
    # Init inputs
    dut.tile_rx_valid.value = 0
    dut.tile_tx_ready.value = 0xF # Always ready to accept
    
    await Timer(10, units="ns")
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    
    driver0 = NocDriver(dut, 0, dut.clk) # Tile 0 (0,0)
    
    dut._log.info("Sending Packet from (0,0) -> (1,1)...")
    payload = 0xDEADBEEF
    
    # Launch packet
    cocotb.start_soon(driver0.send_flit(1, 1, payload))
    
    # Monitor All Tiles to see where packet goes
    for i in range(100):
        await RisingEdge(dut.clk)
        val_vec = int(dut.tile_tx_valid.value)
        
        # Check Tile 0 (Should be 0, it sent it)
        # Check Tile 1 (Intermediate Hop? No, it passes through ROUTER 1, does it come out to Tile 1? NO!)
        # Wait, proper understanding of Mesh:
        # A packet (0,0)->(1,1) travels:
        # 1. R00 (Local In) -> R00 (East Out)
        # 2. Link -> R10 (West In)
        # 3. R10 (West In) -> R10 (South Out)  [It does NOT exit to Tile 1!]
        # 4. Link -> R11 (North In)
        # 5. R11 (North In) -> R11 (Local Out) -> Tile 3 Rx
        
        # So monitoring `dut.tile_tx_valid[1]` (Tile 1 Local Out) is useless if correct.
        # But monitoring `dut.tile_tx_valid[3]` is correct.
        
        # If it failed, it's stuck inside the routers/links.
        
        # We need to spy on internal router signals using hierarchical handles.
        # dut.u_r00.tx_valid... 
        
        # Let's print the status of the "Network Valid" state if possible, or just wait longer? 100 cycles is plenty.
        
        # Maybe reset is the issue?
        
        if (val_vec >> 3) & 1:
            flit_obj = dut.tile_tx_flit[3].value
            flit = int(flit_obj)
            dut._log.info(f"Received at Tile 3: {hex(flit)}")
            # Extract Payload (LSB 238 bits)
            recv_payload = flit & ((1<<238)-1)
            assert recv_payload == payload, f"Payload Mismatch! {hex(recv_payload)}"
            dut._log.info("Test Passed!")
            return
            
        if (val_vec >> 1) & 1:
             dut._log.info("Packet incorrectly routed to Tile 1!")
        if (val_vec >> 2) & 1:
             dut._log.info("Packet incorrectly routed to Tile 2!")
        if (val_vec >> 0) & 1:
             dut._log.info("Packet loopback to Tile 0!")

    assert False, "Packet Timeout! Never reached Tile 3."
