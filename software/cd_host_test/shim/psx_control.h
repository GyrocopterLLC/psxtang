#include <stdint.h>
#define PSX_CONTROL_CTRL_RESET (0x00000001UL)
uint32_t psx_control_get(void);
void psx_hold(void);
void psx_run(void);
