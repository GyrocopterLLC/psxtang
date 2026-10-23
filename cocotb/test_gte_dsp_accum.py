import cocotb
from cocotb.triggers import RisingEdge, FallingEdge, ClockCycles, Timer
from cocotb.clock import Clock
from random import getrandbits


@cocotb.test()
async def test_gte_dsp_accum(dut):

    cocotb.start_soon(Clock(dut.clk, 10, 'ns').start())

    dut.MUL_A.value = 0
    dut.MUL_B.value = 0
    dut.ADD_C.value = 0
    dut.ACCUM.value = 0

    await ClockCycles(dut.clk, 10)

    for _ in range(10):
        dut.MUL_A.value = getrandbits(32)
        dut.MUL_B.value = getrandbits(16)
        dut.ADD_C.value = getrandbits(32)
        dut.ACCUM.value = 0
        mula = dut.MUL_A.value.to_signed()
        mulb = dut.MUL_B.value.to_signed()
        addc = dut.ADD_C.value.to_signed()


        await RisingEdge(dut.clk)
        cocotb.log.info(f"A * B + C: {mula} * {mulb} + {addc}")
        cocotb.log.info(f"Expected {mula*mulb+addc}")
        cocotb.log.info(f"Actual   {dut.DOUT.value.to_signed()}")


    await ClockCycles(dut.clk, 10)
