#ifndef MEDIA_H_
#define MEDIA_H_
// Files on the SD card that the PSX uses: memory card images and the BIOS. Shared by the console
// commands and the OSD menu. File names are on the SD card, with or without the "SD:" prefix.

#include <stdbool.h>

// Mount the SD card if it is not mounted yet (never re-mounts: that would close the CD files).
bool sd_ensure_mounted(void);

// Memory card n (1 or 2): load a 128 KB .mcd image into DDR3 and insert it. The file name is kept,
// so the card can be saved back (memcard_path), also by memcard_autosave().
bool memcard_load(unsigned card, const char* filename);
// Save card n to a file; that file becomes the card's file.
bool memcard_save(unsigned card, const char* filename);
// Save the card if the PSX wrote it, then take it out.
void memcard_eject(unsigned card);
// The card's file ("SD:/..."), NULL when no card is inserted.
const char* memcard_path(unsigned card);
// Write a newly formatted, empty card image (fails if the file exists).
bool memcard_create(const char* filename);
// Call every few tens of ms: saves a card to its file once the PSX wrote it and then left it
// alone for a second.
void memcard_autosave(void);

// Load a BIOS image (512 KB) into SDRAM and restart the PSX with it.
bool bios_load(const char* filename);
// The BIOS file last loaded with bios_load ("SD:/..."), NULL if none.
const char* bios_path(void);

#endif
