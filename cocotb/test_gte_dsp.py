from random import randint

from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, RisingEdge, Timer

import cocotb


def genvals():
    # limits are 32 bit, 17 bit, and 45 bit
    # but let's try to avoid overflow

    # mul1: 32 bit signed
    mul1val = randint(-(2**18), (2**18) - 1)
    # mul2: 17 bit signed
    mul2val = randint(-(2**15), (2**15) - 1)
    # addval: 45 bit signed
    addval = randint(-(2**15), (2**15) - 1)

    return (mul1val, mul2val, addval)


@cocotb.test()
async def test_gte_dsp(dut):
    dut.Mul1.value = 0
    dut.Mul2.value = 0
    dut.Add.value = 0
    dut.Invert_Add.value = 0
    dut.Invert_Mul.value = 0

    cocotb.log.info("testing simple multiply, no inversion")
    for i in range(32):
        mul1val, mul2val, addval = genvals()
        dut.Mul1.value = mul1val
        dut.Mul2.value = mul2val
        await Timer(1, "ns")
        res = dut.Out.value.to_signed()
        if res == mul1val * mul2val:
            cocotb.log.info(f"Test {i + 1} correct ({mul1val} * {mul2val} = {res})")
        else:
            cocotb.log.error(
                f"Test {i + 1} incorrect ({mul1val} * {mul2val} = {mul1val * mul2val}, got {res}) "
            )

    cocotb.log.info("testing simple multiply, invert multiplication")
    dut.Invert_Mul.value = 1
    for i in range(32):
        mul1val, mul2val, addval = genvals()
        dut.Mul1.value = mul1val
        dut.Mul2.value = mul2val
        await Timer(1, "ns")
        res = dut.Out.value.to_signed()
        if res == -(mul1val * mul2val):
            cocotb.log.info(f"Test {i + 1} correct (-{mul1val} * {mul2val} = {res})")
        else:
            cocotb.log.error(
                f"Test {i + 1} incorrect (-{mul1val} * {mul2val} = -{mul1val * mul2val}, got {res}) "
            )

    cocotb.log.info("testing multiply and add, no inversion")
    dut.Invert_Mul.value = 0
    for i in range(32):
        mul1val, mul2val, addval = genvals()
        dut.Mul1.value = mul1val
        dut.Mul2.value = mul2val
        dut.Add.value = addval
        await Timer(1, "ns")
        res = dut.Out.value.to_signed()
        if res == mul1val * mul2val + addval:
            cocotb.log.info(
                f"Test {i + 1} correct ({mul1val} * {mul2val} + {addval} = {res})"
            )
        else:
            cocotb.log.error(
                f"Test {i + 1} incorrect ({mul1val} * {mul2val} + {addval} = {mul1val * mul2val + addval}, got {res}) "
            )

    cocotb.log.info("testing multiply and add, multiply inversion")
    dut.Invert_Mul.value = 1
    for i in range(32):
        mul1val, mul2val, addval = genvals()
        dut.Mul1.value = mul1val
        dut.Mul2.value = mul2val
        dut.Add.value = addval
        await Timer(1, "ns")
        res = dut.Out.value.to_signed()
        if res == -(mul1val * mul2val) + addval:
            cocotb.log.info(
                f"Test {i + 1} correct (-{mul1val} * {mul2val} + {addval} = {res})"
            )
        else:
            cocotb.log.error(
                f"Test {i + 1} incorrect (-{mul1val} * {mul2val} + {addval} = {-(mul1val * mul2val) + addval}, got {res}) "
            )

    cocotb.log.info("testing multiply and add, both multiply and add inversion")
    dut.Invert_Mul.value = 1
    dut.Invert_Add.value = 1
    for i in range(32):
        mul1val, mul2val, addval = genvals()
        dut.Mul1.value = mul1val
        dut.Mul2.value = mul2val
        dut.Add.value = addval
        await Timer(1, "ns")
        res = dut.Out.value.to_signed()
        if res == -(mul1val * mul2val) - addval:
            cocotb.log.info(
                f"Test {i + 1} correct (-{mul1val} * {mul2val} - {addval} = {res})"
            )
        else:
            cocotb.log.error(
                f"Test {i + 1} incorrect (-{mul1val} * {mul2val} - {addval} = {-(mul1val * mul2val) - addval}, got {res}) "
            )
