#ifndef PSX_INTF_H_
#define PSX_INTF_H_
// Register and bit definitions for the AE350 -> PSX core interface

#include <ae350.h>

// *** APB Peripherals ***

// APB2SDRAM at offset 0x00
#define APB2SDRAM_BASE          _IO_(APB_EXT_BASE)
typedef struct _APB2SDRAM_RegDef {
    volatile unsigned int CONTROL;
    volatile unsigned int ADDR;
    volatile unsigned int FIFO_STATUS;
    volatile unsigned int FIFO;
} APB2SDRAM_RegDef;

#define APB2SDRAM       ((APB2SDRAM_RegDef *) APB2SDRAM_BASE)

#define APB2SDRAM_CONTROL_STARTREAD     (0x00000001UL)
#define APB2SDRAM_CONTROL_STARTWRITE    (0x00000002UL)
#define APB2SDRAM_CONTROL_ABORT         (0x00000004UL)
#define APB2SDRAM_CONTROL_REQ_LEN(x)    (((x) & 0x7UL) << 4UL)

#define APB2SDRAM_FIFO_STATUS_WLEN_MASK (0x0000000FUL)
#define APB2SDRAM_FIFO_STATUS_RLEN_MASK (0x00000F00UL)
#define APB2SDRAM_FIFO_STATUS_WLEN(x)   ((x) & APB2SDRAM_FIFO_STATUS_WLEN_MASK)
#define APB2SDRAM_FIFO_STATUS_RLEN(x)   (((x) & APB2SDRAM_FIFO_STATUS_RLEN_MASK) >> 8UL)

// APB_PSX_CONTROL at offset 0x20 (64 byte window, 0x20..0x5F)
#define PSX_CONTROL_BASE        _IO_(APB_EXT_BASE + 0x20UL)
typedef struct _PSX_CONTROL_RegDef {
    volatile unsigned int CTRL;
    volatile unsigned int INITIAL_PC;
    volatile unsigned int INITIAL_GP;
    volatile unsigned int LOAD_ADDR;
    volatile unsigned int FILE_SIZE;
    volatile unsigned int STACK_PTR;
    volatile unsigned int PAD1_STATE;   // buttons and controller type, port 1
    volatile unsigned int PAD1_ANALOG;  // analog sticks, port 1
    volatile unsigned int PAD2_STATE;
    volatile unsigned int PAD2_ANALOG;
    volatile unsigned int MEMCARD;      // memory card inserted / written flags
    volatile unsigned int DDRDBG[4];    // DDR3 path debug (ro, see top.sv), meaningful while stuck
    volatile unsigned int FBDBG;        // frame buffer: [31:16] glitched HDMI lines, [15:0] max DDR3 read
                                        // latency (ddr_intf_clk cycles); write clears both
} PSX_CONTROL_RegDef;

#define PSX_CONTROL     ((PSX_CONTROL_RegDef *) PSX_CONTROL_BASE)

#define PSX_CONTROL_CTRL_RESET          (0x00000001UL)
#define PSX_CONTROL_CTRL_PAUSE          (0x00000002UL)
#define PSX_CONTROL_CTRL_LOADEXE        (0x00000004UL)
#define PSX_CONTROL_CTRL_FASTBOOT       (0x00000008UL)
#define PSX_CONTROL_CTRL_RAM8MB         (0x00000010UL)

// On-screen display at offset 0x60 (src/osd/osd_apb.sv: MiSTer's osd.sv in front of HDMI)
#define OSD_BASE                _IO_(APB_EXT_BASE + 0x60UL)
typedef struct _OSD_RegDef {
    volatile unsigned int CTRL;     // w: [0] select; r: [0] select, [1] shown, [31:16] OSD_ID
    volatile unsigned int DATA;     // w: [15:0] one command / data word (see osd.c)
} OSD_RegDef;

#define OSD_REGS        ((OSD_RegDef *) OSD_BASE)

#define OSD_CTRL_SELECT                 (0x00000001UL)
#define OSD_CTRL_SHOWN                  (0x00000002UL)
#define OSD_ID                          (0x05D1UL)

// Console (src/apb_console.sv) at offset 0x80: shares the BL616 / PC loader UART with the loader.
// The BSP's uart_putc / uart_getc (bsp/lib/uart.c) use it when CONSOLE_REGS->STATUS shows the ID.
#define CONSOLE_BASE            _IO_(APB_EXT_BASE + 0x80UL)
typedef struct _CONSOLE_RegDef {
    volatile unsigned int DATA;     // w: [7:0] send; r: [7:0] received byte, [8] valid (read takes it)
    volatile unsigned int STATUS;   // [0] TX full, [1] TX empty, [2] RX ready, [3] RX overflow, [31:16] ID
    volatile unsigned int CTRL;     // [0] RX interrupt enable (EXT_INT[3]); write [1] clears RX overflow
} CONSOLE_RegDef;

#define CONSOLE_REGS    ((CONSOLE_RegDef *) CONSOLE_BASE)
#define CONSOLE_ID                      (0xC0E5UL)

// PADn_STATE [15:0]: buttons, 1 = pressed, in the order the pad sends them
#define PSX_PAD_SELECT                  (0x00000001UL)
#define PSX_PAD_L3                      (0x00000002UL)
#define PSX_PAD_R3                      (0x00000004UL)
#define PSX_PAD_START                   (0x00000008UL)
#define PSX_PAD_UP                      (0x00000010UL)
#define PSX_PAD_RIGHT                   (0x00000020UL)
#define PSX_PAD_DOWN                    (0x00000040UL)
#define PSX_PAD_LEFT                    (0x00000080UL)
#define PSX_PAD_L2                      (0x00000100UL)
#define PSX_PAD_R2                      (0x00000200UL)
#define PSX_PAD_L1                      (0x00000400UL)
#define PSX_PAD_R1                      (0x00000800UL)
#define PSX_PAD_TRIANGLE                (0x00001000UL)
#define PSX_PAD_CIRCLE                  (0x00002000UL)
#define PSX_PAD_CROSS                   (0x00004000UL)
#define PSX_PAD_SQUARE                  (0x00008000UL)
#define PSX_PAD_BUTTONS_MASK            (0x0000FFFFUL)

// PADn_STATE [27:16]: what is plugged into the port (the core's joypad_t fields)
#define PSX_PAD_PORT_ENABLE             (0x00010000UL)  // something is connected
#define PSX_PAD_PORT_DIGITAL            (0x00020000UL)  // digital pad (SCPH-1080)
#define PSX_PAD_PORT_ANALOG             (0x00040000UL)  // analog stick (SCPH-1110)
#define PSX_PAD_PORT_MOUSE              (0x00080000UL)
#define PSX_PAD_PORT_GUNCON             (0x00100000UL)
#define PSX_PAD_PORT_NEGCON             (0x00200000UL)
#define PSX_PAD_PORT_JUSTIFIER          (0x00400000UL)
#define PSX_PAD_PORT_DUALSHOCK          (0x00800000UL)
#define PSX_PAD_PORT_STICK              (0x01000000UL)
#define PSX_PAD_PORT_POPN               (0x02000000UL)
#define PSX_PAD_WHEEL_MAP               (0x04000000UL)
#define PSX_PAD_TOGGLE_DS               (0x08000000UL)  // DualShock analog button
#define PSX_PAD_TYPE_MASK               (0x0FFF0000UL)

// MEMCARD: [1:0] card inserted (rw), [9:8] card written by the PSX since cleared (write 1 to clear).
// The card images are 128 KB raw .mcd files in DDR3, read and written directly by the AE350 (through the
// data cache: clean after loading, invalidate before saving).
#define PSX_MEMCARD1_DDR_ADDR           (0x08100000UL)
#define PSX_MEMCARD2_DDR_ADDR           (0x08200000UL)
#define PSX_MEMCARD_SIZE                (0x00020000UL)
#define PSX_MEMCARD_INSERTED(n)         (1UL << ((n) - 1))      // n = 1, 2
#define PSX_MEMCARD_WRITTEN(n)          (1UL << ((n) + 7))

// PADn_ANALOG: signed axes, 0 = centre
#define PSX_PAD_ANALOG(lx, ly, rx, ry)  (((uint32_t)(uint8_t)(lx)) | ((uint32_t)(uint8_t)(ly) << 8) | \
                                         ((uint32_t)(uint8_t)(rx) << 16) | ((uint32_t)(uint8_t)(ry) << 24))

// *** AHB Peripherals ***

// SD card interface is at offset 0x00. Not defined here, it's over in sd/diskiodrvr.h

// USB Port 1 at offset 0x1000, port 2 at 0x2000. DONE interrupts: IRQ_USB1_SOURCE / IRQ_USB2_SOURCE
// (bsp/ae350/interrupt.h)
#define USB1_BASE               _IO_(AHB_EXT_BASE + 0x1000UL)
#define USB2_BASE               _IO_(AHB_EXT_BASE + 0x2000UL)
typedef struct _USB_RegDef {
    volatile unsigned int CTRL;
    volatile unsigned int STATUS;
    volatile unsigned int IRQ;
    volatile unsigned int XFER;
    volatile unsigned int RESULT;
    volatile unsigned int TXDATA;
    volatile unsigned int RXDATA;
    volatile unsigned int FIFOCNT;
} USB_RegDef;

#define USB1            ((USB_RegDef *) USB1_BASE)
#define USB2            ((USB_RegDef *) USB2_BASE)


#define USB_CTRL_ENABLE                 (0x00000001UL)
#define USB_CTRL_LOW_SPEED              (0x00000002UL)
#define USB_CTRL_SOF_ENABLE             (0x00000004UL)
#define USB_CTRL_BUS_RESET              (0x00000008UL)
#define USB_CTRL_DONE_IRQEN             (0x00000010UL)
#define USB_CTRL_FLUSH_TXFIFO           (0x00000020UL)
#define USB_CTRL_FLUSH_RXFIFO           (0x00000040UL)
#define USB_CTRL_CONN_IRQEN             (0x00000080UL)

#define USB_STATUS_LINESTATE_MASK       (0x00000003UL)
#define USB_STATUS_LINESTATE_DN         (0x00000001UL)
#define USB_STATUS_LINESTATE_DP         (0x00000002UL)
#define USB_STATUS_BUSY                 (0x00000004UL)
#define USB_STATUS_CONN                 (0x00000008UL)  // connect detector: device attached
#define USB_STATUS_CONN_LS              (0x00000010UL)  // ... and it is low speed
#define USB_STATUS_HAS_CONNDET          (0x80000000UL)  // the controller has the connect detector
#define USB_STATUS_FRAMENUM_POS         (16UL)
#define USB_STATUS_FRAMENUM_MASK        (0x000007FFUL)
#define USB_STATUS_FRAMENUM             (USB_STATUS_FRAMENUM_MASK << USB_STATUS_FRAMENUM_POS)

#define USB_IRQ_DONE                    (0x00000001UL)
#define USB_IRQ_CONN                    (0x00000002UL)  // USB_STATUS_CONN changed

#define USB_XFER_ADDR_POS               (0UL)
#define USB_XFER_ADDR_MASK              (0x0000007FUL)
#define USB_XFER_ADDR(x)                (((x)&USB_XFER_ADDR_MASK) << USB_XFER_ADDR_POS)
#define USB_XFER_ENDP_POS               (7UL)
#define USB_XFER_ENDP_MASK              (0x0000000FUL)
#define USB_XFER_ENDP(x)                (((x)&USB_XFER_ENDP_MASK) << USB_XFER_ENDP_POS)
#define USB_XFER_TYPE_POS               (12)
#define USB_XFER_TYPE_MASK              (0x00000003UL)
#define USB_XFER_TYPE(x)                (((x)&USB_XFER_TYPE_MASK) << USB_XFER_TYPE_POS)
#define USB_XFER_DATA1                  (0x00004000UL)
#define USB_XFER_PAYLOAD_LEN_POS        (16)
#define USB_XFER_PAYLOAD_LEN_MASK       (0x0000007FUL)
#define USB_XFER_PAYLOAD_LEN(x)         (((x)&USB_XFER_PAYLOAD_LEN_MASK) << USB_XFER_PAYLOAD_LEN_POS)

#define USB_RESULT_PID_POS              (0UL)
#define USB_RESULT_PID_MASK             (0x000000FFUL)
#define USB_RESULT_PID                  (USB_RESULT_PID_MASK << USB_RESULT_PID_POS)
#define USB_RESULT_PID_NONE             (0x00000000UL)
#define USB_RESULT_PID_ACK              (0x000000D2UL)
#define USB_RESULT_PID_NACK             (0x0000005AUL)
#define USB_RESULT_PID_STALL            (0x0000001EUL)
#define USB_RESULT_PID_DATA0            (0x000000C3UL)
#define USB_RESULT_PID_DATA1            (0x0000004BUL)
#define USB_RESULT_TIMEOUT              (0x00000100UL)
#define USB_RESULT_CRC16_ERROR          (0x00000200UL)
#define USB_RESULT_RX_ERROR             (0x00000400UL)
#define USB_RESULT_OVERFLOW             (0x00000800UL)
#define USB_RESULT_PAYLOAD_LEN_POS      (16)
#define USB_RESULT_PAYLOAD_LEN_MASK     (0x0000007FUL)
#define USB_RESULT_PAYLOAD_LEN          (USB_RESULT_PAYLOAD_LEN_MASK << USB_RESULT_PAYLOAD_LEN_POS)

#define USB_FIFOCNT_TXCNT_POS           (0UL)
#define USB_FIFOCNT_TXCNT_MASK          (0x0000007FUL)
#define USB_FIFOCNT_TXCNT               (USB_FIFOCNT_TXCNT_MASK << USB_FIFOCNT_TXCNT_POS)
#define USB_FIFOCNT_RXCNT_POS           (16UL)
#define USB_FIFOCNT_RXCNT_MASK          (0x0000007FUL)
#define USB_FIFOCNT_RXCNT               (USB_FIFOCNT_RXCNT_MASK << USB_FIFOCNT_RXCNT_POS)

// CD image bridge at offset 0x3000 (src/cd_bridge.vhd): the AE350 answers cd_top's sector requests,
// as the HPS does on MiSTer. Request interrupt: PLIC source IRQ_CD_SOURCE (GP2), but the firmware polls.
// 32 bit accesses only. BUFFER is write only.
#define CDB_BASE                _IO_(AHB_EXT_BASE + 0x3000UL)
typedef struct _CDB_RegDef {
    volatile unsigned int BUFFER[768];  // 0x000 sector (588 words) or disc table (MiSTer disk_t)
    volatile unsigned int CTRL;         // 0xC00
    volatile unsigned int STATUS;       // 0xC04
    volatile unsigned int REQ_LBA;      // 0xC08 LBA of the pending request (150 = MSF 00:02:00)
    volatile unsigned int SECTOR;       // 0xC0C write: the buffer holds this LBA, send it
    volatile unsigned int TOC;          // 0xC10 write: send BUFFER[0..n-1] as the disc table
} CDB_RegDef;

#define CDB             ((CDB_RegDef *) CDB_BASE)

#define CDB_CTRL_HAS_CD                 (0x00000001UL)
#define CDB_CTRL_LID_OPEN               (0x00000002UL)
#define CDB_CTRL_FAST_CD                (0x00000004UL)
#define CDB_CTRL_IRQ_EN                 (0x00000010UL)

#define CDB_STATUS_REQ_PENDING          (0x00000001UL)  // request not answered yet
#define CDB_STATUS_BUSY                 (0x00000002UL)  // SECTOR / TOC command running, new ones ignored
#define CDB_STATUS_STALE                (0x00000004UL)  // last SECTOR did not match the request, not sent
#define CDB_STATUS_REQ_LINE             (0x00000008UL)  // cd_hps_req now
#define CDB_STATUS_SERVED(x)            (((x) >> 16) & 0xFFFFUL)

#define CDB_SECTOR_BYTES                (2352UL)
#define CDB_SECTOR_WORDS                (CDB_SECTOR_BYTES / 4UL)

#endif
