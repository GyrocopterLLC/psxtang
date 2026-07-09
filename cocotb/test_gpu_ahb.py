import math

import cocotb
import cv2
import numpy as np
from ahb_mem_model import *
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer
from gpu import *

SCR_W = 320
SCR_H = 240

quit_all_coro = False


async def start_clocks(dut):
    global quit_all_coro

    # clk1x = 33.8688 MHz
    # clk2x = 67.7376 MHz (exactly 2x clk1x)
    # clkvid = 53.693175 MHz (about 1.585x clk1x)

    cocotb.start_soon(Clock(dut.clk1x, 29.52, "ns").start())
    cocotb.start_soon(Clock(dut.clk2x, 14.76, "ns").start())
    # cocotb.start_soon(Clock(dut.clk3x, 9.84, 'ns').start())
    cocotb.start_soon(Clock(dut.clkvid, 18.62, "ns").start())

    while not quit_all_coro:
        await RisingEdge(dut.clk1x)
        dut.clk2xIndex.value = 1
        """dut.clk3xIndex.value = 1"""

        # wait for falling edges:
        # make sure we don't accidentally trigger the
        # rising edge of the faster clock on the same
        # cycle as the rising edge of the slower clock
        """await FallingEdge(dut.clk3x) """
        await FallingEdge(dut.clk2x)
        """await RisingEdge(dut.clk3x)
        dut.clk3xIndex.value = 0"""
        await RisingEdge(dut.clk2x)
        dut.clk2xIndex.value = 0


async def frame_saver(dut):
    global quit_all_coro

    vid_dat = np.zeros((320, 240, 3), dtype=np.uint8)
    vidx = 0
    vidy = 0
    frame_num = 0
    while not quit_all_coro:
        await RisingEdge(dut.video_ce)
        if dut.video_hblank.value == 0 and dut.video_vblank.value == 0:
            vid_dat[vidx, vidy, 0] = dut.video_r.value.to_unsigned()
            vid_dat[vidx, vidy, 1] = dut.video_g.value.to_unsigned()
            vid_dat[vidx, vidy, 2] = dut.video_b.value.to_unsigned()
            # dut._log.info(f"Recorded pixel {vidx}, {vidy} = {vid_dat[vidx,vidy,:]}")
            vidx += 1
            if vidx >= 320:
                dut._log.info(f"New line! Completed line {vidy}")
                vidx = 0
                vidy += 1
                if vidy >= 240:
                    # frame done!
                    dut._log.info("Frame done!")
                    cv2.imwrite(
                        f"frame_{frame_num:03}.jpg",
                        np.transpose(vid_dat, axes=(1, 0, 2)),
                    )
                    vid_dat[:] = 0
                    frame_num += 1
                    vidy = 0
        else:
            if vidx != 0 or vidy != 0:
                if dut.video_vsync.value == 1:
                    dut._log.info("Early frame write")
                    cv2.imwrite(
                        f"frame_{frame_num:03}.jpg",
                        np.transpose(vid_dat, axes=(1, 0, 2)),
                    )
                    vid_dat[:] = 0
                    frame_num += 1
                    vidx = 0
                    vidy = 0


async def vid_stats_talker(dut):
    global quit_all_coro

    hsync_on = False
    vsync_on = False
    pix_count = 0
    active_pix_count = 0
    active_line_count = 0
    hsync_count = 0
    vsync_count = 0

    while not quit_all_coro:
        await RisingEdge(dut.clkvid)
        if dut.video_ce.value == 1:
            pix_count += 1
            if dut.video_hblank.value == 0 and dut.video_vblank.value == 0:
                active_pix_count += 1
        if dut.video_hsync.value == 1 and not hsync_on:
            hsync_on = True
            dut._log.info(
                f"Hsync #{hsync_count}. Total pixels: {pix_count}. Active pixels: {active_pix_count}"
            )
            hsync_count += 1
            if dut.video_vblank.value == 0:
                active_line_count += 1
            pix_count = 0
            active_pix_count = 0
        if dut.video_hsync.value == 0 and hsync_on:
            hsync_on = False

        if dut.video_vsync.value == 1 and not vsync_on:
            vsync_on = True
            dut._log.info(
                f"Vsync #{vsync_count}. Total lines: {hsync_count}. Active lines: {active_line_count}"
            )
            hsync_count = 0
            active_line_count = 0
        if dut.video_vsync.value == 0 and vsync_on:
            vsync_on = False


@cocotb.test()
async def test_gpu(dut):
    global quit_all_coro

    dut.clk1x.value = 0
    dut.clk2x.value = 0
    dut.clk2xIndex.value = 0
    dut.clkvid.value = 0
    dut.ce.value = 0
    dut.reset.value = 0

    dut.bus_addr.value = 0
    dut.bus_dataWrite.value = 0
    dut.bus_read.value = 0
    dut.bus_write.value = 0

    dut.vram_HRDATA.value = 0
    dut.vram_HREADY.value = 0
    dut.vram_HRESP.value = 0

    cocotb.start_soon(start_clocks(dut))

    ahb_mem = ahb_mem_model(randomize=False)
    cocotb.start_soon(ahb_mem.run(dut))
    cocotb.start_soon(frame_saver(dut))
    cocotb.start_soon(vid_stats_talker(dut))

    await Timer(10, "ns")
    dut.reset.value = 1
    await Timer(10, "ns")
    dut.reset.value = 0
    dut.ce.value = 1
    await Timer(100, "ns")
    # await send_triangle(dut, 160, 120, 240)
    # await gpu_soft_reset(dut)

    # await Timer(100, 'ns')
    # await gpu_send_gp1(dut, 0x03 << 24) # display enable
    cocotb.log.info("Sending initialization")
    await init_video(dut, SCR_W, SCR_H)
    await Timer(1, "us")
    await RisingEdge(dut.clk1x)
    cocotb.log.info("Set dithering = 0")
    await setDithering(dut, 0)

    cocotb.log.info("Sending triangle")
    await send_triangle(dut, SCR_W // 4, SCR_H // 4, 120)
    # await send_triangle(dut, 3*SCR_W//4, SCR_H//4, 120)
    await Timer(500, "us")
    await RisingEdge(dut.clk1x)
    cocotb.log.info("Sending vram to vram command")
    await send_vram_vram(dut, (100, 50), (200, 100), (64, 16))

    await Timer(1, "ms")

    cocotb.log.info("Set dithering = 1")
    await setDithering(dut, 1)
    cocotb.log.info("Sending triangle")
    await send_triangle(dut, SCR_W / 2, 3 * SCR_H // 4, 120)
    await RisingEdge(dut.video_vsync)  # first frame, kinda junk
    await Timer(1, "ms")
    await RisingEdge(dut.video_vsync)  # second frame should look good
    await Timer(2, "ms")
    await RisingEdge(
        dut.video_vsync
    )  # and one more frame should have correct timing from previous
    await Timer(2, "ms")

    quit_all_coro = True
    ahb_mem.destroy()

    ahb_mem.dump_ram("vram_dump.txt")
    dut._log.info(f"total bytes written = {ahb_mem.bytes_written}")
