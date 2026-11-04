#include "apb2sdram.h"
#include "psx_intf.h"

// Polls of the status registers before a request is given up. A burst takes well under a
// microsecond; this is several milliseconds of APB reads.
#define APB2SDRAM_POLL_LIMIT    100000u

#define APB2SDRAM_CONTROL_BUSY  (APB2SDRAM_CONTROL_STARTREAD | APB2SDRAM_CONTROL_STARTWRITE)

int apb2sdram_busy(void)
{
    return (APB2SDRAM->CONTROL & APB2SDRAM_CONTROL_BUSY) != 0;
}

static apb2sdram_status_t wait_idle(void)
{
    for (uint32_t i = 0; i < APB2SDRAM_POLL_LIMIT; i++) {
        if (!apb2sdram_busy())
            return APB2SDRAM_OK;
    }
    return APB2SDRAM_ERR_TIMEOUT;
}

apb2sdram_status_t apb2sdram_write_burst(uint32_t addr, const uint32_t *words, unsigned nwords)
{
    if ((nwords == 0) || (nwords > APB2SDRAM_MAX_BURST_WORDS) || (addr & 3u))
        return APB2SDRAM_ERR_ARG;
    if (apb2sdram_busy())
        return APB2SDRAM_ERR_BUSY;
    // anything already queued would be written ahead of our data
    if (APB2SDRAM_FIFO_STATUS_WLEN(APB2SDRAM->FIFO_STATUS) != 0)
        return APB2SDRAM_ERR_FIFO;

    for (unsigned i = 0; i < nwords; i++)
        APB2SDRAM->FIFO = words[i];
    APB2SDRAM->ADDR = addr;
    APB2SDRAM->CONTROL = APB2SDRAM_CONTROL_STARTWRITE | APB2SDRAM_CONTROL_REQ_LEN(nwords - 1u);

    return wait_idle();
}

apb2sdram_status_t apb2sdram_read_burst(uint32_t addr, uint32_t *words, unsigned nwords)
{
    if ((nwords == 0) || (nwords > APB2SDRAM_MAX_BURST_WORDS) || (addr & 3u))
        return APB2SDRAM_ERR_ARG;
    if (apb2sdram_busy())
        return APB2SDRAM_ERR_BUSY;
    if (APB2SDRAM_FIFO_STATUS_RLEN(APB2SDRAM->FIFO_STATUS) != 0)
        return APB2SDRAM_ERR_FIFO;

    APB2SDRAM->ADDR = addr;
    APB2SDRAM->CONTROL = APB2SDRAM_CONTROL_STARTREAD | APB2SDRAM_CONTROL_REQ_LEN(nwords - 1u);

    apb2sdram_status_t res = wait_idle();
    if (res != APB2SDRAM_OK)
        return res;

    // The completion flag and the FIFO count cross from the SDRAM clock separately, so the last
    // word can show up a few cycles after the flag clears. Popping an empty FIFO returns junk.
    uint32_t i = 0;
    while (APB2SDRAM_FIFO_STATUS_RLEN(APB2SDRAM->FIFO_STATUS) < nwords) {
        if (++i >= APB2SDRAM_POLL_LIMIT)
            return APB2SDRAM_ERR_TIMEOUT;
    }

    for (unsigned w = 0; w < nwords; w++)
        words[w] = APB2SDRAM->FIFO;
    return APB2SDRAM_OK;
}

apb2sdram_status_t apb2sdram_write_words(uint32_t addr, const uint32_t *words, size_t nwords)
{
    while (nwords > 0) {
        unsigned n = (nwords > APB2SDRAM_MAX_BURST_WORDS) ? APB2SDRAM_MAX_BURST_WORDS : (unsigned)nwords;
        apb2sdram_status_t res = apb2sdram_write_burst(addr, words, n);
        if (res != APB2SDRAM_OK)
            return res;
        addr += 4u * n;
        words += n;
        nwords -= n;
    }
    return APB2SDRAM_OK;
}

apb2sdram_status_t apb2sdram_read_words(uint32_t addr, uint32_t *words, size_t nwords)
{
    while (nwords > 0) {
        unsigned n = (nwords > APB2SDRAM_MAX_BURST_WORDS) ? APB2SDRAM_MAX_BURST_WORDS : (unsigned)nwords;
        apb2sdram_status_t res = apb2sdram_read_burst(addr, words, n);
        if (res != APB2SDRAM_OK)
            return res;
        addr += 4u * n;
        words += n;
        nwords -= n;
    }
    return APB2SDRAM_OK;
}

static uint32_t get_le32(const uint8_t *p)
{
    return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24);
}

static void put_le32(uint8_t *p, uint32_t v)
{
    p[0] = (uint8_t)v;
    p[1] = (uint8_t)(v >> 8);
    p[2] = (uint8_t)(v >> 16);
    p[3] = (uint8_t)(v >> 24);
}

apb2sdram_status_t apb2sdram_write_bytes(uint32_t addr, const void *buf, size_t len)
{
    const uint8_t *src = (const uint8_t *)buf;
    apb2sdram_status_t res;

    // leading partial word: merge with what is there
    if ((addr & 3u) && (len > 0)) {
        uint32_t base = addr & ~3u;
        uint8_t tmp[4];
        uint32_t w;
        res = apb2sdram_read32(base, &w);
        if (res != APB2SDRAM_OK)
            return res;
        put_le32(tmp, w);
        unsigned off = addr & 3u;
        while ((off < 4u) && (len > 0)) {
            tmp[off++] = *src++;
            len--;
            addr++;
        }
        res = apb2sdram_write32(base, get_le32(tmp));
        if (res != APB2SDRAM_OK)
            return res;
    }

    // whole words, a burst at a time (the source buffer may be unaligned)
    while (len >= 4u) {
        uint32_t words[APB2SDRAM_MAX_BURST_WORDS];
        unsigned n = 0;
        while ((n < APB2SDRAM_MAX_BURST_WORDS) && (len >= 4u)) {
            words[n++] = get_le32(src);
            src += 4;
            len -= 4u;
        }
        res = apb2sdram_write_burst(addr, words, n);
        if (res != APB2SDRAM_OK)
            return res;
        addr += 4u * n;
    }

    // trailing partial word
    if (len > 0) {
        uint8_t tmp[4];
        uint32_t w;
        res = apb2sdram_read32(addr, &w);
        if (res != APB2SDRAM_OK)
            return res;
        put_le32(tmp, w);
        for (unsigned i = 0; i < len; i++)
            tmp[i] = src[i];
        res = apb2sdram_write32(addr, get_le32(tmp));
        if (res != APB2SDRAM_OK)
            return res;
    }
    return APB2SDRAM_OK;
}

apb2sdram_status_t apb2sdram_read_bytes(uint32_t addr, void *buf, size_t len)
{
    uint8_t *dst = (uint8_t *)buf;
    uint32_t base = addr & ~3u;
    unsigned skip = addr & 3u;

    while (len > 0) {
        uint32_t words[APB2SDRAM_MAX_BURST_WORDS];
        size_t span = skip + len;
        size_t nwords = (span + 3u) / 4u;
        unsigned n = (nwords > APB2SDRAM_MAX_BURST_WORDS) ? APB2SDRAM_MAX_BURST_WORDS : (unsigned)nwords;

        apb2sdram_status_t res = apb2sdram_read_burst(base, words, n);
        if (res != APB2SDRAM_OK)
            return res;

        for (unsigned w = 0; (w < n) && (len > 0); w++) {
            uint8_t tmp[4];
            put_le32(tmp, words[w]);
            for (unsigned b = skip; (b < 4u) && (len > 0); b++) {
                *dst++ = tmp[b];
                len--;
            }
            skip = 0;
        }
        base += 4u * n;
    }
    return APB2SDRAM_OK;
}

apb2sdram_status_t apb2sdram_write32(uint32_t addr, uint32_t value)
{
    return apb2sdram_write_burst(addr, &value, 1);
}

apb2sdram_status_t apb2sdram_read32(uint32_t addr, uint32_t *value)
{
    return apb2sdram_read_burst(addr, value, 1);
}

void apb2sdram_abort(void)
{
    APB2SDRAM->CONTROL = APB2SDRAM_CONTROL_ABORT;
    (void)wait_idle();

    // words read before the abort would otherwise be returned by the next read
    for (uint32_t i = 0; i < APB2SDRAM_MAX_BURST_WORDS * 2u; i++) {
        if (APB2SDRAM_FIFO_STATUS_RLEN(APB2SDRAM->FIFO_STATUS) == 0)
            break;
        (void)APB2SDRAM->FIFO;
    }
}
