import cocotb
from cocotb.clock import Clock
from cocotb.simtime import get_sim_time
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer, First
from enum import Enum, auto
from ddr_model import ddr_model
from sdram_model import sdram_model
from tqdm import tqdm
import os
import sys
import numpy as np
import cv2
import wave

image_prefix = "test_psx_frame"
soundfile = "test_psx.wav"

# input files, relative to this cocotb directory (works from Windows and WSL); override from the environment
BIOS_FILE = os.environ.get("PSX_BIOS", "../../../../psx/bios/ps-30a.bin")
RAM_INIT_FILE = os.environ.get("PSX_RAM_INIT", "../../../../fpga/psx_mister/cocotb/cputest/duckstation_ps30a_mem_at_shell.bin")
EXE_FILE = os.environ.get("PSX_EXE", "../../../../fpga/ps1-devel/examples/demos/n00bdemo/build/n00bdemo.exe")

SCR_W = 640
SCR_H = 480

def extract_initpc(path):
    with open(path, 'rb') as fil:
        fil.seek(16)
        pcbytes = fil.read(4)
    initpc = int.from_bytes(pcbytes,'little')
    return initpc

class sound_saver:
    def __init__(self):
        self.quit_coro = False
        self.sound_samples = []
    def destroy(self):
        self.quit_coro = True
    def start(self, dut):
        cocotb.start_soon(self.run(dut))

    async def run(self, dut):
        while not self.quit_coro:
            await RisingEdge(dut.clk1x)
            if dut.ipsx.spu_tick.value == 1:
                sampleft = dut.sound_out_left.value.to_signed()
                sampright = dut.sound_out_right.value.to_signed()
                self.sound_samples.append((sampleft,sampright))

    def savewave(self, filename=soundfile):
        fulldata=bytearray()
        for samp in self.sound_samples:
            fulldata.extend(samp[0].to_bytes(2,'little',signed=True))
            fulldata.extend(samp[1].to_bytes(2,'little',signed=True))
        with wave.open(filename, mode="wb") as wave_file:
            wave_file.setnchannels(2)
            wave_file.setsampwidth(2)
            wave_file.setframerate(44100) # default for PSX
            wave_file.writeframes(fulldata)

class frame_saver:
    def __init__(self, img_prefix=image_prefix):
        self.img_prefix = img_prefix
        self.quit_coro = False

    def destroy(self):
        self.quit_coro = True

    def start(self, dut):
        cocotb.start_soon(self.run(dut))

    async def run(self, dut):
        vid_dat = np.zeros((SCR_W, SCR_H, 3), dtype=np.uint8)
        vidx = 0
        vidy = 0
        frame_num = 0
        while not self.quit_coro:
            await RisingEdge(dut.video_ce)
            if dut.hblank.value == 0 and dut.vblank.value == 0:
                if dut.ipsx.igpu.GPUSTAT_VertInterlace.value == 1:
                    active_line = 2*vidy + (1 if dut.ipsx.igpu.video_interlace.value == 1 else 0)
                else:
                    active_line = vidy
                vid_dat[vidx, active_line, 2] = dut.video_r.value.to_unsigned()
                vid_dat[vidx, active_line, 1] = dut.video_g.value.to_unsigned()
                vid_dat[vidx, active_line, 0] = dut.video_b.value.to_unsigned()
                # dut._log.info(f"Recorded pixel {vidx}, {vidy} = {vid_dat[vidx,vidy,:]}")
                vidx += 1
                if vidx >= SCR_W:
                    # cocotb.log.info(f"New line! Completed line {vidy}")
                    vidx = 0
                    vidy += 1
                    max_height = int(SCR_H / 2) if dut.ipsx.igpu.GPUSTAT_VertInterlace.value == 1 else SCR_H
                    if vidy >= max_height:
                        # frame done!
                        cocotb.log.info(f"Frame {frame_num} done!")
                        cv2.imwrite(
                            f"{self.img_prefix}{frame_num:03}.jpg",
                            np.transpose(vid_dat, axes=(1, 0, 2)),
                        )
                        # vid_dat[:] = 0
                        frame_num += 1
                        vidy = 0
            else:
                if vidx != 0 or vidy != 0:
                    if dut.vsync.value == 1:
                        cocotb.log.info(f"Early frame write (frame {frame_num})")
                        cv2.imwrite(
                            f"{self.img_prefix}{frame_num:03}.jpg",
                            np.transpose(vid_dat, axes=(1, 0, 2)),
                        )
                        vid_dat[:] = 0
                        frame_num += 1
                        vidx = 0
                        vidy = 0


default_regs = [
    0x00000000, # zero
    0xFFFE0000, # AT
    0x80030000, # V0
    0x80030000, # V1
    0x00000007, # A0
    0xBFC7FFF0, # A1
    0x00000000, # A2
    0xA000E1F4, # A3
    0x00000000, # T0
    0x0001E988, # T1
    0x00001000, # T2
    0x00000F80, # T3
    0x00010000, # T4
    0x00000304, # T5
    0x80030000, # T6
    0x00000008, # T7
    0x00000000, # S0
    0x00000000, # S1
    0x00000000, # S2
    0x00000000, # S3
    0x00000000, # S4
    0x00000000, # S5
    0x00000000, # S6
    0x00000000, # S7
    0x00000004, # T8
    0x00000300, # T9
    0xBFC0193C, # K0
    0x00000F1C, # K1
    0xA0010FF0, # GP
    0x801FFDE0, # SP
    0x801FFF00, # FP
    0xBFC0702C, # RA
    0x00000004, # HI
    0x00000000, # LO
    0x80030000, # PC
]

"li $AT, 0xFFFE0000 \n "
"li $V0, 0x80030000 \n "
"li $V1, 0x80030000 \n "
"li $A0, 0x00000007 \n "
"li $A1, 0xBFC7FFF0 \n "
"li $A2, 0x00000000 \n "
"li $A3, 0xA000E1F4 \n "
"li $T0, 0x00000000 \n "
"li $T1, 0x0001E988 \n "
"li $T2, 0x00001000 \n "
"li $T3, 0x00000F80 \n "
"li $T4, 0x00010000 \n "
"li $T5, 0x00000304 \n "
"li $T6, 0x80030000 \n "
"li $T7, 0x00000008 \n "
"li $S0, 0x00000000 \n "
"li $S1, 0x00000000 \n "
"li $S2, 0x00000000 \n "
"li $S3, 0x00000000 \n "
"li $S4, 0x00000000 \n "
"li $S5, 0x00000000 \n "
"li $S6, 0x00000000 \n "
"li $S7, 0x00000000 \n "
"li $T8, 0x00000004 \n "
"li $T9, 0x00000300 \n "
"li $K0, 0xBFC0193C \n "
"li $K1, 0x00000F1C \n "
"li $GP, 0xA0010FF0 \n "
"li $SP, 0x801FFDE0 \n "
"li $FP, 0x801FFF00 \n "
"li $RA, 0xBFC0702C \n "

def load_regs(dut):
    for raddr, rval in enumerate(default_regs[0:32]):
        if raddr != 0:
            dut.ipsx.icpu.iregisterfile1.ram[raddr].value = rval
            dut.ipsx.icpu.iregisterfile2.ram[raddr].value = rval
            dut.ipsx.icpu.iregisterfiless.ram[raddr].value = rval
    dut.ipsx.icpu.hi.value = default_regs[32]
    dut.ipsx.icpu.lo.value = default_regs[33]
    dut.ipsx.icpu.pc.value = default_regs[34]

"""
class psx_ddr(ddr_model):
    def __init__(self, memsize="16M", bit_width=64, ddr_delay=20):
        super().__init__(memsize, bit_width, ddr_delay)
        self.quit_now = False
    def destroy(self):
        self.quit_now = True

    def start(self, dut):
        cocotb.start_soon(self.memory_listener(dut))

    async def memory_listener(self, dut):
        rdburstactive = False
        burstlen = 0
        burstcmdsdone = 0
        rdaddr = 0
        while not self.quit_now:
            await RisingEdge(dut.clk2x)
            wren = dut.ddr3_WE.value == 1
            rden = dut.ddr3_RD.value == 1
            addr = dut.ddr3_ADDR.value.to_unsigned()
            wrval = dut.ddr3_DIN.value.to_unsigned()
            byte_en = dut.ddr3_BE.value.to_unsigned()
            if self.isfull():
                dut.ddr3_BUSY.value = 1
            else:
                dut.ddr3_BUSY.value = 0
                if rden:
                    rdburstactive = True
                    burstlen = dut.ddr3_BURSTCNT.value.to_unsigned()
                    burstcmdsdone = 0
                    rdaddr = addr
                if wren:
                    self.proccmd(
                        get_sim_time(unit="ns"), True, False, addr, wrval, byte_en
                    )
                if rdburstactive and (burstcmdsdone < burstlen):
                    self.proccmd(get_sim_time(unit="ns"), False, True, rdaddr, 0, 0)
                    rdaddr = rdaddr + 8
                    burstcmdsdone = burstcmdsdone + 1
            newdat = self.proctick(get_sim_time(unit="ns"))
            if newdat is None:
                dut.ddr3_DOUT_READY.value = 0
            else:
                dut.ddr3_DOUT_READY.value = 1
                dut.ddr3_DOUT.value = newdat
"""

def _env_num(name, default):
    val = os.environ.get(name)
    return type(default)(val) if val is not None else default

class psx_ddr(ddr_model):
    DDR_CLK_NS = 11.428

    def __init__(self, memsize="16M", bit_width=128):
        # actual delays with Gowin IP seem to be about 33 clocks for the
        # first read, and 25 clocks for all after. Give or take.
        # Clocks being the 87.5MHz interface clock.
        # On top of that the real controller jitters a few clocks, stops for refresh
        # (tREFI 7.8us, tRFC ~260ns plus overhead) and loses arbitration to the framebuffer.
        # Override from the environment, e.g. DDR_JITTER_NS=0 DDR_STALL_PROB=0 DDR_REFRESH_NS=0
        # for a fixed latency run, or DDR_SEED=1234 to repeat a run.
        seed = os.environ.get("DDR_SEED")
        super().__init__(memsize, bit_width,
            ddr_delay           = _env_num("DDR_DELAY_NS",       25 * self.DDR_CLK_NS),
            first_extra_ns      = _env_num("DDR_FIRST_EXTRA_NS",  8 * self.DDR_CLK_NS),
            jitter_ns           = _env_num("DDR_JITTER_NS",       4 * self.DDR_CLK_NS),
            stall_prob          = _env_num("DDR_STALL_PROB",      0.05),
            stall_ns            = _env_num("DDR_STALL_NS",        600.0),
            refresh_interval_ns = _env_num("DDR_REFRESH_INTERVAL_NS", 7800.0),
            refresh_ns          = _env_num("DDR_REFRESH_NS",      300.0),
            seed                = int(seed) if seed is not None else None)
        cocotb.log.info(f"DDR model: delay {self.ddr_delay:.0f}ns first+{self.first_extra_ns:.0f} "
                        f"jitter {self.jitter_ns:.0f} stall {self.stall_prob}x{self.stall_ns:.0f} "
                        f"refresh {self.refresh_ns:.0f}/{self.refresh_interval_ns:.0f} seed {self.seed}")
        self.quit_now = False
    def destroy(self):
        self.quit_now = True

    def start(self, dut):
        cocotb.start_soon(self.memory_listener(dut))

    async def memory_listener(self, dut):
        rdburstactive = False
        burstlen = 0
        burstcmdsdone = 0
        rdaddr = 0
        busy_out = False   # the ddr_busy_i value the adapter sees at this edge (driven at the previous one)
        while not self.quit_now:
            await RisingEdge(dut.ddr_clk_i)
            wren = dut.ddr_wr_en_o.value == 1
            rden = dut.ddr_rd_en_o.value == 1
            try:
                addr = dut.ddr_addr_o.value.to_unsigned()
                wrval = dut.ddr_wr_data_o.value.to_unsigned()
                byte_en = dut.ddr_byte_enable_o.value.to_unsigned()
            except:
                addr = 0
                wrval = 0
                byte_en = 0
            # The adapter treats a command as accepted at the edge where it sees busy low, so accept
            # only when the busy value it saw now was 0. Deciding from the current queue state instead
            # accepts a command one edge early when busy drops, then accepts it again at the next edge
            # (a duplicate read shifts all later read data by one word).
            if not busy_out:
                if rden:
                    rdburstactive = True
                    burstlen = 1
                    burstcmdsdone = 0
                    rdaddr = addr
                if wren:
                    self.proccmd(
                        get_sim_time(unit="ns"), True, False, addr, wrval, byte_en
                    )
                if rdburstactive:
                    if burstcmdsdone < burstlen:
                        self.proccmd(get_sim_time(unit="ns"), False, True, rdaddr, 0, 0)
                        rdaddr = rdaddr + 16
                        burstcmdsdone = burstcmdsdone + 1
                    else:
                        rdburstactive = False
            busy_out = self.isfull() or self.in_refresh(get_sim_time(unit="ns"))
            dut.ddr_busy_i.value = 1 if busy_out else 0
            newdat = self.proctick(get_sim_time(unit="ns"))
            if newdat is None:
                dut.ddr_rd_data_valid_i.value = 0
            else:
                dut.ddr_rd_data_valid_i.value = 1
                dut.ddr_rd_data_i.value = newdat

class psx_sdram(sdram_model):
    def start(self, dut):
        cocotb.start_soon(self.cache_read_clk3x(dut))
        cocotb.start_soon(self.dmafifo_read_clk3x(dut))
        cocotb.start_soon(self.memory_listener(dut))

    async def cache_read_clk3x(self, dut):
        while not self.quit_now:
            await RisingEdge(dut.clk3x)
            if dut.ram_ena.value == 1 and dut.ram_cache.value == 1:
                addr = dut.ram_Adr.value.to_unsigned() & 0xFFFFFFF0
                dut.cache_addr.value = (dut.ram_Adr.value.to_unsigned() >> 4) & 0xFF
                await ClockCycles(dut.clk3x, 8)
                for i in range(4):
                    dut.cache_data.value = self.get_mem(addr + 4*i)
                    dut.cache_wr.value = 1<<i
                    await RisingEdge(dut.clk3x)
                    dut.cache_wr.value = 0
                    await RisingEdge(dut.clk3x)

    async def dmafifo_read_clk3x(self, dut):
        class dmastate(Enum):
            IDLE = auto()
            WAIT = auto()
            RW1 = auto()
            RW2 = auto()

        ds = dmastate.IDLE
        idlecount = 0
        dut.ram_dmafifo_read.value = 0
        while not self.quit_now:
            await RisingEdge(dut.clk3x)
            if ds == dmastate.IDLE:
                if idlecount > 0:
                    idlecount = idlecount - 1
                else:
                    if dut.ram_dmafifo_empty.value == 0:
                        dut.ram_dmafifo_read.value = 1
                        self.set_mem(dut.ram_dmafifo_adr.value.to_unsigned(), dut.ram_dmafifo_data.value.to_unsigned(), 0xF)
                        ds = dmastate.WAIT
            elif ds == dmastate.WAIT:
                dut.ram_dmafifo_read.value = 0
                ds = dmastate.RW1
            elif ds == dmastate.RW1:
                dut.ram_dmafifo_read.value = 0
                ds = dmastate.RW2
            elif ds == dmastate.RW2:
                if dut.ram_dmafifo_empty.value == 0:
                    dut.ram_dmafifo_read.value = 1
                    self.set_mem(dut.ram_dmafifo_adr.value.to_unsigned(), dut.ram_dmafifo_data.value.to_unsigned(), 0xF)
                    ds = dmastate.RW1
                else:
                    ds = dmastate.IDLE
                    idlecount = 2

    async def memory_listener(self, dut):
        class memstate(Enum):
            IDLE = auto()
            READING = auto()
            DMAREAD = auto()
            WRITING = auto()

        ms = memstate.IDLE
        addr = 0
        wrval = 0
        mask = 0
        dmacnt = 0
        memdelay = 0
        ena_latch = False

        while not self.quit_now:
            await RisingEdge(dut.clk1x)
            if ms != memstate.IDLE:
                if dut.ram_ena.value == 1:
                    ena_latch = True
            dut.dma_wr.value = 0
            dut.ram_done.value = 0
            if ms == memstate.IDLE:
                if dut.ram_ena.value == 1 or ena_latch:
                    ena_latch = False
                    addr = dut.ram_Adr.value.to_unsigned()
                    if dut.ram_rnw.value == 1:
                        if dut.ram_dma.value == 1:
                            ms = memstate.DMAREAD
                            dmacnt = dut.ram_cntDMA.value.to_unsigned()
                            dut.dma_reqprocessed.value = 1
                        else:
                            ms = memstate.READING
                        memdelay = 2
                    else:
                        ms = memstate.WRITING
                        wrval = dut.ram_dataWrite.value.to_unsigned()
                        mask = dut.ram_be.value.to_unsigned()
                        self.set_mem(addr, wrval, mask)
                        dut.ram_done.value = 1
            elif ms == memstate.READING:
                if memdelay > 0:
                    memdelay = memdelay - 1
                else:
                    memval = self.get_mem(addr)
                    dut.ram_dataRead32.value = memval if memval is not None else 0
                    dut.ram_done.value = 1
                    ms = memstate.IDLE
            elif ms == memstate.DMAREAD:
                dut.dma_reqprocessed.value = 0
                if memdelay > 0:
                    memdelay = memdelay - 1
                else:
                    memval = self.get_mem(addr)
                    dut.dma_wr.value = 1
                    dut.dma_data.value = memval if memval is not None else 0
                    if dmacnt > 0:
                        dmacnt = dmacnt - 1
                        addr = addr + 4
                    else:
                        ms = memstate.IDLE
            elif ms == memstate.WRITING:
                ms = memstate.IDLE



            # if dut.ram_done.value == 1:
            #     dut.ram_done.value = 0
            # if dut.ram_dmafifo_empty.value == 0:
            #     await RisingEdge(dut.clk1x)
            #     if dut.ram_ena.value == 1:
            #         self.ram_ena_latched = True
            #         # cocotb.log.info('latched ram enable')
            #     dut.ram_dmafifo_read.value = 1
            #     wrval = dut.ram_dmafifo_data.value.to_unsigned()
            #     addr = dut.ram_dmafifo_adr.value.to_unsigned()
            #     self.set_mem(addr, wrval, 0xF)
            #     await RisingEdge(dut.clk1x)
            #     if dut.ram_ena.value == 1:
            #         self.ram_ena_latched = True
            #         # cocotb.log.info('latched ram enable')
            #     dut.ram_dmafifo_read.value = 0
            # elif dut.ram_ena.value == 1 or self.ram_ena_latched:
            #     self.ram_ena_latched = False
            #     isread = dut.ram_rnw.value == 1
            #     isdma = dut.ram_dma.value == 1
            #     addr = dut.ram_Adr.value.to_unsigned()
            #     wrval = dut.ram_dataWrite.value.to_unsigned()
            #     mask = dut.ram_be.value.to_unsigned()

            #     if isread:
            #         if isdma:
            #             dmacnt = dut.ram_cntDMA.value.to_unsigned()
            #             dut.dma_reqprocessed.value = 1
            #             await RisingEdge(dut.clk1x)
            #             if dut.ram_ena.value == 1:
            #                 self.ram_ena_latched = True
            #                 # cocotb.log.info('latched ram enable')
            #             dut.dma_reqprocessed.value = 0
            #             await RisingEdge(dut.clk1x)
            #             if dut.ram_ena.value == 1:
            #                 self.ram_ena_latched = True
            #                 # cocotb.log.info('latched ram enable')
            #             for i in range(dmacnt + 1):
            #                 memval = self.get_mem(addr + (4*i))
            #                 dut.dma_wr.value = 1
            #                 dut.dma_data.value = memval
            #                 await RisingEdge(dut.clk1x)
            #                 if dut.ram_ena.value == 1:
            #                     self.ram_ena_latched = True
            #                     # cocotb.log.info('latched ram enable')
            #             dut.dma_wr.value = 0
            #         else:
            #             memval = self.get_mem(addr)
            #             # cocotb.log.info(f'value at {addr:08X} = {memval:08X}')
            #             # await ClockCycles(dut.clk1x, 2 if (dut.ram_cache.value == 0) else 3)
            #             for _ in range(2 if (dut.ram_cache.value == 0) else 3):
            #                 await RisingEdge(dut.clk1x)
            #                 if dut.ram_ena.value == 1:
            #                     self.ram_ena_latched = True
            #                     # cocotb.log.info('latched ram enable')
            #             dut.ram_done.value = 1
            #             if memval is not None:
            #                 dut.ram_dataRead32.value = memval
            #             else:
            #                 dut.ram_dataRead32.value = 0
            #                 dut._log.info(f"Read data  -- {addr:08X}")

            #     else:
            #         if not self.set_mem(addr, wrval, mask):
            #             dut._log.info(f"Write data -- {addr:08X}: {wrval:08X} (mask: {mask:02X})")
            #         dut.ram_done.value = 1

def save_regs(dut, filename):
    with open(filename,"w") as fil:
        for i in range(32):
            fil.write(f"R[{i:02}] = {dut.ipsx.icpu.iregisterfile1.mem[i].value.to_unsigned():08X}\n")


@cocotb.test()
async def test_psx(dut):

    # clk1x = 33.8688 MHz
    # clk2x = 67.7376 MHz (exactly 2x clk1x)
    # clk3x = 101.6064 MHz (exactly 3x clk1x)
    # clkvid = 53.693175 MHz (about 1.585x clk1x)
    # ddr_clk = 87.5 MHz (700 Mbps, 350 MHz, 1:4 so interface is 350/4 = 87.5 MHz))
    #

    cocotb.start_soon(Clock(dut.clk1x, 29.52, "ns").start())
    cocotb.start_soon(Clock(dut.clk2x, 14.76, "ns").start())
    cocotb.start_soon(Clock(dut.clk3x, 9.84, 'ns').start())
    cocotb.start_soon(Clock(dut.clkvid, 18.62, "ns").start())
    cocotb.start_soon(Clock(dut.ddr_clk_i, 11.428, "ns").start())

    dut.reset.value = 1
    dut.pause.value = 1
    dut.hps_busy.value = 0
    dut.loadExe.value = 0
    dut.exe_initial_pc.value = 0
    dut.exe_initial_gp.value = 0
    dut.exe_load_address.value = 0
    dut.exe_file_size.value = 0
    dut.exe_stackpointer.value = 0
    dut.fastboot.value = 0
    dut.ram8mb.value = 0
    dut.TURBO_MEM.value = 0
    dut.TURBO_COMP.value = 0
    dut.TURBO_CACHE.value = 0
    dut.TURBO_CACHE50.value = 0
    dut.REPRODUCIBLEGPUTIMING.value = 0
    dut.INSTANTSEEK.value = 0
    dut.FORCECDSPEED.value = 0
    dut.LIMITREADSPEED.value = 0
    dut.IGNORECDDMATIMING.value = 0
    dut.ditherOff.value = 0
    dut.interlaced480pHack.value = 0
    dut.showGunCrosshairs.value = 0
    dut.enableNeGconRumble.value = 0
    dut.fpscountOn.value = 0
    dut.cdslowOn.value = 0
    dut.testSeek.value = 0
    dut.pauseOnCDSlow.value = 0
    dut.errorOn.value = 0
    dut.LBAOn.value = 0
    dut.PATCHSERIAL.value = 0
    dut.noTexture.value = 0
    dut.textureFilter.value = 0
    dut.textureFilterStrength.value = 0
    dut.textureFilter2DOff.value = 0
    dut.dither24.value = 0
    dut.render24.value = 0
    dut.drawSlow.value = 0
    dut.syncVideoOut.value = 0
    dut.syncInterlace.value = 0
    dut.rotate180.value = 0
    dut.fixedVBlank.value = 0
    dut.vCrop.value = 0
    dut.hCrop.value = 0
    dut.SPUon.value = 1
    dut.SPUIRQTrigger.value = 0
    dut.SPUSDRAM.value = 0
    dut.REVERBOFF.value = 0
    dut.REPRODUCIBLESPUDMA.value = 0
    dut.WIDESCREEN.value = 0
    dut.oldGPU.value = 0
    dut.biosregion.value = 0
    dut.ram_dataRead32.value = 0
    dut.ram_done.value = 0
    dut.ram_dmafifo_read.value = 0
    dut.cache_wr.value = 0
    dut.cache_data.value = 0
    dut.cache_addr.value = 0
    dut.dma_wr.value = 0
    dut.dma_reqprocessed.value = 0
    dut.dma_data.value = 0
    dut.region.value = 0
    dut.hasCD.value = 0
    dut.fastCD.value = 0
    dut.LIDopen.value = 0
    dut.trackinfo_data.value = 0
    dut.trackinfo_addr.value = 0
    dut.trackinfo_write.value = 0
    dut.cd_hps_ack.value = 0
    dut.cd_hps_write.value = 0
    dut.cd_hps_data.value = 0
    dut.spuram_dataRead.value = 0
    dut.spuram_done.value = 0
    dut.memcard1_load.value = 0
    dut.memcard2_load.value = 0
    dut.memcard_save.value = 0
    dut.memcard1_mounted.value = 0
    dut.memcard1_available.value = 0
    dut.memcard1_ack.value = 0
    dut.memcard1_write.value = 0
    dut.memcard1_addr.value = 0
    dut.memcard1_dataIn.value = 0
    dut.memcard2_mounted.value = 0
    dut.memcard2_available.value = 0
    dut.memcard2_ack.value = 0
    dut.memcard2_write.value = 0
    dut.memcard2_addr.value = 0
    dut.memcard2_dataIn.value = 0
    dut.videoout_on.value = 0
    dut.isPal.value = 0
    dut.pal60.value = 0
    dut.DSAltSwitchMode.value = 0
    # dut.joypad1.value = 0
    # dut.joypad2.value = 0
    # dut.joypad3.value = 0
    # dut.joypad4.value = 0
    dut.multitap.value = 0
    dut.multitapDigital.value = 0
    dut.multitapAnalog.value = 0
    dut.neGconRumble.value = 0
    dut.MouseEvent.value = 0
    dut.MouseLeft.value = 0
    dut.MouseRight.value = 0
    dut.MouseX.value = 0
    dut.MouseY.value = 0
    dut.snacPort1.value = 0
    dut.snacPort2.value = 0
    dut.irq10Snac.value = 0
    dut.actionNextSnac.value = 0
    dut.receiveValidSnac.value = 0
    dut.ackSnac.value = 0
    dut.snacMC.value = 0
    dut.receiveBufferSnac.value = 0
    dut.increaseSSHeaderCount.value = 0
    dut.save_state.value = 0
    dut.load_state.value = 0
    dut.savestate_number.value = 0
    dut.rewind_on.value = 0
    dut.rewind_active.value = 0
    dut.cheat_clear.value = 0
    dut.cheats_enabled.value = 0
    dut.cheat_on.value = 0
    dut.cheat_in.value = 0
    dut.Cheats_BusReadData.value = 0
    dut.Cheats_BusDone.value = 0

    sdr = psx_sdram()
    sdr.start(dut)
    ddr3 = psx_ddr()
    ddr3.start(dut)

    sdr.load_bios(BIOS_FILE)
    # cocotb.log.info(f'after loading, bios position 0 = {sdr.bios[0].item():02X}')

    sdr.load_ram(RAM_INIT_FILE)

    sdr.load_exe(EXE_FILE, 0x10000)

    await Timer(10, 'us')

    dut.reset.value = 0
    # dut.pause.value = 0

    await FallingEdge(dut.ipsx.icpu.ss_reset)
    await FallingEdge(dut.ipsx.icpu.ss_regs_load)
    # load_regs(dut)
    # dut.ipsx.icpu.ss_in[0].value = default_regs[34] # set PC
    initial_pc = extract_initpc(EXE_FILE)
    initial_sp = 0x801FFFF0

    # store sp, fp as replaced commands in early bios
    sdr.set_bios(0x20, (0x3C1D0000 | (initial_sp >> 16))) # lui $sp, initial_sp[31:16]
    sdr.set_bios(0x24, (0x37BD0000 | (initial_sp & 0xFFFF))) # ori $sp, $sp, initial_sp[15:0]
    sdr.set_bios(0x28, (0x3C1E0000 | (initial_sp >> 16))) # lui $fp, initial_sp[31:16]
    sdr.set_bios(0x2C, (0x37DE0000 | (initial_sp & 0xFFFF))) # ori $fp, $fp, initial_sp[15:0]
    # initialize the timer and vblank irqs by calling C0(00)

    if False: # checking that we don't need to do that...
        sdr.set_bios(0x30, 0x00004825) # or $t1, $zero, $zero
        sdr.set_bios(0x34, 0x340800C0) # ori $t0, $zero, 0xC0
        sdr.set_bios(0x38, 0x0100F809) # jalr $t0
        sdr.set_bios(0x3C, 0x00000000) # nop
    else:
        sdr.set_bios(0x30, 0x00000000) # nop
        sdr.set_bios(0x34, 0x00000000) # nop
        sdr.set_bios(0x38, 0x00000000) # nop
        sdr.set_bios(0x3C, 0x00000000) # nop

    # and jump to the start position (initial_pc)
    sdr.set_bios(0x40, (0x3C080000 | (initial_pc >> 16))) # lui $t0, initial_pc[31:16]
    sdr.set_bios(0x44, (0x35080000 | (initial_pc & 0xFFFF))) # ori $t0, $t0, initial_pc[15:0]
    sdr.set_bios(0x48, 0x01000008) # jr $t0
    sdr.set_bios(0x4C, 0x00000000) # nop


    # dut.ipsx.icpu.ss_in[0].value = initial_pc
    # dut.ipsx.icpu.pc.value = initial_pc
    dut.pause.value = 0

    total_time = float(os.environ.get("PSX_SIM_MS", 25)) # ms
    iteration_time = 0.1 # ms

    dut.videoout_on.value = 1

    fs = frame_saver()
    ss = sound_saver()
    fs.start(dut)
    ss.start(dut)

    cocotb.log.info("Running to just before loadTextures is called...")

    start_time = cocotb.simtime.get_sim_time(unit='ns')
    i = 0

    while dut.ipsx.icpu.FetchAddr.value.to_unsigned() != 0x800118bc: # this is the call to SpuInit
        await RisingEdge(dut.clk1x)
        if (cocotb.simtime.get_sim_time(unit='ns') - start_time) > 1000000:
            cocotb.log.info(f"{i+1} ms passed...")
            i = i + 1
            start_time = cocotb.simtime.get_sim_time(unit='ns')

    cocotb.log.info("Overwriting ram, vram and skipping loadTextures and unpackModels...")

    # trim the length of this sdram load to make sure we don't clobber the stack
    sdr.load_ram("../../../../fpga/ps1-devel/examples/demos/n00bdemo/build/n00bdemo_ramdump.bin", load_len=0x1FF000)
    ddr3.load_ram("../../../../fpga/ps1-devel/examples/demos/n00bdemo/build/n00bdemo_vramdump.bin")

    # insert jr ra into <init> where the call to loadTextures would be
    # it's called with a j instead of a jal, so when it jr ra's it goes right back to main
    #                                       old instruction     | new instruction
    sdr.set_mem(0x118c4, 0x8fbf0014, 0xF) # jal insertNop       | lw      ra,20(sp)
    sdr.set_mem(0x118c8, 0x00000000, 0xF) # nop                 | nop
    sdr.set_mem(0x118cc, 0x00000000, 0xF) # jal insertNop       | nop
    sdr.set_mem(0x118d0, 0x00000000, 0xF) # nop                 | nop
    sdr.set_mem(0x118d4, 0x00000000, 0xF) # lw ra, 20(sp)       | nop
    sdr.set_mem(0x118d8, 0x03e00008, 0xF) # j loadTextures      | jr      ra
    sdr.set_mem(0x118dc, 0x27bd0018, 0xF) # addiu   sp,sp,24    | addiu   sp,sp,24

    # in main, skip the call to unpackModels
    sdr.set_mem(0x12370, 0x00000000, 0xF) # jal unpackModels    | nop

    try:
        with tqdm(total = total_time, desc='Simulation in progress', file=sys.__stderr__, dynamic_ncols=True, unit="ms",
                  bar_format = "{desc}: {percentage:.3f}%|{bar}| {n:.1f}/{total_fmt} [{elapsed}<{remaining}") as pbar:
            for i in range(int(total_time/iteration_time)):
                await Timer(iteration_time, 'ms')
                pbar.update(iteration_time)
        # await Timer(1000,'us')
        # for i in range(300):
        #     await Timer(10, 'ms')
        #     cocotb.log.info(f"{(i+1)*10} ms elapsed")

        # cocotb.log.info('Final register values (registerfile1):')
        # for i in range(32):
        #     cocotb.log.info(f'Reg{i:02} = {dut.ipsx.icpu.iregisterfile1.ram[i].value.to_unsigned():08X}')
    finally:

        ddr3.destroy()
        sdr.destroy()
        fs.destroy()
        ss.destroy()
        cocotb.log.info("saving sdram...")
        sdr.dump_ram_binary("sdramdump.bin")
        cocotb.log.info("saving ddr...")
        ddr3.dump_ram_binary("ddr3dump.bin")
        cocotb.log.info("saving vram...")
        ddr3.dump_ram_binary("vramdump.bin",start_address=0, length = 1024*1024)
        cocotb.log.info("saving sound output...")
        ss.savewave()
        cocotb.log.info("dumping register file...")
        save_regs(dut,"regdump.txt")
