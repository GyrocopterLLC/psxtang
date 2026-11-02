#ifndef _DELAY_UTIL_H_
#define _DELAY_UTIL_H_

unsigned long long rdmcycle(void);
void mcycle_delay(unsigned long long num_cycles);
void usec_delay(unsigned long usecs);

#endif
