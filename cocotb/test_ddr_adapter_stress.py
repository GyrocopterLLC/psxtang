"""Stress test of psx_ddr_adapter_cdc (src/psx) on its own, at the real clock ratio.

PSX side (psx_clk_i = clk2x, 67.7 MHz): random reads (1..128 x 64 bit, any 8 byte address) and
single writes with random byte enables, issued as the PSX core does: a request is a one cycle
RD / WE while BUSY is low. Read data is checked against a byte model that every write updates.

DDR side (87.5 MHz): random busy (short and long stretches), reads complete in order after a
random latency, one 128 bit word per read command.

A watchdog fails the test when nothing moves for a while and prints the adapter's debug words,
in the same layout as the firmware's "ddrdbg".

  STRESS_SEED, STRESS_REQS (requests), STRESS_BUSY (busy probability), STRESS_MAXLAT (cycles)
"""

import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge

PSX_PERIOD_PS = 14770
DDR_PERIOD_PS = 11428
MEM_BYTES = 64 * 1024          # small, so reads and writes keep hitting the same lines

SEED = int(os.environ.get("STRESS_SEED", "1"))
REQS = int(os.environ.get("STRESS_REQS", "4000"))
BUSY_P = float(os.environ.get("STRESS_BUSY", "0.3"))
MAXLAT = int(os.environ.get("STRESS_MAXLAT", "40"))
# probability per accepted read that read data stalls (refresh, controller queue) while commands
# keep being accepted, so the data then comes back in a clump
CLUMP_P = float(os.environ.get("STRESS_CLUMP", "0.02"))
# probability per request of a PSX reset (psx_reset_i) somewhere in the middle of it
RESET_P = float(os.environ.get("STRESS_RESET", "0.03"))


class Ddr:
    """Controller behind the arbiter: busy, accepts on en && !busy, in-order read data."""

    def __init__(self, dut, mem, rng):
        self.dut, self.mem, self.rng = dut, mem, rng
        self.pending = []          # [cycles left, data]
        self.cycle = 0
        self.busy_left = 0
        self.reads = 0
        self.writes = 0

    async def run(self):
        d = self.dut
        d.ddr_busy_i.value = 0
        d.ddr_rd_data_valid_i.value = 0
        d.ddr_rd_data_i.value = 0
        last_due = 0
        while True:
            await FallingEdge(d.ddr_clk_i)
            self.cycle += 1
            # the previous cycle's busy decided whether a request was taken at the rising edge
            busy = int(d.ddr_busy_i.value)
            wr, rd = int(d.ddr_wr_en_o.value), int(d.ddr_rd_en_o.value)
            assert not (wr and rd), "ddr_wr_en_o and ddr_rd_en_o together"
            # data out: one word per cycle at most, in order
            d.ddr_rd_data_valid_i.value = 0
            if self.pending and self.pending[0][0] <= self.cycle:
                _, data = self.pending.pop(0)
                d.ddr_rd_data_i.value = data
                d.ddr_rd_data_valid_i.value = 1
            # choose busy for the coming rising edge, then see if a request is taken there
            if self.busy_left > 0:
                self.busy_left -= 1
                nb = 1
            elif self.rng.random() < 0.002:
                self.busy_left = self.rng.randint(50, 300)      # refresh / other ports
                nb = 1
            else:
                nb = 1 if self.rng.random() < BUSY_P else 0
            d.ddr_busy_i.value = nb
            if nb == 0 and (wr or rd):
                addr = d.ddr_addr_o.value.to_unsigned() % MEM_BYTES
                assert addr % 16 == 0, f"unaligned DDR address {addr:#x}"
                if wr:
                    be = d.ddr_byte_enable_o.value.to_unsigned()
                    data = d.ddr_wr_data_o.value.to_unsigned()
                    for b in range(16):
                        if be >> b & 1:
                            self.mem[addr + b] = data >> (8 * b) & 0xFF
                    self.writes += 1
                else:
                    data = int.from_bytes(self.mem[addr:addr + 16], "little")
                    lat = self.rng.randint(4, MAXLAT)
                    if self.rng.random() < CLUMP_P:
                        lat += self.rng.randint(50, 250)
                    due = max(self.cycle + lat, last_due + 1)
                    last_due = due
                    self.pending.append([due, data])
                    self.reads += 1


@cocotb.test()
async def stress(dut):
    rng = random.Random(SEED)
    mem = bytearray(MEM_BYTES)
    for i in range(MEM_BYTES):
        mem[i] = rng.getrandbits(8)
    model = bytearray(mem)             # what the PSX has written, as it should read back

    cocotb.start_soon(Clock(dut.psx_clk_i, PSX_PERIOD_PS, unit="ps").start())
    cocotb.start_soon(Clock(dut.ddr_clk_i, DDR_PERIOD_PS, unit="ps").start())
    dut.rstn_i.value = 0
    dut.psx_reset_i.value = 0
    dut.psx_wr_en_i.value = 0
    dut.psx_rd_en_i.value = 0
    dut.psx_addr_i.value = 0
    dut.psx_burstcnt_i.value = 1
    dut.psx_byte_enable_i.value = 0
    dut.psx_wr_data_i.value = 0
    ddr = Ddr(dut, mem, rng)
    cocotb.start_soon(ddr.run())
    await ClockCycles(dut.psx_clk_i, 5)
    dut.rstn_i.value = 1
    await ClockCycles(dut.psx_clk_i, 5)

    expect = []                         # 64 bit words still to come back
    progress = [0]

    async def collect():
        while True:
            await FallingEdge(dut.psx_clk_i)
            if dut.psx_rd_data_valid_o.value == 1:
                got = dut.psx_rd_data_o.value.to_unsigned()
                assert expect, f"read data {got:#018x} nobody asked for"
                addr, want = expect.pop(0)
                if got != want:
                    where = [i for i in range(0, MEM_BYTES, 8)
                             if int.from_bytes(model[i:i + 8], "little") == got]
                    ahead = [k for k, (_, w) in enumerate(expect[:300]) if w == got]
                    dut._log.error(f"read {addr:#x}: got {got:#018x} want {want:#018x}; "
                                   f"got value is at model addresses {[hex(x) for x in where[:4]]}, "
                                   f"{ahead[:4]} words further in the expected stream; {dbg()}")
                assert got == want, f"read {addr:#x}: got {got:#018x} want {want:#018x}"
                progress[0] += 1

    cocotb.start_soon(collect())

    # how often the read FIFO's almost-full flag (DDR clock domain) changes: the adapter uses it
    # in the PSX clock domain without a synchronizer
    alfull_changes = [0]

    async def watch_alfull():
        last = 0
        while True:
            await RisingEdge(dut.ddr_clk_i)
            v = int(dut.read_fifo_alfull.value)
            if v != last:
                alfull_changes[0] += 1
                last = v
            # a write into the full read FIFO is dropped: that read data is lost
            if dut.ddr_rd_data_valid_i.value == 1 and dut.ireadfifo.Full.value == 1:
                assert False, f"read FIFO overflow: {dbg()}"

    cocotb.start_soon(watch_alfull())

    def dbg():
        d0 = dut.dbg_state_o.value.to_unsigned()
        d1 = dut.dbg_count_o.value.to_unsigned()
        st = ["IDLE", "READ_DRAIN", "READ", "READ_FLUSH"][d0 & 3]
        return (f"psx {st} ddr {'READ' if d0 & 4 else 'IDLE'} read_wait {d0 >> 3 & 1} "
                f"reads_in {d0 >> 16 & 0xFF} cmds_out {d0 >> 24} rfifo_empty {d0 >> 4 & 1} "
                f"room {d0 >> 5 & 1} rd_latched {d0 >> 9 & 1} skid {d0 >> 8 & 1} hold {d0 >> 7 & 1} | "
                f"issued {d1 & 0xFFFF} received {d1 >> 16} | ddr pending {len(ddr.pending)}")

    reads = writes = resets = 0
    for n in range(REQS):
        # wait until BUSY is low, watching for a hang
        idle = 0
        while True:
            await FallingEdge(dut.psx_clk_i)
            if dut.psx_busy_o.value == 0:
                break
            idle += 1
            if idle > 20000:
                assert False, f"request {n}: adapter busy for 20000 cycles: {dbg()}"
        if rng.random() < 0.45:
            # single write: 64 bit at an 8 byte address, random byte enables
            addr = rng.randrange(0, MEM_BYTES // 8) * 8
            be = rng.getrandbits(8) or 0xFF
            data = rng.getrandbits(64)
            for b in range(8):
                if be >> b & 1:
                    model[addr + b] = data >> (8 * b) & 0xFF
            dut.psx_addr_i.value = addr
            dut.psx_byte_enable_i.value = be
            dut.psx_wr_data_i.value = data
            dut.psx_burstcnt_i.value = 1
            dut.psx_wr_en_i.value = 1
            writes += 1
        else:
            count = rng.choice([1, 2, 3, 4, 8, 16, 31, 64, 127, 128, 128, 128])
            addr = rng.randrange(0, MEM_BYTES // 8 - count) * 8
            for k in range(count):
                a = addr + 8 * k
                expect.append((a, int.from_bytes(model[a:a + 8], "little")))
            dut.psx_addr_i.value = addr
            dut.psx_burstcnt_i.value = count
            dut.psx_rd_en_i.value = 1
            reads += 1
        await FallingEdge(dut.psx_clk_i)
        dut.psx_wr_en_i.value = 0
        dut.psx_rd_en_i.value = 0
        # as the PSX: the next request may follow at once, or after a pause
        if rng.random() < 0.3:
            await ClockCycles(dut.psx_clk_i, rng.randint(1, 40))
        # a PSX reset, often in the middle of a read burst: the adapter drops that read, and the
        # words it no longer delivers are dropped here once it has seen the reset (2 flop sync)
        if rng.random() < RESET_P:
            await ClockCycles(dut.psx_clk_i, rng.randint(0, 300))
            await FallingEdge(dut.psx_clk_i)
            dut.psx_reset_i.value = 1
            await ClockCycles(dut.psx_clk_i, 3)
            await FallingEdge(dut.psx_clk_i)
            expect.clear()
            await ClockCycles(dut.psx_clk_i, rng.randint(2, 17))
            await FallingEdge(dut.psx_clk_i)
            dut.psx_reset_i.value = 0
            resets += 1
        if n % 1000 == 999:
            dut._log.info(f"{n + 1} requests, {progress[0]} words back, ddr {ddr.reads} reads {ddr.writes} writes")

    # let the last read finish
    for _ in range(20000):
        if not expect:
            break
        await FallingEdge(dut.psx_clk_i)
    assert not expect, f"{len(expect)} words never came back: {dbg()}"
    dut._log.info(f"done: {reads} reads, {writes} writes, {resets} PSX resets, {progress[0]} words checked, "
                  f"read FIFO almost-full changed {alfull_changes[0]} times, {dbg()}")
