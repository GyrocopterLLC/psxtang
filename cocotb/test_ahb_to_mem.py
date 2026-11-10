"""ahb_to_mem_adapter: random AHB reads / writes (8..64 bit) against a DDR model behind it.

AHB at 50 MHz (ahb_clk), memory side at 87.5 MHz (ddr_intf_clk) with random busy and read
latency. Every read is checked against a byte model. Reads often follow writes to the same 16 bytes,
which the adapter's one line read buffer has to get right.

  AHB2MEM_SEED, AHB2MEM_N (transfers)
"""

import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

MEM = 4096
SEED = int(os.environ.get("AHB2MEM_SEED", "1"))
N = int(os.environ.get("AHB2MEM_N", "3000"))


async def mem_side(dut, mem, rng):
    dut.mem_busy_i.value = 0
    dut.mem_rd_data_valid_i.value = 0
    dut.mem_rd_data_i.value = 0
    pending = []
    cycle = 0
    while True:
        await FallingEdge(dut.mem_clk_i)
        cycle += 1
        # the completion flags cross to hclk as flip-flops; they must track the state exactly
        st = int(dut.mem_state.value)
        assert int(dut.mem_wr_complete.value) == (st == 2), f"mem_wr_complete != (state == WRITE_COMPLETE), state {st}"
        assert int(dut.mem_rd_complete.value) == (st == 5), f"mem_rd_complete != (state == READ_COMPLETE), state {st}"
        dut.mem_rd_data_valid_i.value = 0
        if pending and pending[0][0] <= cycle:
            _, data = pending.pop(0)
            dut.mem_rd_data_i.value = data
            dut.mem_rd_data_valid_i.value = 1
        busy = 1 if rng.random() < 0.3 else 0
        dut.mem_busy_i.value = busy
        wr, rd = int(dut.mem_wr_en_o.value), int(dut.mem_rd_en_o.value)
        if not busy and (wr or rd):
            addr = dut.mem_addr_o.value.to_unsigned() % MEM
            if wr:
                be = dut.mem_byte_enable_o.value.to_unsigned()
                data = dut.mem_wr_data_o.value.to_unsigned()
                for b in range(16):
                    if be >> b & 1:
                        mem[addr + b] = data >> (8 * b) & 0xFF
            else:
                pending.append([cycle + rng.randint(3, 30), int.from_bytes(mem[addr:addr + 16], "little")])


@cocotb.test()
async def random_access(dut):
    rng = random.Random(SEED)
    mem = bytearray(rng.getrandbits(8) for _ in range(MEM))
    model = bytearray(mem)
    cocotb.start_soon(Clock(dut.hclk, 20000, unit="ps").start())
    cocotb.start_soon(Clock(dut.mem_clk_i, 11428, unit="ps").start())
    dut.hresetn.value = 0
    dut.mem_resetn_i.value = 0
    for s in (dut.haddr, dut.hsize, dut.htrans, dut.hwdata, dut.hwrite):
        s.value = 0
    dut.hwstrb.value = 0xFF
    dut.hsel.value = 1
    dut.hready.value = 1
    cocotb.start_soon(mem_side(dut, mem, rng))
    await ClockCycles(dut.hclk, 4)
    dut.hresetn.value = 1
    dut.mem_resetn_i.value = 1
    await ClockCycles(dut.hclk, 4)

    line = 0
    checked = 0
    data_phase = None
    for n in range(N + 1):
        # next transfer: often in the same 16 byte line as the last one
        if n < N:
            if rng.random() > 0.6:
                line = rng.randrange(0, MEM // 16) * 16
            size = rng.choice([0, 1, 2, 3])
            addr = line + (rng.randrange(0, 16) & ~((1 << size) - 1))
            write = rng.random() < 0.5
        # address phase: wait for HREADYOUT, the previous transfer's data phase ends at that edge
        while True:
            await FallingEdge(dut.hclk)
            await Timer(1, unit="ns")
            if dut.hreadyout.value == 1:
                break
        if data_phase is not None:
            kind, a, sz = data_phase
            if kind == "r":
                got = dut.hrdata.value.to_unsigned()
                base = a & ~7
                for b in range(1 << sz):
                    off = (a - base) + b
                    assert (got >> (8 * off) & 0xFF) == model[a + b], (
                        f"transfer {n}: read {a:#x} size {sz}: got {got:#018x}, "
                        f"want bytes {model[base:base + 8].hex()}")
                checked += 1
        if n == N:
            break
        dut.htrans.value = 2
        dut.haddr.value = addr
        dut.hsize.value = size
        dut.hwrite.value = 1 if write else 0
        await RisingEdge(dut.hclk)
        dut.htrans.value = 0
        if write:
            data = rng.getrandbits(64)
            dut.hwdata.value = data
            base = addr & ~7
            for b in range(1 << size):
                off = (addr - base) + b
                model[addr + b] = data >> (8 * off) & 0xFF
            data_phase = ("w", addr, size)
        else:
            dut.hwdata.value = rng.getrandbits(64)
            data_phase = ("r", addr, size)
    await ClockCycles(dut.hclk, 50)
    assert bytes(mem) == bytes(model), "memory differs from the model after the run"
    dut._log.info(f"{N} transfers, {checked} reads checked")
