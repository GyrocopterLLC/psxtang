from random import getrandbits, randint

from cocotb.triggers import ClockCycles, RisingEdge, Timer

"""
GPU ports:
    clk2x                : in  std_logic;
    ...
    vram_BUSY            : in  std_logic;
    vram_DOUT            : in  std_logic_vector(63 downto 0);
    vram_DOUT_READY      : in  std_logic;
    vram_BURSTCNT        : out std_logic_vector(7 downto 0) := (others => '0');
    vram_ADDR            : out std_logic_vector(27 downto 0) := (others => '0');
    vram_DIN             : out std_logic_vector(63 downto 0) := (others => '0');
    vram_BE              : out std_logic_vector(7 downto 0) := (others => '0');
    vram_WE              : out std_logic := '0';
    vram_RD              : out std_logic := '0';
"""

# BUSY - high during writes
# BURSTCNT - number of sequential transactions to perform, start at address ADDR
#          - for a read, will pump out data with DOUT_READY high until BURSTCNT is reached
#          - for a write, takes in data when WE is high until BURSTCNT is reached
# ADDR - the usual meaning of a memory address. should be divisible by 8 since we
#      - are sending 64 bit transfers
# DOUT - data reads go here, coming from the DDR memory
# DOUT_READY - high when DOUT is valid
# RD - assert once with the ADDR and BURSTCNT to start a read
# DIN - the data write data, going into the DDR memory
# BE - byte enable, only applies to writes. each of the 8 bytes in the 64-bit input
#    - has a write flag. Writes the byte to that position when high. Valid on every
#    - write.
# WE - write data is valid this cycle. Can start a write when not in the middle of a burst already


class ddr_model:
    def __init__(self, randomize=True, addressing_mode=1, signals=None):
        self.quit_now = False
        self.slow_timing = 5
        self.first_time = True  # write all the vram on the first read
        # need about 128 MB = 2^27
        # but doing 32-bit word addressing rather than byte, so divide by 4 (2 fewer bits)
        self.data = (
            [getrandbits(32) for _ in range(2**25)]
            if randomize
            else [0xFFFFFFFF for _ in range(2**25)]
        )

        self.bytes_written = 0

        if signals:
            self.clk = signals["clk"]
            self.busy = signals["busy"]
            self.dout = signals["dout"]
            self.dout_ready = signals["dout_ready"]
            self.we = signals["we"]
            self.be = signals["be"]
            self.rd = signals["rd"]
            self.burstcnt = signals["burstcnt"]
            self.addr = signals["addr"]
            self.din = signals["din"]
        else:
            self.busy = None
            self.dout = None
            self.dout_ready = None
            self.we = None
            self.be = None
            self.rd = None
            self.burstcnt = None
            self.addr = None
            self.din = None

        self.addressing_mode = addressing_mode

    def dump_ram(self, filename):
        with open(filename, "w") as fil:
            i = 0
            while i < len(self.data):
                fil.write(f"{4 * i:08X}: ")
                for j in range(4):
                    fil.write(f"{self.data[i + j]:08X}, ")
                fil.write("\n")
                i = i + 4

    def destroy(self):
        self.quit_now = True

    async def run(self, dut):
        if self.busy is None:
            self.clk = dut.clk2x
            self.busy = dut.vram_BUSY
            self.dout = dut.vram_DOUT
            self.dout_ready = dut.vram_DOUT_READY
            self.we = dut.vram_WE
            self.be = dut.vram_BE
            self.rd = dut.vram_RD
            self.burstcnt = dut.vram_BURSTCNT
            self.addr = dut.vram_ADDR
            self.din = dut.vram_DIN

        self.busy.value = 0
        self.dout.value = 0
        self.dout_ready.value = 0
        while not self.quit_now:
            await RisingEdge(self.clk)

            if self.we.value == 1:
                burst_count = self.burstcnt.value.to_unsigned()
                try:
                    addr = self.addr.value.to_unsigned() * self.addressing_mode
                    addr = int(addr / 4)  # and back to 32-bit addressing
                    write_succeed = True
                except ValueError:
                    addr = 0
                    write_succeed = False
                i = 0
                while i < burst_count:
                    if self.we.value == 1:
                        self.busy.value = 1
                        be = self.be.value.to_unsigned() if write_succeed else 0
                        try:
                            data_in = self.din.value.resolve(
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
                            memval = (data_in_lo & mask) + (existing_data_lo & antimask)
                            self.data[addr + (2 * i)] = memval

                        if be & 0xF0 == 0xF0:
                            self.data[addr + (2 * i) + 1] = data_in_hi
                        else:
                            mask = 0
                            for be_bit in range(4):
                                if be & (1 << (be_bit + 4)) != 0:
                                    mask = mask + (0xFF << (8 * be_bit))
                            antimask = (~mask) & 0xFFFFFFFF
                            memval = (data_in_hi & mask) + (existing_data_hi & antimask)
                            self.data[addr + (2 * i) + 1] = memval

                        # data_in_high = dut.vram_DIN.value[63:32].to_unsigned()
                        # data_in_low = dut.vram_DIN.value[31:0].to_unsigned()
                        # if (be & 0xF0) == 0xF0:
                        #     self.data[addr + (2*i) + 1] = data_in_high
                        #     self.bytes_written = self.bytes_written + 4
                        # elif (be & 0xF0) == 0xC0:
                        #     self.data[addr + (2*i) + 1] = (data_in_high & 0xFFFF0000) | (self.data[addr + (2*i) + 1] & 0x0000FFFF)
                        #     self.bytes_written = self.bytes_written + 2
                        # elif (be & 0xF0) == 0x30:
                        #     self.data[addr + (2*i) + 1] = (data_in_high & 0x0000FFFF) | (self.data[addr + (2*i) + 1] & 0xFFFF0000)
                        #     self.bytes_written = self.bytes_written + 2

                        # if (be & 0x0F) == 0x0F:
                        #     self.data[addr + (2*i)] = data_in_low
                        #     self.bytes_written = self.bytes_written + 4
                        # elif (be & 0x0F) == 0x0C:
                        #     self.data[addr + (2*i)] = (data_in_low & 0xFFFF0000) | (self.data[addr + (2*i) + 1] & 0x0000FFFF)
                        #     self.bytes_written = self.bytes_written + 2
                        # elif (be & 0x0F) == 0x03:
                        #     self.data[addr + (2*i)] = (data_in_low & 0x0000FFFF) | (self.data[addr + (2*i) + 1] & 0xFFFF0000)
                        #     self.bytes_written = self.bytes_written + 2

                        i += 1
                    await RisingEdge(self.clk)
                    self.busy.value = 0
                    # await RisingEdge(self.clk)
                    # await ClockCycles(self.clk, randint(7,22))
                    # await ClockCycles(self.clk, 24)
                self.busy.value = 0

            if self.rd.value == 1:
                self.busy.value = 1
                if self.first_time:
                    self.first_time = False
                    with open("ramdump.txt", "w") as fil:
                        for dumpaddr, dumpval in enumerate(self.data):
                            fil.write(f"{(dumpaddr * 4):08X}: {dumpval:08X}\n")

                burst_count = self.burstcnt.value.to_unsigned()
                addr = self.addr.value.to_unsigned() * self.addressing_mode
                addr = int(addr / 4)  # and back to 32-bit addressing
                i = 0
                while i < burst_count:
                    if self.slow_timing > 0:
                        self.dout_ready.value = 0
                        await ClockCycles(self.clk, self.slow_timing)
                    self.dout.value = self.data[addr + (2 * i)] + (
                        self.data[addr + (2 * i) + 1] << 32
                    )
                    # dut._log.info(f'Reading {((addr + (2*i))<<2):08X}: {self.data[addr + (2*i)]:08X}')
                    # dut._log.info(f'    and {((addr + (2*i))<<2)+4:08X}: {self.data[addr + (2*i)+1]:08X}')
                    self.dout_ready.value = 1
                    i += 1
                    await RisingEdge(self.clk)
                self.dout_ready.value = 0
                self.busy.value = 0
