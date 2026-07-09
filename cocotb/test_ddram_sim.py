import cocotb
from cocotb.triggers import RisingEdge, FallingEdge, ClockCycles, Timer
from cocotb.clock import Clock
from random import getrandbits

@cocotb.test()
async def test_ddram_sim(dut):

    cocotb.start_soon(Clock(dut.DDRAM_CLK, 10, 'ns').start())

    dut.DDRAM_BURSTCNT.value = 0
    dut.DDRAM_ADDR.value = 0
    dut.DDRAM_RD.value = 0
    dut.DDRAM_DIN.value = 0
    dut.DDRAM_BE.value = 0
    dut.DDRAM_WE.value = 0

    await ClockCycles(dut.DDRAM_CLK, 10)

    dut.DDRAM_ADDR.value = 0x00000400
    dut.DDRAM_BE.value = 0xFF
    for _ in range(16):
        dut.DDRAM_DIN.value = getrandbits(64)
        dut.DDRAM_WE.value = 1
        await RisingEdge(dut.DDRAM_CLK)
        dut.DDRAM_WE.value = 0
        await RisingEdge(dut.DDRAM_CLK)
        while dut.DDRAM_BUSY.value != 0:   
            await RisingEdge(dut.DDRAM_CLK)
        dut.DDRAM_ADDR.value = dut.DDRAM_ADDR.value.to_unsigned() + 4
    
    dut.DDRAM_ADDR.value = 0x00000400
    dut.DDRAM_BURSTCNT.value = 16
    dut.DDRAM_RD.value = 1

    await ClockCycles(dut.DDRAM_CLK, 8)
    dut.DDRAM_RD.value = 0

    await ClockCycles(dut.DDRAM_CLK, 500)
