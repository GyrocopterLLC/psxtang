// host stand-in for the FatFS calls cd_image.c uses ("SD:" maps to $CD_ROOT)
#ifndef FF_SHIM_H
#define FF_SHIM_H
#include <stdio.h>
#include <stdint.h>
typedef unsigned int UINT;
typedef uint32_t DWORD;
typedef uint64_t FSIZE_t;
typedef enum { FR_OK = 0, FR_DISK_ERR, FR_NO_FILE = 4, FR_NOT_ENOUGH_CORE = 17 } FRESULT;
typedef struct { FILE *f; FSIZE_t size, ptr; DWORD *cltbl; } FIL;
#define FA_READ 1
#define CREATE_LINKMAP ((FSIZE_t)0 - 1)
#define f_size(fp) ((fp)->size)
#define f_tell(fp) ((fp)->ptr)
FRESULT f_open(FIL *fp, const char *path, int mode);
FRESULT f_close(FIL *fp);
FRESULT f_read(FIL *fp, void *buf, UINT n, UINT *br);
FRESULT f_lseek(FIL *fp, FSIZE_t ofs);
#endif
