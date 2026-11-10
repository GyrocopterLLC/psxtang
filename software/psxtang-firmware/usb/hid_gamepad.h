#ifndef HID_GAMEPAD_H_
#define HID_GAMEPAD_H_
// Generic HID joystick / gamepad support: find the buttons, sticks and hat switch in a report
// descriptor, then turn input reports into PSX controller state.

#include <stdint.h>
#include <stdbool.h>

#define HID_GAMEPAD_MAX_BUTTONS     16

typedef struct {
    bool     present;
    uint16_t bit_offset;    // from the start of the report data (after the report ID byte)
    uint8_t  bits;
    int32_t  logical_min;
    int32_t  logical_max;
} hid_gamepad_field_t;

typedef struct {
    bool     is_gamepad;    // a Generic Desktop Joystick or Gamepad application collection
    uint8_t  report_id;     // 0 if the device does not use report IDs
    uint8_t  nbuttons;
    hid_gamepad_field_t button[HID_GAMEPAD_MAX_BUTTONS];   // Button page usages 1..16
    hid_gamepad_field_t x, y, z, rx, ry, rz, hat;
} hid_gamepad_layout_t;

typedef struct {
    uint32_t buttons;       // PSX_PAD_* bits (psx_intf.h)
    int8_t   lx, ly, rx, ry;    // signed, 0 = centre
    bool     home;          // button 13 (PS / Home on PlayStation style pads): opens the OSD menu
} hid_gamepad_state_t;

// Returns false if the descriptor has no joystick / gamepad with buttons.
bool hid_gamepad_parse(const uint8_t *desc, uint16_t len, hid_gamepad_layout_t *layout);

// Returns false if the report is not the one the layout describes (other report ID, too short).
bool hid_gamepad_decode(const hid_gamepad_layout_t *layout, const uint8_t *report, uint16_t len,
                        hid_gamepad_state_t *state);

#endif
