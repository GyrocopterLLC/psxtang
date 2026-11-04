#ifndef APB2SDRAM_H_
#define APB2SDRAM_H_
// Driver for apb2sdram: AE350 access to the PSX SDRAM through a pair of 8 word FIFOs.
//
// The hardware moves 1..8 32-bit words per request, at consecutive word addresses. It has no
// byte enables, so every SDRAM write is a whole word; apb2sdram_write_bytes() reads back the
// edge words of an unaligned range to merge them.
//
// SDRAM byte addresses as the PSX core uses them (see memorymux.vhd):
//   0x0000000  main RAM (2 MB, or 8 MB with PSX_CONTROL_CTRL_RAM8MB)
//   0x0800000  BIOS, in 512 KB slots selected by region
//   0x1000000  staging area for an EXE file (2 KB header, then the payload)

#include <stdint.h>
#include <stddef.h>

#define APB2SDRAM_MAX_BURST_WORDS   8u

#define PSX_SDRAM_RAM_BASE          0x00000000UL
#define PSX_SDRAM_BIOS_BASE         0x00800000UL
#define PSX_SDRAM_BIOS_SLOT_SIZE    0x00080000UL
#define PSX_SDRAM_EXE_BASE          0x01000000UL
#define PSX_SDRAM_EXE_PAYLOAD       (PSX_SDRAM_EXE_BASE + 0x800UL)

typedef enum {
    APB2SDRAM_OK            = 0,
    APB2SDRAM_ERR_ARG       = -1,   // bad length or unaligned address
    APB2SDRAM_ERR_TIMEOUT   = -2,   // request did not complete
    APB2SDRAM_ERR_BUSY      = -3,   // a request is still running
    APB2SDRAM_ERR_FIFO      = -4,   // FIFO not in the expected state (left over from an abort)
} apb2sdram_status_t;

// One request of 1..8 words. addr must be word aligned.
apb2sdram_status_t apb2sdram_write_burst(uint32_t addr, const uint32_t *words, unsigned nwords);
apb2sdram_status_t apb2sdram_read_burst(uint32_t addr, uint32_t *words, unsigned nwords);

// Any number of words, split into bursts. addr must be word aligned.
apb2sdram_status_t apb2sdram_write_words(uint32_t addr, const uint32_t *words, size_t nwords);
apb2sdram_status_t apb2sdram_read_words(uint32_t addr, uint32_t *words, size_t nwords);

// Any byte range and buffer alignment (little endian, like the PSX).
apb2sdram_status_t apb2sdram_write_bytes(uint32_t addr, const void *buf, size_t len);
apb2sdram_status_t apb2sdram_read_bytes(uint32_t addr, void *buf, size_t len);

apb2sdram_status_t apb2sdram_write32(uint32_t addr, uint32_t value);
apb2sdram_status_t apb2sdram_read32(uint32_t addr, uint32_t *value);

// True while a read or write request is running.
int apb2sdram_busy(void);

// Stop a running request and empty the read FIFO. Words already in the write FIFO cannot be
// removed from this side; later writes report APB2SDRAM_ERR_FIFO while any are left.
void apb2sdram_abort(void);

#endif
