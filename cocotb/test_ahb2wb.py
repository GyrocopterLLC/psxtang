"""ahb2wb_pipelined: random AHB master (AE350 EXTS style) against a wishbone memory.

The master issues reads and writes of byte / half / word size, back to back or with idle
cycles; the slave stalls and acks after a random delay. Every read is checked against a
byte model, the final memory is compared too, and the wishbone outputs are checked for
protocol (stb only inside cyc, request held while stalled, one request per transfer).
"""

import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, RisingEdge, Timer

MEM_BYTES = 256
N_TRANSFERS = 3000
# AHB_SIZES=2 limits the transfer sizes (0 byte, 1 half, 2 word), comma separated
SIZES = [int(x) for x in os.environ.get("AHB_SIZES", "0,1,2").split(",")]


def lanes(addr, size):
    n = 1 << size
    return [(addr & ~(n - 1)) % 4 + i for i in range(n)]


class Slave:
    """Wishbone pipelined memory: accept on stb && !stall, ack 1..3 cycles later."""

    def __init__(self, dut, rng):
        self.dut, self.rng = dut, rng
        self.mem = bytearray(MEM_BYTES)
        self.requests = 0
        self.pending = None  # (cycles left, read data)

    async def run(self):
        d = self.dut
        d.stall_i.value = 0
        d.ack_i.value = 0
        d.data_i.value = 0
        while True:
            await FallingEdge(d.HCLK)
            cyc, stb = int(d.cyc_o.value), int(d.stb_o.value)
            stall = int(d.stall_i.value)
            assert not (stb and not cyc), "stb without cyc"
            accept = stb and not stall and self.pending is None
            if stb and not stall:
                assert self.pending is None, "second request before the ack"
            if accept:
                self.requests += 1
                addr = d.addr_o.value.to_unsigned() % MEM_BYTES
                sel = d.sel_o.value.to_unsigned()
                base = addr & ~3
                rdata = 0
                if int(d.we_o.value):
                    wdata = d.data_o.value.to_unsigned()
                    for b in range(4):
                        if sel >> b & 1:
                            self.mem[base + b] = wdata >> (8 * b) & 0xFF
                else:
                    rdata = int.from_bytes(self.mem[base:base + 4], "little")
                self.pending = [self.rng.randint(1, 3), rdata]
            await RisingEdge(d.HCLK)
            ack = 0
            if self.pending is not None and not accept:
                self.pending[0] -= 1
                if self.pending[0] == 0:
                    ack = 1
                    d.data_i.value = self.pending[1]
                    self.pending = None
            if not ack:
                d.data_i.value = self.rng.getrandbits(32)  # garbage outside the ack
            d.ack_i.value = ack
            # stall decided for the coming cycle (a stalled stb must be held)
            d.stall_i.value = 1 if self.rng.random() < 0.3 else 0


@cocotb.test()
async def random_traffic(dut):
    rng = random.Random(0xA4B)
    cocotb.start_soon(Clock(dut.HCLK, 20, unit="ns").start())
    dut.HRSTN.value = 0
    dut.HSEL.value = 0
    dut.HREADY.value = 1
    dut.HTRANS.value = 0
    dut.HWRITE.value = 0
    dut.HADDR.value = 0
    dut.HSIZE.value = 0
    dut.HBURST.value = 0
    dut.HPROT.value = 0
    dut.HWDATA.value = 0
    slave = Slave(dut, rng)
    cocotb.start_soon(slave.run())
    for _ in range(3):
        await RisingEdge(dut.HCLK)
    dut.HRSTN.value = 1
    await RisingEdge(dut.HCLK)

    model = bytearray(MEM_BYTES)
    todo = []
    for _ in range(N_TRANSFERS):
        size = rng.choice(SIZES)
        addr = rng.randrange(0, MEM_BYTES) & ~((1 << size) - 1)
        if rng.random() < 0.5:
            todo.append(("w", addr, size, rng.getrandbits(32)))
        else:
            todo.append(("r", addr, size, None))

    data_phase = None   # transfer whose data phase is on the bus
    addr_phase = None   # transfer whose address phase is on the bus
    reads = done = 0
    cycles = 0
    while done < N_TRANSFERS:
        # mid-cycle: decide what is on the bus this cycle
        await FallingEdge(dut.HCLK)
        await Timer(1, unit="ns")
        cycles += 1
        assert cycles < 40 * N_TRANSFERS, "bus hung"
        ready = int(dut.HREADYOUT.value)
        if data_phase is not None and ready:
            kind, addr, size, wdata = data_phase
            if kind == "r":
                got = dut.HRDATA.value.to_unsigned()
                for ln, b in zip(lanes(addr, size), range(8)):
                    exp = model[(addr & ~3) + ln]
                    assert (got >> (8 * ln) & 0xFF) == exp, (
                        f"read {addr:#x} size {size}: lane {ln} got {got:#010x}")
                reads += 1
            done += 1
        await RisingEdge(dut.HCLK)
        # after the edge: advance the pipeline if the slave was ready
        if ready:
            data_phase = addr_phase
            if data_phase is not None:
                kind, addr, size, wdata = data_phase
                if kind == "w":
                    for ln in lanes(addr, size):
                        model[(addr & ~3) + ln] = wdata >> (8 * ln) & 0xFF
                    dut.HWDATA.value = wdata
                else:
                    dut.HWDATA.value = rng.getrandbits(32)
            addr_phase = None
            if todo and rng.random() < 0.7:
                addr_phase = todo.pop(0)
            if addr_phase is not None:
                kind, addr, size, _ = addr_phase
                dut.HSEL.value = 1
                dut.HTRANS.value = 2  # NONSEQ
                dut.HWRITE.value = 1 if kind == "w" else 0
                dut.HADDR.value = addr
                dut.HSIZE.value = size
            else:
                # idle: keep random garbage on the other address-phase signals
                dut.HSEL.value = rng.randint(0, 1)
                dut.HTRANS.value = 0
                dut.HWRITE.value = rng.randint(0, 1)
                dut.HADDR.value = rng.randrange(0, MEM_BYTES)
                dut.HSIZE.value = rng.choice([0, 1, 2]) if len(SIZES) > 1 else SIZES[0]

    # drain
    for _ in range(10):
        await RisingEdge(dut.HCLK)
    assert slave.requests == N_TRANSFERS, f"{slave.requests} wishbone requests for {N_TRANSFERS} transfers"
    assert bytes(slave.mem) == bytes(model), "final memory differs"
    dut._log.info(f"{N_TRANSFERS} transfers ({reads} reads checked) in {cycles} cycles")
