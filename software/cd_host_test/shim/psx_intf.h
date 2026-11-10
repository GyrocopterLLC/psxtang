#include <stdint.h>
#define _IO_(x) (x)
// CD image bridge at offset 0x3000 (src/cd_bridge.vhd): the AE350 answers cd_top's sector requests,
// as the HPS does on MiSTer. Request interrupt: PLIC source IRQ_CD_SOURCE (GP2), but the firmware polls.
// 32 bit accesses only. BUFFER is write only.
typedef struct _CDB_RegDef {
    volatile unsigned int BUFFER[768];  // 0x000 sector (588 words) or disc table (MiSTer disk_t)
    volatile unsigned int CTRL;         // 0xC00
    volatile unsigned int STATUS;       // 0xC04
    volatile unsigned int REQ_LBA;      // 0xC08 LBA of the pending request (150 = MSF 00:02:00)
    volatile unsigned int SECTOR;       // 0xC0C write: the buffer holds this LBA, send it
    volatile unsigned int TOC;          // 0xC10 write: send BUFFER[0..n-1] as the disc table
} CDB_RegDef;

extern CDB_RegDef fake_cdb;
#define CDB (&fake_cdb)

#define CDB_CTRL_HAS_CD                 (0x00000001UL)
#define CDB_CTRL_LID_OPEN               (0x00000002UL)
#define CDB_CTRL_FAST_CD                (0x00000004UL)
#define CDB_CTRL_IRQ_EN                 (0x00000010UL)

#define CDB_STATUS_REQ_PENDING          (0x00000001UL)  // request not answered yet
#define CDB_STATUS_BUSY                 (0x00000002UL)  // SECTOR / TOC command running, new ones ignored
#define CDB_STATUS_STALE                (0x00000004UL)  // last SECTOR did not match the request, not sent
#define CDB_STATUS_REQ_LINE             (0x00000008UL)  // cd_hps_req now
#define CDB_STATUS_SERVED(x)            (((x) >> 16) & 0xFFFFUL)

#define CDB_SECTOR_BYTES                (2352UL)
#define CDB_SECTOR_WORDS                (CDB_SECTOR_BYTES / 4UL)
