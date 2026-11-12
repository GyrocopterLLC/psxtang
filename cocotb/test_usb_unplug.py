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


async def line_level(dut, wb, window_ns=4000, max_ns=30000, min_reads=4):
    """port_line_level() of usb/hcd_psxtang.c: majority of the reads taken with the engine idle"""
    start = get_sim_time("ns")
    count = [0, 0, 0, 0]
    n = 0
    while True:
        st = await wb.access(STATUS)
        if not st & 4:
            count[st & 3] += 1
            n += 1
        t = get_sim_time("ns") - start
        if (t >= window_ns and n >= min_reads) or t >= max_ns:
            break
    if n < min_reads:
        return None
    best = max(range(4), key=lambda i: count[i])
    return best if count[best] * 4 >= n * 3 else None


@cocotb.test()
async def empty_full_speed_port_poll_on_sof(dut):
    """Full speed, SOF switched on at a poll, then polls exactly 1 ms apart (phase locked to the
    SOF) at several offsets around it, an IN retried after each poll as the firmware does after
    an unplug: every sample must read SE0."""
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
    await wb.access(CTRL, 0x01 | 0x10, we=True)                 # PHY on, full speed
    await Timer(50, unit="us")
    await wb.access(CTRL, 0x01 | 0x04 | 0x10, we=True)          # SOF on, from "the poll"
    t_on = get_sim_time("ns")
    in_xfer = (1 << 0) | (1 << 7) | (2 << 12)
    names = {0: "SE0", 1: "D+", 2: "D-", 3: "SE1", None: "none"}
    bad = 0
    offsets = [-6000, -4000, -3000, -2000, -1500, -1000, -500, 0, 500, 1000, 1500, 2000, 3000, 4000]
    for k, off in enumerate(offsets, start=1):
        when = t_on + k * 1_000_000 + off
        await Timer(round(when - get_sim_time("ns")), unit="ns")
        level = await line_level(dut, wb)
        await wb.access(IRQ, 1, we=True)
        await wb.access(XFER, in_xfer, we=True)                 # the IN that is due
        dut._log.info(f"poll at SOF {off / 1000:+.1f} us: {names[level]}")
        if level != 0:
            bad += 1
    assert bad == 0, f"{bad} of {len(offsets)} samples did not read SE0"


async def setup(dut):
    cocotb.start_soon(Clock(dut.wb_clk_i, 20, unit="ns").start())
    cocotb.start_soon(Clock(dut.usb_clk_i, 20834, unit="ps").start())
    for s in (dut.wb_cyc_i, dut.wb_stb_i, dut.wb_we_i, dut.wb_adr_i, dut.wb_dat_i,
              dut.dev_fs, dut.dev_ls, dut.dev_se0):
        s.value = 0
    dut.wb_rst_i.value = 1
    dut.usb_rst_i.value = 1
    await ClockCycles(dut.wb_clk_i, 10)
    dut.wb_rst_i.value = 0
    dut.usb_rst_i.value = 0
    return Wb(dut)


async def connect_detector(dut, low_speed):
    """STATUS[3] / IRQ[1] (connect detector): plug, EOPs, SOF / keep-alive, transactions, bus
    reset, unplug, and an unplug + replug between two reads"""
    wb = await setup(dut)
    dev = dut.dev_ls if low_speed else dut.dev_fs
    ctrl = 0x01 | 0x80 | (0x02 if low_speed else 0)          # PHY on, CONN IRQ on
    await wb.access(CTRL, ctrl | 0x04, we=True)              # keep-alive / SOF running anyway
    await Timer(20, unit="us")

    async def status():
        st = await wb.access(STATUS)
        irq = await wb.access(IRQ)
        return bool(st & 8), bool(st & 0x10), bool(irq & 2), st

    conn, ls, chg, st = await status()
    assert st >> 31 == 1, "STATUS[31]: no connect detector"
    assert not conn and not chg, f"empty port: connected {conn}, change {chg}"

    # plug in
    dev.value = 1
    await Timer(10, unit="us")
    conn, ls, chg, _ = await status()
    assert conn and chg and ls == low_speed, f"after plug: connected {conn}, low speed {ls}, change {chg}"
    await ClockCycles(dut.wb_clk_i, 10)
    assert dut.irq_o.value == 1, "no CONN interrupt"
    await wb.access(IRQ, 2, we=True)
    await ClockCycles(dut.wb_clk_i, 10)
    assert dut.irq_o.value == 0, "CONN interrupt not cleared"

    # 4 frames: an IN at each frame start (the device never answers), and device EOPs
    # (SE0 for 2 bit times, 1.33 us at low speed) in the middle of the frame
    in_xfer = (1 << 0) | (1 << 7) | (2 << 12)
    eop_ns = 1333 if low_speed else 167
    for f in range(4):
        await wb.access(IRQ, 1, we=True)
        await wb.access(XFER, in_xfer, we=True)
        await Timer(300, unit="us")
        for _ in range(3):
            dut.dev_se0.value = 1
            await Timer(eop_ns, unit="ns")
            dut.dev_se0.value = 0
            await Timer(50, unit="us")
        await Timer(550, unit="us")
    conn, ls, chg, _ = await status()
    assert conn and not chg, f"traffic and EOPs: connected {conn}, change {chg}"

    # a device holding SE0 for 2 us (under TDDIS) is still connected
    dut.dev_se0.value = 1
    await Timer(2000, unit="ns")
    dut.dev_se0.value = 0
    await Timer(20, unit="us")
    conn, ls, chg, _ = await status()
    assert conn and not chg, f"2 us SE0: connected {conn}, change {chg}"

    # bus reset (SOF off, as the firmware does it): our own SE0 for 1 ms
    await wb.access(CTRL, ctrl | 0x08, we=True)
    await Timer(1000, unit="us")
    await wb.access(CTRL, ctrl | 0x04, we=True)
    await Timer(50, unit="us")
    conn, ls, chg, _ = await status()
    assert conn and not chg, f"bus reset: connected {conn}, change {chg}"

    # unplug
    dev.value = 0
    await Timer(10, unit="us")
    conn, ls, chg, _ = await status()
    assert not conn and chg, f"after unplug: connected {conn}, change {chg}"
    await wb.access(IRQ, 2, we=True)

    # unplug and replug between two reads: STATUS says connected, IRQ[1] tells
    dev.value = 1
    await Timer(10, unit="us")
    await wb.access(IRQ, 2, we=True)
    dev.value = 0
    await Timer(5, unit="us")
    dev.value = 1
    await Timer(10, unit="us")
    conn, ls, chg, _ = await status()
    assert conn and chg, f"unplug + replug: connected {conn}, change {chg}"
    dut._log.info(f"{'low' if low_speed else 'full'} speed: connect detector OK")


@cocotb.test()
async def connect_detector_full_speed(dut):
    await connect_detector(dut, low_speed=False)


@cocotb.test()
async def connect_detector_low_speed(dut):
    await connect_detector(dut, low_speed=True)
