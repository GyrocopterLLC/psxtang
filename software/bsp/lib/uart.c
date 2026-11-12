/*
 * ******************************************************************************************
 * File		: uart.c
 * Author	: GowinSemicoductor
 * Chip		: AE350_SOC
 * Function	: UART predefine
 * ******************************************************************************************
 */

// Includes ---------------------------------------------------------------------------------
#include "uart.h"
#include "platform.h"


// Definitions ------------------------------------------------------------------------------

// Define UART1 or UART2 used in printf()
#if UART1_USED_IN_PRINTF
#define	DEV_UART	DEV_UART1	// UART1
#else
#define	DEV_UART	DEV_UART2	// UART2
#endif

// Baud rate computed
#define BAUD_RATE(n)            ((UCLKFREQ + 8 * (n)) / (16 * (n)))

// psxtang: the console normally goes over the UART the BL616 / PC loader uses, through
// apb_console (src/apb_console.sv, APB offset 0x80), which shares it with the loader. Bitstreams
// without it use UART2 as before. Input is taken from both. Define CONSOLE_MIRROR_UART2 to copy
// the output to UART2 too (it is much slower, so printing waits for it).
#define CON_DATA                (*(volatile unsigned int *)0xF8000080UL)
#define CON_STATUS              (*(volatile unsigned int *)0xF8000084UL)
#define CON_STATUS_TX_FULL      0x01u
#define CON_STATUS_RX_READY     0x04u
#define CON_ID                  0xC0E5u
#define CON_DATA_VALID          0x100u

#define SERIAL_LSR_RDR          0x01
#define SERIAL_LSR_THRE         0x20

static int con_present = -1;        // -1: not checked yet

static int apb_console(void)
{
	if (con_present < 0)
		con_present = ((CON_STATUS >> 16) == CON_ID);
	return con_present;
}

static void uart2_putc(int c)
{
	while ((DEV_UART->LSR & SERIAL_LSR_THRE) == 0);
	DEV_UART->THR = c;
}

// A byte is waiting (on either input)
int uart_rx_ready(void)
{
	if (apb_console() && (CON_STATUS & CON_STATUS_RX_READY))
		return 1;
	return (DEV_UART->LSR & SERIAL_LSR_RDR) != 0;
}

// Initializes UART
void uart_init(unsigned int baudrate)
{
	/* Set DLAB to 1 */
	DEV_UART->LCR |= 0x80;

	/* Set DLL for baud rate */
	DEV_UART->DLL = (BAUD_RATE(baudrate) >> 0) & 0xff;
	DEV_UART->DLM = (BAUD_RATE(baudrate) >> 8) & 0xff;

	/* LCR: length 8, no parity, 1 stop bit. */
	DEV_UART->LCR = 0x03;

	/* FCR: enable FIFO, reset TX and RX. */
	DEV_UART->FCR = 0x07;
}

// Input a character by UART
int uart_getc(void)
{
	for (;;) {
		if (apb_console()) {
			unsigned int d = CON_DATA;      // reading takes the byte
			if (d & CON_DATA_VALID)
				return d & 0xff;
		}
		if (DEV_UART->LSR & SERIAL_LSR_RDR)
			return DEV_UART->RBR;
	}
}

// Print a character by UART
void uart_putc(int c)
{
	if (apb_console()) {
		while (CON_STATUS & CON_STATUS_TX_FULL);
		CON_DATA = (unsigned int)c & 0xff;
#ifdef CONSOLE_MIRROR_UART2
		uart2_putc(c);
#endif
	} else {
		uart2_putc(c);
	}
}

// Print a string by UART
int uart_puts(const char *s)
{
	int len = 0;

	while (*s)
	{
		uart_putc(*s);

		if (*s == '\n')
		{
			uart_putc('\r');
		}

		s++;
		len++;
	}

	return len;
}

// Overwrite function for printf()
int outbyte(int c)
{
	uart_putc(c);

	if (c =='\n')
	{
		uart_putc('\r');
	}

	return c;
}
