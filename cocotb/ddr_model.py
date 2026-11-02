import numpy as np
import struct
import random
from collections import deque
from random import randint

class ddr_model:
    MAX_QUEUE=8
    def __init__(self, memsize = "16M", bit_width = 64,ddr_delay=20,
                 first_extra_ns=0, jitter_ns=0, stall_prob=0.0, stall_ns=0,
                 refresh_interval_ns=0, refresh_ns=0, seed=None):
        """Latency model, all times in ns. Defaults give the original fixed ddr_delay behaviour.
        first_extra_ns:      added when a command arrives with the queue empty (controller idle)
        jitter_ns:           uniform random 0..jitter_ns added to every command
        stall_prob/stall_ns: with probability stall_prob, add uniform 0..stall_ns (arbitration losses)
        refresh_interval_ns/refresh_ns: every refresh_interval_ns, nothing completes or is accepted
                             for refresh_ns
        Completions stay in command order, as from a real controller."""

        self.ddr_delay = ddr_delay
        self.first_extra_ns = first_extra_ns
        self.jitter_ns = jitter_ns
        self.stall_prob = stall_prob
        self.stall_ns = stall_ns
        self.refresh_interval_ns = refresh_interval_ns
        self.refresh_ns = refresh_ns
        self.seed = seed if seed is not None else random.randrange(2**32)
        self.rng = random.Random(self.seed)
        self.last_due = 0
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
        else:
            msz = int(memsize)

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

    def in_refresh(self, sim_time_ns):
        return self.refresh_interval_ns > 0 and (sim_time_ns % self.refresh_interval_ns) < self.refresh_ns

    def _due_time(self, sim_time_ns):
        due = sim_time_ns + self.ddr_delay
        if len(self.cmdqueue) == 0:
            due += self.first_extra_ns
        if self.jitter_ns > 0:
            due += self.rng.uniform(0, self.jitter_ns)
        if self.stall_prob > 0 and self.rng.random() < self.stall_prob:
            due += self.rng.uniform(0, self.stall_ns)
        # in order completion: never finish before the command ahead of us
        due = max(due, self.last_due)
        self.last_due = due
        return due

    def proccmd(self, sim_time_ns, wren, rden, addr, value, byte_en):
        if wren and rden:
            return False
        if len(self.cmdqueue) < self.MAX_QUEUE:
            if wren:
                self.cmdqueue.append((self._due_time(sim_time_ns),addr,value,byte_en))
                return True
            elif rden:
                self.cmdqueue.append((self._due_time(sim_time_ns),addr,None,None))
                return True
        return False

    def proctick(self, sim_time_ns):
        if len(self.cmdqueue) >= 1 and not self.in_refresh(sim_time_ns):
            if self.cmdqueue[0][0] < sim_time_ns:
                # cmd queue consumed!
                _, addr, value, byte_en = self.cmdqueue.popleft()
                if value is None:
                    return self.mem_read(addr)
                else:
                    self.mem_write(addr,value,byte_en)
        return None

    def dump_ram(self, filename):
        with open(filename, 'w') as fil:
            i = 0
            while i < len(self.mem):
                fil.write(f"{i:08X}: ")
                for j in range(15):
                    fil.write(f"{self.mem[i+j].item():02X}.")
                fil.write(f"{self.mem[i+15].item():02X}")
                fil.write('\n')
                i = i + 16

    def dump_ram_binary(self, filename, start_address = None, length = None):
        if start_address is None:
            start_address = 0
        if length is None:
            length = self.mem.shape[0]
        with open(filename, 'wb') as fil:
            fil.write(self.mem[start_address:start_address+length].tobytes())

    def load_ram(self, filename, start_address = 0):
        with open(filename, 'rb') as fil:
            fileContent = fil.read()
            assert len(fileContent) <= (self.mem.shape[0] + start_address), "Ram file larger than ram size"

            startpos = start_address
            endpos = start_address + len(fileContent)
            self.mem[startpos:endpos] = np.frombuffer(fileContent, np.uint8)
