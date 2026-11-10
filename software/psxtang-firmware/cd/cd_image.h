#ifndef CD_IMAGE_H_
#define CD_IMAGE_H_

// CD images for cd_top, served through the CD bridge (psx_intf.h, src/cd_bridge.vhd).
//
// The AE350 plays MiSTer's HPS role: cd_image_load() parses a .cue (BINARY files, MODE1/2352,
// MODE2/2352 and AUDIO tracks, as Main_MiSTer support/psx/psx.cpp load_cue does), sends the disc
// table and inserts the disc; cd_image_service() then answers cd_top's sector requests. Under
// FreeRTOS the CD task calls it every tick; the functions below share the disc state through a
// lock (cd_image_os_init() creates it, before the scheduler starts).

#include <stdbool.h>
#include <stdint.h>

#define CD_MAX_TRACKS   99

typedef enum {
    CD_REGION_UNKNOWN = 0,
    CD_REGION_JP      = 1,
    CD_REGION_US      = 2,
    CD_REGION_EU      = 3,
} cd_region_t;

// Open a .cue ("SD:" is prefixed), send the disc table and insert the disc. A disc already
// loaded is ejected first. restart: then reset the PSX so the BIOS boots the disc (MiSTer does this
// for a new game); without it the PSX sees a disc change (multi-disc swaps). A PSX held in reset is
// always started. Returns true when the disc is in.
bool cd_image_load(const char *filename, bool restart);

// Create the lock (call once before the tasks start).
void cd_image_os_init(void);

// Take the disc out (cd_top sees no disc) and close the files.
void cd_image_eject(void);

// Lid switch as the PSX sees it (a game asks for the lid to be opened to swap discs).
void cd_image_set_lid(bool open);

// Answer a pending sector request if there is one, otherwise read ahead. Cheap when idle;
// call it as often as possible.
void cd_image_service(void);

// Print the track list, the bridge state and request counters.
void cd_image_print_status(void);

bool cd_image_loaded(void);
// The loaded .cue ("SD:/..."), NULL when there is no disc.
const char *cd_image_path(void);

// Raw 2352 byte sector of the loaded image, as it is sent to cd_top (diagnostics).
bool cd_image_read_sector(int lba, void *buf);

#endif
