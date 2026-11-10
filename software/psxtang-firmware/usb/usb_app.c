#include <stdio.h>
#include <string.h>
#include "tusb.h"
#include "platform.h"
#include "delay_util.h"
#include "usb_app.h"
#include "hid_gamepad.h"
#include "psx_control.h"
#include "psx_intf.h"
#include "menu.h"

// Millisecond time base for TinyUSB (OPT_OS_NONE), from the 64-bit cycle counter
uint32_t tusb_time_millis_api(void)
{
    return (uint32_t)(rdmcycle() / (CPUFREQ / 1000u));
}

bool usb_app_init(void)
{
    if (tusb_inited())
        return true;
    const tusb_rhport_init_t host_init = {
        .role  = TUSB_ROLE_HOST,
        .speed = TUSB_SPEED_FULL,
    };
    if (!tusb_init(BOARD_TUH_RHPORT, &host_init))
        return false;

    // the stack has enabled the USB sources at the PLIC; let them through at the CPU
    irq_global_enable();
    return true;
}

void usb_app_task(void)
{
    tuh_int_handler(BOARD_TUH_RHPORT, false);
    tuh_task();
}

//--------------------------------------------------------------------+
// Device callbacks
//--------------------------------------------------------------------+

void tuh_mount_cb(uint8_t daddr)
{
    uint16_t vid = 0, pid = 0;
    tuh_bus_info_t bus;
    tuh_vid_pid_get(daddr, &vid, &pid);
    tuh_bus_info_get(daddr, &bus);
    if (bus.hub_addr == 0) {
        // the two port hub that hcd_psxtang.c emulates for the physical ports
        printf("USB: host ports ready\n");
        return;
    }
    printf("USB: device %u mounted on port %u, VID %04x PID %04x\n", daddr, bus.hub_port, vid, pid);
}

void tuh_umount_cb(uint8_t daddr)
{
    printf("USB: device %u removed\n", daddr);
}

//--------------------------------------------------------------------+
// HID callbacks
//--------------------------------------------------------------------+

// One slot per mounted HID interface. Interfaces that look like a joystick or gamepad drive the
// PSX controller port matching their USB port (USB port 1 -> PSX pad 1, port 2 -> pad 2).
typedef struct {
    bool     used;
    uint8_t  daddr;
    uint8_t  idx;
    uint8_t  psx_port;          // 1 or 2, 0 if this interface is not a gamepad
    hid_gamepad_layout_t layout;
    uint32_t last_buttons;      // to print only changes
} hid_slot_t;

static hid_slot_t hid_slots[CFG_TUH_HID];

// PSX controller type presented for a USB gamepad
#define PSX_PAD_TYPE_FOR_USB    (PSX_PAD_PORT_ENABLE | PSX_PAD_PORT_DIGITAL)

static hid_slot_t *slot_find(uint8_t daddr, uint8_t idx)
{
    for (unsigned i = 0; i < CFG_TUH_HID; i++) {
        if (hid_slots[i].used && hid_slots[i].daddr == daddr && hid_slots[i].idx == idx)
            return &hid_slots[i];
    }
    return NULL;
}

static void print_psx_buttons(unsigned port, uint32_t buttons)
{
    static const char *const names[16] = {
        "Select", "L3", "R3", "Start", "Up", "Right", "Down", "Left",
        "L2", "R2", "L1", "R1", "Triangle", "Circle", "Cross", "Square"
    };
    printf("PSX pad %u:", port);
    if (buttons == 0)
        printf(" -");
    for (unsigned b = 0; b < 16; b++) {
        if (buttons & (1u << b))
            printf(" %s", names[b]);
    }
    printf("\n");
}

void tuh_hid_mount_cb(uint8_t daddr, uint8_t idx, const uint8_t *report_desc, uint16_t desc_len)
{
    static const char *const protocol_name[] = { "none", "keyboard", "mouse" };
    uint8_t const protocol = tuh_hid_interface_protocol(daddr, idx);

    printf("USB: HID interface %u on device %u, boot protocol %s, report descriptor %u bytes\n",
           idx, daddr, protocol < 3 ? protocol_name[protocol] : "?", desc_len);

    hid_slot_t *slot = NULL;
    for (unsigned i = 0; i < CFG_TUH_HID; i++) {
        if (!hid_slots[i].used) {
            slot = &hid_slots[i];
            break;
        }
    }
    if (slot != NULL) {
        memset(slot, 0, sizeof(*slot));
        slot->used = true;
        slot->daddr = daddr;
        slot->idx = idx;

        tuh_bus_info_t bus;
        tuh_bus_info_get(daddr, &bus);
        bool const port_ok = (bus.hub_port == 1 || bus.hub_port == 2);
        if (port_ok && hid_gamepad_parse(report_desc, desc_len, &slot->layout)) {
            const hid_gamepad_layout_t *l = &slot->layout;
            slot->psx_port = bus.hub_port;
            printf("USB: gamepad on PSX port %u: %u buttons%s%s%s, report ID %u\n", slot->psx_port,
                   l->nbuttons, l->hat.present ? ", hat" : "", (l->x.present && l->y.present) ? ", X/Y" : "",
                   (l->z.present || l->rz.present || l->rx.present) ? ", second stick" : "", l->report_id);
            psx_pad_set(slot->psx_port, PSX_PAD_TYPE_FOR_USB);
            psx_pad_set_analog(slot->psx_port, 0, 0, 0, 0);
        }
    }

    if (!tuh_hid_receive_report(daddr, idx))
        printf("USB: cannot request a report\n");
}

void usb_app_pads_release(void)
{
    for (unsigned i = 0; i < CFG_TUH_HID; i++) {
        if (hid_slots[i].used && hid_slots[i].psx_port != 0) {
            psx_pad_set(hid_slots[i].psx_port, PSX_PAD_TYPE_FOR_USB);
            psx_pad_set_analog(hid_slots[i].psx_port, 0, 0, 0, 0);
        }
    }
}

void tuh_hid_umount_cb(uint8_t daddr, uint8_t idx)
{
    printf("USB: HID interface %u on device %u removed\n", idx, daddr);
    hid_slot_t *slot = slot_find(daddr, idx);
    if (slot == NULL)
        return;
    if (slot->psx_port != 0) {
        // unplug the PSX controller too
        psx_pad_set(slot->psx_port, 0);
        psx_pad_set_analog(slot->psx_port, 0, 0, 0, 0);
    }
    slot->used = false;
}

void tuh_hid_report_received_cb(uint8_t daddr, uint8_t idx, const uint8_t *report, uint16_t len)
{
    hid_slot_t *slot = slot_find(daddr, idx);
    hid_gamepad_state_t state;

    if ((slot != NULL) && (slot->psx_port != 0) && hid_gamepad_decode(&slot->layout, report, len, &state)) {
        // the OSD menu takes the pad while it is open, and buttons that opened or closed it
        bool hide_sticks;
        uint32_t const psx_buttons = menu_pad_filter(slot->psx_port, state.buttons, state.home, &hide_sticks);
        psx_pad_set(slot->psx_port, PSX_PAD_TYPE_FOR_USB | psx_buttons);
        if (hide_sticks)
            psx_pad_set_analog(slot->psx_port, 0, 0, 0, 0);
        else
            psx_pad_set_analog(slot->psx_port, state.lx, state.ly, state.rx, state.ry);
        if (state.buttons != slot->last_buttons) {
            slot->last_buttons = state.buttons;
            print_psx_buttons(slot->psx_port, state.buttons);
        }
    }

    // ask for the next one
    if (!tuh_hid_receive_report(daddr, idx))
        printf("USB: cannot request a report\n");
}
