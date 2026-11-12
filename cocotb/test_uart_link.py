"""uart_link: the loader and the AE350 console sharing one UART (tb_uart_link.sv).

The host side is driven and decoded at the real 2 Mbaud. Checks:
  - plain bytes and console (0x05) frames reach the console RX FIFO, other frames are skipped
  - loader frames still work (write, read back, CPU reset) while the console sends at full rate,
    with every console byte delivered in order and 0xAA escaped
  - a cut-off loader frame is dropped after the timeout and the loader recovers

    make -f test_uart_link.mk
"""

import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer, First

BIT_NS = 500                    # 2 Mbaud
CON_DATA, CON_STATUS, CON_CTRL = 0x00, 0x04, 0x08


# ------------------------------------------------------------------------------------------------
# host UART

async def uart_send(dut, data):
    for b in data:
        dut.rxd.value = 0
        await Timer(BIT_NS, "ns")
        for i in range(8):
            dut.rxd.value = (b >> i) & 1
            await Timer(BIT_NS, "ns")
        dut.rxd.value = 1
        await Timer(BIT_NS, "ns")


class UartMonitor:
    """Collects the bytes the FPGA sends."""

    def __init__(self, dut):
        self.dut = dut
        self.bytes = bytearray()
        cocotb.start_soon(self.run())

    async def run(self):
        while True:
            await FallingEdge(self.dut.txd)
            await Timer(BIT_NS // 2, "ns")
            if self.dut.txd.value != 0:
                continue                        # glitch
            b = 0
            for i in range(8):
                await Timer(BIT_NS, "ns")
                b |= int(self.dut.txd.value) << i
            await Timer(BIT_NS, "ns")
            assert self.dut.txd.value == 1, "framing error on TxD"
            self.bytes.append(b)


def decode_stream(buf):
    """Split what the FPGA sent into console bytes and loader frames (cmd, params)."""
    console = bytearray()
    frames = []
    i = 0
    while i < len(buf):
        if buf[i] != 0xAA:
            console.append(buf[i])
            i += 1
            continue
        assert i + 4 <= len(buf), "frame header cut off"
        n = buf[i + 1] << 8 | buf[i + 2]
        cmd = buf[i + 3]
        params = bytes(buf[i + 4:i + 4 + n])
        assert len(params) == n, "frame cut off"
        if cmd == 0x05:
            console += params
        else:
            frames.append((cmd, params))
        i += 4 + n
    return bytes(console), frames


def frame(cmd, params=b""):
    return bytes([0xAA, len(params) >> 8, len(params) & 0xFF, cmd]) + bytes(params)


# ------------------------------------------------------------------------------------------------
# APB

async def apb_write(dut, addr, data):
    await RisingEdge(dut.clk)
    dut.psel.value, dut.pwrite.value, dut.paddr.value, dut.pwdata.value = 1, 1, addr, data
    dut.penable.value = 0
    await RisingEdge(dut.clk)
    dut.penable.value = 1
    await RisingEdge(dut.clk)
    dut.psel.value, dut.penable.value = 0, 0


async def apb_read(dut, addr):
    await RisingEdge(dut.clk)
    dut.psel.value, dut.pwrite.value, dut.paddr.value = 1, 0, addr
    dut.penable.value = 0
    await RisingEdge(dut.clk)
    dut.penable.value = 1
    await FallingEdge(dut.clk)
    v = int(dut.prdata.value)
    await RisingEdge(dut.clk)
    dut.psel.value, dut.penable.value = 0, 0
    return v


async def console_read_all(dut):
    out = bytearray()
    while True:
        v = await apb_read(dut, CON_DATA)
        if not (v >> 8) & 1:
            return bytes(out)
        out.append(v & 0xFF)


async def console_write(dut, data):
    """printf-like: wait while the TX FIFO is full."""
    for b in data:
        while (await apb_read(dut, CON_STATUS)) & 1:
            pass
        await apb_write(dut, CON_DATA, b)


async def setup(dut):
    cocotb.start_soon(Clock(dut.clk, 20, "ns").start())
    cocotb.start_soon(Clock(dut.mem_clk, 11428, "ps").start())
    dut.rxd.value = 1
    dut.psel.value, dut.penable.value, dut.pwrite.value = 0, 0, 0
    dut.paddr.value, dut.pwdata.value = 0, 0
    dut.rstn.value, dut.presetn.value = 0, 0
    await ClockCycles(dut.clk, 10)
    dut.rstn.value, dut.presetn.value = 1, 1
    await ClockCycles(dut.clk, 10)
    return UartMonitor(dut)


async def wait_quiet(mon, ns=30000):
    """Until nothing new has arrived for `ns`."""
    while True:
        n = len(mon.bytes)
        await Timer(ns, "ns")
        if len(mon.bytes) == n:
            return


# ------------------------------------------------------------------------------------------------

@cocotb.test()
async def console_input(dut):
    """Plain bytes and 0x05 frames go to the console; other frames do not."""
    await setup(dut)
    st = await apb_read(dut, CON_STATUS)
    assert st >> 16 == 0xC0E5, f"ID {st >> 16:04x}"

    await uart_send(dut, b"hi" + frame(0x05, b"A\xaaB") + frame(0x77, b"\x01\x02\xaa") + b"!")
    await Timer(2000, "ns")
    got = await console_read_all(dut)
    assert got == b"hiA\xaaB!", got

    # interrupt follows the RX FIFO when enabled
    await apb_write(dut, CON_CTRL, 1)
    assert dut.con_irq.value == 0
    await uart_send(dut, b"x")
    await Timer(2000, "ns")
    assert dut.con_irq.value == 1
    assert await console_read_all(dut) == b"x"
    await RisingEdge(dut.clk)
    assert dut.con_irq.value == 0


@cocotb.test()
async def console_overflow(dut):
    """RX bytes beyond the FIFO are dropped and flagged."""
    await setup(dut)
    await uart_send(dut, bytes(range(70)))      # FIFO holds 64
    await Timer(2000, "ns")
    st = await apb_read(dut, CON_STATUS)
    assert st & 8, "overflow not flagged"
    assert await console_read_all(dut) == bytes(range(64))
    await apb_write(dut, CON_CTRL, 2)
    assert not (await apb_read(dut, CON_STATUS)) & 8


@cocotb.test()
async def loader_with_console_traffic(dut):
    """Loader frames work and stay whole while the console sends at full rate."""
    mon = await setup(dut)
    random.seed(1)
    text = bytes(random.choice(b"abcdefgh \n\xaa") for _ in range(1500))
    writer = cocotb.start_soon(console_write(dut, text))

    assert dut.cpu_reset.value == 1
    await uart_send(dut, frame(0x11, b"\x01"))          # release the CPU
    await Timer(2000, "ns")
    assert dut.cpu_reset.value == 0

    data = bytes(random.getrandbits(8) for _ in range(256))
    addr = 0x200
    await uart_send(dut, frame(0x12, addr.to_bytes(4, "little") + data))
    await uart_send(dut, frame(0x14, addr.to_bytes(4, "little") + len(data).to_bytes(2, "little")))
    await uart_send(dut, frame(0x14, (addr + 64).to_bytes(4, "little") + (32).to_bytes(2, "little")))

    await writer
    await wait_quiet(mon)
    console, frames = decode_stream(mon.bytes)
    assert console == text, "console text lost or reordered"
    replies = [p for c, p in frames if c == 0x94]
    assert len(replies) == 2, frames
    for r, (a, n) in zip(replies, [(addr, 256), (addr + 64, 32)]):
        assert int.from_bytes(r[0:4], "little") == a
        assert r[4:4 + n] == data[a - addr:a - addr + n], "read back differs"
        assert r[4 + n] == 0, "timeouts"
    dut._log.info(f"{len(mon.bytes)} bytes sent, {len(console)} console, {len(frames)} loader frames")


@cocotb.test()
async def loader_frame_cut_off(dut):
    """A loader frame that stops arriving is dropped; the next one works."""
    mon = await setup(dut)
    await uart_send(dut, bytes([0xAA, 0x00, 0x20, 0x12, 0x00, 0x01]))   # 32 bytes promised, 2 sent
    await Timer(1_200_000, "ns")                                        # timeout is 1 ms here
    await uart_send(dut, b"ok")
    await uart_send(dut, frame(0x14, (0).to_bytes(4, "little") + (16).to_bytes(2, "little")))
    await wait_quiet(mon)
    console, frames = decode_stream(mon.bytes)
    assert frames and frames[0][0] == 0x94 and int.from_bytes(frames[0][1][0:4], "little") == 0, frames
    assert await console_read_all(dut) == b"ok"
