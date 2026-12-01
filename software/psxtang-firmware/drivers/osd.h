#ifndef OSD_H_
#define OSD_H_
// On-screen display (src/osd/osd_apb.sv, MiSTer's osd.sv): a 32 x 16 character text screen over
// the HDMI picture. At 720p it is 512 x 384 pixels, centred, the picture behind it dimmed.
//
// Text goes into a character buffer; osd_update() sends the rows that changed. All functions
// take a lock, so several tasks may use the OSD.

#include <stdbool.h>
#include <stdint.h>

#define OSD_COLS    32
#define OSD_ROWS    16

// Clear the screen buffer and the OSD bitmap, OSD off. Call once before the tasks start.
bool osd_init(void);            // false: no OSD in this bitstream (ID register)
bool osd_present(void);

void osd_show(bool on);
bool osd_shown(void);

// Show the info window instead of the menu screen (MiSTer's popups): the top-left cols x rows
// characters of the screen at x / y, the picture around it untouched. x / y are OSD pixels from
// the top-left of the picture: 2 x 3 screen pixels at 720p (so 640 x 240 of them), 1 x 2 at
// 480p; the box lands a few screen pixels (4 at 480p, 7 at 720p) right of x. y must be 1 or more (osd.sv never starts
// at line 0). osd_show() goes back to the menu screen (true) or hides everything (false).
// src/osd/cocotb test_osd.py osd_info_window checks the placement.
void osd_info_show(int x, int y, int cols, int rows);

// Text: rows 0..OSD_ROWS-1, columns 0..OSD_COLS-1, clipped at the right edge. Characters are the
// MiSTer font (osd_font.h: ASCII, plus symbols above 0x7F).
void osd_clear(void);
void osd_clear_row(int row);
void osd_print(int row, int col, const char* text);
void osd_printf(int row, int col, const char* fmt, ...);
// Show a row inverted (light background, dark text), e.g. the menu cursor.
void osd_invert_row(int row, bool invert);

// Send the changed rows to the OSD (each row is 256 bitmap bytes, about 0.1 ms).
void osd_update(void);

#endif
