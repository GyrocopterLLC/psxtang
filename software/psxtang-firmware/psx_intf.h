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

// APB_PSX_CONTROL at offset 0x20
#define PSX_CONTROL_BASE        _IO_(APB_EXT_BASE + 0x20UL)
typedef struct _PSX_CONTROL_RegDef {
    volatile unsigned int CTRL;
    volatile unsigned int INITIAL_PC;
    volatile unsigned int INITIAL_GP;
    volatile unsigned int LOAD_ADDR;
    volatile unsigned int FILE_SIZE;
    volatile unsigned int STACK_PTR;
} PSX_CONTROL_RegDef;

#define PSX_CONTROL     ((PSX_CONTROL_RegDef *) PSX_CONTROL_BASE)

#define PSX_CONTROL_CTRL_RESET          (0x00000001UL)
#define PSX_CONTROL_CTRL_PAUSE          (0x00000002UL)
#define PSX_CONTROL_CTRL_LOADEXE        (0x00000004UL)
#define PSX_CONTROL_CTRL_FASTBOOT       (0x00000008UL)
#define PSX_CONTROL_CTRL_RAM8MB         (0x00000010UL)

// *** AHB Peripherals ***

// SD card interface is at offset 0x00. Not defined here, it's over in sd/diskiodrvr.h

// USB Port 1 at offset 0x1000
#define USB1_BASE               _IO_(AHB_EXT_BASE + 0x1000UL)
#define USB2_BASE               _IO_(AHB_EXT_BASE + 0x2000UL) // not yet implemented!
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

#define USB_STATUS_LINESTATE_MASK       (0x00000003UL)
#define USB_STATUS_LINESTATE_DN         (0x00000001UL)
#define USB_STATUS_LINESTATE_DP         (0x00000002UL)
#define USB_STATUS_BUSY                 (0x00000004UL)
#define USB_STATUS_FRAMENUM_POS         (16UL)
#define USB_STATUS_FRAMENUM_MASK        (0x000007FFUL)
#define USB_STATUS_FRAMENUM             (USB_STATUS_FRAMENUM_MASK << USB_STATUS_FRAMENUM_POS)

#define USB_IRQ_DONE                    (0x00000001UL)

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

#endif
