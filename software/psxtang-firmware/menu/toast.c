// Toast notices in the OSD info window, see toast.h.

#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include "FreeRTOS.h"
#include "task.h"
#include "osd.h"
#include "toast.h"

#define TOAST_MSG_MS        3000    // a notice stays this long
#define TOAST_DEBUG_MS      4000    // a debug line this long after its last update
#define TOAST_MSGS          TOAST_LINES
#define TOAST_TEXT          (OSD_COLS - 2)  // a column of margin on each side

// Where the window goes, in OSD pixels (osd_info_show; 640 x 240 of them at 720p): bottom left,
// 32 x 24 screen pixels in from the corner. A text row is 8 OSD pixels high.
#define TOAST_X             16
#define TOAST_Y_BOTTOM      232

typedef struct {
    bool       used;
    uint32_t   seq;             // order of arrival (notices)
    TickType_t until;
    char       text[TOAST_TEXT + 1];
} toast_line_t;

static toast_line_t msgs[TOAST_MSGS];
static toast_line_t dbg[TOAST_DBG_COUNT];
static uint32_t seq;
static volatile bool changed;
static volatile bool debug_on;
static bool info_shown;         // the info window is on screen
static bool menu_was_open;

static void format(char* out, const char* fmt, va_list ap)
{
    vsnprintf(out, TOAST_TEXT + 1, fmt, ap);
    for (char* p = out; *p; p++) {
        if (*p == '\n' || *p == '\r') *p = ' ';
    }
}

void toast_show(const char* fmt, ...)
{
    char buf[TOAST_TEXT + 1];
    va_list ap;
    va_start(ap, fmt);
    format(buf, fmt, ap);
    va_end(ap);

    TickType_t const now = xTaskGetTickCount();
    taskENTER_CRITICAL();
    // a free line, else the oldest one
    toast_line_t* t = &msgs[0];
    for (int i = 0; i < TOAST_MSGS; i++) {
        if (!msgs[i].used) { t = &msgs[i]; break; }
        if (msgs[i].seq < t->seq) t = &msgs[i];
    }
    strcpy(t->text, buf);
    t->used = true;
    t->seq = ++seq;
    t->until = now + pdMS_TO_TICKS(TOAST_MSG_MS);
    changed = true;
    taskEXIT_CRITICAL();
}

void toast_debug(unsigned channel, const char* fmt, ...)
{
    if (!debug_on || channel >= TOAST_DBG_COUNT) return;
    char buf[TOAST_TEXT + 1];
    va_list ap;
    va_start(ap, fmt);
    format(buf, fmt, ap);
    va_end(ap);

    TickType_t const now = xTaskGetTickCount();
    taskENTER_CRITICAL();
    toast_line_t* t = &dbg[channel];
    if (!t->used || strcmp(t->text, buf)) {
        strcpy(t->text, buf);
        changed = true;
    }
    t->used = true;
    t->until = now + pdMS_TO_TICKS(TOAST_DEBUG_MS);
    taskEXIT_CRITICAL();
}

void toast_set_debug(bool on)
{
    debug_on = on;
    if (!on) {
        taskENTER_CRITICAL();
        for (int i = 0; i < TOAST_DBG_COUNT; i++) dbg[i].used = false;
        changed = true;
        taskEXIT_CRITICAL();
    }
}

bool toast_debug_enabled(void)
{
    return debug_on;
}

void toast_tick(TickType_t now, bool menu_open)
{
    if (!osd_present()) return;

    // expire
    taskENTER_CRITICAL();
    for (int i = 0; i < TOAST_MSGS; i++) {
        if (msgs[i].used && (int32_t)(now - msgs[i].until) >= 0) { msgs[i].used = false; changed = true; }
    }
    for (int i = 0; i < TOAST_DBG_COUNT; i++) {
        if (dbg[i].used && (int32_t)(now - dbg[i].until) >= 0) { dbg[i].used = false; changed = true; }
    }
    taskEXIT_CRITICAL();

    if (menu_open) {
        // the menu has the OSD (its enable also ended the info window)
        info_shown = false;
        menu_was_open = true;
        return;
    }
    if (menu_was_open) {
        menu_was_open = false;
        changed = true;         // the menu's close hid the OSD: show what is still due
    }
    if (!changed) return;

    // the lines to show: debug channels first, then notices oldest to newest; the newest
    // TOAST_LINES of them
    char lines[TOAST_DBG_COUNT + TOAST_MSGS][TOAST_TEXT + 1];
    int n = 0;
    taskENTER_CRITICAL();
    changed = false;
    for (int i = 0; i < TOAST_DBG_COUNT; i++) {
        if (dbg[i].used) strcpy(lines[n++], dbg[i].text);
    }
    uint32_t last = 0;
    for (;;) {
        // next notice by arrival
        int best = -1;
        for (int i = 0; i < TOAST_MSGS; i++) {
            if (msgs[i].used && msgs[i].seq > last && (best < 0 || msgs[i].seq < msgs[best].seq)) best = i;
        }
        if (best < 0) break;
        last = msgs[best].seq;
        strcpy(lines[n++], msgs[best].text);
    }
    taskEXIT_CRITICAL();

    if (n == 0) {
        if (info_shown) osd_show(false);
        info_shown = false;
        return;
    }
    int const first = n > TOAST_LINES ? n - TOAST_LINES : 0;
    int const rows = n - first;
    int width = 0;
    for (int i = first; i < n; i++) {
        int len = (int)strlen(lines[i]);
        if (len > width) width = len;
    }
    int const cols = width + 2;

    for (int r = 0; r < rows; r++) {
        osd_clear_row(r);
        osd_print(r, 1, lines[first + r]);
    }
    // the window grows upwards from the bottom edge
    osd_info_show(TOAST_X, TOAST_Y_BOTTOM - rows * 8, cols, rows);
    info_shown = true;
}
