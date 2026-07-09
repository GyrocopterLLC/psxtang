from cocotb.triggers import RisingEdge, ClockCycles, Timer
from random import getrandbits, randint

'''
vram_HADDR  : input
vram_HTRANS : input
vram_HWRITE : input
vram_HSIZE  : input
vram_HBURST : input
vram_HWSTRB : input
vram_HWDATA : input
vram_HRDATA : output
vram_HREADY : output
vram_HRESP  : output
'''

class ahb_mem_model:
    def __init__(self, randomize = False):
        self.quit_now = False
        self.slow_timing = 15
        self.first_time = True # write all the vram on the first read
        self.data = [getrandbits(64) for _ in range(2**20)] if randomize else [0xFFFFFFFFFFFFFFFF for _ in range(2**20)]

        self.bytes_written = 0

    def dump_ram(self, filename):
        with open(filename, 'w') as fil:
            i = 0
            while i < len(self.data):
                fil.write(f"{8*i:08X}: ")
                for j in range(2):
                    fil.write(f"{self.data[i+j]:016X}, ")
                fil.write('\n')
                i = i + 2

    def destroy(self):
        self.quit_now = True 

    async def run(self, dut):
        ready = False
        dut.vram_HREADY.value = 0

        read_addr = None
        write_addr = None
        write_wait = None
        read_wait = None
        while not self.quit_now:

            last_ready = ready
            # process reads/writes from previous cycles
            if read_wait is not None:
                if read_wait == 0:
                    ready = True
                    dut.vram_HRDATA.value = self.data[read_addr // 8]
                    read_wait = None
                else:
                    read_wait = read_wait - 1
            if write_wait is not None:
                if write_wait == 0:
                    ready = True
                    newval = dut.vram_HWDATA.value.to_unsigned()
                    hwstrb = dut.vram_HWSTRB.value.to_unsigned()
                    if hwstrb == 0xFF:
                        self.data[write_addr // 8] = newval
                        self.bytes_written += 8
                    else:
                        memval = self.data[write_addr // 8]
                        mask = 0
                        for bb in range(8):
                            self.bytes_written += 1
                            if hwstrb & (1 << bb) != 0:
                                mask = mask + (0xFF << (8*bb))
                        
                        antimask = (~mask) & 0xFFFFFFFFFFFFFFFF
                        memval = (memval & antimask) + (mask & newval)
                        self.data[write_addr // 8] = memval
                    write_wait = None
                else:
                    write_wait = write_wait - 1
            if read_wait is None and write_wait is None:
                ready = True

            if last_ready:
                if dut.vram_HTRANS.value != 0:
                    new_addr = dut.vram_HADDR.value.to_unsigned()
                    if dut.vram_HWRITE.value == 1:
                        # write transaction
                        write_addr = new_addr
                        ready = False
                        write_wait = randint(7,13)
                        # will wait 7 to 13 cycles, then perform write
                    else:
                        # read transaction
                        if (read_addr is not None) and ((read_addr & 0xFFFFFFF0) == (new_addr & 0xFFFFFFF0)):
                            # fast read - already have these 64 bits in our latest 128 bit buffer
                            read_addr = new_addr
                            dut.vram_HRDATA.value = self.data[read_addr // 8]
                            read_wait = None
                            # read_wait = 0
                            ready = True
                        else:
                            read_addr = new_addr
                            read_wait = randint(20,25)
                            ready = False

            dut.vram_HREADY.value = 1 if ready else 0
            await RisingEdge(dut.clk2x)

'''
    async def run(self, dut):
        dut.vram_HREADY.value = 1
        last_addr = 0xFFFFFFFF
        await RisingEdge(dut.clk2x)
        while not self.quit_now:
            if dut.vram_HTRANS.value != 0:
                if dut.vram_HWRITE.value == 1:
                    # write transaction
                    new_addr = dut.vram_HADDR.value.to_unsigned()
                    dut.vram_HREADY.value = 0
                    # dut._log.info(f"Write to {new_addr:08X}")
                    await RisingEdge(dut.clk2x)
                    # TODO: use byte enables
                    newval = dut.vram_HWDATA.value.to_unsigned()
                    hwstrb = dut.vram_HWSTRB.value.to_unsigned()
                    
                    if hwstrb != 0xFF:
                        memval = self.data[new_addr // 8]
                        # dut._log.info(f"Write to {new_addr:08X}: val: {newval:016X}, strb: {hwstrb:02X}")
                        mask = 0
                        for bb in range(8):
                            if hwstrb & (1 << bb) != 0:
                                mask = mask + (0xFF << (8*bb))
                        antimask = (~mask) & 0xFFFFFFFFFFFFFFFF
                        memval = (memval & antimask) + (mask & newval)
                        # dut._log.info(f"Mask is {mask:016X}, antimask is {antimask:016X}")
                        # dut._log.info(f"New memory value is {memval:016X}")

                        self.data[new_addr // 8] = memval
                    else:
                        self.data[new_addr // 8] = newval
                    # dut._log.info(f"New value is {datamem[new_addr // 8]:016X}")
                    await ClockCycles(dut.clk2x, randint(7,13))
                    dut.vram_HREADY.value = 1
                    # await RisingEdge(dut.clk2x)
                else:
                    new_addr = dut.vram_HADDR.value.to_unsigned()
                    # read transaction
                    if (last_addr & 0xFFFFFFF0) == (new_addr & 0xFFFFFFF0):
                        # cached result
                        await RisingEdge(dut.clk2x)
                        dut.vram_HREADY.value = 1
                        dut.vram_HRDATA.value = self.data[new_addr // 8]
                    else:
                        # new read needed
                        dut.vram_HREADY.value = 0
                        await ClockCycles(dut.clk2x, randint(20,25))
                        dut.vram_HREADY.value = 1
                        dut.vram_HRDATA.value = self.data[new_addr // 8]
                    last_addr = new_addr
                    # await RisingEdge(dut.clk2x)
            else:
                # await First(RisingEdge(dut.clk2x), ValueChange(dut.HTRANS))
                await RisingEdge(dut.clk2x)
'''
