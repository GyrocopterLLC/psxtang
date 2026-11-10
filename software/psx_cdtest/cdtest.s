# cdtest: talks to the CD controller directly (interrupts off, polled), the way the BIOS reads
# its first sectors, and leaves a log in PSX RAM for the AE350 firmware ("psxlog", "cdcheck").
#
#   Getstat, GetTN, GetTD 1, GetTD 0, Init, Setmode 0x80 (double speed, 2048 bytes), Setloc 00:02:04 (LBA 154), ReadN,
#   sector 154 read through the data register  -> RAM 0x100000 (2048 bytes)
#   sector 155 read by DMA channel 3           -> RAM 0x110000 (2048 bytes)
#   Pause, then GetlocP (also after a failed read)
#
# Log at RAM 0x120000, one word per entry:
#   5EA70000           start
#   01 0000 cc         command cc sent
#   02 nnnn tt         interrupt type tt (after nnnn polls / 4096)
#   03 0000 bb         response byte bb
#   04 0000 ss         status register (1F801800) when a wait timed out
#   EE 0000 0x         timeout (x: 1 interrupt, 2 data FIFO, 3 DMA)
#   B0 nnnn nn         data register read: bytes read before the FIFO ran empty (0x800 = all)
#   D0 ......          DMA done, next entry: CHCR, then MADR
#   C0DEC0DE           done
#
# Build (WSL): sh build.sh   ->  cdtest.exe (PS-X EXE, load 0x80010000)
# Position independent: only PC relative branches (bal), constant addresses.

        .set noreorder
        .set noat
        .text
        .globl _start
_start:
        mtc0    $zero, $12              # SR = 0: no interrupts, the kernel's CD handler stays out
        nop
        li      $s0, 0xBF801800         # CD controller
        li      $s1, 0xA0120000         # log pointer (uncached)

        # clear 1 KB of log
        move    $t0, $s1
        li      $t1, 256
1:      sw      $zero, 0($t0)
        addiu   $t1, $t1, -1
        bnez    $t1, 1b
        addiu   $t0, $t0, 4

        li      $t0, 0x5EA70000
        sw      $t0, 0($s1)
        addiu   $s1, $s1, 4

        # index 1: acknowledge everything, enable all interrupt types
        li      $t0, 1
        sb      $t0, 0($s0)
        li      $t0, 0x1F
        sb      $t0, 3($s0)
        sb      $t0, 2($s0)

        # Getstat
        bal     send_cmd
        li      $a0, 0x01
        bal     wait_int
        nop

        # what cd_top has of the disc table: GetTN (first, last track), GetTD 1, GetTD 0
        bal     send_cmd
        li      $a0, 0x13
        bal     wait_int
        nop
        sb      $zero, 0($s0)
        li      $t0, 0x01
        sb      $t0, 2($s0)
        bal     send_cmd
        li      $a0, 0x14
        bal     wait_int
        nop
        sb      $zero, 0($s0)
        sb      $zero, 2($s0)
        bal     send_cmd
        li      $a0, 0x14
        bal     wait_int
        nop

        # Init (as the BIOS does): INT3, then INT2 once the motor is up
        bal     send_cmd
        li      $a0, 0x0A
        bal     wait_int
        nop
        bal     wait_int
        nop

        # Setmode 0x80
        sb      $zero, 0($s0)
        li      $t0, 0x80
        sb      $t0, 2($s0)
        bal     send_cmd
        li      $a0, 0x0E
        bal     wait_int
        nop

        # Setloc 00:02:04
        sb      $zero, 0($s0)
        sb      $zero, 2($s0)
        li      $t0, 0x02
        sb      $t0, 2($s0)
        li      $t0, 0x04
        sb      $t0, 2($s0)
        bal     send_cmd
        li      $a0, 0x02
        bal     wait_int
        nop

        # ReadN: INT3, then INT1 per sector
        bal     send_cmd
        li      $a0, 0x06
        bal     wait_int
        nop

        # ---- sector 154 through the data register ----
        bal     wait_int1
        nop
        beqz    $v0, finish
        nop
        bal     want_data
        nop
        li      $t3, 0xA0100000
        li      $t4, 0                  # bytes read
        li      $t5, 2048
2:      lbu     $t0, 0($s0)             # status: bit 6 data FIFO not empty
        nop
        andi    $t0, $t0, 0x40
        beqz    $t0, 3f
        nop
        lbu     $t1, 2($s0)
        addiu   $t4, $t4, 1
        sb      $t1, 0($t3)
        bne     $t4, $t5, 2b
        addiu   $t3, $t3, 1
3:      li      $t0, 0xB0000000
        or      $t0, $t0, $t4
        sw      $t0, 0($s1)
        addiu   $s1, $s1, 4

        # ---- sector 155 by DMA channel 3 ----
        bal     wait_int1
        nop
        beqz    $v0, finish
        nop
        bal     want_data
        nop
        li      $t6, 0xBF801080         # DMA registers
        lw      $t0, 0x70($t6)          # DPCR: enable channel 3
        nop
        ori     $t0, $t0, 0x8000
        sw      $t0, 0x70($t6)
        li      $t0, 0x00110000
        sw      $t0, 0x30($t6)          # D3_MADR
        li      $t0, 0x00010200
        sw      $t0, 0x34($t6)          # D3_BCR: 1 block of 0x200 words
        li      $t0, 0x11000000
        sw      $t0, 0x38($t6)          # D3_CHCR: start + trigger, device to RAM
        li      $t2, 0x01000000
4:      lw      $t0, 0x38($t6)
        nop
        srl     $t1, $t0, 24
        andi    $t1, $t1, 1
        beqz    $t1, 5f
        addiu   $t2, $t2, -1
        bnez    $t2, 4b
        nop
        li      $t0, 0xEE000003
        sw      $t0, 0($s1)
        addiu   $s1, $s1, 4
        b       6f
        nop
5:      li      $t1, 0xD0000000
        sw      $t1, 0($s1)
        sw      $t0, 4($s1)             # CHCR
        lw      $t0, 0x30($t6)          # MADR after the transfer
        nop
        sw      $t0, 8($s1)
        addiu   $s1, $s1, 12
6:
        # Pause
        bal     send_cmd
        li      $a0, 0x09
        bal     wait_int
        nop
        bal     wait_int
        nop

finish:
        # GetlocP: track / index / position the subchannel lookup found (track AA = lead-out)
        bal     send_cmd
        li      $a0, 0x11
        bal     wait_int
        nop
        li      $t0, 0xC0DEC0DE
        sw      $t0, 0($s1)
7:      b       7b
        nop

# ---------------------------------------------------------------------------------------------
# send_cmd: a0 = command (set in the delay slot of the bal)
send_cmd:
        li      $t2, 0x100000
1:      lbu     $t0, 0($s0)             # wait while busy (bit 7)
        nop
        andi    $t0, $t0, 0x80
        beqz    $t0, 2f
        addiu   $t2, $t2, -1
        bnez    $t2, 1b
        nop
2:      sb      $zero, 0($s0)           # index 0
        sb      $a0, 1($s0)
        li      $t0, 0x01000000
        or      $t0, $t0, $a0
        sw      $t0, 0($s1)
        jr      $ra
        addiu   $s1, $s1, 4

# wait_int: v0 = interrupt type (0 on timeout); logs type and response bytes, acknowledges
wait_int:
        li      $t2, 0                  # polls
        li      $t7, 0x08000000         # limit
        li      $t0, 1
        sb      $t0, 0($s0)             # index 1
1:      lbu     $v0, 3($s0)
        nop
        andi    $v0, $v0, 7
        bnez    $v0, 2f
        addiu   $t2, $t2, 1
        bne     $t2, $t7, 1b
        nop
        lbu     $t0, 0($s0)
        li      $t1, 0x04000000
        or      $t0, $t0, $t1
        sw      $t0, 0($s1)
        li      $t0, 0xEE000001
        sw      $t0, 4($s1)
        addiu   $s1, $s1, 8
        jr      $ra
        li      $v0, 0
2:      srl     $t0, $t2, 12
        sll     $t0, $t0, 8
        or      $t0, $t0, $v0
        li      $t1, 0x02000000
        or      $t0, $t0, $t1
        sw      $t0, 0($s1)
        addiu   $s1, $s1, 4
3:      lbu     $t0, 0($s0)             # response FIFO not empty: bit 5
        nop
        andi    $t0, $t0, 0x20
        beqz    $t0, 4f
        nop
        lbu     $t0, 1($s0)
        li      $t1, 0x03000000
        or      $t0, $t0, $t1
        sw      $t0, 0($s1)
        b       3b
        addiu   $s1, $s1, 4
4:      li      $t0, 1
        sb      $t0, 0($s0)             # index 1
        li      $t0, 0x1F
        sb      $t0, 3($s0)             # acknowledge
        li      $t0, 200
5:      addiu   $t0, $t0, -1
        bnez    $t0, 5b
        nop
        jr      $ra
        nop

# wait_int1: wait for a data interrupt (type 1), up to 4 interrupts; v0 = 1 or 0
wait_int1:
        move    $t9, $ra
        li      $t8, 4
1:      bal     wait_int
        nop
        li      $t0, 1
        beq     $v0, $t0, 2f
        nop
        li      $t0, 5
        beq     $v0, $t0, 3f            # error: give up
        nop
        beqz    $v0, 3f
        addiu   $t8, $t8, -1
        bnez    $t8, 1b
        nop
3:      jr      $t9
        li      $v0, 0
2:      jr      $t9
        li      $v0, 1

# want_data: request the sector into the data FIFO (BFRD) and wait until it fills
want_data:
        sb      $zero, 0($s0)           # index 0
        sb      $zero, 3($s0)
        li      $t0, 0x80
        sb      $t0, 3($s0)             # request register: want data
        li      $t2, 0x100000
1:      lbu     $t0, 0($s0)
        nop
        andi    $t0, $t0, 0x40
        bnez    $t0, 2f
        addiu   $t2, $t2, -1
        bnez    $t2, 1b
        nop
        li      $t0, 0xEE000002
        sw      $t0, 0($s1)
        addiu   $s1, $s1, 4
2:      jr      $ra
        nop
