from random import getrandbits, randint

import cocotb
import numpy as np
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

quit_all_coro = False


async def start_clocks(dut):
    global quit_all_coro

    # clk1x = 33.8688 MHz
    # clk2x = 67.7376 MHz (exactly 2x clk1x)
    # clkvid = 53.693175 MHz (about 1.585x clk1x)

    cocotb.start_soon(Clock(dut.clk1x, 29.52, "ns").start())
    cocotb.start_soon(Clock(dut.clk2x, 14.76, "ns").start())
    # cocotb.start_soon(Clock(dut.clk3x, 9.84, 'ns').start())
    # cocotb.start_soon(Clock(dut.clkvid, 18.62, "ns").start())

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


@cocotb.test()
async def test_spu(dut):
    global quit_all_coro

    dut.clk1x.value = 0
    dut.clk2x.value = 0
    dut.clk2xIndex.value = 0
    dut.ce.value = 0
    dut.reset_in.value = 0
    dut.hps_busy.value = 0
    dut.loadExe.value = 0
    dut.savestate_number.value = 0
    dut.increaseSSHeaderCount.value = 0
    dut.save.value = 0
    dut.load.value = 0
    dut.savestate_address.value = 0
    dut.SS_idle.value = 0
    dut.system_paused.value = 0
    dut.useSPUSDRAM.value = 0
    dut.SS_DataRead_CPU.value = 0
    dut.SS_DataRead_GPU.value = 0
    dut.SS_DataRead_GPUTiming.value = 0
    dut.SS_DataRead_DMA.value = 0
    dut.SS_DataRead_GTE.value = 0
    dut.SS_DataRead_JOYPAD.value = 0
    dut.SS_DataRead_MDEC.value = 0
    dut.SS_DataRead_MEMORY.value = 0
    dut.SS_DataRead_TIMER.value = 0
    dut.SS_DataRead_SOUND.value = 0
    dut.SS_DataRead_IRQ.value = 0
    dut.SS_DataRead_SIO.value = 0
    dut.SS_DataRead_SCP.value = 0
    dut.SS_DataRead_CD.value = 0
    dut.sdram_done.value = 0
    dut.ddr3_BUSY.value = 0
    dut.ddr3_DOUT.value = 0
    dut.ddr3_DOUT_READY.value = 0
    dut.ram_done.value = 0
    dut.ram_data.value = 0
    dut.SS_SPURAM_dataRead.value = 0
    dut.SS_SPURAM_done.value = 0

    cocotb.log.info("Starting Savestate simulation...")

    # cocotb.start_soon(Clock(dut.clk1x, 20, "ns").start())
    # cocotb.start_soon(Clock(dut.clk2x, 10, "ns").start())

    cocotb.start_soon(start_clocks(dut))

    await ClockCycles(dut.clk1x, 100)
    dut.reset_in.value = 1
    await ClockCycles(dut.clk1x, 100)
    dut.reset_in.value = 0
    await ClockCycles(dut.clk1x, 100)
    dut.reset_in.value = 1
    await ClockCycles(dut.clk1x, 100)
    dut.reset_in.value = 0

    quit_all_coro = True
