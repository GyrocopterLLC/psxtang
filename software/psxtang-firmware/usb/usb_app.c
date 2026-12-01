#include <stdio.h>
#include <string.h>
#include "tusb.h"
#include "platform.h"
#include "delay_util.h"
#include "usb_app.h"
#include "hid_gamepad.h"
#include "xinput/xinput_host.h"
#include "psx_control.h"
#include "psx_intf.h"
#include "menu.h"
#include "toast.h"
#include "osd.h"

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

// debug line on the screen (osd debug on): the buttons held, in short names
static void toast_psx_buttons(unsigned port, uint32_t buttons)
{
    static const char *const names[16] = {
        "Sel", "L3", "R3", "St", "Up", "Rt", "Dn", "Lt",
        "L2", "R2", "L1", "R1", "Tri", "O", "X", "Sq"
    };
    if (!toast_debug_enabled())
        return;
    char buf[OSD_COLS + 1];
    int n = snprintf(buf, sizeof(buf), "Pad %u:", port);
    if (buttons == 0)
        n += snprintf(buf + n, sizeof(buf) - n, " -");
    for (unsigned b = 0; b < 16 && n < (int)sizeof(buf) - 1; b++) {
        if (buttons & (1u << b))
            n += snprintf(buf + n, sizeof(buf) - n, " %s", names[b]);
    }
    toast_debug(port == 1 ? TOAST_DBG_PAD1 : TOAST_DBG_PAD2, "%s", buf);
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
            toast_show("Pad %u connected (HID)", slot->psx_port);
            psx_pad_set(slot->psx_port, PSX_PAD_TYPE_FOR_USB);
            psx_pad_set_analog(slot->psx_port, 0, 0, 0, 0);
        }
    }

    if (!tuh_hid_receive_report(daddr, idx))
        printf("USB: cannot request a report\n");
}

static void xinput_pads_release(void);

void usb_app_pads_release(void)
{
    xinput_pads_release();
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
        toast_show("Pad %u removed", slot->psx_port);
        psx_pad_set(slot->psx_port, 0);
        psx_pad_set_analog(slot->psx_port, 0, 0, 0, 0);
    }
    slot->used = false;
}

// A decoded pad state (HID or XInput) to the PSX controller port
static void pad_output(unsigned psx_port, const hid_gamepad_state_t *state, uint32_t *last_buttons)
{
    // the OSD menu takes the pad while it is open, and buttons that opened or closed it
    bool hide_sticks;
    uint32_t const psx_buttons = menu_pad_filter(psx_port, state->buttons, state->home, &hide_sticks);
    psx_pad_set(psx_port, PSX_PAD_TYPE_FOR_USB | psx_buttons);
    if (hide_sticks)
        psx_pad_set_analog(psx_port, 0, 0, 0, 0);
    else
        psx_pad_set_analog(psx_port, state->lx, state->ly, state->rx, state->ry);
    if (state->buttons != *last_buttons) {
        *last_buttons = state->buttons;
        print_psx_buttons(psx_port, state->buttons);
        toast_psx_buttons(psx_port, state->buttons);
    }
}

void tuh_hid_report_received_cb(uint8_t daddr, uint8_t idx, const uint8_t *report, uint16_t len)
{
    hid_slot_t *slot = slot_find(daddr, idx);
    hid_gamepad_state_t state;

    if ((slot != NULL) && (slot->psx_port != 0) && hid_gamepad_decode(&slot->layout, report, len, &state))
        pad_output(slot->psx_port, &state, &slot->last_buttons);

    // ask for the next one
    if (!tuh_hid_receive_report(daddr, idx))
        printf("USB: cannot request a report\n");
}

//--------------------------------------------------------------------+
// XInput (usb/xinput)
//--------------------------------------------------------------------+

usbh_class_driver_t const *usbh_app_driver_get_cb(uint8_t *driver_count)
{
    *driver_count = 1;
    return &usbh_xinput_driver;
}

// One slot per device (CFG_TUH_XINPUT is 1); like HID, USB port n drives PSX pad n
typedef struct {
    bool     used;
    uint8_t  daddr;
    uint8_t  inst;
    uint8_t  psx_port;
    uint32_t last_buttons;
} xinput_slot_t;

static xinput_slot_t xinput_slots[CFG_TUH_DEVICE_MAX];

static const char *xinput_type_name(xinput_type_t type)
{
    switch (type) {
        case XBOXONE:          return "Xbox One";
        case XBOX360_WIRELESS: return "Xbox 360 wireless";
        case XBOX360_WIRED:    return "Xbox 360";
        case XBOXOG:           return "original Xbox";
        default:               return "unknown";
    }
}

static xinput_slot_t *xinput_slot_find(uint8_t daddr, uint8_t inst)
{
    for (unsigned i = 0; i < CFG_TUH_DEVICE_MAX; i++) {
        if (xinput_slots[i].used && xinput_slots[i].daddr == daddr && xinput_slots[i].inst == inst)
            return &xinput_slots[i];
    }
    return NULL;
}

// XInput stick (-32768..32767, up positive) to the PSX range (-128..127, down positive for Y)
static int8_t xinput_axis(int16_t v, bool invert)
{
    int32_t const s = v >> 8;               // -128..127
    return (int8_t)(invert ? -s - 1 : s);   // -s - 1 maps -128..127 onto 127..-128
}

// the XInput trigger threshold Microsoft documents (XINPUT_GAMEPAD_TRIGGER_THRESHOLD)
#define XINPUT_TRIGGER_THRESHOLD    30

static void xinput_to_psx(const xinput_gamepad_t *pad, hid_gamepad_state_t *state)
{
    static const struct { uint16_t xinput; uint32_t psx; } map[] = {
        { XINPUT_GAMEPAD_DPAD_UP,        PSX_PAD_UP },
        { XINPUT_GAMEPAD_DPAD_DOWN,      PSX_PAD_DOWN },
        { XINPUT_GAMEPAD_DPAD_LEFT,      PSX_PAD_LEFT },
        { XINPUT_GAMEPAD_DPAD_RIGHT,     PSX_PAD_RIGHT },
        { XINPUT_GAMEPAD_START,          PSX_PAD_START },
        { XINPUT_GAMEPAD_BACK,           PSX_PAD_SELECT },
        { XINPUT_GAMEPAD_LEFT_THUMB,     PSX_PAD_L3 },
        { XINPUT_GAMEPAD_RIGHT_THUMB,    PSX_PAD_R3 },
        { XINPUT_GAMEPAD_LEFT_SHOULDER,  PSX_PAD_L1 },
        { XINPUT_GAMEPAD_RIGHT_SHOULDER, PSX_PAD_R1 },
        { XINPUT_GAMEPAD_A,              PSX_PAD_CROSS },       // same positions on the pad
        { XINPUT_GAMEPAD_B,              PSX_PAD_CIRCLE },
        { XINPUT_GAMEPAD_X,              PSX_PAD_SQUARE },
        { XINPUT_GAMEPAD_Y,              PSX_PAD_TRIANGLE },
    };
    memset(state, 0, sizeof(*state));
    for (unsigned i = 0; i < sizeof(map) / sizeof(map[0]); i++) {
        if (pad->wButtons & map[i].xinput)
            state->buttons |= map[i].psx;
    }
    if (pad->bLeftTrigger > XINPUT_TRIGGER_THRESHOLD)
        state->buttons |= PSX_PAD_L2;
    if (pad->bRightTrigger > XINPUT_TRIGGER_THRESHOLD)
        state->buttons |= PSX_PAD_R2;
    state->home = (pad->wButtons & XINPUT_GAMEPAD_GUIDE) != 0;
    state->lx = xinput_axis(pad->sThumbLX, false);
    state->ly = xinput_axis(pad->sThumbLY, true);
    state->rx = xinput_axis(pad->sThumbRX, false);
    state->ry = xinput_axis(pad->sThumbRY, true);
}

void tuh_xinput_mount_cb(uint8_t daddr, uint8_t inst, const xinputh_interface_t *xid_itf)
{
    tuh_bus_info_t bus;
    tuh_bus_info_get(daddr, &bus);
    printf("USB: XInput (%s) interface %u on device %u\n", xinput_type_name(xid_itf->type), inst, daddr);

    xinput_slot_t *slot = NULL;
    for (unsigned i = 0; i < CFG_TUH_DEVICE_MAX; i++) {
        if (!xinput_slots[i].used) {
            slot = &xinput_slots[i];
            break;
        }
    }
    if (slot != NULL) {
        memset(slot, 0, sizeof(*slot));
        slot->used = true;
        slot->daddr = daddr;
        slot->inst = inst;
        if (bus.hub_port == 1 || bus.hub_port == 2) {
            slot->psx_port = bus.hub_port;
            printf("USB: gamepad on PSX port %u\n", slot->psx_port);
            toast_show("Pad %u connected (%s)", slot->psx_port, xinput_type_name(xid_itf->type));
            psx_pad_set(slot->psx_port, PSX_PAD_TYPE_FOR_USB);
            psx_pad_set_analog(slot->psx_port, 0, 0, 0, 0);
            // player LED to match the PSX port (360 pads; also wakes up some third party ones)
            tuh_xinput_set_led(daddr, inst, slot->psx_port, false);
        }
    }

    if (!tuh_xinput_receive_report(daddr, inst))
        printf("USB: cannot request an XInput report\n");
}

void tuh_xinput_umount_cb(uint8_t daddr, uint8_t inst)
{
    printf("USB: XInput interface %u on device %u removed\n", inst, daddr);
    xinput_slot_t *slot = xinput_slot_find(daddr, inst);
    if (slot == NULL)
        return;
    if (slot->psx_port != 0) {
        toast_show("Pad %u removed", slot->psx_port);
        psx_pad_set(slot->psx_port, 0);
        psx_pad_set_analog(slot->psx_port, 0, 0, 0, 0);
    }
    slot->used = false;
}

void tuh_xinput_report_received_cb(uint8_t daddr, uint8_t inst, const xinputh_interface_t *xid_itf, uint16_t len)
{
    (void) len;
    xinput_slot_t *slot = xinput_slot_find(daddr, inst);
    if (slot != NULL && slot->psx_port != 0) {
        hid_gamepad_state_t state;
        xinput_to_psx(&xid_itf->pad, &state);
        pad_output(slot->psx_port, &state, &slot->last_buttons);
    }

    if (!tuh_xinput_receive_report(daddr, inst))
        printf("USB: cannot request an XInput report\n");
}

static void xinput_pads_release(void)
{
    for (unsigned i = 0; i < CFG_TUH_DEVICE_MAX; i++) {
        if (xinput_slots[i].used && xinput_slots[i].psx_port != 0) {
            psx_pad_set(xinput_slots[i].psx_port, PSX_PAD_TYPE_FOR_USB);
            psx_pad_set_analog(xinput_slots[i].psx_port, 0, 0, 0, 0);
        }
    }
}
