"""usb_host_wb on an empty low speed port (pull-downs on both lines), keep-alive on, as after an
unplug: the firmware keeps retrying the pad's IN once per frame.

Reads STATUS back to back for a few frames and reports when the engine is busy and when the
line state changes, i.e. whether a 4 us "steady line, engine idle" read can succeed.
"""

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from cocotb.utils import get_sim_time

CTRL, STATUS, IRQ, XFER, RESULT = 0x00, 0x04, 0x08, 0x0C, 0x10


class Wb:
    def __init__(self, dut):
        self.dut = dut

    async def access(self, adr, data=0, we=False):
        d = self.dut
        await FallingEdge(d.wb_clk_i)
        d.wb_cyc_i.value = 1
        d.wb_stb_i.value = 1
        d.wb_we_i.value = 1 if we else 0
        d.wb_adr_i.value = adr
        d.wb_dat_i.value = data
        while True:
            await RisingEdge(d.wb_clk_i)
            if d.wb_stall_o.value == 0:
                break
        await FallingEdge(d.wb_clk_i)
        d.wb_stb_i.value = 0
        while d.wb_ack_o.value != 1:
            await FallingEdge(d.wb_clk_i)
        val = d.wb_dat_o.value.to_unsigned()
        d.wb_cyc_i.value = 0
        return val


@cocotb.test()
async def empty_low_speed_port(dut):
    cocotb.start_soon(Clock(dut.wb_clk_i, 20, unit="ns").start())
    cocotb.start_soon(Clock(dut.usb_clk_i, 20834, unit="ps").start())
    for s in (dut.wb_cyc_i, dut.wb_stb_i, dut.wb_we_i, dut.wb_adr_i, dut.wb_dat_i):
        s.value = 0
    dut.wb_rst_i.value = 1
    dut.usb_rst_i.value = 1
    await ClockCycles(dut.wb_clk_i, 10)
    dut.wb_rst_i.value = 0
    dut.usb_rst_i.value = 0
    wb = Wb(dut)
    await wb.access(CTRL, 0x01 | 0x02 | 0x04 | 0x10, we=True)   # PHY on, low speed, keep-alive, IRQ
    await Timer(1500, unit="us")

    in_xfer = (1 << 0) | (1 << 7) | (2 << 12)
    t0 = get_sim_time("ns")
    last = None
    since = t0
    runs = []           # (state, start_us, length_us)
    next_xfer = t0
    while get_sim_time("ns") - t0 < 4_000_000:
        now = get_sim_time("ns")
        if now >= next_xfer:
            await wb.access(IRQ, 1, we=True)
            await wb.access(XFER, in_xfer, we=True)
            next_xfer += 1_000_000
            dut._log.info(f"XFER at {(now - t0) / 1000:.1f} us")
        st = await wb.access(STATUS)
        state = ("busy" if st & 4 else "idle", st & 3)
        now = get_sim_time("ns")
        if state != last:
            if last is not None:
                runs.append((last, (since - t0) / 1000, (now - since) / 1000))
            last, since = state, now
    runs.append((last, (since - t0) / 1000, (get_sim_time("ns") - since) / 1000))
    names = {0: "SE0", 1: "D+", 2: "D-", 3: "SE1"}
    for (b, l), start, length in runs:
        dut._log.info(f"{start:9.2f} us  {length:9.2f} us  {b} {names[l]}")
    idle_se0 = sum(length for (b, l), _, length in runs if b == "idle" and l == 0)
    dut._log.info(f"idle with SE0 for {idle_se0:.0f} of {(get_sim_time('ns') - t0) / 1000:.0f} us")
