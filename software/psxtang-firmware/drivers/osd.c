// On-screen display driver, see osd.h.
//
// osd.sv protocol (MiSTer Main osd.cpp): CTRL select high, then DATA writes: the first is a
// command, the rest its data; select low ends it.
//   0x20 | line   bitmap bytes from text row (line) 0..15 on, 256 per row: one byte per pixel
//                 column, bit 0 on top (the font's layout). The start line is command bits 4:0;
//                 bit 3 set (rows 8-15) also turns on the 128 line bitmap, which stays on until a
//                 disable. So a show first sends 0x28 alone (highres, no data), as MiSTer does.
//   0x41 / 0x40   show / hide, applied when select goes low.
//   0x45 x y w h r  show the info window instead (MiSTer's popups): the bitmap's top-left w x h
//                 (in 8 pixel units) at x / y, nothing dimmed outside it. A later 0x41 is the
//                 normal OSD again.

#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include "FreeRTOS.h"
#include "semphr.h"
#include "psx_intf.h"
#include "osd.h"
#include "osd_font.h"

#define CMD_WRITE       0x20u
#define CMD_HIGHRES     0x08u
#define CMD_ENABLE      0x41u
#define CMD_DISABLE     0x40u
#define CMD_INFO        0x45u

static char text[OSD_ROWS][OSD_COLS];
static bool inverted[OSD_ROWS];
static uint32_t dirty;          // one bit per row
static bool shown;
static bool present;
static SemaphoreHandle_t lock;

static void take(void) { if (lock) xSemaphoreTakeRecursive(lock, portMAX_DELAY); }
static void give(void) { if (lock) xSemaphoreGiveRecursive(lock); }

static void command(unsigned cmd)
{
    OSD_REGS->CTRL = OSD_CTRL_SELECT;
    OSD_REGS->DATA = cmd;
    OSD_REGS->CTRL = 0;
}

static void send_row(int row)
{
    OSD_REGS->CTRL = OSD_CTRL_SELECT;
    OSD_REGS->DATA = CMD_WRITE | (unsigned)row;     // bytes from row * 256 (command bits 4:0)
    uint8_t x = inverted[row] ? 0xFF : 0x00;
    for (int c = 0; c < OSD_COLS; c++) {
        const uint8_t* g = osd_font[(uint8_t)text[row][c]];
        for (int k = 0; k < 8; k++)
            OSD_REGS->DATA = g[k] ^ x;
    }
    OSD_REGS->CTRL = 0;
}

bool osd_present(void)
{
    return present;
}

bool osd_init(void)
{
    present = (OSD_REGS->CTRL >> 16) == OSD_ID;
    if (!present) return false;
    if (!lock) lock = xSemaphoreCreateRecursiveMutex();
    command(CMD_DISABLE);
    shown = false;
    memset(text, ' ', sizeof(text));
    memset(inverted, 0, sizeof(inverted));
    dirty = (1u << OSD_ROWS) - 1u;
    osd_update();
    return true;
}

void osd_show(bool on)
{
    if (!present) return;
    take();
    if (on) {
        osd_update();
        command(CMD_WRITE | CMD_HIGHRES);   // 128 line bitmap (a disable turned it off)
        command(CMD_ENABLE);
    } else {
        command(CMD_DISABLE);
    }
    shown = on;
    give();
}

bool osd_shown(void)
{
    return shown;
}

void osd_info_show(int x, int y, int cols, int rows)
{
    if (!present) return;
    if (cols < 1) cols = 1;
    if (cols > OSD_COLS) cols = OSD_COLS;
    if (rows < 1) rows = 1;
    if (rows > OSD_ROWS) rows = OSD_ROWS;
    take();
    osd_update();
    OSD_REGS->CTRL = OSD_CTRL_SELECT;
    OSD_REGS->DATA = CMD_INFO;
    OSD_REGS->DATA = (unsigned)x & 0xFFFu;
    OSD_REGS->DATA = (unsigned)y & 0xFFFu;
    OSD_REGS->DATA = (unsigned)cols;    // osd.sv: width / 8 pixels = characters
    OSD_REGS->DATA = (unsigned)rows;    // height / 8 lines = text rows
    OSD_REGS->DATA = 0;                 // no rotation
    OSD_REGS->CTRL = 0;
    shown = false;                      // not the menu screen
    give();
}

void osd_clear_row(int row)
{
    if (row < 0 || row >= OSD_ROWS) return;
    take();
    memset(text[row], ' ', OSD_COLS);
    inverted[row] = false;
    dirty |= 1u << row;
    give();
}

void osd_clear(void)
{
    take();
    for (int r = 0; r < OSD_ROWS; r++) osd_clear_row(r);
    give();
}

void osd_print(int row, int col, const char* s)
{
    if (row < 0 || row >= OSD_ROWS || col < 0) return;
    take();
    for (; *s && col < OSD_COLS; s++, col++) text[row][col] = *s;
    dirty |= 1u << row;
    give();
}

void osd_printf(int row, int col, const char* fmt, ...)
{
    char buf[160];      // the BSP's vsprintf has no length limit: keep formats short
    va_list ap;
    va_start(ap, fmt);
    vsprintf(buf, fmt, ap);
    va_end(ap);
    osd_print(row, col, buf);
}

void osd_invert_row(int row, bool invert)
{
    if (row < 0 || row >= OSD_ROWS) return;
    take();
    if (inverted[row] != invert) {
        inverted[row] = invert;
        dirty |= 1u << row;
    }
    give();
}

void osd_update(void)
{
    if (!present) return;
    take();
    for (int r = 0; r < OSD_ROWS; r++) {
        if (dirty & (1u << r)) send_row(r);
    }
    dirty = 0;
    give();
}
