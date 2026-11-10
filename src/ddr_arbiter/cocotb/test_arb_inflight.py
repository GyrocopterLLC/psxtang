"""ddr_arbiter: every read's data must go back to the port that asked for it, however many reads the
DDR3 controller has in flight.

The controller model takes up to ARB_QDEPTH commands (busy beyond that) and answers each read
ARB_LAT cycles after taking it, in order; the data is the read address. Ports read their own address
ranges and check every word they get back, in order:
  port 1 like the frame buffer: bursts of 9 reads (up to 6 back to back)
  port 2 like the AE350: 1 or 2 reads now and then
  port 3 like the PSX adapter: bursts of 4 to 8 reads
With a slow controller (long latency, deep queue) more than 64 reads are in flight, the depth of the
arbiter's port FIFO. Everything runs on the falling edge: drive, settle (ReadOnly), sample what the
arbiter and the controller model accept at the next rising edge.
"""

import os
import random
from collections import deque

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly

CYCLES = int(os.environ.get("ARB_CYCLES", "40000"))
QDEPTH = int(os.environ.get("ARB_QDEPTH", "128"))
LAT = int(os.environ.get("ARB_LAT", "150"))


class Port:
    def __init__(self, n, base, bursts, gaps, rng):
        self.n, self.base, self.bursts, self.gaps, self.rng = n, base, bursts, gaps, rng
        self.addr = base
        self.left = 0           # reads left in the current burst
        self.wait = rng.choice(gaps)
        self.expect = deque()   # addresses taken by the arbiter, data not back yet
        self.got = 0

    def drive(self, dut):
        if self.left == 0:
            if self.wait > 0:
                self.wait -= 1
            else:
                self.left = self.rng.choice(self.bursts)
        en = 1 if self.left else 0
        getattr(dut, f"ddr{self.n}_rd_en_i").value = en
        getattr(dut, f"ddr{self.n}_addr_i").value = self.addr
        return en

    def taken(self):
        self.expect.append(self.addr)
        self.addr = self.base + ((self.addr - self.base + 16) & 0xFFFFF)
        self.left -= 1
        if self.left == 0:
            self.wait = self.rng.choice(self.gaps)


@cocotb.test()
async def reads_go_to_their_port(dut):
    d = dut
    d.rstn_i.value = 0
    for n in (1, 2, 3, 4):
        for sig in ("wr_en_i", "rd_en_i", "addr_i", "wr_data_i", "wr_strb_i"):
            getattr(d, f"ddr{n}_{sig}").value = 0
    d.ddr_busy_i.value = 0
    d.ddr_rd_data_i.value = 0
    d.ddr_rd_data_valid_i.value = 0
    cocotb.start_soon(Clock(d.ddr_clk_i, 11428, unit="ps").start())
    await ClockCycles(d.ddr_clk_i, 5)
    d.rstn_i.value = 1
    await ClockCycles(d.ddr_clk_i, 5)

    rng = random.Random(7)
    ports = [Port(1, 0x0100000, [9, 9, 18, 54], [0, 20, 60, 200], rng),
             Port(2, 0x0300000, [1, 1, 2], [5, 20, 80], rng),
             Port(3, 0x0500000, [4, 8], [2, 10, 40], rng)]
    queue = deque()          # (cycle the data is ready, address) in the controller model
    errors = 0
    max_flight = 0
    for cycle in range(CYCLES):
        await FallingEdge(d.ddr_clk_i)
        busy = len(queue) >= QDEPTH
        d.ddr_busy_i.value = 1 if busy else 0
        if queue and queue[0][0] <= cycle:
            _, a = queue.popleft()
            d.ddr_rd_data_i.value = a
            d.ddr_rd_data_valid_i.value = 1
        else:
            d.ddr_rd_data_valid_i.value = 0
        ens = [p.drive(d) for p in ports]
        await ReadOnly()
        if d.ddr_rd_en_o.value == 1 and not busy:
            queue.append((cycle + LAT, d.ddr_addr_o.value.to_unsigned()))
        max_flight = max(max_flight, len(queue))
        for p, en in zip(ports, ens):
            if en and getattr(d, f"ddr{p.n}_busy_o").value == 0:
                p.taken()
            if getattr(d, f"ddr{p.n}_rd_data_valid_o").value == 1:
                data = getattr(d, f"ddr{p.n}_rd_data_o").value.to_unsigned()
                want = p.expect.popleft() if p.expect else None
                p.got += 1
                if data != want:
                    errors += 1
                    if errors <= 5:
                        d._log.warning(f"cycle {cycle}: port {p.n} got data of {data:#x}, expected "
                                       f"{'nothing' if want is None else hex(want)}")
    d._log.info(f"reads answered: " + ", ".join(f"port {p.n} {p.got}" for p in ports) +
                f"; most reads in flight {max_flight} (controller queue {QDEPTH}, latency {LAT}); "
                f"{errors} words to the wrong port")
    assert errors == 0, f"{errors} read words went to the wrong port"
