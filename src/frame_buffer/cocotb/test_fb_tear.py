"""Frame buffer (frame_buffer_interlaced): every output frame must show whole, recent fields.

Small video modes so the PSX and output vsyncs drift through every relative phase quickly:
  input  96 x 24 per field (interlaced, 48 line frame) or 96 x 48 progressive
  output frame_buffer_top with small VOUT_* parameters (see test_fb_tear.mk), 96 x 48 container

Every input pixel encodes its field number F, its line in the field and its burst (48 pixels) in
the line, so a burst written to the wrong place in DDR3 shows up as well as a stale field:
  r = F mod 256, g = 0x80 | line, b = 0x40 | (x // 48)
The field flag (vin_il_frame_i) toggles one line after vsync rises, as in gpu_videoout_async: vsync
at the bottom, the flag at the next line boundary. An output frame may then only show the latest
complete even field and odd field, two consecutive field numbers (one in progressive mode). A
third value, or an old one, is a slot the writer was overwriting (the moving bands on hardware).

  FBT_FRAMES (output frames to check), FBT_INTERLACE (1 / 0), FBT_IL_DELAY (lines after vsync)
  FBT_STALL_NS: the DDR3 stub stops for this long (nothing accepted or returned) at random times,
  about every FBT_STALL_GAP ns, like the controller busy with PSX GPU traffic. Every output row must
  then still be whole (all WIDTH pixels valid field colours), every pixel in its place, and the RTL
  underrun and lost write word counters 0.
"""

import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

from ddr_stub import ddr_stub

FRAMES = int(os.environ.get("FBT_FRAMES", "400"))
INTERLACE = os.environ.get("FBT_INTERLACE", "1") == "1"
IL_DELAY = int(os.environ.get("FBT_IL_DELAY", "1"))
STALL_NS = int(os.environ.get("FBT_STALL_NS", "0"))
STALL_GAP = int(os.environ.get("FBT_STALL_GAP", "3000"))

WIDTH = int(os.environ.get("FBT_WIDTH", "96"))   # input = container width (1:1); 288 for mid-line bursts
FIELD_LINES = 24 if INTERLACE else 48     # active lines per field
VBLANK = 6                                # blank lines per field
HTOT = WIDTH + int(os.environ.get("FBT_HBLANK", "30"))   # pixels per line
PIXDIV = int(os.environ.get("FBT_PIXDIV", "3"))         # vin clocks per pixel (input field a bit longer than an output frame)
# the image is centred in the output line (VOUT_WIDTH, test_fb_tear.mk FBT_VOUT_WIDTH): de covers all of it
X_OFFSET = (int(os.environ.get("FBT_VOUT_WIDTH", "128")) - WIDTH) // 2
VS_LINE = FIELD_LINES + 1                 # vsync starts here (after the active lines) ...
VS_LEN = 3                                # ... for this many lines


async def video_in(dut, state):
    """PSX style source on vin_clk_i: active lines first, then blanking with vsync."""
    d = dut
    for s in (d.vin_ce_i, d.vin_de_i, d.vin_vsync_i, d.vin_hsync_i, d.vin_il_frame_i):
        s.value = 0
    field = 1
    il = 0
    while not state["quit"]:
        for line in range(FIELD_LINES + VBLANK):
            for pix in range(HTOT):
                for clk in range(PIXDIV):
                    await RisingEdge(d.vin_clk_i)
                    last = clk == PIXDIV - 1
                    d.vin_ce_i.value = 1 if last else 0
                    active = line < FIELD_LINES and pix < WIDTH
                    d.vin_de_i.value = 1 if active else 0
                    d.vin_hsync_i.value = 1 if (WIDTH + 8 <= pix < WIDTH + 18) else 0
                    if pix == 0 and clk == 0:
                        # vsync rises at the start of VS_LINE; the field flag follows IL_DELAY lines later
                        d.vin_vsync_i.value = 1 if VS_LINE <= line < VS_LINE + VS_LEN else 0
                        if INTERLACE and line == VS_LINE + IL_DELAY:
                            il ^= 1
                            d.vin_il_frame_i.value = il
                    if active:
                        d.vin_r_i.value, d.vin_g_i.value, d.vin_b_i.value =                             field & 0xFF, 0x80 | line, 0x40 | (pix // 48)
                    else:
                        d.vin_r_i.value, d.vin_g_i.value, d.vin_b_i.value = 0xFC, 0xC0, 0x18
        state["fields"] = field
        field += 1


async def ddr_stalls(stub, state):
    rng = random.Random(1)
    while not state["quit"]:
        await Timer(int(rng.uniform(0.5, 1.5) * STALL_GAP), unit="ns")
        stub.stall_until = cocotb.simtime.get_sim_time(unit="ns") + STALL_NS


@cocotb.test()
async def no_tearing(dut):
    d = dut
    d.rstn_i.value = 0
    for s in (d.vin_hsync_i, d.vin_vsync_i, d.vin_de_i, d.vin_ce_i, d.vin_r_i, d.vin_g_i, d.vin_b_i,
              d.vin_il_frame_i):
        s.value = 0
    d.vin_width_i.value = WIDTH
    d.vin_height_i.value = 48
    d.vout_width_i.value = WIDTH
    d.vout_height_i.value = 48
    d.vout_bg_color_i.value = 0
    d.mem_busy_i.value = 0
    d.mem_rd_data_i.value = 0
    d.mem_rd_data_valid_i.value = 0
    d.dbg_clear_i.value = 0

    cocotb.start_soon(Clock(d.vin_clk_i, 18620, unit="ps").start())
    cocotb.start_soon(Clock(d.vout_clk_i, 13468, unit="ps").start())
    cocotb.start_soon(Clock(d.mem_clk_i, 11428, unit="ps").start())
    await Timer(100, unit="ns")
    d.rstn_i.value = 1
    await Timer(100, unit="ns")

    state = {"quit": False, "fields": 0}
    stub = ddr_stub(mem_size=int(os.environ.get("FBT_MEM_SIZE", "22")))
    # every write must land in a line's pixel data: word offset in the line (pitch: the power of 2
    # above the burst-rounded line length, fb_mem_control calc_line_width) below the words of WIDTH
    line_words = (WIDTH * 3 + 15) // 16
    line_len = -(-WIDTH // 48) * 9
    pitch = 2
    while line_len >= pitch:
        pitch *= 2
    stray = {"n": 0, "first": None}
    def check_write(addr):
        if (addr & (pitch - 1)) >= line_words:
            stray["n"] += 1
            if stray["first"] is None:
                stray["first"] = addr
    stub.on_write = check_write
    cocotb.start_soon(stub.run(d))
    cocotb.start_soon(video_in(d, state))
    if STALL_NS:
        cocotb.start_soon(ddr_stalls(stub, state))

    seen = set()
    rows = []          # field number per container row, in order (1:1 vertical: row k = input line k)
    row_v = None
    row_valid = 0
    row_first = False
    row_de = False
    row_col = 0
    misplaced = 0
    rows_short = 0
    rows_checked = 0
    parity_bad = 0
    checked = bad = 0
    frame = 0
    first_bad = None
    in_frame = False
    while frame < FRAMES:
        await FallingEdge(d.vout_clk_i)
        if d.vout_vsync_o.value == 1:
            if in_frame:
                in_frame = False
                frame += 1
                if seen and frame > 12:          # let the first frames fill all slots
                    checked += 1
                    lo, hi = min(seen), max(seen)
                    ok = (hi - lo) <= (1 if INTERLACE else 0) and len(seen) <= (2 if INTERLACE else 1)
                    if not ok:
                        bad += 1
                        if first_bad is None:
                            first_bad = (frame, sorted(seen), state["fields"])
                        if bad <= 5:
                            d._log.warning(f"output frame {frame}: fields {sorted(seen)} on screen "
                                           f"(input at field {state['fields']})")
                    # row k shows input line k: even lines come from odd fields (field 1 is even lines)
                    if INTERLACE and len(rows) == 48:
                        for k, f in enumerate(rows):
                            if (k % 2 == 0) != (f % 2 == 1):
                                parity_bad += 1
                                if parity_bad <= 3:
                                    d._log.warning(f"output frame {frame}: row {k} shows field {f}")
                                break
                seen = set()
                rows = []
            continue
        in_frame = True
        de = d.vout_de_o.value == 1
        # an output row is one run of de (v_count moves on a clock before the last pixel leaves
        # when the container fills the line)
        if de and not row_de:
            row_valid = 0
            row_col = 0
            row_first = True
            row_v = d.vout_v_count_o.value.to_unsigned()
        if row_de and not de and frame > 12:
            rows_checked += 1
            if 0 < row_valid < WIDTH:
                rows_short += 1
                if rows_short <= 3:
                    d._log.warning(f"output frame {frame} row {row_v}: {row_valid} of {WIDTH} pixels valid")
        row_de = de
        if de:
            r = d.vout_r_o.value.to_unsigned()
            g = d.vout_g_o.value.to_unsigned()
            b = d.vout_b_o.value.to_unsigned()
            if (g & 0xC0) == 0x80 and (b & 0xF0) == 0x40:
                row_valid += 1
                # field number (mod 256), unwrapped against the field the input is sending now
                f = state["fields"] + 1 - ((state["fields"] + 1 - r) & 0xFF)   # +1: the field being written
                seen.add(f)
                # row k of the 48 line frame is field line k // 2 (interlaced) or k
                k = len(rows) - (0 if row_first else 1)
                want_line = (k >> 1) if INTERLACE else k
                x = row_col - X_OFFSET
                if frame > 12 and ((b & 0x0F) != x // 48 or (g & 0x3F) != want_line):
                    misplaced += 1
                    if misplaced <= 3:
                        d._log.warning(f"output frame {frame} row {k} pixel {row_col}: from line {g & 0x3F} "
                                       f"burst {b & 0x0F}, expected line {want_line} burst {x // 48}")
                if row_first:
                    rows.append(f)       # field of the row's first valid pixel
                    row_first = False
            row_col += 1
    state["quit"] = True
    stub.destroy()
    underruns = d.dbg_underrun_lines_o.value.to_unsigned()
    max_lat = d.dbg_max_rd_latency_o.value.to_unsigned()
    try:
        wr = d.dbg_wr_o.value.to_unsigned()
    except AttributeError:      # a copy without the write side counters (FB_DIR)
        wr = 0
    lost, max_in, max_wait = wr >> 16, (wr >> 8) & 0xFF, (wr & 0xFF) * 8
    d._log.info(f"rows checked {rows_checked}, incomplete {rows_short}, misplaced pixels {misplaced}; RTL counters: "
                f"{underruns} underrun lines, max read latency {max_lat} mem cycles, {lost} write words lost, "
                f"input FIFO up to {max_in} words, write waited up to {max_wait} mem cycles (stall {STALL_NS} ns)")
    d._log.info(f"{checked} output frames checked, {bad} showed a stale or torn field, {parity_bad} wrong line order "
                f"({'interlaced' if INTERLACE else 'progressive'}, flag {IL_DELAY} line(s) after vsync)")
    assert bad == 0, f"{bad} of {checked} output frames torn, first: {first_bad}"
    assert parity_bad == 0, f"{parity_bad} output frames with lines from the wrong field"
    assert rows_short == 0, f"{rows_short} output rows with missing pixels"
    assert misplaced == 0, f"{misplaced} pixels from the wrong line or burst"
    assert underruns == 0, f"RTL counted {underruns} underrun lines"
    assert lost == 0, f"RTL counted {lost} lost write words"
    d._log.info(f"{stray['n']} writes past a line's {line_words} words (pitch {pitch})"
                + (f", first at word address {stray['first']:#x}" if stray['n'] else ""))
    assert stray["n"] == 0, f"{stray['n']} writes past the end of a line"
