#ifndef USB_HOST_H_
#define USB_HOST_H_
// Low level driver for usb_host_wb, the USB 1.1 (full and low speed) host controller.
//
// The controller runs one transaction (token, optional data, handshake) at a time and sends
// SOF (full speed) or keep-alive (low speed) every 1 ms by itself. Firmware loads the TX FIFO
// for SETUP/OUT, writes XFER, waits for DONE, reads RESULT and, for IN, the RX FIFO.
// Retries, data toggles and transfers longer than one packet are up to the caller.
//
// Every register access crosses into the 48 MHz USB clock domain, so each takes a few hundred
// nanoseconds. The DONE interrupt is not wired to the AE350 yet: poll usb_host_poll_done().

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#include "psx_intf.h"

#define USB_HOST_MAX_PACKET     64u

typedef enum {
    USB_HOST_TOKEN_SETUP = 0,
    USB_HOST_TOKEN_OUT   = 1,
    USB_HOST_TOKEN_IN    = 2,
} usb_host_token_t;

typedef enum {
    USB_HOST_LINE_SE0 = 0,      // nothing attached (or bus reset / EOP)
    USB_HOST_LINE_FS  = 1,      // D+ high: full speed device idle (J)
    USB_HOST_LINE_LS  = 2,      // D- high: low speed device idle (J)
    USB_HOST_LINE_SE1 = 3,      // both high: invalid
} usb_host_line_t;

// RESULT register decoding
#define USB_HOST_RESULT_PID(r)          ((uint8_t)((r) & USB_RESULT_PID_MASK))
#define USB_HOST_RESULT_LEN(r)          (((r) & USB_RESULT_PAYLOAD_LEN) >> USB_RESULT_PAYLOAD_LEN_POS)
#define USB_HOST_RESULT_ERRORS          (USB_RESULT_TIMEOUT | USB_RESULT_CRC16_ERROR | USB_RESULT_RX_ERROR | USB_RESULT_OVERFLOW)

// Reset the controller state: PHY enabled at full speed, no SOF, no bus reset, FIFOs and DONE
// cleared. Speed is chosen later from the line state with usb_host_set_low_speed().
void usb_host_init(USB_RegDef *usb);
// Turn the PHY off (bus floats; the device sees a disconnect).
void usb_host_disable(USB_RegDef *usb);

usb_host_line_t usb_host_line_state(USB_RegDef *usb);
void usb_host_set_low_speed(USB_RegDef *usb, bool low_speed);
// Drive SE0 while asserted. The caller times it (USB needs at least 10 ms from a root port).
// SOF / keep-alive should be off during the reset; usb_host_bus_reset(true) turns it off.
void usb_host_bus_reset(USB_RegDef *usb, bool assert);
// SOF tokens at full speed, keep-alive EOPs at low speed, every 1 ms.
void usb_host_sof_enable(USB_RegDef *usb, bool enable);
// 11 bit frame number, counts while SOF is enabled.
uint32_t usb_host_frame_number(USB_RegDef *usb);
// A transaction is running or waiting for its start window.
bool usb_host_busy(USB_RegDef *usb);

void usb_host_flush_tx(USB_RegDef *usb);
void usb_host_flush_rx(USB_RegDef *usb);
// Push up to 64 bytes into the TX FIFO, returns the number pushed.
size_t usb_host_write_tx(USB_RegDef *usb, const uint8_t *data, size_t len);
// Pop up to max bytes of the last IN payload, returns the number read.
size_t usb_host_read_rx(USB_RegDef *usb, uint8_t *data, size_t max);

// Start a transaction. For SETUP/OUT, len bytes must already be in the TX FIFO. Clears DONE
// first. Returns false (and starts nothing) if the controller is busy.
bool usb_host_start(USB_RegDef *usb, uint8_t dev_addr, uint8_t ep_num, usb_host_token_t token,
                    bool data1, uint8_t len);
// If the transaction has finished, clear DONE, store RESULT and return true.
bool usb_host_poll_done(USB_RegDef *usb, uint32_t *result);

// Blocking helper for bring-up and tests: one transaction, waiting up to timeout_us.
// out_data is sent for SETUP/OUT; IN data (up to in_max bytes) goes to in_data.
// Returns RESULT, or USB_RESULT_TIMEOUT if the controller never reported DONE.
uint32_t usb_host_transaction(USB_RegDef *usb, uint8_t dev_addr, uint8_t ep_num, usb_host_token_t token,
                              bool data1, const uint8_t *out_data, uint8_t out_len,
                              uint8_t *in_data, size_t in_max, uint32_t timeout_us);

#endif
