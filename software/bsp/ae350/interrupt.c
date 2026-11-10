/*
 * ******************************************************************************************
 * File		: interrupt.c
 * Author	: GowinSemicoductor
 * Chip		: AE350_SOC
 * Function	: Platform level external interrupt handler
 * ******************************************************************************************
 */

// No Vectored PLIC

// Includes ---------------------------------------------------------------------------------
#include <stdio.h>
#include "platform.h"


// Definitions ------------------------------------------------------------------------------

// Interrupt handler function pointer
typedef void (*isr_func)(void);

// Source being handled by mext_interrupt(), for the default handler's message
static unsigned int current_irq_source;

// Default interrupt handler functions
// Reports each unhandled source once, so a level interrupt nobody clears does not flood the console.
void default_irq_handler(void)
{
	static unsigned long long reported;
	unsigned int source = current_irq_source;

	if ((source >= 64) || !(reported & (1ULL << source)))
	{
		if (source < 64)
		{
			reported |= 1ULL << source;
		}
		printf("Default interrupt handler: source %u (reported once)\r\n", source);
	}
}


// Interrupt handler function declarations
void rtc_period_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));	// RTC period interrupt
void rtc_alarm_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));	// RTC alarm interrupt
void pit_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// PIT interrupt
void usb1_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GP0 interrupt, USB host port 1
void spi_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// SPI interrupt
void i2c_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// I2C interrupt
void gpio_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GPIO interrupt
void uart1_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// UART1 interrupt
void uart2_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// UART2 interrupt
void dma_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// DMA interrupt
void usb2_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GP1 interrupt, USB host port 2
void gp2_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// GP2 interrupt
void gp3_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// GP3 interrupt
void gp4_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// GP4 interrupt
void gp5_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// GP5 interrupt
void gp6_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// GP6 interrupt
void gp7_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// GP7 interrupt
void gp8_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// GP8 interrupt
void gp9_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));			// GP9 interrupt
void gp10_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GP10 interrupt
void gp11_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GP11 interrupt
void gp12_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GP12 interrupt
void gp13_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GP13 interrupt
void gp14_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GP14 interrupt
void gp15_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// GP15 interrupt
void standby_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// SMU2Core standby interrupt
void wakeup_irq_handler(void) __attribute__((weak, alias("default_irq_handler")));		// SMU2Core wake up interrupt


// Interrupt handler functions entry
const isr_func irq_handler[] =
{
	default_irq_handler,		// 0
	rtc_period_irq_handler,		// 1
	rtc_alarm_irq_handler,		// 2
	pit_irq_handler,			// 3
	usb1_irq_handler,			// 4  (EXT_INT[0])
	spi_irq_handler,			// 5
	i2c_irq_handler,			// 6
	gpio_irq_handler,			// 7
	uart1_irq_handler,			// 8
	uart2_irq_handler,			// 9
	dma_irq_handler,			// 10
	usb2_irq_handler,			// 11 (EXT_INT[1])
	gp2_irq_handler,			// 12
	gp3_irq_handler,			// 13
	gp4_irq_handler,			// 14
	gp5_irq_handler,			// 15
	gp6_irq_handler,			// 16
	gp7_irq_handler,			// 17
	gp8_irq_handler,			// 18
	gp9_irq_handler,			// 19
	gp10_irq_handler,			// 20
	gp11_irq_handler,			// 21
	gp12_irq_handler,			// 22
	gp13_irq_handler,			// 23
	gp14_irq_handler,			// 24
	gp15_irq_handler,			// 25
	standby_irq_handler,		// 26
	wakeup_irq_handler,			// 27
	default_irq_handler,		// 28
	default_irq_handler,		// 29
	default_irq_handler,		// 30
	default_irq_handler			// 31
};


// Machine external interrupt handler
void mext_interrupt(unsigned int irq_source)
{
	/* Claim returned nothing: the source went away (e.g. was disabled) after raising MEIP */
	if (irq_source == 0)
	{
		return;
	}

#ifndef USE_FREERTOS
	/* Enable interrupts in general to allow nested (not under FreeRTOS: its trap handler switches
	   to the one interrupt stack on every entry, so a nested interrupt would overwrite it) */
	HAL_MIE_ENABLE();
#endif

	/* Do interrupt handler (sources past the table go to the default handler) */
	current_irq_source = irq_source;
	if (irq_source < (sizeof(irq_handler) / sizeof(irq_handler[0])))
	{
		irq_handler[irq_source]();
	}
	else
	{
		default_irq_handler();
	}

	__nds__plic_complete_interrupt(irq_source);

#ifndef USE_FREERTOS
	/* Disable interrupt in general to restore context */
	HAL_MIE_DISABLE();
#endif
}

#ifdef USE_FREERTOS
/* FreeRTOS trap handler entry for machine external interrupts (portasmHANDLE_INTERRUPT): it passes
   mcause, not the PLIC source, so claim the source here (as trap.c does without FreeRTOS). */
void freertos_ext_interrupt(void)
{
	mext_interrupt(__nds__plic_claim_interrupt());
}
#endif

void irq_source_enable(unsigned int source, unsigned int priority)
{
	HAL_INTERRUPT_SET_LEVEL(source, priority);
	HAL_INTERRUPT_ENABLE(source);
}

void irq_source_disable(unsigned int source)
{
	HAL_INTERRUPT_DISABLE(source);
}

void irq_global_enable(void)
{
	HAL_MEIP_ENABLE();
	HAL_MIE_ENABLE();
}

void irq_global_disable(void)
{
	HAL_MIE_DISABLE();
	HAL_MEIP_DISABLE();
}
