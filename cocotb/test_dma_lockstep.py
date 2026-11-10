"""Lockstep check: src/psx/dma.vhd against an earlier copy (dma_ref.vhd), same random inputs,
every output compared on every clk3x falling edge (dma_lockstep_tb.vhd, generated).

Random register writes start DMAs on all channels (both directions, sync modes 0/1/2, chopping),
device requests and the GPU request toggle at random, so the step logic is exercised hard.

  LOCKSTEP_CYCLES (clk1x cycles), LOCKSTEP_SEED
"""

import os
import random

import cocotb
from cocotb.triggers import ClockCycles, FallingEdge

CYCLES = int(os.environ.get("LOCKSTEP_CYCLES", "200000"))
SEED = int(os.environ.get("LOCKSTEP_SEED", "1"))


@cocotb.test()
async def lockstep(dut):
    rng = random.Random(SEED)
    with open("dma_lockstep_ports.txt") as f:
        ports = [l.split(None, 2) for l in f.read().splitlines()]
    ins = {n: t for n, d, t in ports if d == "in" and n not in ("clk1x", "clk3x", "clk3xIndex")}

    def width(t):
        if t == "std_logic":
            return 1
        a, b = t[t.index("(") + 1:t.rindex(")")].split("downto")
        return int(a) - int(b) + 1

    for n, t in ins.items():
        getattr(dut, n).value = 0
    dut.reset.value = 1
    dut.ce.value = 1
    clk = dut.clk1x_o
    await ClockCycles(clk, 10)
    dut.reset.value = 0

    static = ["TURBO", "TURBO_CACHE", "ram8mb", "ignoreCDTiming", "cd_memctrl", "com0_delay",
              "spu_timing_on", "spu_timing_value"]
    noisy = ["canDMA", "dma_wr", "dma_reqprocessed", "dma_data", "ram_dmafifo_read",
             "gpu_dmaRequest", "DMA_GPU_read", "mdec_dmaWriteRequest", "mdec_dmaReadRequest",
             "DMA_MDEC_read", "DMA_CD_read", "spu_dmaRequest", "DMA_SPU_read"]
    counts = {"DMA_GPU_writeEna": 0, "DMA_GPU_readEna": 0, "DMA_MDEC_writeEna": 0,
              "DMA_MDEC_readEna": 0, "DMA_CD_readEna": 0, "DMA_SPU_writeEna": 0,
              "DMA_SPU_readEna": 0, "dmaOn": 0}
    for n in static:
        getattr(dut, n).value = rng.getrandbits(width(ins[n]))

    hist = {}
    for cyc in range(CYCLES):
        await FallingEdge(clk)
        if cyc % 50000 == 0:
            for n in static:
                getattr(dut, n).value = rng.getrandbits(width(ins[n]))
            dut.TURBO.value = (cyc // 50000) & 1
        dut.ce.value = 0 if rng.random() < 0.03 else 1
        # as in psx_top: the CPU pauses while the DMA asks for the bus (with an occasional miss)
        stall = 1 if "1" in (str(dut.a_dmaRequest.value), str(dut.a_dmaStallCPU.value), str(dut.a_dmaOn.value)) else 0
        dut.cpuPaused.value = stall if rng.random() < 0.97 else 1 - stall
        for n in noisy:
            w = width(ins[n])
            if w == 1:
                p = {"canDMA": 0.85, "gpu_dmaRequest": 0.5, "ram_dmafifo_read": 0.5}.get(n, 0.3)
                getattr(dut, n).value = 1 if rng.random() < p else 0
            else:
                getattr(dut, n).value = rng.getrandbits(w)
        dut.bus_write.value = 0
        dut.bus_read.value = 0
        r = rng.random()
        if r < 0.008:
            ch = rng.choice([0, 1, 1, 2, 2, 2, 2, 3, 3, 4, 6])
            reg = rng.choice([0, 4, 8, 8])
            if reg == 0:
                val = rng.getrandbits(24) & ~3
            elif reg == 4:
                val = (rng.randint(0, 3) << 16) | rng.randint(1, 24)
            else:
                # direction (bit 0, 1 = from RAM to the device) as the hardware allows it:
                # MDEC in only to the device, MDEC out / CD / OTC only from it
                todev = {0: 1, 1: 0, 3: 0, 6: 0}.get(ch, rng.getrandbits(1))
                val = (todev | (rng.getrandbits(1) << 1) | (rng.getrandbits(1) << 8)
                       | (rng.choice([0, 1, 2]) << 9) | (rng.getrandbits(3) << 16)
                       | (rng.getrandbits(3) << 20) | (1 << 24) | (rng.getrandbits(1) << 28))
            dut.bus_addr.value = ch * 16 + reg
            dut.bus_dataWrite.value = val
            dut.bus_write.value = 1
        elif r < 0.009:
            dut.bus_addr.value = 0x70           # DPCR: every channel enabled, random priorities
            dut.bus_dataWrite.value = 0x08888888 | rng.getrandbits(28) & 0x07777777
            dut.bus_write.value = 1
        elif r < 0.010:
            dut.bus_addr.value = 0x74           # DICR
            dut.bus_dataWrite.value = rng.getrandbits(32)
            dut.bus_write.value = 1
        elif r < 0.025:
            dut.bus_addr.value = rng.getrandbits(7) & ~3
            dut.bus_read.value = 1
        if rng.random() < 0.00002:
            dut.reset.value = 1
        else:
            dut.reset.value = 0
        for n in counts:
            if getattr(dut, "a_" + n).value == 1:
                counts[n] += 1
        if os.environ.get("LOCKSTEP_DEBUG"):
            st = (str(dut.i_dma.dmaState.value), str(dut.i_dma.activeChannel.value), str(dut.i_dma.toDevice.value))
            hist[st] = hist.get(st, 0) + 1
        if dut.mismatches.value.to_unsigned() if hasattr(dut.mismatches.value, "to_unsigned") else int(dut.mismatches.value):
            break

    mm = int(dut.mismatches.value)
    first = int(dut.first_mismatch.value)
    outs = [n for n, d, t in ports if d != "in"]
    dut._log.info(f"{cyc + 1} cycles, strobes: {counts}")
    if hist:
        dut._log.info(f"states: {sorted(hist.items(), key=lambda kv: -kv[1])[:12]}")
    assert mm == 0, f"{mm} mismatching cycles, first output {outs[first] if first >= 0 else '?'}"
