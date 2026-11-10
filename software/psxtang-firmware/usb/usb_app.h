#ifndef USB_APP_H_
#define USB_APP_H_
// USB host application layer: starts TinyUSB on the root port and reports HID devices
// (controllers, keyboards, mice) on the console.

#include <stdbool.h>

// Start the host stack. Safe to call more than once.
bool usb_app_init(void);
// Service the controller and the stack; call as often as possible from the main loop.
void usb_app_task(void);
// Show the PSX nothing pressed and centred sticks on every gamepad port (the OSD menu opened;
// pads may not send another report until a button changes).
void usb_app_pads_release(void);

#endif
