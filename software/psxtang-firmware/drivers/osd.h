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
