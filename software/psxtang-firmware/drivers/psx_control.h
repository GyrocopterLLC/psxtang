#ifndef PSX_CONTROL_H_
#define PSX_CONTROL_H_
// Driver for apb_psx_control: reset, pause and boot options of the PSX core, and EXE loading.
//
// The CTRL register comes out of reset as RESET | PAUSE, so the core is held until firmware
// releases it.

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>

// --- core control ---

uint32_t psx_control_get(void);
void psx_control_set_bits(uint32_t bits);
void psx_control_clear_bits(uint32_t bits);

// Hold the core in reset (and paused), as after power up.
void psx_hold(void);
// Release reset and pause: the core boots from the BIOS in SDRAM.
void psx_run(void);
// Pause or resume a running core without resetting it.
void psx_pause(bool pause);

// Boot options. Change them while the core is held in reset.
void psx_set_fastboot(bool enable);
void psx_set_ram8mb(bool enable);

// --- controller ports ---

// port 1 or 2. state: PSX_PAD_PORT_* type bits | PSX_PAD_* pressed buttons (psx_intf.h);
// 0 means nothing plugged in.
void psx_pad_set(unsigned port, uint32_t state);
// Signed stick positions, 0 = centre, -128 = left / up.
void psx_pad_set_analog(unsigned port, int8_t lx, int8_t ly, int8_t rx, int8_t ry);

// --- memory cards ---

// Card n (1 or 2) is visible to the PSX. Load its image to PSX_MEMCARDn_DDR_ADDR first.
void psx_memcard_insert(unsigned card, bool inserted);
// True if the PSX has written card n since the last psx_memcard_clear_written(n).
bool psx_memcard_written(unsigned card);
void psx_memcard_clear_written(unsigned card);

// --- PS-X EXE loading ---

#define PSX_EXE_HEADER_SIZE     0x800u
#define PSX_EXE_DEFAULT_SP      0x801FFFF0UL

typedef struct {
    uint32_t pc;            // initial PC
    uint32_t gp;            // initial GP
    uint32_t load_addr;     // where the payload goes in PSX memory
    uint32_t size;          // payload size in bytes (the file minus the 2 KB header)
    uint32_t sp;            // initial SP and FP, 0 to keep the BIOS value
} psx_exe_info_t;

// Check the "PS-X EXE" magic and read the fields of the first 0x38 (or more) header bytes.
// Returns false if the header is not a PS-X EXE.
bool psx_exe_parse(const uint8_t *header, size_t len, psx_exe_info_t *info);

// Start an EXE that is already in SDRAM at PSX_SDRAM_EXE_BASE (header included, payload at
// PSX_SDRAM_EXE_PAYLOAD). The core must be running: memorymux patches the BIOS shell call,
// copies the payload to info->load_addr and resets the CPU, which then boots into the EXE.
void psx_exe_start(const psx_exe_info_t *info);

#endif
