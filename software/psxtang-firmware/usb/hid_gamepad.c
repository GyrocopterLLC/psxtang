#include <string.h>
#include "hid_gamepad.h"
#include "psx_intf.h"

// HID usages (HID Usage Tables 1.4)
#define PAGE_GENERIC_DESKTOP    0x01
#define PAGE_BUTTON             0x09
#define GD_JOYSTICK             0x04
#define GD_GAMEPAD              0x05
#define GD_X                    0x30
#define GD_Y                    0x31
#define GD_Z                    0x32
#define GD_RX                   0x33
#define GD_RY                   0x34
#define GD_RZ                   0x35
#define GD_HAT_SWITCH           0x39

// item tags, with the type bits ([3:2]) included
#define ITEM_INPUT              0x80
#define ITEM_COLLECTION         0xA0
#define ITEM_END_COLLECTION     0xC0
#define ITEM_USAGE_PAGE         0x04
#define ITEM_LOGICAL_MIN        0x14
#define ITEM_LOGICAL_MAX        0x24
#define ITEM_REPORT_SIZE        0x74
#define ITEM_REPORT_ID          0x84
#define ITEM_REPORT_COUNT       0x94
#define ITEM_USAGE              0x08
#define ITEM_USAGE_MIN          0x18
#define ITEM_USAGE_MAX          0x28

#define MAX_LOCAL_USAGES        16
#define MAX_REPORT_IDS          8

// Generic button numbers to PSX buttons. Generic pads disagree on the order; this is the common
// "PC USB gamepad" layout of PlayStation style pads (1 Triangle, 2 Circle, 3 Cross, 4 Square,
// 5 L2, 6 R2, 7 L1, 8 R1, 9 Select, 10 Start, 11 L3, 12 R3). Adjust for other pads.
static const uint32_t button_map[HID_GAMEPAD_MAX_BUTTONS] = {
    PSX_PAD_TRIANGLE, PSX_PAD_CIRCLE, PSX_PAD_CROSS, PSX_PAD_SQUARE,
    PSX_PAD_L2, PSX_PAD_R2, PSX_PAD_L1, PSX_PAD_R1,
    PSX_PAD_SELECT, PSX_PAD_START, PSX_PAD_L3, PSX_PAD_R3,
    0, 0, 0, 0
};

static int32_t item_signed(const uint8_t *p, uint8_t size)
{
    switch (size) {
        case 1: return (int8_t)p[0];
        case 2: return (int16_t)(p[0] | (p[1] << 8));
        case 4: return (int32_t)(p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24));
        default: return 0;
    }
}

static uint32_t item_unsigned(const uint8_t *p, uint8_t size)
{
    switch (size) {
        case 1: return p[0];
        case 2: return (uint32_t)(p[0] | (p[1] << 8));
        case 4: return (uint32_t)(p[0] | (p[1] << 8) | (p[2] << 16) | ((uint32_t)p[3] << 24));
        default: return 0;
    }
}

static void set_field(hid_gamepad_field_t *f, uint16_t offset, uint8_t bits, int32_t lmin, int32_t lmax)
{
    if (f->present)
        return;     // first one wins
    f->present = true;
    f->bit_offset = offset;
    f->bits = bits;
    f->logical_min = lmin;
    f->logical_max = lmax;
}

bool hid_gamepad_parse(const uint8_t *desc, uint16_t len, hid_gamepad_layout_t *layout)
{
    memset(layout, 0, sizeof(*layout));

    // global state
    uint16_t usage_page = 0;
    int32_t  logical_min = 0, logical_max = 0;
    uint32_t logical_max_u = 0;     // the same item read unsigned
    uint8_t  report_size = 0, report_count = 0, report_id = 0;
    // local state
    uint32_t usages[MAX_LOCAL_USAGES];
    uint8_t  nusages = 0;
    uint32_t usage_min = 0, usage_max = 0;
    bool     have_range = false;
    // input bit offset per report ID
    uint8_t  ids[MAX_REPORT_IDS] = { 0 };
    uint16_t offsets[MAX_REPORT_IDS] = { 0 };
    uint8_t  nids = 1;      // entry 0 is "no report ID"
    uint8_t  cur = 0;
    bool     uses_ids = false;
    bool     chosen = false;    // report ID of the gamepad fields picked

    uint16_t i = 0;
    while (i < len) {
        uint8_t const prefix = desc[i];
        if (prefix == 0xFE) {
            // long item: 0xFE, size, tag, data
            if (i + 1 >= len)
                break;
            i = (uint16_t)(i + 3 + desc[i + 1]);
            continue;
        }
        uint8_t size = prefix & 3;
        if (size == 3)
            size = 4;
        if (i + 1 + size > len)
            break;
        const uint8_t *data = &desc[i + 1];
        uint8_t const tag = prefix & 0xFC;
        i = (uint16_t)(i + 1 + size);

        switch (tag) {
            case ITEM_USAGE_PAGE:   usage_page = (uint16_t)item_unsigned(data, size); break;
            case ITEM_LOGICAL_MIN:  logical_min = item_signed(data, size); break;
            case ITEM_LOGICAL_MAX:
                logical_max = item_signed(data, size);
                logical_max_u = item_unsigned(data, size);
                break;
            case ITEM_REPORT_SIZE:  report_size = (uint8_t)item_unsigned(data, size); break;
            case ITEM_REPORT_COUNT: report_count = (uint8_t)item_unsigned(data, size); break;
            case ITEM_REPORT_ID: {
                report_id = (uint8_t)item_unsigned(data, size);
                uses_ids = true;
                cur = 0xFF;
                for (uint8_t k = 1; k < nids; k++) {
                    if (ids[k] == report_id)
                        cur = k;
                }
                if (cur == 0xFF) {
                    if (nids >= MAX_REPORT_IDS)
                        return layout->is_gamepad && layout->nbuttons > 0;
                    cur = nids++;
                    ids[cur] = report_id;
                    offsets[cur] = 0;
                }
                break;
            }
            case ITEM_USAGE: {
                uint32_t u = item_unsigned(data, size);
                if (size < 4)
                    u |= (uint32_t)usage_page << 16;
                if (nusages < MAX_LOCAL_USAGES)
                    usages[nusages++] = u;
                break;
            }
            case ITEM_USAGE_MIN:
                usage_min = item_unsigned(data, size);
                if (size < 4)
                    usage_min |= (uint32_t)usage_page << 16;
                have_range = true;
                break;
            case ITEM_USAGE_MAX:
                usage_max = item_unsigned(data, size);
                if (size < 4)
                    usage_max |= (uint32_t)usage_page << 16;
                have_range = true;
                break;
            case ITEM_COLLECTION:
                // an application collection for a joystick or gamepad
                if ((size > 0) && (data[0] == 0x01) && (nusages > 0)) {
                    uint32_t const u = usages[nusages - 1];
                    if (u == ((PAGE_GENERIC_DESKTOP << 16) | GD_JOYSTICK) ||
                        u == ((PAGE_GENERIC_DESKTOP << 16) | GD_GAMEPAD))
                        layout->is_gamepad = true;
                }
                nusages = 0;
                have_range = false;
                break;
            case ITEM_END_COLLECTION:
                nusages = 0;
                have_range = false;
                break;
            case ITEM_INPUT: {
                uint32_t const flags = item_unsigned(data, size);
                bool const constant = flags & 0x01;
                bool const variable = flags & 0x02;
                uint16_t const base = offsets[cur];
                // many descriptors write e.g. 255 as the single byte 0xFF, which reads as -1
                int32_t const lmax = (logical_max < logical_min) ? (int32_t)logical_max_u : logical_max;

                bool const usable = layout->is_gamepad && !constant && variable &&
                                    (!chosen || layout->report_id == (uses_ids ? report_id : 0));
                for (uint8_t f = 0; usable && f < report_count; f++) {
                    uint32_t u = 0;
                    if (nusages > 0) {
                        u = usages[(f < nusages) ? f : (uint8_t)(nusages - 1)];
                    } else if (have_range && (usage_min + f) <= usage_max) {
                        u = usage_min + f;
                    } else {
                        continue;
                    }
                    uint16_t const page = (uint16_t)(u >> 16);
                    uint16_t const id = (uint16_t)u;
                    uint16_t const off = (uint16_t)(base + f * report_size);
                    hid_gamepad_field_t *fld = NULL;

                    if (page == PAGE_BUTTON && id >= 1 && id <= HID_GAMEPAD_MAX_BUTTONS) {
                        fld = &layout->button[id - 1];
                        if (id > layout->nbuttons)
                            layout->nbuttons = (uint8_t)id;
                    } else if (page == PAGE_GENERIC_DESKTOP) {
                        switch (id) {
                            case GD_X:          fld = &layout->x; break;
                            case GD_Y:          fld = &layout->y; break;
                            case GD_Z:          fld = &layout->z; break;
                            case GD_RX:         fld = &layout->rx; break;
                            case GD_RY:         fld = &layout->ry; break;
                            case GD_RZ:         fld = &layout->rz; break;
                            case GD_HAT_SWITCH: fld = &layout->hat; break;
                            default: break;
                        }
                    }
                    if (fld != NULL) {
                        set_field(fld, off, report_size, logical_min, lmax);
                        if (!chosen) {
                            chosen = true;
                            layout->report_id = uses_ids ? report_id : 0;
                        }
                    }
                }

                offsets[cur] = (uint16_t)(base + report_size * report_count);
                nusages = 0;
                have_range = false;
                break;
            }
            default:
                // Output and Feature items belong to other report directions; other locals and
                // globals (units, push / pop, strings) do not matter here
                if ((tag & 0x0C) == 0x00) {     // any main item ends the local state
                    nusages = 0;
                    have_range = false;
                }
                break;
        }
    }

    return layout->is_gamepad && (layout->nbuttons > 0);
}

static uint32_t get_bits(const uint8_t *data, uint16_t len, uint16_t offset, uint8_t bits)
{
    uint32_t v = 0;
    for (uint8_t b = 0; b < bits && b < 32; b++) {
        uint16_t const bit = (uint16_t)(offset + b);
        if ((bit >> 3) >= len)
            break;
        if (data[bit >> 3] & (1u << (bit & 7)))
            v |= 1u << b;
    }
    return v;
}

static int32_t field_value(const hid_gamepad_field_t *f, const uint8_t *data, uint16_t len)
{
    uint32_t v = get_bits(data, len, f->bit_offset, f->bits);
    if ((f->logical_min < 0) && (f->bits < 32) && (v & (1u << (f->bits - 1))))
        return (int32_t)(v | ~((1u << f->bits) - 1u));     // sign extend
    return (int32_t)v;
}

// logical range to -128..127
static int8_t axis_value(const hid_gamepad_field_t *f, const uint8_t *data, uint16_t len)
{
    if (!f->present || f->logical_max <= f->logical_min)
        return 0;
    int32_t v = field_value(f, data, len);
    if (v < f->logical_min)
        v = f->logical_min;
    if (v > f->logical_max)
        v = f->logical_max;
    int32_t const scaled = (int32_t)(((int64_t)(v - f->logical_min) * 255) / (f->logical_max - f->logical_min)) - 128;
    return (int8_t)scaled;
}

bool hid_gamepad_decode(const hid_gamepad_layout_t *layout, const uint8_t *report, uint16_t len,
                        hid_gamepad_state_t *state)
{
    if (layout->report_id != 0) {
        if ((len < 1) || (report[0] != layout->report_id))
            return false;
        report++;
        len--;
    }

    memset(state, 0, sizeof(*state));
    for (uint8_t b = 0; b < layout->nbuttons; b++) {
        const hid_gamepad_field_t *f = &layout->button[b];
        if (f->present && get_bits(report, len, f->bit_offset, f->bits))
            state->buttons |= button_map[b];
    }
    if (layout->nbuttons > 12 && layout->button[12].present)
        state->home = get_bits(report, len, layout->button[12].bit_offset, layout->button[12].bits) != 0;

    state->lx = axis_value(&layout->x, report, len);
    state->ly = axis_value(&layout->y, report, len);
    // the right stick is Z / Rz on most pads, Rx / Ry on some
    if (layout->z.present || layout->rz.present) {
        state->rx = axis_value(&layout->z, report, len);
        state->ry = axis_value(&layout->rz, report, len);
    } else {
        state->rx = axis_value(&layout->rx, report, len);
        state->ry = axis_value(&layout->ry, report, len);
    }

    if (layout->hat.present) {
        // 0 = up, then clockwise in 45 degree steps; anything outside the range is centred
        static const uint32_t hat_map[8] = {
            PSX_PAD_UP, PSX_PAD_UP | PSX_PAD_RIGHT, PSX_PAD_RIGHT, PSX_PAD_DOWN | PSX_PAD_RIGHT,
            PSX_PAD_DOWN, PSX_PAD_DOWN | PSX_PAD_LEFT, PSX_PAD_LEFT, PSX_PAD_UP | PSX_PAD_LEFT
        };
        int32_t const h = field_value(&layout->hat, report, len) - layout->hat.logical_min;
        if (h >= 0 && h < 8)
            state->buttons |= hat_map[h];
    } else {
        // no hat: simple pads report the d-pad as the X / Y axes
        if (state->lx < -64) state->buttons |= PSX_PAD_LEFT;
        if (state->lx >  64) state->buttons |= PSX_PAD_RIGHT;
        if (state->ly < -64) state->buttons |= PSX_PAD_UP;
        if (state->ly >  64) state->buttons |= PSX_PAD_DOWN;
    }
    return true;
}
