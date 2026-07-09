from random import getrandbits, randint

import cocotb
import numpy as np
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer


class ddr_model:
    def __init__(self, dut):
        self.dut = dut
        self.quit_all = False
        self.data = [getrandbits(32) for _ in range(2**25)]
        self.min_delay = 15
        self.max_delay = 30

    def destroy(self):
        self.quit_all = True

    async def run(self):
        self.dut.mem_ack.value = 0
        self.dut.mem_DOUT.value = 0
        self.dut.mem_DOUT_READY.value = 0

        while not self.quit_all:
            await RisingEdge(self.dut.clk2x)
            self.dut.mem_ack.value = 0
            if self.dut.mem_request.value == 1:
                # arbiter is always idle, vram is always paused
                # wait a single cycle for the arbiter to switch over to SPU
                await RisingEdge(self.dut.clk2x)
                # now serve the request
                if self.dut.mem_WE.value == 1:
                    burst_count = self.dut.mem_BURSTCNT.value.to_unsigned()
                    try:
                        addr = self.dut.mem_ADDR.value.to_unsigned()
                        addr = int(addr / 4)  # and back to 32-bit addressing
                        write_succeed = True
                    except ValueError:
                        addr = 0
                        write_succeed = False
                    i = 0
                    while i < burst_count:
                        if self.dut.mem_WE.value == 1:
                            be = (
                                self.dut.mem_BE.value.to_unsigned()
                                if write_succeed
                                else 0
                            )
                            try:
                                data_in = self.dut.mem_DIN.value.resolve(
                                    resolver="zeros"
                                ).to_unsigned()
                            except ValueError:
                                data_in = 0
                            data_in_lo = data_in & 0xFFFFFFFF
                            data_in_hi = (data_in >> 32) & 0xFFFFFFFF
                            existing_data_lo = self.data[addr + (2 * i)]
                            existing_data_hi = self.data[addr + (2 * i) + 1]

                            if be & 0x0F == 0x0F:
                                self.data[addr + (2 * i)] = data_in_lo
                            else:
                                mask = 0
                                for be_bit in range(4):
                                    if be & (1 << be_bit) != 0:
                                        mask = mask + (0xFF << (8 * be_bit))
                                antimask = (~mask) & 0xFFFFFFFF
                                memval = (data_in_lo & mask) + (
                                    existing_data_lo & antimask
                                )
                                self.data[addr + (2 * i)] = memval

                            if be & 0xF0 == 0xF0:
                                self.data[addr + (2 * i) + 1] = data_in_hi
                            else:
                                mask = 0
                                for be_bit in range(4):
                                    if be & (1 << (be_bit + 4)) != 0:
                                        mask = mask + (0xFF << (8 * be_bit))
                                antimask = (~mask) & 0xFFFFFFFF
                                memval = (data_in_hi & mask) + (
                                    existing_data_hi & antimask
                                )
                                self.data[addr + (2 * i) + 1] = memval
                            i += 1
                        await RisingEdge(self.dut.clk2x)
                        self.dut.mem_ack.value = 1
                if self.dut.mem_RD.value == 1:
                    burst_count = self.dut.mem_BURSTCNT.value.to_unsigned()
                    try:
                        addr = self.dut.mem_ADDR.value.to_unsigned()
                        addr = int(addr / 4)  # and back to 32-bit addressing
                    except ValueError:
                        addr = 0
                    i = 0
                    while i < burst_count:
                        self.dut.mem_DOUT_READY.value = 0
                        await ClockCycles(
                            self.dut.clk2x, randint(self.min_delay, self.max_delay)
                        )

                        self.dut.mem_DOUT.value = self.data[addr + (2 * i)] + (
                            self.data[addr + (2 * i) + 1] << 32
                        )
                        self.dut.mem_DOUT_READY.value = 1
                        i += 1
                        await RisingEdge(self.dut.clk2x)
                    self.dut.mem_DOUT_READY.value = 0
                    await RisingEdge(self.dut.clk2x)
                    self.dut.mem_ack.value = 1


class test_helper:
    def __init__(self, dut):
        self.dut = dut
        self.quit_all = False

    def destroy(self):
        self.quit_all = True

    async def clk_index(self):
        while not self.quit_all:
            await RisingEdge(self.dut.clk1x)
            self.dut.clk2xIndex.value = 1
            """self.dut.clk3xIndex.value = 1"""

            # wait for falling edges:
            # make sure we don't accidentally trigger the
            # rising edge of the faster clock on the same
            # cycle as the rising edge of the slower clock
            """await FallingEdge(self.dut.clk3x) """
            await FallingEdge(self.dut.clk2x)
            """await RisingEdge(self.dut.clk3x)
            self.dut.clk3xIndex.value = 0"""
            await RisingEdge(self.dut.clk2x)
            self.dut.clk2xIndex.value = 0


async def bus_read(dut, addr):
    await RisingEdge(dut.clk1x)
    dut.bus_read.value = 1
    dut.bus_addr.value = addr & 0x3FF  # 10 bit addressing
    await RisingEdge(dut.clk1x)
    dut.bus_read.value = 0
    return dut.bus_dataRead.value.to_unsigned()


async def bus_write(dut, addr, value):
    await RisingEdge(dut.clk1x)
    dut.bus_write.value = 1
    dut.bus_addr.value = addr & 0x3FF  # 10 bit addressing
    dut.bus_dataWrite.value = value & 0xFFFF  # 16 bit data bus
    await RisingEdge(dut.clk1x)
    dut.bus_write.value = 0


@cocotb.test()
async def test_spu(dut):

    # initial values
    dut.reset.value = 1
    dut.ce.value = 0
    dut.SPUon.value = 0
    dut.SPUIRQTrigger.value = 0
    dut.useSDRAM.value = 0
    dut.REPRODUCIBLESPUIRQ.value = 0
    dut.REPRODUCIBLESPUDMA.value = 0
    dut.REVERBOFF.value = 0
    dut.cpuPaused.value = 0
    dut.cd_left.value = 0
    dut.cd_right.value = 0
    dut.bus_addr.value = 0
    dut.bus_dataWrite.value = 0
    dut.bus_read.value = 0
    dut.bus_write.value = 0
    dut.dma_read.value = 0
    dut.dma_write.value = 0
    dut.dma_writedata.value = 0
    dut.sdram_dataRead.value = 0
    dut.sdram_done.value = 0
    dut.SS_reset.value = 0
    dut.loading_savestate.value = 0
    dut.SS_DataWrite.value = 0
    dut.SS_Adr.value = 0
    dut.SS_wren.value = 0
    dut.SS_rden.value = 0
    dut.SS_RAM_dataWrite.value = 0
    dut.SS_RAM_Adr.value = 0
    dut.SS_RAM_request.value = 0
    dut.SS_RAM_rnw.value = 0

    cocotb.log.info("Starting SPU simulation...")

    cocotb.start_soon(Clock(dut.clk1x, 20, "ns").start())
    cocotb.start_soon(Clock(dut.clk2x, 10, "ns").start())

    th = test_helper(dut)
    cocotb.start_soon(th.clk_index())

    ddr = ddr_model(dut)
    cocotb.start_soon(ddr.run())

    await ClockCycles(dut.clk1x, 10)
    dut.reset.value = 0
    dut.SS_reset.value = 1
    await RisingEdge(dut.clk1x)
    dut.SS_reset.value = 0
    await RisingEdge(dut.clk1x)
    dut.reset.value = 1
    await ClockCycles(dut.clk1x, 10)
    dut.reset.value = 0
    await ClockCycles(dut.clk1x, 10)
    dut.ce.value = 1

    addr = 0
    while addr < 0x200:
        await bus_write(dut, addr, 0)
        addr += 2

    await Timer(100, unit="us")

    await bus_write(dut, 0x194, 0xFFFF)  # enable noise generator?
    await bus_write(dut, 0x1AA, 0xFF00)  # enable spu, unmute, max noise stuff
    await bus_write(dut, 0x180, 0x3FFF)  # left volume
    await bus_write(dut, 0x182, 0x3FFF)  # right volume
    await bus_write(dut, 0x000, 0x3FFF)  # voice 1 left volume
    await bus_write(dut, 0x002, 0x3FFF)  # voice 1 right volume
    await bus_write(dut, 0x010, 0x3FFF)  # voice 2 left volume
    await bus_write(dut, 0x012, 0x3FFF)  # voice 2 right volume
    await bus_write(dut, 0x020, 0x3FFF)  # voice 3 left volume
    await bus_write(dut, 0x022, 0x3FFF)  # voice 3 right volume
    await bus_write(dut, 0x188, 0xFFFF)  # key on all the voices
    dut.SPUon.value = 1

    for i in range(5):
        await Timer(1, unit="ms")
        infostr = f"{i + 1} millisec"
        infostr += "s" if i > 0 else ""
        cocotb.log.info(infostr)

    th.destroy()
    ddr.destroy()
