import cocotb
from cocotb.clock import Clock
from cocotb.triggers import Timer, RisingEdge, ClockCycles
from cocotb.simtime import get_sim_time
import ddr_model

class gpu_ddr(ddr_model.ddr_model):
    def __init__(self, memsize = "16M", bit_width = 64,ddr_delay=20):
        super().__init__(memsize,bit_width,ddr_delay)
        self.quit_now = False
    def destroy(self):
        self.quit_now = True

    async def start(self, dut):
        rdburstactive = False
        burstlen = 0
        burstcmdsdone = 0
        while not self.quit_now:
            await RisingEdge(dut.clk2x)
            wren = dut.vram_WE.value == 1
            rden = dut.vram_RD.value == 1
            addr = dut.vram_ADDR.value.to_unsigned()
            wrval = dut.vram_DIN.value.to_unsigned()
            byte_en = dut.vram_BE.value.to_unsigned()
            if self.isfull():
                dut.vram_BUSY.value = 1
            else:
                dut.vram_BUSY.value = 0
                if rden:
                    rdburstactive=True
                    burstlen = dut.vram_BURSTCNT.value.to_unsigned()
                    burstcmdsdone = 0
                    rdaddr = addr
                if wren:
                    self.proccmd(get_sim_time(unit="ns"),
                                 True,False,
                                 addr,wrval,byte_en)
                if rdburstactive and (burstcmdsdone < burstlen):
                    self.proccmd(get_sim_time(unit="ns"),
                                 False,True,
                                 rdaddr,0,0)
                    rdaddr = rdaddr + 8
                    burstcmdsdone = burstcmdsdone + 1
            newdat = self.proctick(get_sim_time(unit="ns"))
            if newdat is None:
                dut.vram_DOUT_READY.value = 0
            else:
                dut.vram_DOUT_READY.value = 1
                dut.vram_DOUT.value = newdat

async def buswrite(dut, addr, value):
    await RisingEdge(dut.clk1x)
    dut.bus_addr.value = addr
    dut.bus_dataWrite.value = value
    dut.bus_write.value = 1
    await RisingEdge(dut.clk1x)
    dut.bus_write.value = 0

async def busread(dut, addr):
    await RisingEdge(dut.clk1x)
    dut.bus_addr.value = addr
    dut.bus_read.value = 1
    await RisingEdge(dut.clk1x)
    dut.bus_read.value = 0
    while dut.bus_stall.value == 1:
        await RisingEdge(dut.clk1x)
    return dut.bus_dataRead.value.to_unsigned()

@cocotb.test()
async def test_gpu(dut):
    dut.reset.value = 1
    dut.ce.value = 0
    dut.savestate_busy.value = 0
    dut.system_paused.value = 0
    dut.ditherOff.value = 0
    dut.interlaced480pHack.value = 0 
    dut.REPRODUCIBLEGPUTIMING.value = 0
    dut.videoout_on.value = 0
    dut.isPal.value = 0
    dut.pal60.value = 0
    dut.fpscountOn.value = 0 
    dut.noTexture.value = 0
    dut.textureFilter.valuw = 0
    dut.textureFilterStrength.value = 0
    dut.textureFilter2DOff.value = 0
    dut.dither24.value = 0
    dut.render24.value = 0
    dut.drawSlow.value = 0
    dut.debugmodeOn.value = 0
    dut.syncVideoOut.value = 1
    dut.syncInterlace.value = 0 
    dut.rotate180.value = 0
    dut.fixedVBlank.value = 0
    dut.vCrop.value = 0
    dut.hCrop.value = 0

    dut.oldGPU.value = 0

    dut.Gun1CrosshairOn.value = 0
    dut.Gun1X.value = 0
    dut.Gun1Y_scanlines.value = 0
    dut.Gun1offscreen.value = 0

    dut.Gun2CrosshairOn.value = 0
    dut.Gun2X.value = 0
    dut.Gun2Y_scanlines.value = 0
    dut.Gun2offscreen.value = 0

    dut.errorOn.value = 0
    dut.errorEna.value = 0
    dut.errorCode.value = 0

    dut.LBAOn.value = 0
    dut.LBAdisplay.value = 0

    dut.bus_addr.value = 0
    dut.bus_dataWrite.value = 0
    dut.bus_read.value = 0
    dut.bus_write.value = 0
    dut.bus_stall.value = 0

    dut.dmaOn.value = 0
    dut.gpu_dmaRequest.value = 0
    dut.DMA_GPU_waiting.value = 0
    dut.DMA_GPU_writeEna.value = 0
    dut.DMA_GPU_readEna.value = 0
    dut.DMA_GPU_write.value = 0

    dut.vram_pause.value = 0
    dut.vram_BUSY.value = 0
    dut.vram_DOUT.value = 0
    dut.vram_DOUT_READY.value = 0

    dut.loading_savestate.value = 0
    dut.SS_reset.value = 1
    dut.SS_DataWrite.value = 0
    dut.SS_Adr.value = 0
    dut.SS_wren_GPU.value = 0
    dut.SS_wren_Timing.value = 0
    dut.SS_rden_GPU.value = 0
    dut.SS_rden_Timing.value = 0



    cocotb.start_soon(Clock(dut.clk1x,20,"ns").start())
    cocotb.start_soon(Clock(dut.clk2x,10,"ns").start())
    cocotb.start_soon(Clock(dut.clkvid,14.2,"ns").start())

    gpumem = gpu_ddr()
    cocotb.start_soon(gpumem.start(dut))

    await ClockCycles(dut.clk1x,30)
    dut.reset.value = 0
    dut.SS_reset.value = 1
    await RisingEdge(dut.clk1x)
    dut.SS_reset.value = 0
    await RisingEdge(dut.clk1x)
    dut.reset.value = 1
    await RisingEdge(dut.clk1x)
    dut.reset.value = 0
    await ClockCycles(dut.clk1x,20)
    dut.ce.value = 1
    await ClockCycles(dut.clk1x,20)
    await buswrite(dut, 4,0) # reset
    await buswrite(dut, 4, 0x03000000) # displayoff is off (so display is on?)
    dut.videoout_on.value = 1

    # putDispEnv:
    # vram location (0x05nn.nnnn)
    # h_range (0x06nn.nnnn)
    # v_range (0x07nn.nnnn)
    # mode (0x08nn.nnnn)

    # putDrawEnv:


    await Timer(2,"ms")
    gpumem.destroy()

