#ifndef MENU_H_
#define MENU_H_
// The OSD menu, driven by the USB gamepads: load or swap a disc, memory cards, BIOS, reset.
//
// Opened and closed with the pad's Home / PS button (HID button 13), or by holding Select + Start
// for a moment. It is also open at power on. While it is open the PSX sees no buttons pressed and centred sticks; buttons still
// held when it closes stay hidden from the PSX until they are released.

#include <stdbool.h>
#include <stdint.h>

// Create the menu task (before the scheduler starts, after osd_init).
void menu_init(void);

// For every gamepad report on PSX port 1 or 2 (USB task). buttons: PSX_PAD_* bits; home: the
// menu button. Returns the buttons the PSX should see; *hide_sticks: send centred sticks.
uint32_t menu_pad_filter(unsigned port, uint32_t buttons, bool home, bool* hide_sticks);

bool menu_is_open(void);

#endif
