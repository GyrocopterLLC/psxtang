"""cd_bridge feeding the real cd_top (cd_bridge_tb.vhd).

cocotb plays two parts:
  * the AE350 firmware on the bridge's wishbone port: it sends the disc table (MiSTer's disk_t,
    psx.cpp send_cue_and_metadata), then answers each sector request from a disc image
  * the PSX CPU on cd_top's register port: Getstat, GetTN, GetTD, Setmode, Setloc, ReadN, and
    reads the delivered sectors out of the data FIFO

Checks:
  * the disc table only reaches cd_top once its reset is released, word for word
  * GetTN / GetTD answer from that table
  * every sector transfer carries the requested sector, 1176 half-words, low half first
  * a SECTOR command with the wrong LBA sends nothing, sets STALE and re-reports the request
  * the bytes the CPU reads (2340 byte mode) match the image, for several consecutive sectors

The disc is synthetic by default: one Mode 2 data track whose sectors carry their own MSF and an
LBA dependent pattern. CD_BIN=path/to/track1.bin uses a real single track image instead.
"""

import os

import cocotb
from cocotb.triggers import FallingEdge, RisingEdge, ClockCycles, with_timeout

SECTOR = 2352
PREGAP = 150

# bridge registers
BUF = 0x000
CTRL = 0xC00
STATUS = 0xC04
REQ_LBA = 0xC08
SECTOR_CMD = 0xC0C
TOC_CMD = 0xC10

CTRL_HAS_CD = 1 << 0
CTRL_IRQ_EN = 1 << 4

ST_PENDING = 1 << 0
ST_BUSY = 1 << 1
ST_STALE = 1 << 2


def bcd(v):
    return ((v // 10) << 4) | (v % 10)


def lba_to_msf(lba):
    return lba // 4500, (lba // 75) % 60, lba % 75


class Disc:
    """Single data track. Disc LBA 150 is the first sector of the image (MSF 00:02:00)."""

    def __init__(self, sectors=400, path=None):
        self.data = None
        if path:
            with open(path, "rb") as f:
                self.data = f.read()
            sectors = len(self.data) // SECTOR
        self.sectors = sectors
        self.end = PREGAP + sectors          # psx.cpp toc.end

    def sector(self, lba):
        if lba < PREGAP or lba >= self.end:
            return bytes(SECTOR)
        if self.data:
            off = (lba - PREGAP) * SECTOR
            return self.data[off:off + SECTOR]
        m, s, f = lba_to_msf(lba)
        sync = bytes([0x00] + [0xFF] * 10 + [0x00])
        header = bytes([bcd(m), bcd(s), bcd(f), 0x02])
        subheader = bytes([0x00, 0x00, 0x08, 0x00] * 2)     # form 1 data
        body = bytes(((lba * 7 + i * 13) ^ (i >> 8)) & 0xFF for i in range(SECTOR - 24))
        return sync + header + subheader + body

    def table(self):
        """disk_t as 32 bit words, as send_cue_and_metadata builds it (one data track)."""
        words = [0] * (4 + 4 * 99)
        words[0] = (bcd(1) << 8) | 1
        words[1] = self.end
        m = (self.end // 75) // 60
        s = (self.end // 75) % 60
        words[2] = (bcd(m) << 8) | bcd(s)
        words[3] = 0                          # no LibCrypt, region unknown, no reset request
        # track 1: start 0, end toc.end - 1, BCD time of start + index 1 (150), data
        words[4] = 0
        words[5] = self.end - 1
        m, s, _ = lba_to_msf(PREGAP)
        words[6] = (bcd(m) << 8) | bcd(s)
        return words


class Firmware:
    """The AE350 side: wishbone accesses on wb_clk, driven and sampled on the falling edge."""

    def __init__(self, dut, disc):
        self.dut = dut
        self.disc = disc
        self.served = []
        self.inject_stale_once = False
        self.stale_seen = 0

    async def access(self, we, adr, data=0):
        dut = self.dut
        await FallingEdge(dut.wb_clk)
        dut.wb_cyc.value = 1
        dut.wb_stb.value = 1
        dut.wb_we.value = we
        dut.wb_adr.value = adr
        dut.wb_dat_w.value = data
        await FallingEdge(dut.wb_clk)
        dut.wb_stb.value = 0
        await FallingEdge(dut.wb_clk)
        assert dut.wb_ack.value == 1, f"no ack for {'write' if we else 'read'} at 0x{adr:03x}"
        rdata = dut.wb_dat_r.value.to_unsigned()
        dut.wb_cyc.value = 0
        dut.wb_we.value = 0
        return rdata

    async def write(self, adr, data):
        await self.access(1, adr, data)

    async def read(self, adr):
        return await self.access(0, adr)

    async def wait_not_busy(self):
        # a sector stream is 1176 clk1x cycles, about 1200 of these reads
        for _ in range(20000):
            st = await self.read(STATUS)
            if not st & ST_BUSY:
                return st
        raise AssertionError("bridge stays BUSY")

    async def send_table(self):
        words = self.disc.table()
        for i, w in enumerate(words):
            await self.write(BUF + 4 * i, w)
        await self.write(TOC_CMD, len(words))

    async def load_sector(self, lba):
        data = self.disc.sector(lba)
        for i in range(SECTOR // 4):
            await self.write(BUF + 4 * i, int.from_bytes(data[4 * i:4 * i + 4], "little"))

    async def serve(self):
        dut = self.dut
        while True:
            if dut.cd_irq.value != 1:
                await RisingEdge(dut.cd_irq)
            st = await self.read(STATUS)
            assert st & ST_PENDING, "irq without REQ_PENDING"
            lba = await self.read(REQ_LBA)
            if self.inject_stale_once:
                self.inject_stale_once = False
                await self.load_sector(lba + 1)
                await self.write(SECTOR_CMD, lba + 1)
                st = await self.wait_not_busy()
                assert st & ST_STALE, "wrong LBA was not flagged STALE"
                # the bridge reports the still open request again
                for _ in range(3000):
                    st = await self.read(STATUS)
                    if st & ST_PENDING:
                        break
                assert st & ST_PENDING, "request not re-reported after STALE"
                assert await self.read(REQ_LBA) == lba
                self.stale_seen += 1
                dut._log.info(f"stale answer for LBA {lba} rejected and re-reported")
            await self.load_sector(lba)
            await self.write(SECTOR_CMD, lba)
            st = await self.wait_not_busy()
            assert not st & ST_STALE, f"LBA {lba} answered but flagged STALE"
            self.served.append(lba)
            assert (st >> 16) == len(self.served), "served counter out of step"


class Cpu:
    """The PSX CPU on cd_top's register port (0x1F801800..3), clk1x falling edge."""

    def __init__(self, dut):
        self.dut = dut

    async def write(self, addr, value):
        dut = self.dut
        await FallingEdge(dut.clk1x)
        dut.bus_addr.value = addr
        dut.bus_dataWrite.value = value
        dut.bus_write.value = 1
        await FallingEdge(dut.clk1x)
        dut.bus_write.value = 0

    async def read(self, addr):
        dut = self.dut
        await FallingEdge(dut.clk1x)
        dut.bus_addr.value = addr
        dut.bus_read.value = 1
        await FallingEdge(dut.clk1x)
        dut.bus_read.value = 0
        return dut.bus_dataRead.value.to_unsigned()

    async def index(self, i):
        await self.write(0, i)

    async def irq_flags(self):
        await self.index(1)
        v = await self.read(3) & 0x07
        await self.index(0)
        return v

    async def ack_irq(self):
        await self.index(1)
        await self.write(3, 0x1F)
        await self.index(0)

    async def responses(self):
        # STATUS (with RSLRRDY) is registered once per clock: let it catch up after each pop
        out = []
        while (await self.read(0)) & 0x20:
            out.append(await self.read(1))
            await ClockCycles(self.dut.clk1x, 2)
        return out

    async def wait_int(self, cycles=40_000_000):
        """Wait for a cd_top interrupt, return (INT number, response bytes), then acknowledge."""
        dut = self.dut
        if await self.irq_flags() == 0:
            await with_timeout(RisingEdge(dut.irqOut), cycles * 30, "ns")
        flags = await self.irq_flags()
        resp = await self.responses()
        await self.ack_irq()
        return flags, resp

    async def command(self, cmd, params=()):
        for p in params:
            await self.write(2, p)
        await self.write(1, cmd)
        return await self.wait_int(2_000_000)


@cocotb.test()
async def test_cd_bridge(dut):
    disc = Disc(path=os.environ.get("CD_BIN"))
    fw = Firmware(dut, disc)
    cpu = Cpu(dut)

    for sig in (dut.wb_cyc, dut.wb_stb, dut.wb_we, dut.wb_adr, dut.wb_dat_w,
                dut.bus_addr, dut.bus_dataWrite, dut.bus_read, dut.bus_write, dut.INSTANTSEEK):
        sig.value = 0
    dut.wb_rst.value = 1
    dut.psx_reset.value = 1
    dut.SS_reset.value = 1
    await ClockCycles(dut.clk1x, 10)
    dut.SS_reset.value = 0
    dut.wb_rst.value = 0
    await ClockCycles(dut.clk1x, 10)

    # monitors: disc table writes and sector transfers as cd_top sees them
    table_writes = []
    transfers = []

    async def watch_table():
        # wake per clock only while the strobe is high: the run is tens of millions of cycles
        while True:
            await RisingEdge(dut.trackinfo_write)
            while True:
                await FallingEdge(dut.clk1x)
                if dut.trackinfo_write.value != 1:
                    break
                assert dut.psx_reset.value == 0, "disc table written while cd_top is in reset"
                table_writes.append((dut.trackinfo_addr.value.to_unsigned(),
                                     dut.trackinfo_data.value.to_unsigned()))

    async def watch_transfers():
        while True:
            await RisingEdge(dut.cd_hps_ack)
            lba = dut.cd_hps_lba.value.to_unsigned()
            halves = []
            while True:
                await FallingEdge(dut.clk1x)
                if dut.cd_hps_write.value == 1:
                    halves.append(dut.cd_hps_data.value.to_unsigned())
                if dut.cd_hps_ack.value == 0:
                    break
            transfers.append((lba, halves))

    cocotb.start_soon(watch_table())
    cocotb.start_soon(watch_transfers())

    # firmware: disc table while the PSX is still held in reset, then the disc goes in
    await fw.send_table()
    await ClockCycles(dut.clk1x, 2000)
    assert not table_writes, "disc table replayed during reset"
    assert (await fw.read(STATUS)) & ST_BUSY, "TOC command finished during reset"
    await fw.write(CTRL, CTRL_HAS_CD | CTRL_IRQ_EN)
    await ClockCycles(dut.clk1x, 10)
    dut.psx_reset.value = 0

    await fw.wait_not_busy()
    expect = list(enumerate(disc.table()))
    assert table_writes == expect, "disc table differs from what the firmware sent"
    dut._log.info(f"disc table: {len(table_writes)} words after reset release")

    fw_task = cocotb.start_soon(fw.serve())

    # spin up: cd_top starts its motor at reset release when a disc is present (~0.5 s, 17M
    # cycles, ten minutes of simulation). Shorten the wait by loading its delay counter.
    # CD_SPINUP=1 keeps the real delay.
    for _ in range(3000):
        if dut.icd_top.driveBusy.value == 0:
            break
        if not os.environ.get("CD_SPINUP") and int(dut.icd_top.driveDelay.value) > 20000:
            dut.icd_top.driveDelay.value = 20000
        await ClockCycles(dut.clk1x, 10_000)
    assert dut.icd_top.driveBusy.value == 0, "drive still busy after spin-up"
    dut._log.info("drive ready")

    # enable all cd_top interrupts, clear any left over
    await cpu.index(1)
    await cpu.write(2, 0x1F)
    await cpu.write(3, 0x1F)
    await cpu.index(0)

    flags, resp = await cpu.command(0x01)                     # Getstat
    dut._log.info(f"Getstat: INT{flags} {[hex(b) for b in resp]}")
    assert flags == 3

    flags, resp = await cpu.command(0x13)                     # GetTN
    dut._log.info(f"GetTN: INT{flags} {[hex(b) for b in resp]}")
    assert flags == 3 and resp[1:] == [0x01, 0x01]

    flags, resp = await cpu.command(0x14, [0x01])             # GetTD track 1
    dut._log.info(f"GetTD 1: INT{flags} {[hex(b) for b in resp]}")
    assert flags == 3 and resp[1:] == [0x00, 0x02]

    flags, resp = await cpu.command(0x14, [0x00])             # GetTD 0: end of disc
    m = (disc.end // 75) // 60
    s = (disc.end // 75) % 60
    dut._log.info(f"GetTD 0: INT{flags} {[hex(b) for b in resp]}")
    assert flags == 3 and resp[1:] == [bcd(m), bcd(s)]

    # SeekL to 00:02:04 (the license sector the BIOS reads first): cd_top checks the subchannel
    # it builds from its track RAM and fails the seek (INT5, error 04) if it finds lead-out.
    # GetlocP then reports the track it found. This is what failed on hardware when cd_top's RAMs
    # were left out of the build.
    flags, resp = await cpu.command(0x02, [0x00, 0x02, 0x04])  # Setloc
    assert flags == 3
    flags, resp = await cpu.command(0x15)                     # SeekL
    assert flags == 3, f"SeekL: INT{flags} {resp}"
    for _ in range(3000):                                     # seek time: shorten as for spin-up
        if await cpu.irq_flags():
            break
        if int(dut.icd_top.driveDelay.value) > 20000:
            dut.icd_top.driveDelay.value = 20000
        await ClockCycles(dut.clk1x, 10_000)
    flags, resp = await cpu.wait_int()
    dut._log.info(f"SeekL done: INT{flags} {[hex(b) for b in resp]}")
    assert flags == 2, f"SeekL to 00:02:04 failed: INT{flags} {[hex(b) for b in resp]}"
    flags, resp = await cpu.command(0x11)                     # GetlocP
    dut._log.info(f"GetlocP: INT{flags} {[hex(b) for b in resp]}")
    assert flags == 3 and resp[0] == 0x01, f"GetlocP after the seek: track {resp[0]:#x}, want 01"

    flags, resp = await cpu.command(0x0E, [0xA0])             # Setmode: double speed, 2340 bytes
    assert flags == 3

    start = PREGAP + 16                                       # the ISO 9660 volume descriptor
    m, s, f = lba_to_msf(start)
    flags, resp = await cpu.command(0x02, [bcd(m), bcd(s), bcd(f)])   # Setloc
    assert flags == 3

    fw.inject_stale_once = True
    flags, resp = await cpu.command(0x06)                     # ReadN
    dut._log.info(f"ReadN: INT{flags} {[hex(b) for b in resp]}")
    assert flags == 3

    count = int(os.environ.get("CD_SECTORS", "4"))
    for k in range(count):
        flags, resp = await cpu.wait_int()
        assert flags == 1, f"sector {k}: INT{flags} {resp}"
        await cpu.write(3, 0x80)                              # BFRD: sector to the data FIFO
        for _ in range(1000):
            if (await cpu.read(0)) & 0x40:
                break
        data = bytearray()
        for _ in range(SECTOR - 12):
            data.append(await cpu.read(2))
        want = disc.sector(start + k)[12:]
        if data != want:
            bad = next(i for i in range(len(want)) if data[i] != want[i])
            raise AssertionError(f"sector {k} (LBA {start + k}) differs from byte {bad}: "
                                 f"got {data[bad:bad + 8].hex()} want {want[bad:bad + 8].hex()}")
        await cpu.write(3, 0x00)                              # done with this sector
        dut._log.info(f"sector {k}: LBA {start + k} read back OK, header {data[:4].hex()}")

    flags, resp = await cpu.command(0x09)                     # Pause
    assert flags == 3
    fw_task.cancel()

    # every transfer cd_top saw carried the sector it asked for
    assert transfers, "no sector transfers"
    for lba, halves in transfers:
        assert len(halves) == SECTOR // 2, f"LBA {lba}: {len(halves)} half-words"
        got = b"".join(h.to_bytes(2, "little") for h in halves)
        assert got == disc.sector(lba), f"LBA {lba}: transfer content differs"
    assert fw.stale_seen == 1
    dut._log.info(f"{len(transfers)} transfers for LBAs {[t[0] for t in transfers]}, "
                  f"served {fw.served}")
