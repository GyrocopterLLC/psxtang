#ifndef RTOS_GLUE_H_
#define RTOS_GLUE_H_

#include <stdint.h>

// Rate of the AE350 machine timer (mtime), measured against the CPU cycle counter, in Hz
// (rounded to 1 kHz). Busy-waits 20 ms; call before the scheduler starts.
uint32_t rtos_measure_timer_hz(void);

// Console "tasks" command: task states, stack high water marks, heap use.
void rtos_print_tasks(void);

#endif
