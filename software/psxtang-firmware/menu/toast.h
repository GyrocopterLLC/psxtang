#ifndef TOAST_H_
#define TOAST_H_
// Short notices over the game picture ("toasts"), in the OSD's info window (osd_info_show): a
// small box in a corner, the rest of the picture untouched. Up to TOAST_LINES lines, newest at
// the bottom; each goes away on its own.
//
// Any task may call toast_show() / toast_debug(); the menu task draws them (toast_tick). While
// the menu is open they wait (the menu uses the whole OSD) and show after it closes if they have
// not expired by then.
//
// Debug lines (toast_debug) are off until toast_set_debug(true) (console: osd debug on). Each
// channel has one line that is updated in place, e.g. the pad buttons or the CD sector.

#include <stdbool.h>
#include "FreeRTOS.h"

#define TOAST_LINES         4

enum {
    TOAST_DBG_PAD1,
    TOAST_DBG_PAD2,
    TOAST_DBG_CD,
    TOAST_DBG_COUNT
};

void toast_show(const char* fmt, ...) __attribute__((format(printf, 1, 2)));
void toast_debug(unsigned channel, const char* fmt, ...) __attribute__((format(printf, 2, 3)));

void toast_set_debug(bool on);
bool toast_debug_enabled(void);

// menu task, every tick
void toast_tick(TickType_t now, bool menu_open);

#endif
