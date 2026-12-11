// OSD menu, see menu.h.
//
// Screen layout (32 x 16): row 0 title, row 1 path (file browser), rows 2-13 items, row 14 status,
// row 15 button help. The task wakes on every button press and at least every MENU_TICK_MS (auto
// repeat, the Select + Start hold, memory card auto save).

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "FreeRTOS.h"
#include "task.h"
#include "ff.h"
#include "osd.h"
#include "psx_intf.h"
#include "psx_control.h"
#include "cd_image.h"
#include "media.h"
#include "usb_app.h"
#include "menu.h"
#include "toast.h"

#define MENU_TASK_PRIO      2       // below the USB (3) and CD (4) tasks, above the console (1)
#define MENU_TASK_STACK     (6 * 1024)      // words

#define MENU_TICK_MS        20
#define HOTKEY_HOLD_MS      800     // Select + Start
#define REPEAT_DELAY_MS     400
#define REPEAT_MS           70
// a selected file name too long for its row scrolls: wait, a character per step, hold the end
#define SCROLL_WAIT_MS      1000
#define SCROLL_STEP_MS      150
#define SCROLL_HOLD_MS      1500

#define ROW_TITLE           0
#define ROW_PATH            1
#define ROW_LIST            2
#define LIST_ROWS           12
#define ROW_STATUS          14
#define ROW_HELP            15

#define PATH_LEN            256
#define MAX_ENTRIES         500

#define HOTKEY_COMBO        (PSX_PAD_SELECT | PSX_PAD_START)
#define DIRS                (PSX_PAD_UP | PSX_PAD_DOWN | PSX_PAD_LEFT | PSX_PAD_RIGHT)

// ---------------------------------------------------------------------------------------------
// pad input, shared with the USB task

static volatile bool open;
static uint32_t held[3];        // [port 1, 2]: buttons now
static uint32_t pressed[3];     // press edges the menu task has not seen yet
static bool home_held[3];
static bool home_pressed;
static uint32_t swallow[3];     // held when the menu closed: hidden from the PSX until released
static TaskHandle_t menu_task_handle;

uint32_t menu_pad_filter(unsigned port, uint32_t buttons, bool home, bool* hide_sticks)
{
    if (port < 1 || port > 2) {
        *hide_sticks = false;
        return buttons;
    }
    bool wake;
    uint32_t out;
    taskENTER_CRITICAL();
    uint32_t const edges = buttons & ~held[port];
    pressed[port] |= edges;
    held[port] = buttons;
    bool const home_edge = home && !home_held[port];
    home_held[port] = home;
    if (home_edge) home_pressed = true;
    wake = edges || home_edge || ((buttons & HOTKEY_COMBO) == HOTKEY_COMBO);
    if (open) {
        out = 0;
    } else {
        swallow[port] &= buttons;
        out = buttons & ~swallow[port];
    }
    *hide_sticks = open;
    taskEXIT_CRITICAL();
    if (wake && menu_task_handle) xTaskNotifyGive(menu_task_handle);
    return out;
}

bool menu_is_open(void)
{
    return open;
}

// ---------------------------------------------------------------------------------------------
// screens

typedef enum { SCR_MAIN, SCR_CARD, SCR_BROWSE } screen_t;
typedef enum { BR_DISC_LOAD, BR_DISC_SWAP, BR_CARD, BR_BIOS, BR_COUNT } browse_t;

enum { M_LOAD, M_SWAP, M_EJECT, M_CARD1, M_CARD2, M_BIOS, M_RESET, M_CLOSE, M_COUNT };
enum { C_LOAD, C_NEW, C_SAVE, C_EJECT, C_BACK, C_COUNT };

static screen_t screen;
static int main_cursor;
static int card_cursor;
static unsigned card_sel;       // 1 or 2 on the card screen
static char status[OSD_COLS + 1];

// file browser
typedef struct {
    char* name;
    bool  dir;
} entry_t;

static browse_t br_kind;
static char br_dir[PATH_LEN];
static char br_last[BR_COUNT][PATH_LEN];
static entry_t entries[MAX_ENTRIES];
static int nentries;
static int br_cursor, br_top;

// The BSP's snprintf ignores its size argument: build strings with these.
static void str_copy(char* out, size_t size, const char* a)
{
    strncpy(out, a, size - 1);
    out[size - 1] = 0;
}

static void str_cat(char* out, size_t size, const char* a)
{
    size_t n = strlen(out);
    if (n < size - 1) strncat(out, a, size - 1 - n);
}

static const char* base_name(const char* path)
{
    if (!path) return NULL;
    const char* b = path;
    for (const char* p = path; *p; p++)
        if (*p == '/' || *p == ':') b = p + 1;
    return b;
}

static void set_status(const char* s)
{
    str_copy(status, sizeof(status), s);
}

static void set_status2(const char* a, const char* b)
{
    str_copy(status, sizeof(status), a);
    str_cat(status, sizeof(status), b);
}

// text clipped to width columns; a cut name ends in '~'
static void print_clipped(int row, int col, const char* s, int width)
{
    char buf[OSD_COLS + 1];
    int n = (int)strlen(s);
    if (width > OSD_COLS - col) width = OSD_COLS - col;
    if (width <= 0) return;
    if (n > width) {
        memcpy(buf, s, width - 1);
        buf[width - 1] = '~';
        buf[width] = 0;
    } else {
        strcpy(buf, s);
    }
    osd_print(row, col, buf);
}

// ---------------------------------------------------------------------------------------------
// Scrolling fields: a file name too long for its place on screen. While shown it waits, moves
// a character per step until its end is on show, holds, and starts again (scroll_tick, from the
// menu task). A step rewrites only the field's columns, so labels, the cursor and row inversion
// stay. A full redraw keeps a field's position when the same text is at the same place.

#define MAX_SCROLLERS       6

typedef struct {
    bool       used, live;      // live: drawn again by the redraw in progress
    int        row, col, width;
    int        off;             // first character shown
    TickType_t next;            // time of the next step
    char       text[PATH_LEN];
} scroller_t;

static scroller_t scrollers[MAX_SCROLLERS];

static void scroll_draw(const scroller_t* f)
{
    char buf[OSD_COLS + 1];
    const char* t = f->text + f->off;
    int const n = (int)strlen(t);
    int const w = f->width;
    if (n > w) {
        memcpy(buf, t, w - 1);
        buf[w - 1] = '~';
    } else {
        memcpy(buf, t, n);
        memset(buf + n, ' ', w - n);        // clear what the longer text left behind
    }
    buf[w] = 0;
    osd_print(f->row, f->col, buf);
}

// print text at row / col in width columns, scrolling it if it does not fit
static void scroll_field(int row, int col, int width, const char* text)
{
    if (width > OSD_COLS - col) width = OSD_COLS - col;
    if (width <= 1 || (int)strlen(text) <= width || strlen(text) >= PATH_LEN) {
        print_clipped(row, col, text, width);
        return;
    }
    scroller_t* f = NULL;
    for (int i = 0; i < MAX_SCROLLERS && !f; i++) {
        scroller_t* g = &scrollers[i];
        if (g->used && g->row == row && g->col == col && g->width == width && !strcmp(g->text, text)) f = g;
    }
    if (!f) {
        for (int i = 0; i < MAX_SCROLLERS && !f; i++) {
            if (!scrollers[i].used) f = &scrollers[i];
        }
        if (!f) {
            print_clipped(row, col, text, width);
            return;
        }
        f->used = true;
        f->row = row;
        f->col = col;
        f->width = width;
        f->off = 0;
        f->next = xTaskGetTickCount() + pdMS_TO_TICKS(SCROLL_WAIT_MS);
        strcpy(f->text, text);
    }
    f->live = true;
    scroll_draw(f);
}

static void scroll_begin_redraw(void)
{
    for (int i = 0; i < MAX_SCROLLERS; i++) scrollers[i].live = false;
}

// fields the redraw did not draw again are gone
static void scroll_end_redraw(void)
{
    for (int i = 0; i < MAX_SCROLLERS; i++) {
        if (!scrollers[i].live) scrollers[i].used = false;
    }
}

static void scroll_clear(void)
{
    for (int i = 0; i < MAX_SCROLLERS; i++) scrollers[i].used = false;
}

static void scroll_tick(TickType_t now)
{
    bool changed = false;
    for (int i = 0; i < MAX_SCROLLERS; i++) {
        scroller_t* f = &scrollers[i];
        if (!f->used || (int32_t)(now - f->next) < 0) continue;
        int const extra = (int)strlen(f->text) - f->width;
        if (f->off >= extra) {
            // the end has been on show: back to the start
            f->off = 0;
            f->next = now + pdMS_TO_TICKS(SCROLL_WAIT_MS);
        } else {
            f->off++;
            f->next = now + pdMS_TO_TICKS(f->off >= extra ? SCROLL_HOLD_MS : SCROLL_STEP_MS);
        }
        scroll_draw(f);
        changed = true;
    }
    if (changed) osd_update();
}

static void draw_frame(const char* title, const char* help)
{
    osd_clear();
    int n = (int)strlen(title);
    int col = n < OSD_COLS ? (OSD_COLS - n) / 2 : 0;
    print_clipped(ROW_TITLE, col, title, OSD_COLS);
    osd_invert_row(ROW_TITLE, true);
    print_clipped(ROW_STATUS, 1, status, OSD_COLS - 1);
    print_clipped(ROW_HELP, 1, help, OSD_COLS - 1);
}

static void draw_item(int i, int cursor, const char* label, const char* value)
{
    int row = ROW_LIST + i;
    print_clipped(row, 1, label, OSD_COLS - 1);
    if (value) scroll_field(row, 10, OSD_COLS - 10, value);
    if (i == cursor) {
        osd_print(row, 0, "\x10");      // MiSTer font: arrow
        osd_invert_row(row, true);
    }
}

static void draw_main(void)
{
    draw_frame("PSXTANG", "X select  O close");
    const char* c1 = base_name(memcard_path(1));
    const char* c2 = base_name(memcard_path(2));
    const char* bios = base_name(bios_path());
    draw_item(M_LOAD, main_cursor, "Load disc...", NULL);
    draw_item(M_SWAP, main_cursor, "Swap disc...", NULL);
    draw_item(M_EJECT, main_cursor, "Eject disc", NULL);
    draw_item(M_CARD1, main_cursor, "Card 1", c1 ? c1 : "-");
    draw_item(M_CARD2, main_cursor, "Card 2", c2 ? c2 : "-");
    draw_item(M_BIOS, main_cursor, "BIOS", bios ? bios : "-");
    draw_item(M_RESET, main_cursor, "Reset PSX", NULL);
    draw_item(M_CLOSE, main_cursor, "Close menu", NULL);
    const char* disc = base_name(cd_image_path());
    osd_print(ROW_LIST + M_COUNT + 1, 1, "Disc:");
    scroll_field(ROW_LIST + M_COUNT + 1, 7, OSD_COLS - 7, disc ? disc : "-");
}

static void draw_card(void)
{
    char title[16];
    sprintf(title, "MEMORY CARD %u", card_sel);
    draw_frame(title, "X select  O back");
    draw_item(C_LOAD, card_cursor, "Load image...", NULL);
    draw_item(C_NEW, card_cursor, "New card", NULL);
    draw_item(C_SAVE, card_cursor, "Save now", NULL);
    draw_item(C_EJECT, card_cursor, "Eject", NULL);
    draw_item(C_BACK, card_cursor, "Back", NULL);
    const char* f = memcard_path(card_sel);
    int row = ROW_LIST + C_COUNT + 1;
    if (f) {
        osd_print(row, 1, "File:");
        scroll_field(row, 7, OSD_COLS - 7, base_name(f));
        osd_print(row + 1, 1, "Saved to it automatically");
    } else {
        osd_print(row, 1, "No card inserted");
    }
}

static int entry_width(const entry_t* e)
{
    return e->dir ? OSD_COLS - 2 : OSD_COLS - 1;    // a folder keeps a column for its '/'
}

static void draw_browse(void)
{
    static const char* const titles[BR_COUNT] = { "LOAD DISC", "SWAP DISC", "CARD IMAGE", "BIOS" };
    char title[24];
    if (br_kind == BR_CARD) sprintf(title, "CARD %u IMAGE", card_sel);
    else strcpy(title, titles[br_kind]);
    draw_frame(title, "X open  O up  Tri back");
    // the path's end matters most
    int n = (int)strlen(br_dir);
    if (n <= OSD_COLS) osd_print(ROW_PATH, 0, br_dir);
    else {
        osd_print(ROW_PATH, 0, "~");
        osd_print(ROW_PATH, 1, br_dir + n - (OSD_COLS - 1));
    }
    if (nentries == 0) {
        osd_print(ROW_LIST, 2, "(nothing here)");
        return;
    }
    for (int i = 0; i < LIST_ROWS && br_top + i < nentries; i++) {
        const entry_t* e = &entries[br_top + i];
        int const row = ROW_LIST + i;
        int const w = entry_width(e);
        bool const sel = (br_top + i == br_cursor);
        // only the selected name scrolls
        if (sel) scroll_field(row, 1, w, e->name);
        else print_clipped(row, 1, e->name, w);
        if (e->dir) {
            int len = (int)strlen(e->name);
            osd_print(row, 1 + (len < w ? len : w), "/");
        }
        if (sel) {
            osd_print(row, 0, "\x10");
            osd_invert_row(row, true);
        }
    }
}

static void redraw(void)
{
    scroll_begin_redraw();
    switch (screen) {
        case SCR_MAIN:   draw_main(); break;
        case SCR_CARD:   draw_card(); break;
        case SCR_BROWSE: draw_browse(); break;
    }
    scroll_end_redraw();
    osd_update();
}

// shown before something slow (SD card reads)
static void busy(const char* what)
{
    set_status(what);
    osd_clear_row(ROW_STATUS);
    print_clipped(ROW_STATUS, 1, status, OSD_COLS - 1);
    osd_update();
}

// ---------------------------------------------------------------------------------------------
// open / close

static void menu_open(void)
{
    open = true;
    usb_app_pads_release();
    screen = SCR_MAIN;
    status[0] = 0;
    scroll_clear();     // names start from the beginning again
    redraw();
    osd_show(true);
}

static void menu_close(void)
{
    taskENTER_CRITICAL();
    for (int p = 1; p <= 2; p++) swallow[p] = held[p];
    open = false;
    taskEXIT_CRITICAL();
    osd_show(false);
}

// ---------------------------------------------------------------------------------------------
// file browser

static void free_entries(void)
{
    for (int i = 0; i < nentries; i++) free(entries[i].name);
    nentries = 0;
}

static int lower(int c) { return (c >= 'A' && c <= 'Z') ? c + 32 : c; }

static int entry_cmp(const void* a, const void* b)
{
    const entry_t* x = a;
    const entry_t* y = b;
    if (x->dir != y->dir) return x->dir ? -1 : 1;
    const char* p = x->name;
    const char* q = y->name;
    while (*p && lower(*p) == lower(*q)) { p++; q++; }
    return lower(*p) - lower(*q);
}

static bool wanted(browse_t kind, const char* name)
{
    const char* ext = strrchr(name, '.');
    if (!ext) return false;
    char e[6];
    int n = 0;
    for (ext++; *ext && n < 5; ext++) e[n++] = (char)lower(*ext);
    e[n] = 0;
    switch (kind) {
        case BR_DISC_LOAD:
        case BR_DISC_SWAP: return !strcmp(e, "cue");
        case BR_CARD:      return !strcmp(e, "mcd") || !strcmp(e, "mcr") || !strcmp(e, "mc");
        case BR_BIOS:      return !strcmp(e, "bin") || !strcmp(e, "rom");
        default:           return false;
    }
}

static void join(char* out, const char* dir, const char* name)
{
    str_copy(out, PATH_LEN, dir);
    if (strcmp(dir, "/")) str_cat(out, PATH_LEN, "/");
    str_cat(out, PATH_LEN, name);
}

static void sd_path(char* out, size_t size, const char* dir)
{
    str_copy(out, size, "SD:");
    str_cat(out, size, dir);
}

static bool read_dir(void)
{
    free_entries();
    br_cursor = br_top = 0;
    char path[PATH_LEN + 4];
    sd_path(path, sizeof(path), br_dir);
    DIR dir;
    if (f_opendir(&dir, path) != FR_OK) return false;
    FILINFO fno;
    bool full = false;
    while (f_readdir(&dir, &fno) == FR_OK && fno.fname[0]) {
        if (fno.fattrib & (AM_HID | AM_SYS)) continue;
        if (fno.fname[0] == '.') continue;
        bool isdir = (fno.fattrib & AM_DIR) != 0;
        if (!isdir && !wanted(br_kind, fno.fname)) continue;
        if (nentries == MAX_ENTRIES) { full = true; break; }
        char* n = malloc(strlen(fno.fname) + 1);
        if (!n) { full = true; break; }
        strcpy(n, fno.fname);
        entries[nentries].name = n;
        entries[nentries].dir = isdir;
        nentries++;
    }
    f_closedir(&dir);
    qsort(entries, nentries, sizeof(entries[0]), entry_cmp);
    if (full) set_status("Folder too big, list cut");
    return true;
}

static bool dir_exists(const char* d)
{
    char path[PATH_LEN + 4];
    sd_path(path, sizeof(path), d);
    FILINFO fno;
    return f_stat(path, &fno) == FR_OK && (fno.fattrib & AM_DIR);
}

static void browse(browse_t kind)
{
    busy("Reading the SD card...");
    if (!sd_ensure_mounted()) {
        set_status("No SD card");
        redraw();
        return;
    }
    br_kind = kind;
    // the last folder used for this kind, else a usual place
    static const char* const guesses[BR_COUNT][3] = {
        { "/psx/games", "/psx", "/" }, { "/psx/games", "/psx", "/" }, { "/psx/memcards", "/psx", "/" }, { "/psx/bios", "/psx" , "/" },
    };
    browse_t slot = (kind == BR_DISC_SWAP) ? BR_DISC_LOAD : kind;
    strcpy(br_dir, "/");
    if (br_last[slot][0] && dir_exists(br_last[slot])) {
        strcpy(br_dir, br_last[slot]);
    } else {
        for (int i = 0; i < 3; i++) {
            if (dir_exists(guesses[kind][i])) { strcpy(br_dir, guesses[kind][i]); break; }
        }
    }
    status[0] = 0;
    if (!read_dir()) {
        strcpy(br_dir, "/");
        read_dir();
    }
    screen = SCR_BROWSE;
    redraw();
}

static void browse_up(void)
{
    char* s = strrchr(br_dir, '/');
    if (!s || !strcmp(br_dir, "/")) return;
    char child[PATH_LEN];
    strcpy(child, s + 1);
    if (s == br_dir) s[1] = 0;
    else *s = 0;
    read_dir();
    for (int i = 0; i < nentries; i++) {    // keep the cursor on the folder we came from
        if (entries[i].dir && !strcmp(entries[i].name, child)) {
            br_cursor = i;
            br_top = i >= LIST_ROWS ? i - LIST_ROWS / 2 : 0;
            break;
        }
    }
}

static void back_from_browse(void)
{
    free_entries();
    screen = (br_kind == BR_CARD) ? SCR_CARD : SCR_MAIN;
}

// a file was picked
static void browse_pick(const char* path)
{
    browse_t slot = (br_kind == BR_DISC_SWAP) ? BR_DISC_LOAD : br_kind;
    strcpy(br_last[slot], br_dir);
    switch (br_kind) {
        case BR_DISC_LOAD:
        case BR_DISC_SWAP:
            busy("Loading disc...");
            if (cd_image_load(path, br_kind == BR_DISC_LOAD)) {
                back_from_browse();
                set_status2("Disc: ", base_name(path));
                menu_close();
                return;
            }
            set_status("Not a usable .cue image");
            break;
        case BR_CARD:
            busy("Loading card...");
            if (memcard_load(card_sel, path)) {
                back_from_browse();
                set_status(card_sel == 1 ? "Card 1 inserted" : "Card 2 inserted");
            } else {
                set_status("Not a 128 KB card image");
            }
            break;
        case BR_BIOS:
            busy("Loading BIOS...");
            if (bios_load(path)) {
                back_from_browse();
                set_status("BIOS loaded, PSX restarted");
                menu_close();
                return;
            }
            set_status("Not a 512 KB BIOS image");
            break;
        default:
            break;
    }
    redraw();
}

static void browse_keys(uint32_t keys)
{
    if (keys & PSX_PAD_TRIANGLE) { back_from_browse(); redraw(); return; }
    if (keys & PSX_PAD_CIRCLE) {
        if (!strcmp(br_dir, "/")) back_from_browse();
        else browse_up();
        redraw();
        return;
    }
    if (nentries == 0) return;
    int c = br_cursor;
    if (keys & PSX_PAD_UP)    c = (c > 0) ? c - 1 : nentries - 1;
    if (keys & PSX_PAD_DOWN)  c = (c < nentries - 1) ? c + 1 : 0;
    if (keys & PSX_PAD_LEFT)  c = (c >= LIST_ROWS) ? c - LIST_ROWS : 0;
    if (keys & PSX_PAD_RIGHT) c = (c + LIST_ROWS < nentries) ? c + LIST_ROWS : nentries - 1;
    if (c != br_cursor) {
        br_cursor = c;
        if (br_cursor < br_top) br_top = br_cursor;
        if (br_cursor >= br_top + LIST_ROWS) br_top = br_cursor - LIST_ROWS + 1;
        redraw();
    }
    if (keys & PSX_PAD_CROSS) {
        const entry_t* e = &entries[br_cursor];
        char path[PATH_LEN];
        join(path, br_dir, e->name);
        if (e->dir) {
            strcpy(br_dir, path);
            status[0] = 0;
            read_dir();
            redraw();
        } else {
            browse_pick(path);
        }
    }
}

// ---------------------------------------------------------------------------------------------
// main and card screens

static void new_card(void)
{
    busy("Creating card...");
    if (!sd_ensure_mounted()) { set_status("No SD card"); return; }
    f_mkdir("SD:/psx/memcards");
    // named after the disc, if there is one
    char base[48];
    const char* disc = base_name(cd_image_path());
    if (disc) {
        str_copy(base, sizeof(base), disc);
        char* dot = strrchr(base, '.');
        if (dot) *dot = 0;
    } else {
        strcpy(base, "card");
    }
    char path[PATH_LEN];
    for (int k = 1; k < 100; k++) {
        if (k == 1) sprintf(path, "/psx/memcards/%s_%u.mcd", base, card_sel);     // base: 47 at most
        else sprintf(path, "/psx/memcards/%s_%u_%d.mcd", base, card_sel, k);
        char full[PATH_LEN + 4];
        sd_path(full, sizeof(full), path);
        FILINFO fno;
        if (f_stat(full, &fno) == FR_NO_FILE) {
            if (memcard_create(path) && memcard_load(card_sel, path)) set_status("New card inserted");
            else set_status("Could not create the card");
            return;
        }
    }
    set_status("Too many cards with that name");
}

static void card_keys(uint32_t keys)
{
    if (keys & PSX_PAD_CIRCLE) { screen = SCR_MAIN; redraw(); return; }
    if (keys & PSX_PAD_UP)   card_cursor = (card_cursor + C_COUNT - 1) % C_COUNT;
    if (keys & PSX_PAD_DOWN) card_cursor = (card_cursor + 1) % C_COUNT;
    if (keys & PSX_PAD_CROSS) {
        switch (card_cursor) {
            case C_LOAD:  browse(BR_CARD); return;
            case C_NEW:   new_card(); break;
            case C_SAVE:
                if (!memcard_path(card_sel)) set_status("No card inserted");
                else {
                    busy("Saving...");
                    set_status(memcard_save(card_sel, memcard_path(card_sel)) ? "Saved" : "Save failed");
                }
                break;
            case C_EJECT:
                busy("Ejecting...");
                memcard_eject(card_sel);
                set_status("Card ejected");
                break;
            case C_BACK:  screen = SCR_MAIN; break;
        }
    }
    redraw();
}

static void main_keys(uint32_t keys)
{
    if (keys & PSX_PAD_CIRCLE) { menu_close(); return; }
    if (keys & PSX_PAD_UP)   main_cursor = (main_cursor + M_COUNT - 1) % M_COUNT;
    if (keys & PSX_PAD_DOWN) main_cursor = (main_cursor + 1) % M_COUNT;
    if (keys & PSX_PAD_CROSS) {
        switch (main_cursor) {
            case M_LOAD:  browse(BR_DISC_LOAD); return;
            case M_SWAP:  browse(BR_DISC_SWAP); return;
            case M_EJECT:
                cd_image_eject();
                set_status("Disc ejected");
                break;
            case M_CARD1:
            case M_CARD2:
                card_sel = (main_cursor == M_CARD1) ? 1 : 2;
                card_cursor = memcard_path(card_sel) ? C_SAVE : C_LOAD;
                status[0] = 0;
                screen = SCR_CARD;
                break;
            case M_BIOS:  browse(BR_BIOS); return;
            case M_RESET:
                psx_hold();
                vTaskDelay(pdMS_TO_TICKS(10));
                psx_run();
                menu_close();
                return;
            case M_CLOSE: menu_close(); return;
        }
    }
    redraw();
}

// ---------------------------------------------------------------------------------------------
// task

static void menu_task(void* arg)
{
    (void)arg;
    TickType_t combo_since = 0;
    bool combo_used = false;
    uint32_t rep_btn = 0;
    TickType_t rep_next = 0;

    // shown at power on, so a disc / BIOS can be picked without knowing the hotkeys
    if (osd_present()) menu_open();

    for (;;) {
        ulTaskNotifyTake(pdTRUE, pdMS_TO_TICKS(MENU_TICK_MS));
        TickType_t const now = xTaskGetTickCount();

        uint32_t edges, now_held;
        bool home;
        taskENTER_CRITICAL();
        edges = pressed[1] | pressed[2];
        pressed[1] = pressed[2] = 0;
        now_held = held[1] | held[2];
        home = home_pressed;
        home_pressed = false;
        taskEXIT_CRITICAL();

        // hotkeys: Home, or Select + Start held (pads may report only on change, so time it here)
        bool toggle = home;
        if ((now_held & HOTKEY_COMBO) == HOTKEY_COMBO) {
            if (!combo_since) combo_since = now ? now : 1;
            else if (!combo_used && (now - combo_since) >= pdMS_TO_TICKS(HOTKEY_HOLD_MS)) {
                toggle = true;
                combo_used = true;
            }
        } else {
            combo_since = 0;
            combo_used = false;
        }

        if (toggle) {
            if (open) menu_close();
            else if (osd_present()) menu_open();
            rep_btn = 0;
        } else if (open) {
            // d-pad auto repeat
            uint32_t keys = edges;
            uint32_t const dir_edge = edges & DIRS;
            if (dir_edge) {
                rep_btn = dir_edge & (uint32_t)-(int32_t)dir_edge;    // one direction
                rep_next = now + pdMS_TO_TICKS(REPEAT_DELAY_MS);
            } else if (rep_btn && (now_held & rep_btn)) {
                if ((int32_t)(now - rep_next) >= 0) {
                    keys |= rep_btn;
                    rep_next = now + pdMS_TO_TICKS(REPEAT_MS);
                }
            } else {
                rep_btn = 0;
            }
            if (keys) {
                switch (screen) {
                    case SCR_MAIN:   main_keys(keys); break;
                    case SCR_CARD:   card_keys(keys); break;
                    case SCR_BROWSE: browse_keys(keys); break;
                }
            }
        }

        if (open) scroll_tick(now);
        toast_tick(now, open);

        memcard_autosave();
    }
}

void menu_init(void)
{
    if (xTaskCreate(menu_task, "menu", MENU_TASK_STACK, NULL, MENU_TASK_PRIO, &menu_task_handle) != pdPASS)
        printf("Could not create the menu task\n");
}
