"""osd_apb: MiSTer's OSD between the frame buffer and HDMI, written through APB.

tb_osd.sv makes the video (blanking first, active area at the end of each line, like
fb_read_control) with blue fixed at 0x81, red / green from the pixel counters. Checks:
  1. OSD off: every output pixel, de and the delayed cx / cy match the input 4 clocks earlier.
  2. A random highres bitmap (256 x 128) written over APB and enabled: the pixels whose blue
     changed form one box, of the size osd.sv gives for this display (OSD_W x OSD_H), every OSD
     pixel cell in it is uniform and shows the written bit, the other channels are the dimmed input
     (osd.sv: {pixel, pixel, OSD_COLOR bit, input[7:3]}), and everything outside the box is the
     unchanged input.
  3. Disabled again: the picture is clean.
Display size from OSD_H_ACTIVE / OSD_V_ACTIVE (defaults 1280 x 720, the real HDMI mode).
"""

import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, ReadOnly, RisingEdge

H_ACTIVE = int(os.environ.get("OSD_H_ACTIVE", "1280"))
H_TOTAL = int(os.environ.get("OSD_H_TOTAL", "1650"))
V_ACTIVE = int(os.environ.get("OSD_V_ACTIVE", "720"))
V_TOTAL = int(os.environ.get("OSD_V_TOTAL", "750"))
H_BLANK = H_TOTAL - H_ACTIVE
V_BLANK = V_TOTAL - V_ACTIVE
OSD_COLOR = 0b101  # tb_osd.sv

# osd.sv sizing: pixel width = (active width >> 9) clocks when that is over 1, else 1; pixel
# height by active lines: < 320 -> 1, < 640 -> 2, < 960 -> 3 ...
PIX_W = (H_ACTIVE >> 9) if (H_ACTIVE >> 9) > 1 else 1
PIX_H = 1 if V_ACTIVE < 320 else 2 if V_ACTIVE < 640 else 3 if V_ACTIVE < 960 else 4
OSD_W, OSD_H = 256 * PIX_W, 128 * PIX_H


async def apb_write(d, addr, data):
    await FallingEdge(d.APB_PCLK)
    d.APB_PSEL.value = 1
    d.APB_PENABLE.value = 0
    d.APB_PWRITE.value = 1
    d.APB_PADDR.value = addr
    d.APB_PWDATA.value = data
    await FallingEdge(d.APB_PCLK)
    d.APB_PENABLE.value = 1
    await FallingEdge(d.APB_PCLK)
    d.APB_PSEL.value = 0
    d.APB_PENABLE.value = 0


async def apb_read(d, addr):
    await FallingEdge(d.APB_PCLK)
    d.APB_PSEL.value = 1
    d.APB_PENABLE.value = 0
    d.APB_PWRITE.value = 0
    d.APB_PADDR.value = addr
    await FallingEdge(d.APB_PCLK)
    d.APB_PENABLE.value = 1
    await FallingEdge(d.APB_PCLK)
    v = d.APB_PRDATA.value.to_unsigned()
    d.APB_PSEL.value = 0
    d.APB_PENABLE.value = 0
    return v


async def osd_command(d, words):
    await apb_write(d, 0x00, 1)           # select
    for w in words:
        await apb_write(d, 0x04, w)
    await apb_write(d, 0x00, 0)           # deselect (enable / disable take effect here)


async def wait_frames(d, n):
    for _ in range(n):
        while True:
            await RisingEdge(d.clk_video)
            if d.cx_o.value.to_unsigned() == 0 and d.cy_o.value.to_unsigned() == 0:
                break


async def capture_frame(d):
    """One output frame: {(x, y): (r, g, b)} for active pixels (x, y from 0), plus mismatches of
    de / passthrough channels found on the way."""
    await wait_frames(d, 1)
    pix = {}
    errors = []
    for _ in range(H_TOTAL * V_TOTAL):
        await RisingEdge(d.clk_video)
        await ReadOnly()
        cx = d.cx_o.value.to_unsigned()
        cy = d.cy_o.value.to_unsigned()
        # the input pixel came with cx one later (tb_osd.sv): with cx 0 it is the previous line's last
        src_x = (cx - 1) % H_TOTAL
        src_y = cy if cx else (cy - 1) % V_TOTAL
        active = src_x >= H_BLANK and src_y >= V_BLANK
        if int(d.de_o.value) != int(active):
            if len(errors) < 5:
                errors.append(f"de {d.de_o.value} at cx {cx} cy {cy}")
        if active:
            pix[(src_x - H_BLANK, src_y - V_BLANK)] = (d.r_o.value.to_unsigned(), d.g_o.value.to_unsigned(),
                                                    d.b_o.value.to_unsigned())
    return pix, errors


def input_pixel(x, y):
    sx = x + H_BLANK
    sy = y + V_BLANK
    return 0x80 | (sx & 0x7F), 0x80 | (sy & 0x3F), 0x81


def dim(v, color_bit, on):
    return (0xC0 if on else 0) | (color_bit << 5) | (v >> 3)


async def start(d):
    cocotb.start_soon(Clock(d.APB_PCLK, 20, unit="ns").start())
    cocotb.start_soon(Clock(d.clk_video, 13468, unit="ps").start())
    d.APB_PRSTN.value = 0
    d.APB_PSEL.value = 0
    d.APB_PENABLE.value = 0
    d.APB_PWRITE.value = 0
    d.APB_PADDR.value = 0
    d.APB_PWDATA.value = 0
    await ClockCycles(d.APB_PCLK, 5)
    d.APB_PRSTN.value = 1
    await ClockCycles(d.APB_PCLK, 5)


def check_clean(d, pix, errors, what):
    bad = 0
    for (x, y), v in pix.items():
        if v != input_pixel(x, y):
            bad += 1
            if bad <= 3:
                d._log.warning(f"{what}: pixel ({x}, {y}) {v}, input {input_pixel(x, y)}")
    for e in errors:
        d._log.warning(f"{what}: {e}")
    assert len(pix) == H_ACTIVE * V_ACTIVE, f"{what}: {len(pix)} active pixels"
    assert not errors, f"{what}: de wrong"
    assert bad == 0, f"{what}: {bad} pixels differ from the input"


@cocotb.test()
async def osd_draws_bitmap(dut):
    d = dut
    await start(d)
    ident = await apb_read(d, 0x00)
    assert ident >> 16 == 0x05D1, f"CTRL read {ident:#x}"

    pix, errors = await capture_frame(d)
    check_clean(d, pix, errors, "OSD off")
    d._log.info(f"OSD off: {H_ACTIVE} x {V_ACTIVE} output matches the input (pixels, de, cx / cy)")

    rng = random.Random(5)
    bitmap = [rng.randrange(256) for _ in range(4096)]
    await osd_command(d, [0x28])               # highres (128 lines); its own command: the start
    await osd_command(d, [0x20] + bitmap)      # line is bits 4:0, so 0x28 would start at line 8
    await osd_command(d, [0x41])               # enable
    st = await apb_read(d, 0x00)
    assert st & 2, f"osd_status not set after enable ({st:#x})"
    await wait_frames(d, 5)                    # osd.sv shows it two updates (every other frame) later
    pix, errors = await capture_frame(d)
    assert not errors, errors

    box = [(x, y) for (x, y), v in pix.items() if v[2] != 0x81]
    assert box, "no OSD pixels"
    x0 = min(x for x, _ in box); x1 = max(x for x, _ in box)
    y0 = min(y for _, y in box); y1 = max(y for _, y in box)
    w, h = x1 - x0 + 1, y1 - y0 + 1
    d._log.info(f"OSD box at ({x0}, {y0}), {w} x {h} (expected {OSD_W} x {OSD_H}: OSD pixel "
                f"{PIX_W} x {PIX_H})")
    assert (w, h) == (OSD_W, OSD_H), f"OSD box {w} x {h}"
    assert len(box) == w * h, f"OSD box not a rectangle: {len(box)} of {w * h} pixels"

    bad_bits = bad_dim = outside = 0
    for (x, y), v in pix.items():
        inp = input_pixel(x, y)
        if not (x0 <= x <= x1 and y0 <= y <= y1):
            if v != inp:
                outside += 1
            continue
        col = (x - x0) // PIX_W
        row = (y - y0) // PIX_H
        bit = (bitmap[(row >> 3) * 256 + col] >> (row & 7)) & 1
        exp = (dim(inp[0], (OSD_COLOR >> 2) & 1, bit), dim(inp[1], (OSD_COLOR >> 1) & 1, bit),
               dim(inp[2], OSD_COLOR & 1, bit))
        if v != exp:
            if (v[2] & 0xC0 == 0xC0) != bool(bit):
                bad_bits += 1
                if bad_bits <= 3:
                    d._log.warning(f"pixel ({x}, {y}) = OSD ({col}, {row}): {'on' if v[2] & 0x80 else 'off'}, "
                                   f"bitmap bit {bit}")
            else:
                bad_dim += 1
                if bad_dim <= 3:
                    d._log.warning(f"pixel ({x}, {y}): {v}, expected {exp}")
    d._log.info(f"OSD on: {bad_bits} wrong bitmap pixels, {bad_dim} wrongly tinted, {outside} changed "
                f"outside the box")
    assert bad_bits == 0 and bad_dim == 0 and outside == 0

    await osd_command(d, [0x40])               # disable
    await wait_frames(d, 2)
    pix, errors = await capture_frame(d)
    check_clean(d, pix, errors, "OSD disabled again")
    d._log.info("disabled again: output matches the input")


@cocotb.test()
async def osd_info_window(dut):
    """Info mode (command 0x45, MiSTer's popups): x, y, width / 8, height / 8, rotation. Finds where
    the window lands for a few x / y, checks its size and that it shows the bitmap's top-left
    corner, and that the picture outside is untouched (no dimming)."""
    d = dut
    await start(d)
    rng = random.Random(7)
    bitmap = [rng.randrange(1, 255) for _ in range(4096)]
    await osd_command(d, [0x20] + bitmap)
    W8, H8 = 24, 2                               # 24 characters, 2 text rows
    for (ix, iy) in [(0, 0), (8, 8), (40, 100), (100, 200)]:
        await osd_command(d, [0x45, ix, iy, W8, H8, 0])
        st = await apb_read(d, 0x00)
        await wait_frames(d, 5)
        pix, errors = await capture_frame(d)
        assert not errors, errors
        box = [(x, y) for (x, y), v in pix.items() if v[2] != 0x81]
        if not box:
            d._log.warning(f"info x {ix} y {iy}: nothing shown")
            continue
        x0 = min(x for x, _ in box); x1 = max(x for x, _ in box)
        y0 = min(y for _, y in box); y1 = max(y for _, y in box)
        w, h = x1 - x0 + 1, y1 - y0 + 1
        d._log.info(f"info x {ix} y {iy}: box at ({x0}, {y0}), {w} x {h}; osd_status {(st >> 1) & 1}")
        assert (w, h) == (W8 * 8 * PIX_W, H8 * 8 * PIX_H), f"info box {w} x {h}"
        bad = outside = 0
        for (x, y), v in pix.items():
            inp = input_pixel(x, y)
            if not (x0 <= x <= x1 and y0 <= y <= y1):
                outside += v != inp
                continue
            col = (x - x0) // PIX_W
            row = (y - y0) // PIX_H
            bit = (bitmap[(row >> 3) * 256 + col] >> (row & 7)) & 1
            bad += ((v[2] & 0xC0) == 0xC0) != bool(bit)
        d._log.info(f"info x {ix} y {iy}: {bad} wrong bitmap pixels, {outside} changed outside")
        assert bad == 0 and outside == 0
    await osd_command(d, [0x40])
    await wait_frames(d, 2)
    pix, errors = await capture_frame(d)
    check_clean(d, pix, errors, "info window disabled")
