"""usb_host_wb: every XFER write must produce a DONE, including one written while the engine
sends the 1 ms SOF (it used to be dropped silently, which froze the firmware's port).

Full speed, SOF on, a device that never answers: every IN ends in a timeout.
  USBX_TARGETED (XFERs written during a SOF), USBX_RANDOM (XFERs at random times)
"""

import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

CTRL, STATUS, IRQ, XFER, RESULT = 0x00, 0x04, 0x08, 0x0C, 0x10
TARGETED = int(os.environ.get("USBX_TARGETED", "12"))
RANDOM = int(os.environ.get("USBX_RANDOM", "12"))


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

    async def read(self, adr):
        return await self.access(adr)

    async def write(self, adr, data):
        await self.access(adr, data, we=True)


@cocotb.test()
async def xfer_never_dropped(dut):
    rng = random.Random(1)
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
    await wb.write(CTRL, 0x01 | 0x04)               # PHY on, full speed, SOF on
    await Timer(1100, unit="us")                    # let SOFs run

    in_xfer = (1 << 0) | (1 << 7) | (2 << 12)       # IN, address 1, endpoint 1
    during_sof = 0
    for n in range(TARGETED + RANDOM):
        if n < TARGETED:
            # wait for a SOF on the wire: busy with nothing of ours queued
            for _ in range(200000):
                if (await wb.read(STATUS)) & 0x4:
                    break
            else:
                assert False, "never saw the SOF busy"
            during_sof += 1
        else:
            await Timer(rng.randint(1, 1500), unit="us")
        await wb.write(XFER, in_xfer)
        done = False
        for _ in range(3000):                       # a transaction finishes within ~1 frame
            if (await wb.read(IRQ)) & 1:
                done = True
                break
            await Timer(1, unit="us")
        assert done, f"XFER {n} ({'during a SOF' if n < TARGETED else 'random time'}): no DONE"
        res = await wb.read(RESULT)
        assert res & 0x100, f"XFER {n}: expected a timeout result, got {res:#x}"
        await wb.write(IRQ, 1)
    dut._log.info(f"{TARGETED + RANDOM} XFERs ({during_sof} written during a SOF), each one DONE")
