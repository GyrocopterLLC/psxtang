/*
 * ******************************************************************************************
 * File		: ae350.c
 * Author	: GowinSemicoductor
 * Chip		: AE350_SOC
 * Function	: Platform and system initialized, and start up
 * ******************************************************************************************
 */

// Includes ---------------------------------------------------------------------------------
#include "platform.h"
#include "cache.h"


// Declarations -----------------------------------------------------------------------------
extern void reset_vector(void);


// Definitions ------------------------------------------------------------------------------
/* This must be a leaf function, no child function */
void __platform_init (void) __attribute__((naked));
void __platform_init(void)
{
	/* Do your platform low-level initial */

#ifdef CFG_CACHE_ENABLE
	/*
	 * Enable I/D cache with HW pre-fetcher,
	 * D-cache write-around (threshold: 4 cache lines),
	 * and CM (Coherence Manager).
	 */
	/* CSR: control and status register */
	clear_csr(NDS_MCACHE_CTL, (3 << 13));
	set_csr(NDS_MCACHE_CTL, (1 << 19) | (1 << 13) | (1 << 10) | (1 << 9) | (1 << 1) | (1 << 0));

	/* Check if CPU support CM or not. */
	if (read_csr(NDS_MCACHE_CTL) & (1 << 19))
	{
		/* Wait for cache coherence enabling completed */
		while((read_csr(NDS_MCACHE_CTL) & (1 << 20)) == 0);
	}
#endif

	__asm("ret");
}

/* Start up */
void c_startup(void)
{
#define MEMCPY(des, src, n)     __builtin_memcpy ((des), (src), (n))
#define MEMSET(s, c, n)         __builtin_memset ((s), (c), (n))

	/* Data section initialization */
	extern char  _edata, _end;
	unsigned int size;

	/* Start up and execute in ROM/Flash (0x80000000) */
#ifdef CFG_XIP
	extern char __data_lmastart, __data_start;

	/* Copy data section from LMA to VMA */
	size = &_edata - &__data_start;
	MEMCPY(&__data_start, &__data_lmastart, size);
#endif

#ifdef DATA_RESTORE_ADDR
	/*
	 * psxtang: the program runs in place in DDR3, so a CPU-only reset (UART loader) restarts it
	 * with the initialized data as the last run left it. The first start after the image is
	 * loaded saves the data (everything after .fini_array up to _edata) at DATA_RESTORE_ADDR;
	 * later starts copy it back. data_pristine is part of that data: it holds the magic only in
	 * a freshly loaded image.
	 */
	{
		static volatile unsigned int data_pristine = 0x600DDA7Au;
		extern char __fini_array_end;
		struct data_copy { unsigned int magic, size, sum, pad; } *copy = (struct data_copy *)DATA_RESTORE_ADDR;
		char *start = &__fini_array_end;
		unsigned int *words = (unsigned int *)(copy + 1);
		unsigned int sum = 0, i;

		size = &_edata - start;
		if (data_pristine == 0x600DDA7Au)
		{
			MEMCPY(words, start, size);
			for (i = 0; i < size / 4; i++) sum += words[i] ^ i;
			copy->size = size;
			copy->sum = sum;
			copy->magic = 0xDA7AC0B1u;
			ae350_dcache_writeback_range((unsigned long)copy, sizeof(*copy) + size);
		}
		else if ((copy->magic == 0xDA7AC0B1u) && (copy->size == size))
		{
			for (i = 0; i < size / 4; i++) sum += words[i] ^ i;
			if (sum == copy->sum) MEMCPY(start, words, size);
		}
		data_pristine = 0;
	}
#endif

	/* Clear BSS section */
	size = &_end - &_edata;
	MEMSET(&_edata, 0, size);
}

/* Initializes system */
void system_init(void)
{
	/*
	 * Do your system reset handler here
	 */
	/* Reset the CPU reset vector for this program. */
	/* Entry address upon processor reset */
	/* ROM/Flash address: 0x80000000 */
	/* Single core CPU, hart0, 0x50 */
	DEV_SMU->HART0_RESET_VECTOR = (unsigned int)(long)reset_vector;

	/* Enable PLIC features */
	if (read_csr(NDS_MMISC_CTL) & (1 << 1))
	{
		/* External PLIC interrupt is vectored */
		__nds__plic_set_feature(NDS_PLIC_FEATURE_PREEMPT | NDS_PLIC_FEATURE_VECTORED);
	}
	else
	{
		/* External PLIC interrupt is NOT vectored */
		__nds__plic_set_feature(NDS_PLIC_FEATURE_PREEMPT);
	}

	/* Enable misaligned access and non-blocking load */
	set_csr(NDS_MMISC_CTL, (1 << 8) | (1 << 6));
}
