// CD images from the SD card for cd_top, see cd_image.h.
//
// The track table follows Main_MiSTer support/psx/psx.cpp (load_cue, send_cue_and_metadata,
// psx_read_cd, psx_get_region, psx_get_game_info) so that cd_top sees the same disc table and
// sector numbering as on MiSTer, including its conventions for pregaps:
//  - LBAs as cd_top uses them include the 150 sector lead-in pregap (LBA 150 = MSF 00:02:00).
//  - track 1 (data) starts at LBA 150; a track with its own file starts where the previous ended;
//    tracks of a single .bin start at their INDEX 01 position in the file.
//  - PREGAP sectors (not in the file) read as zeros.

#include "cd_image.h"
#include "toast.h"

#include <stdio.h>
#include <string.h>

#include "ff.h"
#include "psx_intf.h"
#include "platform.h"
#include "delay_util.h"
#include "psx_control.h"
#include "FreeRTOS.h"
#include "semphr.h"

#define SECTOR_BYTES    CDB_SECTOR_BYTES
#define CUE_MAX_BYTES   (64u * 1024u)
#define PATH_MAX_LEN    256
#define CLMT_WORDS      256          // fast seek link map per file: (CLMT_WORDS - 1) / 2 fragments
#define CACHE_SECTORS   16           // read-ahead window, direct mapped by LBA
#define DISK_T_WORDS    (4 + 4 * CD_MAX_TRACKS)
#define ROOT_FOLDER_LBA (150 + 22)
#define LICENSE_LBA     154

typedef enum { TT_CDDA = 0, TT_DATA = 1 } track_type_t;

typedef struct {
    int      file;      // index in files[] holding this track's data
    bool     own_file;  // a FILE line came before the track (MiSTer: tracks[i].f opened)
    uint32_t offset;    // byte position of the track start in the file
    bool     pregap;    // PREGAP command: pregap sectors are not in the file
    int      start;     // first LBA (cd_top numbering)
    int      end;       // last LBA
    int      index1;    // MiSTer indexes[1]: sectors from start to INDEX 01
    track_type_t type;
} track_t;

typedef struct {
    bool     loaded;
    int      ntracks;
    int      end;       // MiSTer toc.end: one past the last LBA
    int      nfiles;
    track_t  tracks[CD_MAX_TRACKS + 1];   // +1: MiSTer reads tracks[i + 1] past the last one
    char     game_id[11];
    cd_region_t region;
    uint16_t libcrypt_mask;
    char     path[PATH_MAX_LEN];  // the .cue, with the SD: prefix
} disc_t;

static disc_t disc;
static FIL files[CD_MAX_TRACKS];
static DWORD clmt[CD_MAX_TRACKS][CLMT_WORDS];

static char cue_text[CUE_MAX_BYTES + 1];
static uint32_t disk_words[DISK_T_WORDS];

// read-ahead: slot (lba % CACHE_SECTORS) holds cache_lba[slot] if it is >= 0
static uint32_t cache_data[CACHE_SECTORS][CDB_SECTOR_WORDS];
static int cache_lba[CACHE_SECTORS];
static int last_request = -1;

static struct {
    uint32_t requests, hits, misses, stale, read_errors;
    uint32_t worst_us;              // longest request -> SECTOR command time
} stats;

static uint32_t now_us(void)
{
    return (uint32_t)(rdmcycle() / (CPUFREQ / 1000000u));
}

// ---------------------------------------------------------------------------------------------
// small parsing helpers (no sscanf in this libc build)

static const char *skip_spaces(const char *p)
{
    while (*p == ' ' || *p == '\t') p++;
    return p;
}

static bool starts_with(const char *p, const char *word)
{
    size_t n = strlen(word);
    return !strncmp(p, word, n) && (p[n] == ' ' || p[n] == '\t' || p[n] == 0);
}

static bool parse_uint(const char **pp, int *v)
{
    const char *p = *pp;
    if (*p < '0' || *p > '9') return false;
    int x = 0;
    while (*p >= '0' && *p <= '9') x = x * 10 + (*p++ - '0');
    *v = x;
    *pp = p;
    return true;
}

// mm:ss:ff -> sectors
static bool parse_msf(const char *p, int *sectors)
{
    int m, s, f;
    p = skip_spaces(p);
    if (!parse_uint(&p, &m) || *p++ != ':') return false;
    if (!parse_uint(&p, &s) || *p++ != ':') return false;
    if (!parse_uint(&p, &f)) return false;
    *sectors = (m * 60 + s) * 75 + f;
    return true;
}

static const void *find_bytes(const void *hay, size_t hay_len, const void *needle, size_t n)
{
    const uint8_t *h = hay;
    if (n == 0 || hay_len < n) return NULL;
    for (size_t i = 0; i + n <= hay_len; i++)
        if (h[i] == *(const uint8_t *)needle && !memcmp(h + i, needle, n)) return h + i;
    return NULL;
}

static uint8_t bcd(int v)
{
    return (uint8_t)(((v / 10) << 4) | (v % 10));
}

static int from_bcd(uint8_t v)
{
    return (v >> 4) * 10 + (v & 0x0F);
}

static void make_path(char *out, const char *name)
{
    out[0] = 0;
    if (strncmp(name, "SD:", 3) && strncmp(name, "sd:", 3)) strcpy(out, "SD:");
    strncat(out, name, PATH_MAX_LEN - strlen(out) - 1);
}

// ---------------------------------------------------------------------------------------------
// files

static void close_files(void)
{
    for (int i = 0; i < disc.nfiles; i++) f_close(&files[i]);
    disc.nfiles = 0;
}

static int open_file(const char *path)
{
    if (disc.nfiles >= CD_MAX_TRACKS) return -1;
    FIL *fp = &files[disc.nfiles];
    FRESULT fres = f_open(fp, path, FA_READ);
    if (fres != FR_OK) {
        printf("CD: cannot open %s (%d)\n", path, (int)fres);
        return -1;
    }
    // fast seek: random access without walking the FAT chain from the start of the file
    clmt[disc.nfiles][0] = CLMT_WORDS;
    fp->cltbl = clmt[disc.nfiles];
    if (f_lseek(fp, CREATE_LINKMAP) != FR_OK) {
        fp->cltbl = NULL;          // too fragmented for the table, seek the slow way
        printf("CD: %s is fragmented, seeks will be slow\n", path);
    }
    return disc.nfiles++;
}

// ---------------------------------------------------------------------------------------------
// .cue parser, after Main_MiSTer load_cue

static bool load_cue(const char *cue_path)
{
    char dir[PATH_MAX_LEN];
    char path[PATH_MAX_LEN];
    FIL fp;
    UINT n = 0;

    FRESULT fres = f_open(&fp, cue_path, FA_READ);
    if (fres != FR_OK) {
        printf("CD: cannot open %s (%d)\n", cue_path, (int)fres);
        return false;
    }
    if (f_size(&fp) > CUE_MAX_BYTES) {
        printf("CD: %s is too big for a cue sheet\n", cue_path);
        f_close(&fp);
        return false;
    }
    fres = f_read(&fp, cue_text, CUE_MAX_BYTES, &n);
    f_close(&fp);
    if (fres != FR_OK) {
        printf("CD: read error %d\n", (int)fres);
        return false;
    }
    cue_text[n] = 0;

    // track files are relative to the folder of the .cue
    strcpy(dir, cue_path);
    char *slash = strrchr(dir, '/');
    char *bslash = strrchr(dir, '\\');
    if (bslash > slash) slash = bslash;
    if (!slash) slash = strchr(dir, ':');
    if (slash) slash[1] = 0; else dir[0] = 0;

    int pregap = 0;
    int cur_file = -1;
    track_t *tr;
    char *line = cue_text;

    while (*line) {
        char *eol = line;
        while (*eol && *eol != '\n' && *eol != '\r') eol++;
        char saved = *eol;
        *eol = 0;
        const char *p = skip_spaces(line);
        tr = &disc.tracks[disc.ntracks];

        if (starts_with(p, "FILE")) {
            p = skip_spaces(p + 4);
            char name[PATH_MAX_LEN];
            int k = 0;
            if (*p == '"') {
                p++;
                while (*p && *p != '"' && k < PATH_MAX_LEN - 1) name[k++] = *p++;
                if (*p == '"') p++;
            } else {
                while (*p && *p != ' ' && *p != '\t' && k < PATH_MAX_LEN - 1) name[k++] = *p++;
            }
            name[k] = 0;
            if (!strstr(p, "BINARY")) {
                printf("CD: unsupported file type: %s\n", line);
                return false;
            }
            strcpy(path, dir);
            strncat(path, name, PATH_MAX_LEN - strlen(path) - 1);
            cur_file = open_file(path);
            if (cur_file < 0) return false;
            tr->file = cur_file;
            tr->own_file = true;
            tr->offset = 0;
        }
        else if (starts_with(p, "PREGAP")) {
            int len;
            if (parse_msf(p + 6, &len)) {
                pregap += len;
                tr->pregap = true;
            }
        }
        else if (starts_with(p, "TRACK")) {
            int num;
            p = skip_spaces(p + 5);
            pregap = 0;
            if (!parse_uint(&p, &num) || num != disc.ntracks + 1) {
                printf("CD: missing tracks: %s\n", line);
                return false;
            }
            if (strstr(p, "MODE1/2352") || strstr(p, "MODE2/2352")) {
                tr->type = TT_DATA;
                if (disc.ntracks == 0) disc.end = 150;   // implicit 2 s pregap of track 1
            } else if (strstr(p, "AUDIO")) {
                tr->type = TT_CDDA;
            } else {
                printf("CD: unsupported track type: %s\n", line);
                return false;
            }
            if (!tr->own_file) tr->file = cur_file;
        }
        else if (starts_with(p, "INDEX")) {
            int idx, pos;
            p = skip_spaces(p + 5);
            if (parse_uint(&p, &idx) && parse_msf(p, &pos) && (idx == 0 || idx == 1)) {
                if (cur_file < 0) {
                    printf("CD: INDEX before FILE\n");
                    return false;
                }
                if (idx == 0) {
                    if (!tr->own_file) pregap = pos;    // single bin
                } else if (!tr->own_file) {
                    // single bin: the track starts at its position in the shared file
                    tr->start = pos;
                    if (tr->pregap) tr->start += pregap;
                    tr->offset = (uint32_t)tr->start * SECTOR_BYTES;
                    if (disc.ntracks) {
                        disc.tracks[disc.ntracks - 1].end = tr->start - 1;
                        if (pregap) {
                            tr->index1 = tr->start - pregap;
                            if (!tr->pregap) {
                                tr->offset -= SECTOR_BYTES * (uint32_t)tr->index1;
                                tr->index1 = tr->start - pregap;
                            } else {
                                tr->index1 = pregap;
                            }
                        }
                    } else if (tr->type) {
                        tr->index1 = 150;
                    }
                    tr->end = disc.end - 1;
                    disc.ntracks++;
                } else {
                    // the track has its own file
                    tr->index1 = pos;
                    if (tr->type && !disc.ntracks) tr->index1 = 150;
                    tr->start = disc.end;
                    disc.end += (int)(f_size(&files[tr->file]) / SECTOR_BYTES);
                    tr->offset = 0;
                    tr->end = disc.end - 1;
                    disc.ntracks++;
                }
                if (disc.ntracks >= CD_MAX_TRACKS) break;
            }
        }

        *eol = saved;
        line = eol;
        while (*line == '\n' || *line == '\r') line++;
    }

    if (!disc.ntracks) {
        printf("CD: no tracks in %s\n", cue_path);
        return false;
    }
    return true;
}

// ---------------------------------------------------------------------------------------------
// sector reads, after Main_MiSTer psx_read_cd (one sector)

static bool read_sector(int lba, uint8_t *buf)
{
    if (!disc.ntracks || lba < disc.tracks[0].start) {
        memset(buf, 0, SECTOR_BYTES);
        return true;
    }
    for (int i = 0; i < disc.ntracks; i++) {
        track_t *tr = &disc.tracks[i];
        if (lba < tr->start || lba > tr->end) continue;
        const track_t *next = &disc.tracks[i + 1];
        if (next->pregap && lba > next->start - next->index1) {
            memset(buf, 0, SECTOR_BYTES);   // PREGAP sectors of the next track, not in the file
            return true;
        }
        FIL *fp = &files[tr->file];
        FSIZE_t pos = (FSIZE_t)tr->offset + (FSIZE_t)(lba - tr->start) * SECTOR_BYTES;
        UINT n = 0;
        FRESULT fres = FR_OK;
        if (f_tell(fp) != pos) fres = f_lseek(fp, pos);
        if (fres == FR_OK) fres = f_read(fp, buf, SECTOR_BYTES, &n);
        if (fres != FR_OK) {
            stats.read_errors++;
            memset(buf, 0, SECTOR_BYTES);
            return false;
        }
        if (n < SECTOR_BYTES) memset(buf + n, 0xAA, SECTOR_BYTES - n);   // past the end of the file, as on MiSTer
        return true;
    }
    memset(buf, 0xAA, SECTOR_BYTES);   // beyond the last track, as MiSTer fills it
    return true;
}

// ---------------------------------------------------------------------------------------------
// region, game ID, LibCrypt (psx_get_region / psx_get_game_info / libCryptMask)

static const uint32_t libcrypt_sectors[16] = {
    14105, 14231, 14485, 14579, 14649, 14899, 15056, 15130,
    15242, 15312, 15378, 15628, 15919, 16031, 16101, 16167,
};

static const struct { const char *prefix; cd_region_t region; } region_table[] = {
    { "SCES", CD_REGION_EU }, { "SLES", CD_REGION_EU }, { "SCUS", CD_REGION_US }, { "SLUS", CD_REGION_US },
    { "SCPM", CD_REGION_JP }, { "SLPM", CD_REGION_JP }, { "SCPS", CD_REGION_JP }, { "SLPS", CD_REGION_JP },
    { "SIPS", CD_REGION_JP },
    // demo discs
    { "PUPX", CD_REGION_US }, { "PEPX", CD_REGION_EU }, { "PAPX", CD_REGION_JP }, { "PCPX", CD_REGION_JP },
    { "SCZS", CD_REGION_JP }, { "SCED", CD_REGION_EU }, { "SLED", CD_REGION_EU },
};

static cd_region_t license_region(uint8_t *buf)
{
    static const char lic[] = "          Licensed  by          Sony Computer Entertainment ";
    read_sector(LICENSE_LBA, buf);
    const uint8_t *p = find_bytes(buf, SECTOR_BYTES, lic, 60);
    if (!p) return CD_REGION_UNKNOWN;
    p += 60;
    if (!memcmp(p, "Amer  ica ", 10)) return CD_REGION_US;
    if (!memcmp(p, "Inc.", 4)) return CD_REGION_JP;
    if (!memcmp(p, "Euro pe", 7)) return CD_REGION_EU;
    return CD_REGION_UNKNOWN;
}

static cd_region_t find_game_id(uint8_t *buf)
{
    memset(disc.game_id, 0, sizeof(disc.game_id));
    for (int lba = ROOT_FOLDER_LBA; lba < ROOT_FOLDER_LBA + 25; lba++) {
        read_sector(lba, buf);
        char *start = NULL;
        cd_region_t region = CD_REGION_UNKNOWN;
        for (unsigned i = 0; i < sizeof(region_table) / sizeof(region_table[0]); i++) {
            start = (char *)find_bytes(buf, SECTOR_BYTES, region_table[i].prefix, 4);
            region = region_table[i].region;
            if (start) break;
        }
        if (!start) continue;
        size_t at = (size_t)(start - (char *)buf);
        const char *end = find_bytes(start, SECTOR_BYTES - at, ";1", 2);
        if (!end) continue;
        size_t size = (size_t)(end - start);
        // file names are CCCC_DDD.DD, the ID is CCCC-DDDDD
        if (size == 11) {
            if (start[4] == '_') start[4] = '-';
            if (start[8] == '.') {
                start[8] = start[9];
                start[9] = start[10];
                size--;
            }
        }
        if (size > sizeof(disc.game_id) - 1) size = sizeof(disc.game_id) - 1;
        memcpy(disc.game_id, start, size);
        return region;
    }
    return CD_REGION_UNKNOWN;
}

// <image>.sbi next to the .cue: LibCrypt sub-channel sectors
static uint16_t libcrypt_mask(const char *cue_path)
{
    char path[PATH_MAX_LEN];
    uint8_t sbi[4 + 14 * 64];
    FIL fp;
    UINT n = 0;
    uint16_t mask = 0;

    strcpy(path, cue_path);
    char *dot = strrchr(path, '.');
    if (!dot) return 0;
    strcpy(dot, ".sbi");
    if (f_open(&fp, path, FA_READ) != FR_OK) return 0;
    f_read(&fp, sbi, sizeof(sbi), &n);
    f_close(&fp);
    for (UINT pos = 4; pos + 3 <= n; pos += 14) {
        uint32_t lba = (uint32_t)((from_bcd(sbi[pos]) * 60 + from_bcd(sbi[pos + 1])) * 75 + from_bcd(sbi[pos + 2]));
        for (int m = 0; m < 16; m++)
            if (libcrypt_sectors[m] == lba) mask |= (uint16_t)(1u << (15 - m));
    }
    printf("CD: %s, LibCrypt mask %04X\n", path, mask);
    return mask;
}

// ---------------------------------------------------------------------------------------------
// bridge

static bool bridge_wait_idle(uint32_t timeout_us)
{
    uint32_t t0 = now_us();
    while (CDB->STATUS & CDB_STATUS_BUSY)
        if (now_us() - t0 > timeout_us) return false;
    return true;
}

static void bridge_write_buffer(const uint32_t *words, unsigned count)
{
    for (unsigned i = 0; i < count; i++) CDB->BUFFER[i] = words[i];
}

// MiSTer send_cue_and_metadata: disk_t as 32 bit words
static void send_disc_table(void)
{
    memset(disk_words, 0, sizeof(disk_words));
    disk_words[0] = ((uint32_t)bcd(disc.ntracks) << 8) | (uint32_t)disc.ntracks;
    disk_words[1] = (uint32_t)disc.end;
    int m = (disc.end / 75) / 60;
    int s = (disc.end / 75) % 60;
    disk_words[2] = ((uint32_t)bcd(m) << 8) | bcd(s);
    disk_words[3] = disc.libcrypt_mask | ((uint32_t)disc.region << 16);   // bit 18 (reset request) not used
    for (int i = 0; i < disc.ntracks; i++) {
        const track_t *tr = &disc.tracks[i];
        uint32_t start = i ? (uint32_t)tr->start : 0;
        uint32_t *w = &disk_words[4 + 4 * i];
        w[0] = start;
        w[1] = (uint32_t)tr->end;
        m = (((int)start + tr->index1) / 75) / 60;
        s = (((int)start + tr->index1) / 75) % 60;
        w[2] = ((uint32_t)bcd(m) << 8) | bcd(s) | ((tr->type ? 0u : 1u) << 16);
        w[3] = 0;
    }

    // A table sent while the PSX is held in reset waits in the bridge until reset is released,
    // reading the buffer then, so rewriting the buffer meanwhile is harmless.
    if (!bridge_wait_idle(2000))
        printf("CD: bridge busy, the table goes in when the PSX leaves reset\n");
    bridge_write_buffer(disk_words, DISK_T_WORDS);
    CDB->TOC = DISK_T_WORDS;
}

static void cache_clear(void)
{
    for (int i = 0; i < CACHE_SECTORS; i++) cache_lba[i] = -1;
    last_request = -1;
}

static uint32_t *cache_fill(int lba)
{
    int slot = lba % CACHE_SECTORS;
    read_sector(lba, (uint8_t *)cache_data[slot]);
    cache_lba[slot] = lba;
    return cache_data[slot];
}

// ---------------------------------------------------------------------------------------------
// API

static bool loaded_unlocked(void)
{
    return disc.loaded;
}

static void eject_unlocked(void)
{
    CDB->CTRL = CDB->CTRL & ~CDB_CTRL_HAS_CD;
    close_files();
    memset(&disc, 0, sizeof(disc));
    cache_clear();
}

static void set_lid_unlocked(bool open)
{
    if (open)
        CDB->CTRL = CDB->CTRL | CDB_CTRL_LID_OPEN;
    else
        CDB->CTRL = CDB->CTRL & ~CDB_CTRL_LID_OPEN;
}

static bool load_unlocked(const char *filename, bool restart)
{
    static uint8_t probe[SECTOR_BYTES] __attribute__((aligned(4)));
    char cue_path[PATH_MAX_LEN];

    eject_unlocked();
    make_path(cue_path, filename);
    const char *ext = strrchr(cue_path, '.');
    if (!ext || (strcmp(ext, ".cue") && strcmp(ext, ".CUE"))) {
        printf("CD: only .cue images are supported\n");
        printf("Entered path: %s\n", cue_path);
        printf("Extension: %s\n", ext);
        return false;
    }
    if (!load_cue(cue_path)) {
        eject_unlocked();
        return false;
    }

    cd_region_t id_region = find_game_id(probe);
    disc.region = license_region(probe);
    if (disc.region == CD_REGION_UNKNOWN) disc.region = id_region;
    disc.libcrypt_mask = libcrypt_mask(cue_path);

    static const char *region_names[] = { "unknown", "Japan", "USA", "Europe" };
    printf("CD: %d track(s), %d sectors, game ID %s, region %s\n", disc.ntracks, disc.end,
           disc.game_id[0] ? disc.game_id : "-", region_names[disc.region]);

    // cd_top's reset is not psx_reset: the core pulses it during its reset sequence after
    // psx_reset is released, and cd_top ignores disc table writes while it is in reset. So the
    // table goes in while the core runs. If the PSX is held, let it run and finish that sequence.
    bool was_held = (psx_control_get() & PSX_CONTROL_CTRL_RESET) != 0;
    if (was_held) {
        psx_run();
        usec_delay(100000);
    }

    send_disc_table();
    if (!bridge_wait_idle(10000))
        printf("CD: the disc table did not go out (bridge still busy)\n");
    cache_clear();
    memset(&stats, 0, sizeof(stats));
    disc.loaded = true;
    strcpy(disc.path, cue_path);
    CDB->CTRL = (CDB->CTRL & ~(CDB_CTRL_IRQ_EN | CDB_CTRL_LID_OPEN)) | CDB_CTRL_HAS_CD;

    // A table write looks like a lid open / disc change to cd_top. Booting a new game, restart the
    // PSX as MiSTer does after mounting, so the BIOS starts with the disc already in (the table
    // survives cd_top's reset).
    if (restart || was_held) {
        psx_hold();
        usec_delay(10000);
        psx_run();
        printf("CD: PSX restarted with the disc in\n");
    }
    return true;
}

static void service_unlocked(void)
{
    if (!disc.loaded) return;
    uint32_t st = CDB->STATUS;
    if (st & CDB_STATUS_BUSY) return;

    if (st & CDB_STATUS_REQ_PENDING) {
        uint32_t t0 = now_us();
        int lba = (int)CDB->REQ_LBA;
        int slot = lba % CACHE_SECTORS;
        const uint32_t *data;
        stats.requests++;
        if (st & CDB_STATUS_STALE) stats.stale++;
        if (cache_lba[slot] == lba) {
            stats.hits++;
            data = cache_data[slot];
        } else {
            stats.misses++;
            data = cache_fill(lba);
        }
        bridge_write_buffer(data, CDB_SECTOR_WORDS);
        CDB->SECTOR = (uint32_t)lba;
        last_request = lba;
        uint32_t dt = now_us() - t0;
        if (dt > stats.worst_us) stats.worst_us = dt;
        if (toast_debug_enabled()) {
            // MSF as the disc counts it (LBA 150 = 00:02:00)
            toast_debug(TOAST_DBG_CD, "CD LBA %d  %02d:%02d:%02d  %u us", lba, lba / (75 * 60),
                        (lba / 75) % 60, lba % 75, (unsigned)dt);
        }
        return;
    }

    // idle: read the next sector after the last request that is not cached yet
    if (last_request < 0) return;
    for (int k = 1; k < CACHE_SECTORS; k++) {
        int lba = last_request + k;
        if (lba >= disc.end) return;
        if (cache_lba[lba % CACHE_SECTORS] != lba) {
            cache_fill(lba);
            return;
        }
    }
}

static void print_status_unlocked(void)
{
    uint32_t st = CDB->STATUS;
    uint32_t ctrl = CDB->CTRL;
    printf("Bridge: CTRL %02X (%s%s), STATUS %08X: %s%s%s%s, %u sectors sent\n",
           (unsigned)ctrl, (ctrl & CDB_CTRL_HAS_CD) ? "disc" : "no disc", (ctrl & CDB_CTRL_LID_OPEN) ? ", lid open" : "",
           (unsigned)st, (st & CDB_STATUS_REQ_PENDING) ? "pending " : "", (st & CDB_STATUS_BUSY) ? "busy " : "",
           (st & CDB_STATUS_STALE) ? "stale " : "", (st & CDB_STATUS_REQ_LINE) ? "req" : "",
           (unsigned)CDB_STATUS_SERVED(st));
    if (!disc.loaded) {
        printf("No disc loaded.\n");
        return;
    }
    printf("Disc: %d track(s), end LBA %d, game ID %s, region %d, LibCrypt %04X\n", disc.ntracks, disc.end,
           disc.game_id[0] ? disc.game_id : "-", (int)disc.region, disc.libcrypt_mask);
    for (int i = 0; i < disc.ntracks; i++) {
        const track_t *tr = &disc.tracks[i];
        printf("  %2d %s start %6d end %6d index1 %4d file %d offset %u%s\n", i + 1, tr->type ? "data " : "audio",
               tr->start, tr->end, tr->index1, tr->file, (unsigned)tr->offset, tr->pregap ? " pregap" : "");
    }
    printf("Requests %u (cache hits %u, misses %u, stale %u), read errors %u, slowest answer %u us, last LBA %d\n",
           (unsigned)stats.requests, (unsigned)stats.hits, (unsigned)stats.misses, (unsigned)stats.stale,
           (unsigned)stats.read_errors, (unsigned)stats.worst_us, last_request);
}

static bool read_sector_unlocked(int lba, void *buf)
{
    if (!disc.loaded) return false;
    return read_sector(lba, (uint8_t *)buf);
}

// ---------------------------------------------------------------------------------------------
// Locked API: the CD task (cd_image_service) and the console (load, swap, eject, status) share
// the disc state. The lock is recursive; cd_image_service only tries it, so a load in progress
// makes it skip a turn instead of waiting.

static SemaphoreHandle_t cd_lock;

void cd_image_os_init(void)
{
    if (!cd_lock) cd_lock = xSemaphoreCreateRecursiveMutex();
}

static bool lock(TickType_t wait)
{
    return !cd_lock || xSemaphoreTakeRecursive(cd_lock, wait) == pdTRUE;
}

static void unlock(void)
{
    if (cd_lock) xSemaphoreGiveRecursive(cd_lock);
}

bool cd_image_loaded(void)
{
    return loaded_unlocked();   // one flag, read without the lock
}

const char *cd_image_path(void)
{
    return disc.loaded ? disc.path : NULL;
}

void cd_image_eject(void)
{
    lock(portMAX_DELAY);
    eject_unlocked();
    unlock();
}

void cd_image_set_lid(bool open)
{
    lock(portMAX_DELAY);
    set_lid_unlocked(open);
    unlock();
}

bool cd_image_load(const char *filename, bool restart)
{
    lock(portMAX_DELAY);
    bool ok = load_unlocked(filename, restart);
    unlock();
    return ok;
}

void cd_image_service(void)
{
    if (!lock(0)) return;
    service_unlocked();
    unlock();
}

void cd_image_print_status(void)
{
    lock(portMAX_DELAY);
    print_status_unlocked();
    unlock();
}

bool cd_image_read_sector(int lba, void *buf)
{
    lock(portMAX_DELAY);
    bool ok = read_sector_unlocked(lba, buf);
    unlock();
    return ok;
}
