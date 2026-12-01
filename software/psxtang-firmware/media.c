// Memory card images and the BIOS on the SD card, see media.h.
#include <stdio.h>
#include <string.h>
#include "ff.h"
#include "diskio.h"
#include "cache.h"
#include "FreeRTOS.h"
#include "semphr.h"
#include "task.h"
#include "apb2sdram.h"
#include "psx_control.h"
#include "psx_intf.h"
#include "media.h"
#include "toast.h"

#define PATH_LEN            256
#define AUTOSAVE_QUIET_MS   1000u
#define BIOS_SIZE           (512u * 1024u)

extern FATFS fs;                    // main.c

static char card_file[3][PATH_LEN]; // [1], [2]: "" = no card
static char bios_file[PATH_LEN];
static SemaphoreHandle_t lock;      // card state: the console and the menu task both use it

static void take(void)
{
    if (!lock) {
        taskENTER_CRITICAL();
        if (!lock) lock = xSemaphoreCreateRecursiveMutex();
        taskEXIT_CRITICAL();
    }
    xSemaphoreTakeRecursive(lock, portMAX_DELAY);
}
static void give(void) { xSemaphoreGiveRecursive(lock); }

static void make_path(char* out, const char* name)
{
    out[0] = 0;
    if (strncmp(name, "SD:", 3) && strncmp(name, "sd:", 3)) strcpy(out, "SD:");
    strncat(out, name, PATH_LEN - strlen(out) - 1);
}

static uint32_t card_base(unsigned card)
{
    return (card == 1) ? PSX_MEMCARD1_DDR_ADDR : PSX_MEMCARD2_DDR_ADDR;
}

bool sd_ensure_mounted(void)
{
    if (fs.fs_type != 0) return true;
    for (int tries = 0; tries < 10; tries++) {
        FRESULT fres = f_mount(&fs, "SD:", 1);
        if (fres == FR_OK) return true;
        printf("sd card mount error: %d\n", (int)fres);
        disk_forget(0, 1);      // start the card over on the next try
        // back to back tries all fail within a few ms on a card that is not ready yet
        vTaskDelay(pdMS_TO_TICKS(50));
    }
    return false;
}

// --- memory cards ------------------------------------------------------------------------------
// The images live in DDR3, where the PSX reads and writes them directly (see psx_intf.h).

bool memcard_load(unsigned card, const char* filename)
{
    if (card != 1 && card != 2) return false;
    char filepath[PATH_LEN];
    make_path(filepath, filename);
    uint32_t base = card_base(card);
    bool ok = false;

    take();
    FIL fp;
    FRESULT fres = f_open(&fp, filepath, FA_READ);
    if (fres != FR_OK) {
        printf("File failed to open (%d)\n", (int)fres);
        goto out;
    }
    if (f_size(&fp) != PSX_MEMCARD_SIZE) {
        printf("%s is %u bytes, a memory card image is %u.\n", filepath, (unsigned int)f_size(&fp), (unsigned int)PSX_MEMCARD_SIZE);
        f_close(&fp);
        goto out;
    }

    // take the card out while its data changes
    psx_memcard_insert(card, false);
    card_file[card][0] = 0;
    UINT bytes_read = 0;
    fres = f_read(&fp, (void*)base, PSX_MEMCARD_SIZE, &bytes_read);
    f_close(&fp);
    if ((fres != FR_OK) || (bytes_read != PSX_MEMCARD_SIZE)) {
        printf("Error during file read (%d, %u bytes)\n", (int)fres, (unsigned int)bytes_read);
        goto out;
    }
    // the PSX reads DDR3, not the AE350 data cache
    ae350_dcache_writeback_range(base, PSX_MEMCARD_SIZE);

    const uint8_t *img = (const uint8_t*)base;
    if ((img[0] != 'M') || (img[1] != 'C')) {
        printf("Warning: no 'MC' header, the PSX will see an unformatted card.\n");
    }
    psx_memcard_clear_written(card);
    psx_memcard_insert(card, true);
    strcpy(card_file[card], filepath);
    printf("Memory card %u loaded from %s and inserted.\n", card, filepath);
    ok = true;
out:
    give();
    return ok;
}

bool memcard_save(unsigned card, const char* filename)
{
    if (card != 1 && card != 2) return false;
    char filepath[PATH_LEN];
    make_path(filepath, filename);
    uint32_t base = card_base(card);
    bool ok = false;

    take();
    // drop cached lines so the file gets what the PSX wrote to DDR3
    psx_memcard_clear_written(card);
    ae350_dcache_invalidate_range(base, PSX_MEMCARD_SIZE);

    FIL fp;
    FRESULT fres = f_open(&fp, filepath, FA_CREATE_ALWAYS | FA_WRITE);
    if (fres != FR_OK) {
        printf("File failed to open (%d)\n", (int)fres);
        goto out;
    }
    UINT bytes_written = 0;
    fres = f_write(&fp, (const void*)base, PSX_MEMCARD_SIZE, &bytes_written);
    FRESULT cres = f_close(&fp);
    if ((fres != FR_OK) || (cres != FR_OK) || (bytes_written != PSX_MEMCARD_SIZE)) {
        printf("Error during file write (%d / %d, %u bytes)\n", (int)fres, (int)cres, (unsigned int)bytes_written);
        goto out;
    }
    if (psx_memcard_written(card)) {
        printf("Warning: the PSX wrote card %u while it was being saved; save again once it is idle.\n", card);
    }
    strcpy(card_file[card], filepath);
    printf("Memory card %u saved to %s.\n", card, filepath);
    ok = true;
out:
    give();
    return ok;
}

const char* memcard_path(unsigned card)
{
    if (card != 1 && card != 2) return NULL;
    return card_file[card][0] ? card_file[card] : NULL;
}

void memcard_eject(unsigned card)
{
    if (card != 1 && card != 2) return;
    take();
    if (card_file[card][0] && psx_memcard_written(card)) memcard_save(card, card_file[card]);
    psx_memcard_insert(card, false);
    card_file[card][0] = 0;
    give();
}

// Formatted, empty card (layout as psx-spx "Memory Card Data Format", as emulators create it):
// block 0 holds the header frame, 15 directory frames (all free), 20 broken sector entries (none)
// and the write test frame; the rest of the card is 0xFF.
static void format_block0(uint8_t* b)
{
    memset(b, 0xFF, 8192);
    for (int f = 0; f < 64; f++) {
        uint8_t* fr = b + f * 128;
        if (f == 0 || f == 63) {
            memset(fr, 0, 128);
            fr[0] = 'M';
            fr[1] = 'C';
        } else if (f < 16) {                // directory: free block, no next block
            memset(fr, 0, 128);
            fr[0] = 0xA0;
            fr[8] = 0xFF;
            fr[9] = 0xFF;
        } else if (f < 36) {                // broken sector list: none
            memset(fr, 0, 128);
            fr[0] = fr[1] = fr[2] = fr[3] = 0xFF;
            fr[8] = 0xFF;
            fr[9] = 0xFF;
        } else {
            continue;                       // replacement data and unused frames stay 0xFF
        }
        uint8_t x = 0;
        for (int i = 0; i < 127; i++) x ^= fr[i];
        fr[127] = x;
    }
}

bool memcard_create(const char* filename)
{
    static uint8_t block[8192];
    char filepath[PATH_LEN];
    make_path(filepath, filename);
    bool ok = false;

    take();
    FIL fp;
    FRESULT fres = f_open(&fp, filepath, FA_CREATE_NEW | FA_WRITE);
    if (fres != FR_OK) {
        printf("Cannot create %s (%d)\n", filepath, (int)fres);
        goto out;
    }
    ok = true;
    for (int blk = 0; blk < 16 && ok; blk++) {
        if (blk == 0) format_block0(block);
        else if (blk == 1) memset(block, 0xFF, sizeof(block));
        UINT bw = 0;
        fres = f_write(&fp, block, sizeof(block), &bw);
        if (fres != FR_OK || bw != sizeof(block)) ok = false;
    }
    if (f_close(&fp) != FR_OK) ok = false;
    if (ok) printf("Created memory card %s\n", filepath);
    else printf("Error writing %s (%d)\n", filepath, (int)fres);
out:
    give();
    return ok;
}

void memcard_autosave(void)
{
    // A write sets the card's sticky flag; clearing it and waiting for a quiet second means the
    // save does not land in the middle of a game's save sequence.
    static TickType_t last_write[3];
    static bool pending[3];
    TickType_t now = xTaskGetTickCount();
    for (unsigned card = 1; card <= 2; card++) {
        if (!card_file[card][0]) {
            pending[card] = false;
            continue;
        }
        if (psx_memcard_written(card)) {
            psx_memcard_clear_written(card);
            pending[card] = true;
            last_write[card] = now;
        } else if (pending[card] && (now - last_write[card]) >= pdMS_TO_TICKS(AUTOSAVE_QUIET_MS)) {
            pending[card] = false;
            take();
            if (card_file[card][0]) {
                if (memcard_save(card, card_file[card])) {
                    toast_show("Memory card %u saved", card);
                } else {
                    printf("Memory card %u: auto save failed\n", card);
                    toast_show("Memory card %u: SAVE FAILED", card);
                }
            }
            give();
        }
    }
}

// --- BIOS --------------------------------------------------------------------------------------

bool bios_load(const char* filename)
{
    static uint8_t buf[4096];
    char filepath[PATH_LEN];
    make_path(filepath, filename);

    FIL fp;
    FRESULT fres = f_open(&fp, filepath, FA_READ);
    if (fres != FR_OK) {
        printf("BIOS: cannot open %s (%d)\n", filepath, (int)fres);
        return false;
    }
    if (f_size(&fp) != BIOS_SIZE) {
        printf("BIOS: %s is %u bytes, a BIOS is %u\n", filepath, (unsigned)f_size(&fp), BIOS_SIZE);
        f_close(&fp);
        return false;
    }

    // the core reads the BIOS from SDRAM: keep it in reset while it changes
    psx_hold();
    bool ok = true;
    for (uint32_t off = 0; off < BIOS_SIZE && ok; off += sizeof(buf)) {
        UINT br = 0;
        fres = f_read(&fp, buf, sizeof(buf), &br);
        if (fres != FR_OK || br != sizeof(buf)) {
            printf("BIOS: read error at %u (%d)\n", (unsigned)off, (int)fres);
            ok = false;
        } else if (apb2sdram_write_bytes(PSX_SDRAM_BIOS_BASE + off, buf, sizeof(buf)) != APB2SDRAM_OK) {
            printf("BIOS: SDRAM write failed at %u\n", (unsigned)off);
            ok = false;
        }
    }
    f_close(&fp);
    if (!ok) {
        bios_file[0] = 0;
        return false;       // left in reset: a part-written BIOS would crash
    }
    strcpy(bios_file, filepath);
    psx_run();
    printf("BIOS %s loaded, PSX restarted\n", filepath);
    return true;
}

const char* bios_path(void)
{
    return bios_file[0] ? bios_file : NULL;
}
