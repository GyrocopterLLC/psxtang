import numpy as np
import struct

class sdram_model:
    def __init__(self, bios_size = 512*1024, ram_size = 2048*1024):
        self.quit_now = False
        self.bios_size = bios_size
        self.ram_size = ram_size
        self.bios = np.zeros((bios_size,),dtype=np.uint8) # 512 K of BIOS as bytes
        self.ram = np.zeros((ram_size,),dtype=np.uint8) # 2 Meg of RAM as bytes

    def load_bios(self, filename):
        with open(filename, 'rb') as fil:
            fileContent = fil.read()
            assert len(fileContent) <= self.bios_size, "Bios file larger than bios size"

            endpos = len(fileContent)
            self.bios[:endpos] = np.frombuffer(fileContent, np.uint8)

    def load_ram(self, filename, load_len = None):
        with open(filename, 'rb') as fil:
            fileContent = fil.read()
            if load_len is not None:
                assert len(fileContent) >= load_len, "Requested size larger than file size"
            assert len(fileContent) <= self.ram_size, "Ram file larger than ram size"

            if load_len is not None:
                endpos = load_len
            else:
                endpos = len(fileContent)
                load_len =len(fileContent)
            self.ram[:endpos] = np.frombuffer(fileContent[:load_len], np.uint8)

    def load_exe(self, filename, offset):
        with open(filename, 'rb') as fil:
            fileContent = fil.read()[0x800:] # trim the exe header placed by psn00bsdk

            assert (len(fileContent) + offset) <= self.ram_size, "Exe content larger than ram size"

            startpos = offset
            endpos = offset + len(fileContent)
            self.ram[startpos:endpos] = np.frombuffer(fileContent, np.uint8)

    def get_mem(self, addr):

        if addr < 0x800000: # RAM
            return self.ram[addr:addr+4].view(np.uint32)[0].item()
        elif addr >= 0x800000 and addr < 0x880000:
            biosaddr = addr - 0x800000
            return self.bios[biosaddr:biosaddr+4].view(np.uint32)[0].item()
        else:
            return None


    def set_mem(self, addr, data, mask) -> bool:
        if addr < 0x800000: # ram
            prev_data = self.ram[addr:addr+4]
            new_data = np.frombuffer(struct.pack('<I',data),np.uint8)
            mask_list = np.unpackbits(np.array([mask],dtype=np.uint8),bitorder='little').astype(bool)
            masked_new_data = np.where(mask_list[0:4], new_data, prev_data)
            self.ram[addr:addr+4] = masked_new_data
            return True
        else:
            return False

    def set_bios(self, biosaddr, data) -> bool:
        # used only for debugging purposes. bios shouldn't be modified...usually.
        if biosaddr < 0x080000: # 512k bios
            new_data = np.frombuffer(struct.pack('<I', data), np.uint8)
            self.bios[biosaddr:biosaddr+4] = new_data
            return True
        else:
            return False

    def dump_ram(self, filename):
        with open(filename, 'w') as fil:
            i = 0
            while i < len(self.ram):
                fil.write(f"{i:08X}: ")
                for j in range(15):
                    fil.write(f"{self.ram[i+j].item():02X}, ")
                fil.write(f"{self.ram[i+15].item():02X}")
                fil.write('\n')
                i = i + 16

    def dump_ram_binary(self, filename):
        with open(filename, 'wb') as fil:
            fil.write(self.ram.tobytes())

    def destroy(self):
        self.quit_now = True

    # def start(self, dut):
    #     cocotb.start_soon(self.cache_read_clk3x(dut))
    #     cocotb.start_soon(self.memory_listener(dut))

    # async def cache_read_clk3x(self, dut):
    #     while not self.quit_now:
    #         await RisingEdge(dut.clk3x)
    #         if dut.ram_ena.value == 1 and dut.ram_cache.value == 1:
    #             addr = dut.ram_Adr.value.to_unsigned() & 0xFFFFFFF0
    #             dut.cache_addr.value = (dut.ram_Adr.value.to_unsigned() >> 4) & 0xFF
    #             await ClockCycles(dut.clk3x, 8)
    #             for i in range(4):
    #                 dut.cache_data.value = self.get_mem(addr + 4*i)
    #                 dut.cache_wr.value = 1<<i
    #                 await RisingEdge(dut.clk3x)
    #                 dut.cache_wr.value = 0
    #                 await RisingEdge(dut.clk3x)

    # async def memory_listener(self, dut):
    #     cocotb.start_soon(self.cache_read_clk3x(dut))
    #     # first_print = False
    #     while not self.quit_now:
    #         await RisingEdge(dut.clk1x)
    #         if dut.ram_done.value == 1:
    #             dut.ram_done.value = 0
    #         if dut.ram_ena.value == 1:
    #             isread = dut.ram_rnw.value == 1
    #             addr = dut.ram_Adr.value.to_unsigned()
    #             wrval = dut.ram_dataWrite.value.to_unsigned()
    #             mask = dut.ram_be.value.to_unsigned()

    #             if isread:
    #                 memval = self.get_mem(addr)
    #                 await ClockCycles(dut.clk1x, 2 if (dut.ram_cache.value == 0) else 3)
    #                 dut.ram_done.value = 1
    #                 if memval is not None:
    #                     dut.ram_dataRead32.value = memval
    #                 else:
    #                     dut.ram_dataRead32.value = 0
    #                     dut._log.info(f"Read data  -- {addr:08X}")

    #             else:
    #                 if not self.set_mem(addr, wrval, mask):
    #                     dut._log.info(f"Write data -- {addr:08X}: {wrval:08X} (mask: {mask:02X})")
    #                 dut.ram_done.value = 1
