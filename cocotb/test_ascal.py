import cocotb
from cocotb.triggers import RisingEdge, FallingEdge, ClockCycles, Timer
from cocotb.clock import Clock
from cv2 import imwrite
import numpy as np

from psx_vidgen import psx_vidgen
from ddram_model import ddr_model

quit_all_coro = False

# //1920x1080@60 PCLK=148.5MHz CEA
# reg  [11:0] WIDTH   = 1920;
# reg  [11:0] HFP     = 88;
# reg  [12:0] HS      = 48; !! this should be 44
# reg  [11:0] HBP     = 148;
# reg  [11:0] HEIGHT  = 1080;
# reg  [11:0] VFP     = 4;
# reg  [12:0] VS      = 5;
# reg  [11:0] VBP     = 36;
# reg         HDMI_PR = 0;

WIDTH = 1920
HFP = 88
HBP = 148
HS = 44
HEIGHT = 1080
VFP = 4
VBP = 36
VS = 5

# not sure if this will work...
videow = 800
videoh = 600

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
        await RisingEdge(dut.o_clk)
        if dut.o_ce.value == 1:
            pix_count += 1
            if dut.o_de.value == 1:
                active_pix_count += 1
        if dut.o_hs.value == 1 and not hsync_on:
            hsync_on = True
            dut._log.info(f"Hsync #{hsync_count}. Total pixels: {pix_count}. Active pixels: {active_pix_count}")
            hsync_count += 1
            if dut.o_vbl.value == 0:
                active_line_count += 1
            pix_count = 0
            active_pix_count = 0
        if dut.o_hs.value == 0 and hsync_on:
            hsync_on = False

        if dut.o_vs.value == 1 and not vsync_on:
            vsync_on = True
            dut._log.info(f"Vsync #{vsync_count}. Total lines: {hsync_count}. Active lines: {active_line_count}")
            hsync_count = 0
            active_line_count = 0
        if dut.o_vs.value == 0 and vsync_on:
            vsync_on = False

async def frame_in_saver(dut):
    global quit_all_coro

    vid_dat = np.zeros((240,320,3),dtype=np.uint8)
    vidx = 0
    vidy = 0
    frame_num = 0
    while not quit_all_coro:
        await RisingEdge(dut.i_clk)
        if dut.i_de.value == 1 and dut.i_ce.value == 1:
            vid_dat[vidy,vidx,0] = dut.i_b.value.to_unsigned()
            vid_dat[vidy,vidx,1] = dut.i_g.value.to_unsigned()
            vid_dat[vidy,vidx,2] = dut.i_r.value.to_unsigned()
            # dut._log.info(f"Recorded pixel {vidx}, {vidy} = {vid_dat[vidx,vidy,:]}")
            vidx += 1
            if vidx >= 320:
                # dut._log.info(f"New line! Completed line {vidy}")
                vidx = 0
                vidy += 1
                if vidy >= 240:
                    # frame done!
                    dut._log.info('Frame in done!')
                    imwrite(f'ascal_in_frame_{frame_num:03}.jpg', vid_dat)
                    vid_dat[:] = 0
                    frame_num += 1
                    vidy = 0
        else:
            if vidx != 0 or vidy != 0:
                if dut.i_vs.value.is_resolvable:
                    if dut.i_vs.value == 1:
                        dut._log.info('Early frame in write')
                        imwrite(f'ascal_in_frame_{frame_num:03}.jpg', vid_dat)
                        vid_dat[:] = 0
                        frame_num += 1
                        vidx = 0
                        vidy = 0


async def frame_out_saver(dut):
    global quit_all_coro

    vid_dat = np.zeros((HEIGHT,WIDTH,3),dtype=np.uint8)
    vidx = 0
    vidy = 0
    frame_num = 0
    while not quit_all_coro:
        await RisingEdge(dut.o_clk)
        if dut.o_de.value == 1:
            vid_dat[vidy,vidx,0] = dut.o_b.value.to_unsigned()
            vid_dat[vidy,vidx,1] = dut.o_g.value.to_unsigned()
            vid_dat[vidy,vidx,2] = dut.o_r.value.to_unsigned()
            # dut._log.info(f"Recorded pixel {vidx}, {vidy} = {vid_dat[vidx,vidy,:]}")
            vidx += 1
            if vidx >= WIDTH:
                # dut._log.info(f"New line! Completed line {vidy}")
                vidx = 0
                vidy += 1
                if vidy >= HEIGHT:
                    # frame done!
                    dut._log.info('Frame out done!')
                    imwrite(f'ascal_out_frame_{frame_num:03}.jpg', vid_dat)
                    vid_dat[:] = 0
                    frame_num += 1
                    vidy = 0
        else:
            if vidx != 0 or vidy != 0:
                if dut.o_vs.value.is_resolvable:
                    if dut.o_vs.value == 1:
                        dut._log.info('Early frame out write')
                        imwrite(f'ascal_out_frame_{frame_num:03}.jpg', vid_dat)
                        vid_dat[:] = 0
                        frame_num += 1
                        vidx = 0
                        vidy = 0

@cocotb.test()
async def test_ascal(dut):
    global quit_all_coro

    dut.i_r.value = 0
    dut.i_g.value = 0
    dut.i_b.value = 0
    dut.i_hs.value = 0
    dut.i_vs.value = 0
    dut.i_fl.value = 0
    dut.i_de.value = 0
    dut.i_ce.value = 0
    dut.i_clk.value = 0
    
    dut.o_ce.value = 0
    dut.o_clk.value = 0
    
    dut.o_border.value = 0
    
    dut.o_fb_ena.value = 0
    dut.o_fb_hsize.value = 0
    dut.o_fb_vsize.value = 0
    dut.o_fb_format.value = 0
    dut.o_fb_base.value = 0
    dut.o_fb_stride.value = 0
    
    dut.pal1_clk.value = 0
    dut.pal1_dw.value = 0
    
    dut.pal1_a.value = 0
    dut.pal1_wr.value = 0
    
    dut.pal_n.value = 0
    
    dut.pal2_clk.value = 0
    dut.pal2_dw.value = 0
    dut.pal2_a.value = 0
    dut.pal2_wr.value = 0
    
    dut.iauto.value = 0
    dut.himin.value = 0
    dut.himax.value = 0
    dut.vimin.value = 0
    dut.vimax.value = 0
    
    dut.run.value = 0
    dut.freeze.value = 0
    dut.mode.value = 0 
    dut.bob_deint.value = 0
    
    dut.htotal.value = 0
    dut.hsstart.value = 0
    dut.hsend.value = 0
    dut.hdisp.value = 0
    dut.hmin.value = 0
    dut.hmax.value = 0
    dut.vtotal.value = 0
    dut.vsstart.value = 0
    dut.vsend.value = 0
    dut.vdisp.value = 0
    dut.vmin.value = 0
    dut.vmax.value = 0
    dut.vrr.value = 0
    dut.vrrmax.value = 0
    dut.swblack.value = 0
    
    dut.format.value = 0
    
    dut.poly_clk.value = 0
    dut.poly_dw.value = 0
    dut.poly_a.value = 0
    dut.poly_wr.value = 0
    
    dut.avl_clk.value = 0
    dut.avl_waitrequest.value = 0
    dut.avl_readdata.value = 0
    dut.avl_readdatavalid.value = 0

    dut.reset_na.value = 0

    vidgen = psx_vidgen(image = 'Resident Evil 2026-03-07-22-02-04.png')
    ddr = ddr_model(False, 
        {"clk": dut.avl_clk,
         "busy": dut.avl_waitrequest, 
         "dout": dut.avl_readdata,
         "dout_ready": dut.avl_readdatavalid,
         "we": dut.avl_write,
         "be": dut.avl_byteenable,
         "rd": dut.avl_read,
         "burstcnt": dut.avl_burstcount,
         "addr": dut.avl_address,
         "din": dut.avl_writedata})

    cocotb.start_soon(Clock(dut.i_clk, 18.62, "ns").start()) # 53.693 MHz (clk_ihdmi)
    cocotb.start_soon(Clock(dut.o_clk, 6.734, "ns").start()) # 148.5 MHz (clk_hdmi)
    cocotb.start_soon(Clock(dut.poly_clk, 29.526, "ns").start()) # 33.8688 MHz (clk_sys)
    cocotb.start_soon(Clock(dut.pal1_clk, 40.69, "ns").start()) # 24.576 MHz (pll_audio, clk_audio, clk_pal)
    cocotb.start_soon(Clock(dut.avl_clk, 10, "ns").start()) # 100 MHz (clk_100m)

    await Timer(100, 'us')

    cocotb.start_soon(vidgen.run(dut.i_clk, dut.i_ce, dut.i_de, dut.i_vs, dut.i_hs, dut.i_r, dut.i_g, dut.i_b))
    cocotb.start_soon(ddr.run(dut))
    cocotb.start_soon(frame_out_saver(dut))
    cocotb.start_soon(frame_in_saver(dut))


    # cocotb.start_soon(vid_stats_talker(dut))
    dut.reset_na.value = 1
    dut.o_ce.value = 1
    dut.run.value = 1

    dut.iauto.value = 1
    dut.htotal.value = WIDTH + HFP + HBP + HS
    dut.hsstart.value = WIDTH + HFP
    dut.hsend.value = WIDTH + HFP + HS
    dut.hdisp.value = WIDTH
    dut.vtotal.value = HEIGHT + VFP + VBP + VS
    dut.vsstart.value = HEIGHT + VFP
    dut.vsend.value = HEIGHT + VFP + VS
    dut.vdisp.value = HEIGHT
    dut.hmin.value = (WIDTH - videow) // 2
    dut.hmax.value = ((WIDTH - videow) // 2) + videow - 1
    dut.vmin.value = (HEIGHT - videoh) // 2
    dut.vmax.value = ((HEIGHT - videoh) // 2) + videoh - 1
    dut.vrrmax.value = HEIGHT + VBP + VS + 1

    # dut.fb_en.value = 1

    # mode
    # .mode     ({~lowlat,LFB_EN ? LFB_FLT : |scaler_flt,2'b00}),
    # with lowlat disabled, LFB_EN, then mode is 0b01000 (triple buffering, nearest neighbor)
    dut.mode.value = 0b01000
    # dut.mode.value = 0b00000 # low latency enabled

    # (FB_EN | FB_FMT_RxB | FB_FMT_8888)); // format, enable flag
    # define FB_FMT_565  0b00100
    # define FB_FMT_1555 0b01100
    # define FB_FMT_888  0b00101
    # define FB_FMT_8888 0b00110
    # define FB_FMT_PAL8 0b00011
    # define FB_FMT_RxB  0b10000
    # define FB_EN       0x8000

    # so the 16-bit value is set to 0x8016

    # 0: {LFB_EN,LFB_FLT,LFB_FMT} <= {io_din[15], io_din[14], io_din[5:0]};

    # meaning LFB_EN is 1, LFB_FLT is 0, LFB_FMT is 0x16 (0b010110)

    # uint32_t fb_addr = FB_ADDR + (FB_SIZE * 4 * n) + (n ? 0 : 4096);
    # FB_SIZE is 1920x1024
    # define FB_ADDR  (0x20000000 + (32*1024*1024)) // 512mb + 32mb(Core's fb)
    # n is usually 0
    # 
    # fb_width is set to psx video width or 1024
    # fb_height is set to psx video height or 512
    # fb_stride is set to fb_width*4

    dut.o_fb_ena.value = 1
    dut.o_fb_hsize.value = 320
    dut.o_fb_vsize.value = 240
    dut.o_fb_format.value = 0x16
    # dut.o_fb_base.value = 0x20000000 + (32*1024*1024)
    dut.o_fb_base.value = 0
    dut.o_fb_stride.value = 320*4

    for i in range(100):
        await Timer(1, 'ms')
        dut._log.info(f"{i+1} ms elapsed")

    vidgen.destroy()

    await Timer(10, 'us')

    quit_all_coro = True

    ddr.dump_ram('ascal_vram_dump.txt')
