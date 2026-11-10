// Host run of psxtang-firmware/cd/cd_image.c: FatFS on stdio ("SD:" = $CD_ROOT), the bridge as RAM.
// usage: ours <cue path below CD_ROOT> ; LBAs on stdin ; same output as mister_ref.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "ff.h"
#include "psx_intf.h"
#include "cd_image.h"

CDB_RegDef fake_cdb;
unsigned long long rdmcycle(void) { static unsigned long long t; return t += 1000; }
void usec_delay(unsigned long us) { (void)us; }
uint32_t psx_control_get(void) { return 0; }
void psx_hold(void) {}
void psx_run(void) {}

FRESULT f_open(FIL *fp, const char *path, int mode)
{
    (void)mode;
    char host[1024];
    if (strncmp(path, "SD:", 3)) return FR_NO_FILE;
    snprintf(host, sizeof(host), "%s/%s", getenv("CD_ROOT"), path + 3);
    fp->f = fopen(host, "rb");
    if (!fp->f) return FR_NO_FILE;
    fseek(fp->f, 0, SEEK_END);
    fp->size = (FSIZE_t)ftell(fp->f);
    fseek(fp->f, 0, SEEK_SET);
    fp->ptr = 0;
    fp->cltbl = NULL;
    return FR_OK;
}
FRESULT f_close(FIL *fp) { if (fp->f) fclose(fp->f); fp->f = NULL; return FR_OK; }
FRESULT f_read(FIL *fp, void *buf, UINT n, UINT *br)
{
    *br = (UINT)fread(buf, 1, n, fp->f);
    fp->ptr += *br;
    return FR_OK;
}
FRESULT f_lseek(FIL *fp, FSIZE_t ofs)
{
    if (ofs == CREATE_LINKMAP) return FR_OK;
    fseek(fp->f, (long)ofs, SEEK_SET);
    fp->ptr = ofs;
    return FR_OK;
}

static unsigned long long fnv(const unsigned char *p, int n)
{
    unsigned long long h = 1469598103934665603ull;
    while (n--) { h ^= *p++; h *= 1099511628211ull; }
    return h;
}

int main(int argc, char **argv)
{
    if (!cd_image_load(argv[1], true)) { printf("LOAD FAILED\n"); return 0; }
    // region / LibCrypt are not in MiSTer's reference call (passed as 0): mask them out
    for (int i = 0; i < 400; i++) printf("toc %3d %08x\n", i, i == 3 ? 0u : fake_cdb.BUFFER[i]);
    if (fake_cdb.TOC != 400) printf("TOC command %u\n", fake_cdb.TOC);
    int lba, idle;
    unsigned char sec[CDB_SECTOR_BYTES];
    // "<lba> <idle calls>": request, then let the read-ahead run
    while (scanf("%d %d", &lba, &idle) == 2) {
        fake_cdb.STATUS = CDB_STATUS_REQ_PENDING;
        fake_cdb.REQ_LBA = (unsigned)lba;
        fake_cdb.SECTOR = 0xFFFFFFFF;
        cd_image_service();
        if (fake_cdb.SECTOR != (unsigned)lba) printf("SECTOR command %u for %d\n", fake_cdb.SECTOR, lba);
        for (int i = 0; i < (int)CDB_SECTOR_WORDS; i++) memcpy(sec + 4 * i, (const void *)&fake_cdb.BUFFER[i], 4);
        printf("lba %d %016llx\n", lba, fnv(sec, CDB_SECTOR_BYTES));
        fake_cdb.STATUS = 0;
        while (idle--) cd_image_service();
    }
    cd_image_print_status();
    return 0;
}
