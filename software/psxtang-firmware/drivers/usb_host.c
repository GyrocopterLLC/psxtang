#include "usb_host.h"
#include "platform.h"
#include "delay_util.h"

#define USB_RXDATA_VALID        (0x00000100UL)

static void ctrl_update(USB_RegDef *usb, uint32_t clear, uint32_t set)
{
    // CTRL reads back without the self clearing flush bits, so a read-modify-write is safe
    usb->CTRL = (usb->CTRL & ~clear) | set;
}

void usb_host_init(USB_RegDef *usb)
{
    usb->CTRL = USB_CTRL_ENABLE | USB_CTRL_FLUSH_TXFIFO | USB_CTRL_FLUSH_RXFIFO;
    usb->IRQ = USB_IRQ_DONE;
}

void usb_host_disable(USB_RegDef *usb)
{
    usb->CTRL = 0;
    usb->IRQ = USB_IRQ_DONE;
}

usb_host_line_t usb_host_line_state(USB_RegDef *usb)
{
    return (usb_host_line_t)(usb->STATUS & USB_STATUS_LINESTATE_MASK);
}

void usb_host_set_low_speed(USB_RegDef *usb, bool low_speed)
{
    ctrl_update(usb, USB_CTRL_LOW_SPEED, low_speed ? USB_CTRL_LOW_SPEED : 0);
}

void usb_host_bus_reset(USB_RegDef *usb, bool assert)
{
    if (assert)
        ctrl_update(usb, USB_CTRL_SOF_ENABLE, USB_CTRL_BUS_RESET);
    else
        ctrl_update(usb, USB_CTRL_BUS_RESET, 0);
}

void usb_host_sof_enable(USB_RegDef *usb, bool enable)
{
    ctrl_update(usb, USB_CTRL_SOF_ENABLE, enable ? USB_CTRL_SOF_ENABLE : 0);
}

uint32_t usb_host_frame_number(USB_RegDef *usb)
{
    return (usb->STATUS >> USB_STATUS_FRAMENUM_POS) & USB_STATUS_FRAMENUM_MASK;
}

bool usb_host_busy(USB_RegDef *usb)
{
    return (usb->STATUS & USB_STATUS_BUSY) != 0;
}

void usb_host_flush_tx(USB_RegDef *usb)
{
    ctrl_update(usb, 0, USB_CTRL_FLUSH_TXFIFO);
}

void usb_host_flush_rx(USB_RegDef *usb)
{
    ctrl_update(usb, 0, USB_CTRL_FLUSH_RXFIFO);
}

size_t usb_host_write_tx(USB_RegDef *usb, const uint8_t *data, size_t len)
{
    uint32_t used = (usb->FIFOCNT & USB_FIFOCNT_TXCNT) >> USB_FIFOCNT_TXCNT_POS;
    size_t room = (used < USB_HOST_MAX_PACKET) ? (USB_HOST_MAX_PACKET - used) : 0;
    if (len > room)
        len = room;
    for (size_t i = 0; i < len; i++)
        usb->TXDATA = data[i];
    return len;
}

size_t usb_host_read_rx(USB_RegDef *usb, uint8_t *data, size_t max)
{
    size_t n = 0;
    while (n < max) {
        uint32_t v = usb->RXDATA;
        if (!(v & USB_RXDATA_VALID))
            break;
        data[n++] = (uint8_t)v;
    }
    return n;
}

bool usb_host_start(USB_RegDef *usb, uint8_t dev_addr, uint8_t ep_num, usb_host_token_t token,
                    bool data1, uint8_t len)
{
    if (usb_host_busy(usb))
        return false;
    usb->IRQ = USB_IRQ_DONE;
    usb->XFER = USB_XFER_ADDR(dev_addr) | USB_XFER_ENDP(ep_num) | USB_XFER_TYPE((uint32_t)token) |
                (data1 ? USB_XFER_DATA1 : 0) | USB_XFER_PAYLOAD_LEN(len);
    return true;
}

bool usb_host_poll_done(USB_RegDef *usb, uint32_t *result)
{
    if (!(usb->IRQ & USB_IRQ_DONE))
        return false;
    *result = usb->RESULT;
    usb->IRQ = USB_IRQ_DONE;
    return true;
}

uint32_t usb_host_transaction(USB_RegDef *usb, uint8_t dev_addr, uint8_t ep_num, usb_host_token_t token,
                              bool data1, const uint8_t *out_data, uint8_t out_len,
                              uint8_t *in_data, size_t in_max, uint32_t timeout_us)
{
    uint32_t result = 0;
    unsigned long long limit = (unsigned long long)timeout_us * (CPUFREQ / MHz);
    unsigned long long start;

    // wait for any previous transaction (or its start window) to clear
    start = rdmcycle();
    while (usb_host_busy(usb)) {
        if ((rdmcycle() - start) > limit)
            return USB_RESULT_TIMEOUT;
    }

    if (token == USB_HOST_TOKEN_IN) {
        out_len = 0;
    } else {
        usb_host_flush_tx(usb);
        if (out_len > USB_HOST_MAX_PACKET)
            out_len = USB_HOST_MAX_PACKET;
        out_len = (uint8_t)usb_host_write_tx(usb, out_data, out_len);
    }

    if (!usb_host_start(usb, dev_addr, ep_num, token, data1, out_len))
        return USB_RESULT_TIMEOUT;

    start = rdmcycle();
    while (!usb_host_poll_done(usb, &result)) {
        if ((rdmcycle() - start) > limit)
            return USB_RESULT_TIMEOUT;
    }

    if ((token == USB_HOST_TOKEN_IN) && (in_data != NULL)) {
        uint8_t pid = USB_HOST_RESULT_PID(result);
        if ((pid == USB_RESULT_PID_DATA0) || (pid == USB_RESULT_PID_DATA1))
            (void)usb_host_read_rx(usb, in_data, in_max);
    }
    return result;
}
