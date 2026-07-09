import cocotb
from cocotb.triggers import RisingEdge, FallingEdge, ClockCycles, Timer
from cocotb.clock import Clock
from gte_test_patterns import gte_tests

quit_all_coro = False

gte_names = [
    # Data registers
    "V0X,V0Y",
    "V0Z",
    "V1X,V1Y",
    "V1Z",
    "V2X,V2Y",
    "V2Z",
    "RGBC",
    "OTZ",
    "IR0",
    "IR1",
    "IR2",
    "IR3",
    "SX0,SY0",
    "SX1,SY1",
    "SX2,SY2",
    "SXP,SYP",
    "SZ0",
    "SZ1",
    "SZ2",
    "SZ3",
    "RGB0",
    "RGB1",
    "RGB2",
    "RES1",
    "MAC0",
    "MAC1",
    "MAC2",
    "MAC3",
    "IRGB/ORGB",
    "IRGB/ORGB",
    "LZCS",
    "LZCR",
    # Control registers
    "RT11,RT12",
    "RT13,RT21",
    "RT22,RT23",
    "RT31,RT32",
    "RT33",
    "TR0",
    "TR1",
    "TR2",
    "LL11,LL12",
    "LL13,LL21",
    "LL22,LL23",
    "LL31,LL32",
    "LL33",
    "RBK",
    "GBK",
    "BBK",
    "LC11,LC12",
    "LC13,LC21",
    "LC22,LC23",
    "LC31,LC32",
    "LC33",
    "FC0",
    "FC1",
    "FC2",
    "OFX",
    "OFY",
    "H",
    "DQA",
    "DQB",
    "ZSF3",
    "ZSF4",
    "FLAG"
]

async def init_regs(dut, test_num):

    if test_num < 1 or test_num > 1150:
        dut._log.error(f"Bad test number {test_num}. Valid range 1 to 1150")
        assert(False)

    reg_vals = gte_tests[test_num-1]["input"]

    for regaddr, regval in enumerate(reg_vals):
        dut.gte_writeAddr_in.value = regaddr
        dut.gte_writeData_in.value = regval
        dut.gte_writeEna_in.value = 1

        await RisingEdge(dut.clk1x)

    dut.gte_writeAddr_in.value = 0
    dut.gte_writeData_in.value = 0
    dut.gte_writeEna_in.value = 0
    await RisingEdge(dut.clk1x)

async def start_test(dut, test_num):
    if test_num < 1 or test_num > 1150:
        dut._log.error(f"Bad test number {test_num}. Valid range 1 to 1150")
        assert(False)

    if gte_tests[test_num-1]["opcode"]  != 0xFFFFFFFF:
        # weirdness in the ps1 tests library. they use 0xFFFFFFFF to denote no-op. but that's a valid NCCT command...
        dut.gte_cmdData.value = gte_tests[test_num-1]["opcode"] 
        dut.gte_cmdEna.value = 1
    await RisingEdge(dut.clk1x)
    dut.gte_cmdEna.value = 0

async def end_test(dut):
    if dut.gte_busy.value == 1:
        await FallingEdge(dut.gte_busy)
    await RisingEdge(dut.clk1x)

async def run_test(dut, test_num):
    await init_regs(dut, test_num)
    await start_test(dut, test_num)
    await end_test(dut)

async def print_all_regs(dut):
    await RisingEdge(dut.clk1x)
    for i in range(64):
        dut.gte_readAddr.value = i
        dut.gte_readEna.value = 1
        await RisingEdge(dut.clk1x)
        await Timer(10,'ps')
        res = dut.gte_readData.value.to_unsigned()
        # res2 = dut.gte_readData_2.value.to_unsigned()
        dut._log.info(f"r{i:02}[{gte_names[i]:>10}] => \033[32m0x{res:08X}")
        # if res1 != res2:
        #     dut._log.info(f"r{i:02}[{gte_names[i]:>10}] => \033[31m1: 0x{res1:08X} 2: 0x{res2:08X}\033[0m")
        # else:
        #     dut._log.info(f"r{i:02}[{gte_names[i]:>10}] => \033[32m1: 0x{res1:08X} 2: 0x{res2:08X}\033[0m")
    dut.gte_readEna.value = 0

async def check_all_regs(dut, test_num, debug_print = False):
    success = True
    await RisingEdge(dut.clk1x)
    for i in range(64):
        dut.gte_readAddr.value = i
        dut.gte_readEna.value = 1
        await RisingEdge(dut.clk1x)
        await Timer(10, 'ps')
        res = dut.gte_readData.value.to_unsigned()
        expected = gte_tests[test_num-1]["output"][i]
        if res != expected:
            success = False
            dut._log.error(f"Test {test_num} r{i:02}[{gte_names[i]:>10}] => \033[31mSim: 0x{res:08X} \033[32mExpected: 0x{expected:08X}\033[0m")
        else:
            if debug_print:
                dut._log.info(f"Test {test_num} r{i:02}[{gte_names[i]:>10}] => \033[32mSim: 0x{res:08X} \033[32mExpected: 0x{expected:08X}\033[0m")
    
    dut.gte_readEna.value = 0
    return success

async def run_and_check_test(dut, test_num, debug_print = False):
    await run_test(dut, test_num)
    passfail = await check_all_regs(dut, test_num, debug_print)
    await RisingEdge(dut.clk1x)
    return passfail

@cocotb.test()
async def test_gte(dut):
    global quit_all_coro

    # initialize all inputs to reset values
    dut.clk1x.value = 0
    dut.clk2x.value = 0
    # dut.clk2xIndex.value = 0
    dut.ce.value = 0
    dut.reset.value = 0
    dut.WIDESCREEN.value = 0
    dut.TURBO.value = 0
    dut.gte_readAddr.value = 0
    dut.gte_readEna.value = 0
    dut.gte_writeAddr_in.value = 0
    dut.gte_writeData_in.value = 0
    dut.gte_writeEna_in.value = 0
    dut.gte_cmdData.value = 0
    dut.gte_cmdEna.value = 0

    cocotb.start_soon(Clock(dut.clk1x, 20, 'ns').start())
    cocotb.start_soon(Clock(dut.clk2x, 10, 'ns').start())
    dut.reset.value = 1
    await ClockCycles(dut.clk1x, 10)
    dut.reset.value = 0
    dut.ce.value = 1
    await ClockCycles(dut.clk1x, 10)

    passed_test_count = 0
    failed_test_count = 0

    for i in range(1, len(gte_tests)+1):
    # for i in range(1, 100):
        passfail = await run_and_check_test(dut, i)
        if passfail:
            dut._log.info(f'Ran test {i} ' + '\033[32mPASSED\033[0m')
            passed_test_count += 1
        else:
            dut._log.info(f'Ran test {i} ' + '\033[33mFAILED\033[0m')
            failed_test_count += 1
    dut._log.info(f"Passing tests: {passed_test_count}, Failing tests: {failed_test_count}")
    # await run_and_check_test(dut, 56, True)
    # await run_and_check_test(dut, 1051, True)
    # await run_and_check_test(dut, 551, True)

    quit_all_coro = True
