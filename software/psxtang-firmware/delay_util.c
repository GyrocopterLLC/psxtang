#include "platform.h"
#include "delay_util.h"

unsigned long long rdmcycle(void)
{
#if __riscv_xlen == 32
	do
	{
		unsigned long hi = read_csr(NDS_MCYCLEH);
		unsigned long lo = read_csr(NDS_MCYCLE);

		if (hi == read_csr(NDS_MCYCLEH))
		{
			return ((unsigned long long)hi << 32) | lo;
		}
	} while(1);
#else
	return (unsigned long long)read_csr(NDS_MCYCLE);
#endif
}

void mcycle_delay(unsigned long long num_cycles)
{
    unsigned long long start_cycle = rdmcycle();

    while ((rdmcycle() - start_cycle) < num_cycles);
}

void usec_delay(unsigned long usecs)
{
    const unsigned long CoreClkMHz = (CPUFREQ/MHz);

    unsigned long long cycles = usecs * CoreClkMHz;
    mcycle_delay(cycles);
}
