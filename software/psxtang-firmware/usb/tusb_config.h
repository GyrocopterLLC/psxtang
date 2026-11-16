#ifndef TUSB_CONFIG_H_
#define TUSB_CONFIG_H_
// TinyUSB configuration for the psxtang USB host (usb_host_wb, driven by usb/hcd_psxtang.c)

#ifdef __cplusplus
extern "C" {
#endif

//--------------------------------------------------------------------
// Common
//--------------------------------------------------------------------
// no TinyUSB port for this controller: hcd_psxtang.c provides the HCD functions
#define CFG_TUSB_MCU                OPT_MCU_NONE
#define CFG_TUSB_OS                 OPT_OS_NONE

// 0 off, 1 errors, 2 warnings and enumeration, 3 everything (printf over the console UART)
#ifndef CFG_TUSB_DEBUG
#define CFG_TUSB_DEBUG              0
#endif

#define CFG_TUH_MEM_SECTION
#define CFG_TUH_MEM_ALIGN           __attribute__ ((aligned(4)))

//--------------------------------------------------------------------
// Host
//--------------------------------------------------------------------
#define CFG_TUH_ENABLED             1
#define CFG_TUH_MAX_SPEED           OPT_MODE_FULL_SPEED
#define BOARD_TUH_RHPORT            0

#define CFG_TUH_ENUMERATION_BUFSIZE 256

// TinyUSB drives one controller, so hcd_psxtang.c shows the two physical ports as a two port hub
// on the root port (emulated in software). Real hubs are not supported: low speed devices behind
// one would need PRE packets, which the controller does not send.
#define CFG_TUH_HUB                 1
#define CFG_TUH_DEVICE_MAX          2

#define CFG_TUH_CDC                 0
#define CFG_TUH_HID                 8
#define CFG_TUH_MSC                 0
#define CFG_TUH_VENDOR              0

#define CFG_TUH_HID_EPIN_BUFSIZE    64
#define CFG_TUH_HID_EPOUT_BUFSIZE   64

// XInput pads (Xbox 360 / One and the many pads that copy them, e.g. 8BitDo in X mode):
// usb/xinput (kept here, outside the tinyusb submodule), registered by usb_app.c as an application driver.
// One XInput interface per device (a 360 wireless receiver shows only its first pad).
#define CFG_TUH_XINPUT              1

#ifdef __cplusplus
}
#endif

#endif
