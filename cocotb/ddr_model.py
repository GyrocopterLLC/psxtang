import numpy as np
import struct
from collections import deque
from random import randint

class ddr_model:
    MAX_QUEUE=8
    def __init__(self, memsize = "16M", bit_width = 64,ddr_delay=20):

        self.ddr_delay = ddr_delay
        suffix = None
        for unitsuffix in ('k','M','G'):
            sufloc = memsize.find(unitsuffix)
            if sufloc >= 0:
                suffix = unitsuffix
                break
        if suffix is not None:
            msz = int(memsize[:sufloc])
            if suffix == "k":
                msz = msz * 1024
            if suffix == "M":
                msz = msz * (2**20)
            if suffix == "G":
                msz = msz * (2**30)

        self.mem = np.zeros((msz,), dtype=np.uint8)
        if bit_width == 64:
            self.bw64 = True
            self.maxaddr = self.mem.shape[0] // 8
        else:
            self.bw64 = False
            self.maxaddr = self.mem.shape[0] // 16

        self.cmdqueue=deque()

    def mem_write(self, addr, value, byte_en):
        if self.bw64:
            self.mem_write64(addr, value, byte_en)
        else:
            self.mem_write128(addr, value, byte_en)

    def mem_read(self, addr):
        if self.bw64:
            return self.mem_read64(addr)
        else:
            return self.mem_read128(addr)

    def mem_write64(self, addr, value, byte_en):
        if addr % 8 != 0:
            # error, must be 64 bit aligned
            return
        if (addr // 8) > self.maxaddr:
            # error, past end of memory
            return

        writebytes = struct.pack("<Q",value)
        for be in range(8):
            if byte_en & (1 << be) != 0:
                self.mem[addr + be] = int(writebytes[be])

    def mem_write128(self, addr, value, byte_en):
        if addr % 16 != 0:
            # error, must be 128 bit aligned
            return
        if (addr // 16) > self.maxaddr:
            # error, past end of memory
            return

        hiqword = value >> 64
        loqword = value & 0xFFFFFFFFFFFFFFFF
        hibytes = struct.pack("<Q",hiqword)
        lobytes = struct.pack("<Q",loqword)
        writebytes = lobytes + hibytes
        for be in range(16):
            if byte_en & (1 << be) != 0:
                self.mem[addr + be] = int(writebytes[be])


    def mem_read64(self, addr):
        if addr % 8 != 0:
            # error, must be 64 bit aligned
            return 0
        if (addr // 8) > self.maxaddr:
            # error, past end of memory
            return 0

        readbytes = bytes(self.mem[addr : addr + 8].tolist())
        value, = struct.unpack("<Q",readbytes)
        return value

    def mem_read128(self, addr):
        if addr % 16 != 0:
            # error, must be 128 bit aligned
            return 0
        if (addr // 16) > self.maxaddr:
            # error, past end of memory
            return 0

        readbytes = bytes(self.mem[addr : addr + 16].tolist())
        hivalue, = struct.unpack("<Q",readbytes[8:])
        lovalue, = struct.unpack("<Q",readbytes[:8])
        return lovalue + (hivalue << 64)

    def isfull(self):
        return len(self.cmdqueue) >= self.MAX_QUEUE

    def proccmd(self, sim_time_ns, wren, rden, addr, value, byte_en):
        if wren and rden:
            return False
        if len(self.cmdqueue) < self.MAX_QUEUE:
            if wren:
                self.cmdqueue.append((sim_time_ns,addr,value,byte_en))
                return True
            elif rden:
                self.cmdqueue.append((sim_time_ns,addr,None,None))
                return True
        return False

    def proctick(self, sim_time_ns):
        if len(self.cmdqueue) >= 1:
            if (self.cmdqueue[0][0] + self.ddr_delay) < sim_time_ns:
                # cmd queue consumed!
                _, addr, value, byte_en = self.cmdqueue.popleft()
                if value is None:
                    return self.mem_read(addr)
                else:
                    self.mem_write(addr,value,byte_en)
        return None


                



