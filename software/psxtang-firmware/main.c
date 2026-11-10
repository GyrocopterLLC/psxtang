/*
 * ******************************************************************************************
 * File		: demo_led.c
 * Author	: GowinSemicoductor
 * Chip		: AE350_SOC
 * Function	: Waterfall led demo
 * ******************************************************************************************
 */

/*
 ********************************************************************************************
 * This example program shows the usage of the GPIO interface.
 * It demonstrates the waterfall led.
 *
 * Scenario:
 *
 * After initialized, the demo program will set GPIO direction to output for waterfall led.
 * The waterfall led is lighted each led, the UART output lighted led.
 *
 * Note: Only GPIO pin as output, there is no GPIO pin as input interrupt event, callback
 * function has no event to be handled.
 ********************************************************************************************
* */

// Includes ---------------------------------------------------------------------------------



// *********** Includes *********** //
#include "Driver_GPIO.h"
#include "fatfs/ff.h"
#include "uart.h"
#include "platform.h"
#include "delay.h"
#include "config.h"
#include "cache.h"
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <stdbool.h>
#include <stdint.h>
#include "ff.h"
#include "diskio.h"
#include "apb2sdram.h"
#include "psx_control.h"
#include "psx_intf.h"
#include "usb_app.h"
#include "cd_image.h"
#include "delay_util.h"
#include "FreeRTOS.h"
#include "task.h"
#include "rtos_glue.h"
#include "osd.h"

typedef enum {
	ASZ_None = '\0',
	ASZ_Byte = 'b',
	ASZ_Half = 'h',
	ASZ_Word = 'w'
} tAccessSize;

tAccessSize access_size;

volatile int exception;

FATFS fs;

uint8_t temp_block[512];

// ********** Definitions ********* //

#define SDRAMSIZE               (64u*1024u*1024u) // 64MB SDRAM

extern AE350_DRIVER_GPIO Driver_GPIO;		// GPIO

#define GPIO_LED_USED_MASK		0x7			// GPIO pins output as LED
#define NUM_LED					3			// LED number


void gpio_callback(uint32_t event);
int uart_scan(char* buffer, int max_size, bool echo);
void test_memory(uint32_t address);
//void test_sdram(uint32_t start_address, uint32_t size);
void set_memory(uint32_t address, int data, uint32_t num);
void read_memory(uint32_t address);
void setup_access(void);
void write_memory(uint32_t address, uint32_t data);

void filedump(FIL* fp, uint32_t startaddr);
void savefile(FIL* fp, uint32_t startaddress, uint32_t filen);
void savesdram(FIL* fp, uint32_t startaddress, uint32_t filen);
void hexdump(uint32_t address);
void sdramdump(uint32_t address);
void aux_print_hex_byte(uint8_t byte);
uint64_t hexstr2uint64(char *buffer, unsigned int length);

void store_unsigned_word(uint32_t address, uint32_t val);
void store_unsigned_half(uint32_t address, uint16_t val);
void store_unsigned_byte(uint32_t address, uint8_t val);

uint32_t load_unsigned_word(uint32_t address);
uint16_t load_unsigned_half(uint32_t address);
uint8_t load_unsigned_byte(uint32_t address);

/*
void sdram_write(uint32_t addr, uint32_t size, uint8_t* data);
void sdram_read(uint32_t addr, uint32_t size, uint8_t* data);
*/
void patchbios(uint32_t initial_pc, uint32_t initial_sp);
void patchkernel(uint32_t initial_pc);
void psxinit(void);

int mkdir_p_vramdumps(); // create a folder, skip if exists
int mkdir_p_sdramdumps(); // create a folder, skip if exists

void usb_host_console(void);
void osd_console(const char* arg, const char* line);
void load_exe(const char* filename);
void memcard_load(unsigned card, const char* filename);
void memcard_save(unsigned card, const char* filename);
void background_tasks(void);
bool console_rx_ready(void);
const char* line_arg(const char* line, int n);
void cd_check_ram(int lba);
void psx_cdtest_log(void);
void ddr_debug_print(void);
void fb_debug_print(bool clear);
void ddr_test(unsigned passes);
uint32_t hcd_psxtang_lost_starts(uint8_t p);

// GPIO callback event
void gpio_callback(uint32_t event)
{
	switch (event)
	{
		// Don't have GPIO pins as interrupt event
		default:
			break;
	}
}

// simplified scanf
int uart_scan(char* buffer, int max_size, bool echo) {
	char c = 0;
	int length = 0;
	while(true) {
		// wait for input without using the CPU (the CD and USB tasks run meanwhile)
		while (!console_rx_ready()) vTaskDelay(1);
		c = uart_getc();
		if (c == '\b') { // backspace
			if(length != 0) {
				if (true == echo) {
					uart_puts("\b \b"); // delete last char in console
				}
				buffer--;
				length--;
			}
		}
		else if ((c == '\r') || (c == '\n')) { // enter
			break;
		}
		else if ((c >= ' ' ) && (c <= '~') && (length < (max_size-1))) {
			if (true == echo) {
				uart_putc(c);
			}
			*buffer++ = c;
			length++;
		}
	}
	*buffer = '\0'; // terminate string

	return length;
}

// Application entry function
/*
int demo_led(void)
{
	AE350_DRIVER_GPIO *GPIO_Dri = &Driver_GPIO;
	uint8_t num = 0;
	uint32_t led_pin = 0;	// This led

	long begin_time = 0;
	long end_time = 0;
	long use_time = 0;

	// Initializes UART
	uart_init(38400);		// Baud rate is 38400

	printf("\r\nIt's a Waterfall Led demo.\r\n\r\n");

	// Initializes GPIO
	GPIO_Dri->Initialize(gpio_callback);

	// Set GPIO direction (GPIO pins as led: output)
	GPIO_Dri->SetDir(GPIO_LED_USED_MASK, AE350_GPIO_DIR_OUTPUT);

	// Waterfall led
	while(1)
	{
		begin_time = time();

#ifdef CFG_CACHE_ENABLE
		simple_delay(10000);
#else
		simple_delay(100);
#endif

		// This led
		led_pin = 0x1 << (num++);

		// Other leds are off
		GPIO_Dri->Write(~led_pin, 0);

		// This led is on
		GPIO_Dri->Write(led_pin, 1);

		end_time = time();

		use_time = end_time - begin_time;

		printf("led[%d] is on %d.\r\n", num, (int)use_time);

		if(num == NUM_LED)
		{
			num = 0;
			printf("\r\n");
		}
	}

	return 0;
}
*/

// FreeRTOS tasks (priorities: higher number runs first; idle is 0)
#define CD_TASK_PRIO        4   // answers cd_top's sector requests within a tick
#define USB_TASK_PRIO       3   // USB host stack, 1 ms polling plus the controllers' interrupts
#define CONSOLE_TASK_PRIO   1   // UART command line; busy loops in commands only delay this task

#define CD_TASK_STACK       (4 * 1024)      // words
#define USB_TASK_STACK      (4 * 1024)
#define CONSOLE_TASK_STACK  (16 * 1024)

static void cd_task(void* arg)
{
    (void)arg;
    for (;;) {
        cd_image_service();
        vTaskDelay(1);
    }
}

static void usb_task(void* arg)
{
    (void)arg;
    if (!usb_app_init()) {
        printf("USB host stack failed to start.\n");
        vTaskDelete(NULL);
    }
    for (;;) {
        usb_app_task();
        vTaskDelay(1);
    }
}

static void console_task(void* arg)
{
	char buffer[256];
	char line[256];       // unsplit copy, for file names with spaces (see line_arg)
	char strtok_delimiter[] = " ";
	int length = 0;

	(void)arg;
	for(;;) {
		printf("BUS_EXPLORER:> ");
		length = uart_scan(buffer, sizeof(buffer), 1);
		printf("\n");
		if(!length) continue; // nothing to be done
		strcpy(line, buffer);

		char* command;
		char* arg0;
		char* arg1;
		char* arg2;

		command = strtok(buffer, strtok_delimiter);
		arg0 = strtok(NULL, strtok_delimiter);
		arg1 = strtok(NULL, strtok_delimiter);
		arg2 = strtok(NULL, strtok_delimiter);
		// decode input and execute command
    	if ((!strcmp(command, "help")) || (command == NULL)) {
      		printf(
			"Available commands:\n"
			" help                         - show this text\n"
			" setup                        - configure memory access width (byte,half,word)\n"
			" test [address]               - test memory interface at [address]\n"
			" set [address] [value] [num]  - write [value] [num] times to memory starting at [address]\n"
			" read [address]               - read data from [address]\n"
			" write [address] [value]      - write [value] to [address]\n"
			" dump [address]               - hex dump bytes + ASCII starting at [address]\n"
			" sync                         - synchronize with main memory\n"
			" usbhost                      - USB host status (the stack always runs in the background)\n"
			" tasks                        - FreeRTOS tasks: state, free stack, heap use\n"
			" osd [on|off|clear|demo|print <row> <text>]  - on-screen display test\n"
			" loadexe [file]               - load a PS-X EXE from the SD card and boot it\n"
			" mcload [1|2] [file]          - load a 128 KB .mcd memory card image and insert it\n"
			" mcsave [1|2] [file]          - save memory card 1 or 2 to a file on the SD card\n"
			" cdload [file.cue]            - insert a CD image (.cue with BINARY tracks) and restart the PSX\n"
			" cdswap [file.cue]            - change the disc without a restart (multi-disc games)\n"
			" cdeject                      - take the CD out\n"
			" cdlid [open|close]           - open or close the CD lid (disc swaps)\n"
			" cdstat                       - show the CD tracks and sector request counters\n"
			" cdcheck [lba]                - look for a disc sector (default 154) in PSX RAM\n"
			" psxlog                       - print the log of cdtest.exe (PSX RAM 0x120000)\n"
			" ddrdbg                       - show the PSX DDR3 path state (run it 2-3 times when frozen)\n"
			" fbdbg [clear]                - HDMI frame buffer: glitched lines, DDR3 read / write waits\n"
			" ddrtest [passes]             - check DDR3 data: write and read back 1 MB at 07000000\n"
			"\n"
			"NOTE: [address], [num] and [value] are 32-bit hexadecimal numbers without prefix.\n"
			"      If less than 8 hex chars are entered the remaining MSBs are filled with zeros.\n"
			"\n"
			"Examples:\n"
			" write 80000020 feedcafe\n"
			" read 00000460\n"
			" set 80000100 deadc0de 100\n\n"
		);
		}

        else if (!strcmp(command, "sdinit")) {
        DRESULT res = disk_initialize(0);
        if (res == RES_OK) printf("disk initialized.\n");
        else {
            printf("Error initializing SD. Code: %d\n",res);
        }
        }

        else if (!strcmp(command, "sdread")) {
        if (arg0 == NULL) {
    			  printf("Insufficient arguments.\n");
    			  printf("sdread [blocknum]\n");
        } else {
            uint32_t blocknum = (uint32_t)hexstr2uint64(arg0, 8);
            DRESULT res = disk_read(0, (BYTE*)&temp_block, (LBA_t)blocknum, 1);
            if (res == RES_OK) {
            printf("Results written to local memory: 0x%08X\n", (int)(&temp_block));
            }
            else {
            printf("Error reading: %d\n", res);
            }
        }
        }

        else if (!strcmp(command, "sdclear")) {
        // clear errors on sd
        volatile uint32_t* sd_cmd = (uint32_t*)(0xE8000000ul);
        *sd_cmd = 0x00008080;
        }

        else if (!strcmp(command, "sdcmd")) {
        volatile uint32_t* sd_cmd = (uint32_t*)(0xE8000000ul);
        volatile uint32_t* sd_arg = (uint32_t*)(0xE8000004ul);
        if ((arg0 == NULL) || (arg1 == NULL) || (arg2 == NULL)) {
    			  printf("Insufficient arguments.\n");
    			  printf("sdcmd [cmdnum] [arg] [resptype]\n");
    		  } else {
            uint32_t cmdnum =(uint32_t)hexstr2uint64(arg0, 8);
            uint32_t arg =(uint32_t)hexstr2uint64(arg1, 8);
            uint32_t resptype =(uint32_t)hexstr2uint64(arg2, 8);
            if (resptype > 3) {
            printf("Resp type must be 0 (none), 1 (R1), 2 (R2), or 3 (R1b)\n");
            } else {
            *sd_arg = arg;
            *sd_cmd = 0x40 | cmdnum | (resptype << 8);
            }
        }
        }

        else if (!strcmp(command, "fmount")) {
        unsigned int retries = 10;
        FRESULT fres = FR_DISK_ERR;
        while ((fres != FR_OK) && (retries > 0) ) {
            printf("Mounting sd card...\n");
            fres = f_mount(&fs, "SD:", 1);
            if(fres == FR_OK) {
            printf("sd card mount ok.\n");
            } else {
            printf("sd card mount error: %d\n", ((int)fres));
            disk_forget(0, 1); // start the card over on the next try
            }
            retries--;
        }
        }

        else if(!strcmp(command, "fmkfs")) {
        printf("Formatting sd card...\n");
        BYTE work[FF_MAX_SS];
        FRESULT fres;
        fres = f_mkfs("SD:", NULL, &work, sizeof(work));
        if(fres==FR_OK) {
            printf("sd card formatted with default settings.\n");
        } else {
            printf("sd card format error: %d\n", ((int)fres));
        }
        }

        else if(!strcmp(command, "fmkfile")) {
        printf("creating simple file...\n");
        FRESULT fres;
        FIL fil;
        fres = f_open(&fil, "sd:new_file_woohoo.txt", FA_OPEN_ALWAYS|FA_WRITE|FA_READ);
        if(fres==FR_OK) {
            printf("File open succeeded.\n");

            char* buff = "Some stuff in the file.\r\n";
            UINT bw;
            fres = f_write(&fil, buff, 25, &bw);
            if(fres == FR_OK) {
            printf("File write succeeded. Wrote %d bytes.\n", (int)bw);
            } else {
            printf("File write failed with error: %d\n", (int)fres);
            }
            fres = f_close(&fil);
            if (fres == FR_OK) {
            printf("File close succeeded.\n");
            } else {
            printf("File close failed with error: %d\n", (int)fres);

            }
        } else {
            printf("File open error: %d\n", ((int)fres));
        }
        }

        else if(!strcmp(command, "fdir")) {
        FRESULT fres;
        FILINFO fno;
        int nfile, ndir;
        DIR dir;
        char dirpath[64] = "SD:";

        // optional subdirectory
        if (arg0 != NULL) {
            strncat(dirpath, arg0, 64 - strlen(dirpath) - 1);
        }

        fres = f_opendir(&dir, dirpath);
        if (fres == FR_OK) {
            nfile = ndir = 0;
            for(;;) {
            fres = f_readdir(&dir, &fno);
            if (fno.fname[0] == 0) break;
            if(fno.fattrib & AM_DIR) {
                printf("   <DIR>   %s\n", fno.fname);
                ndir++;
            } else {
                printf("%10u: %s\n", (int)fno.fsize, fno.fname);
                nfile++;
            }
            }
            f_closedir(&dir);
            printf("%d dirs, %d files.\n", ndir, nfile);
        } else { printf("Failed to open \"SD:\". (%u)\n", fres); }
        }

		else if (!strcmp(command, "setup")) {
			setup_access();
		}

		else if (!strcmp(command, "test")) {
		if (arg0 == NULL) {
			printf("Insufficient arguments.\n");
			printf("test [address]\n");
		}
		else {
			test_memory((uint32_t)hexstr2uint64(arg0, 8));
		}
		}

		else if (!strcmp(command, "set")) {
		if ((arg0 == NULL) || (arg1 == NULL) || (arg2 == NULL)) {
			printf("Insufficient arguments.\n");
			printf("set [address] [value] [num]\n");
		}
		else {
			set_memory((uint32_t)hexstr2uint64(arg0, 8),
					(uint32_t)hexstr2uint64(arg1, 8),
					(uint32_t)hexstr2uint64(arg2, 8));
		}
		}

		else if (!strcmp(command, "read")) {
		if (arg0 == NULL) {
			printf("Insufficient arguments.\n");
			printf("read [address]\n");
		}
		else {
			read_memory((uint32_t)hexstr2uint64(arg0, 8));
		}
		}

		else if (!strcmp(command, "write")) {
		if ((arg0 == NULL) || (arg1 == NULL)) {
			printf("Insufficient arguments.\n");
			printf("write [address] [value]\n");
		}
		else {
			write_memory((uint32_t)hexstr2uint64(arg0, 8),
						(uint32_t)hexstr2uint64(arg1, 8));
		}
		}

		else if (!strcmp(command, "dump")) {
		if (arg0 == NULL) {
			printf("Insufficient arguments.\n");
			printf("dump [address]\n");
		}
		else {
			hexdump((uint32_t)hexstr2uint64(arg0, 8));
		}
		}

		else if (!strcmp(command, "sync")) {
			printf("Synchronizing... ");
			asm volatile ("fence");
			asm volatile ("fence.i");
			asm volatile ("fence");
			printf("ok\n");
		}

        else if (!strcmp(command, "loadbios")) {
        printf("Loading a stub bios program...");
        volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
        volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
        volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

        *sdram_fifo = 0x31080000; // ANDI $t0, $t0, 0x0
        *sdram_fifo = 0x0; // nop (SLL $zero $zero 0x0)
        *sdram_fifo = 0x01000008; // JR $t0
        *sdram_fifo = 0x0;

        *sdram_addr = 0x00800000;
        *sdram_ctrl = 0x32; // write 4 words
        printf(" done. PSX cpu will jump to 0x0\n");
        }

        else if (!strcmp(command, "loadbiosnocache")) {
        printf("Loading a stub bios program...");
        volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
        volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
        volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

        *sdram_fifo = 0x31080000; // ANDI $t0, $t0, 0x0
        *sdram_fifo = 0x3C08A000; // LUI $t0, 0xA0000
        *sdram_fifo = 0x01000008; // JR $t0
        *sdram_fifo = 0x0;

        *sdram_addr = 0x00800000;
        *sdram_ctrl = 0x32; // write 4 words
        printf(" done. PSX cpu will jump to 0xA0000000\n");
        }

        else if (!strcmp(command, "loadbiosinval")) {
        // invalidate cache
        printf("Loading a stub bios program with cache invalidation...");
        volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
        volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
        volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

        // set BCC to 0x804
        *sdram_fifo = 0x24090804;// addiu t1, zero, 0x804
        *sdram_fifo = 0x3C01FFFE;// lui at, 0xFFFE
        *sdram_fifo = 0xAC290130;// sw t1, 0x130(at)

        // save current COP0_SR
        *sdram_fifo = 0x40086000;// mfc0 t0, SR
        // set COP0_SR isolate cache bit
        *sdram_fifo = 0x3C0C0001;// lui t4, 0x0001
        *sdram_fifo = 0x408C6000;// mtc0 t4, SR

        // we're now in no man's land
        *sdram_fifo = 0x00000000;// nop (sll zero, zero, 0)
        *sdram_fifo = 0x00000000;// nop

        *sdram_addr = 0x00800000;
        *sdram_ctrl = 0x72; // write 8 words
        while(((*sdram_ctrl) & 0x2) != 0); // wait to finish the write
        *sdram_addr = (*sdram_addr) + (8*4);

        *sdram_fifo = 0x240A0000;// addiu t2, zero, 0
        *sdram_fifo = 0x240B0F80;// addiu t3, zero, 0xF80
        *sdram_fifo = 0xAD400000;// sw zero, 0x0(t2)
        *sdram_fifo = 0x154BFFFE;// bne t2, t3, -2
        *sdram_fifo = 0x214A0010;// addi t2, t2, 0x10

        // return SR to sanity
        *sdram_fifo = 0x40806000;// mtc0 zero, SR


        *sdram_ctrl = 0x52; // write 6 words
        while(((*sdram_ctrl) & 0x2) != 0); // wait to finish the write
        *sdram_addr = (*sdram_addr) + (6*4);

        // set BCC to default value 0x1E988 (RAM + DS + IBLKSZ + IS1 + RDPRI + NOPAD + BGNT + LDSCH)
        *sdram_fifo = 0x3C01FFFE;// lui t1, 0x0001
        *sdram_fifo = 0x3529E988;// ori t1, t1, 0xE988
        *sdram_fifo = 0x3C01FFFE;// lui at, 0xFFFE
        *sdram_fifo = 0xAC290130;// sw t1, 0x130(at)

        // reset to the saved COP0_SR
        *sdram_fifo = 0x40886000;// mtc0 t0, SR

        *sdram_ctrl = 0x42; // write 5 words
        while(((*sdram_ctrl) & 0x2) != 0); // wait to finish the write
        *sdram_addr = (*sdram_addr) + (5*4);

        *sdram_fifo = 0x31080000;// andi t0, t0, 0
        *sdram_fifo = 0x00000000;// nop
        *sdram_fifo = 0x01000008;// jr t0
        *sdram_fifo = 0x00000000;// nop


        *sdram_ctrl = 0x32; // write 4 words
        while(((*sdram_ctrl) & 0x2) != 0); // wait to finish the write
        // *sdram_addr = (*sdram_addr) + (5*4);
        printf(" done. PSX cpu will invalidate cache and jump to 0x00000000\n");


        }

        else if (!strcmp(command, "loadprgm")) {
        printf("Loading a stub main program...");
        volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
        volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
        volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

        // some random crap
        *sdram_fifo = 0x00002825; // move a1, zero
        *sdram_fifo = 0x26041124; // addiu a0, s0, 4388
        *sdram_fifo = 0x0; // nop
        *sdram_fifo = 0x00409025; // move s2, v0

        // branch backwards
        *sdram_fifo = 0x00004025; // move t0, zero
        *sdram_fifo = 0x1100FFFA; // beq t0, zero, -6
        *sdram_fifo = 0x0;
        *sdram_fifo = 0x0;

        *sdram_addr = 0x0;
        *sdram_ctrl = 0x72; // write 8 words
        printf(" done. PSX cpu will loop endlessly\n");
        }

        else if (!strcmp(command, "dumpsdram")) {
            if (arg0 == NULL) {
            printf("Insufficient arguments.\n");
            printf("dump [address]\n");
        }
        else {
            sdramdump((uint32_t)hexstr2uint64(arg0, 8));
        }
        }

        else if (!strcmp(command, "dumpfile")) {
            if ((arg0 == NULL) || (arg1 == NULL)) {
                printf("Insufficient arguments. Usage:\ndumpfile <filename> <start address hex>\n");
            } else {
                // load file from sd card
                char filepath[256] = "SD:";
                strcat(filepath, arg0);
                uint32_t startaddr = (uint32_t)hexstr2uint64(arg1, 8);
                FIL fp;
                FRESULT fres;
                fres = f_open(&fp, filepath, FA_READ);
                if(fres != FR_OK) {
                    printf("File failed to open\n");
                } else {
                    uint32_t filelen = f_size(&fp);
                    if (startaddr >= filelen) {
                        printf("Start address beyond length of file. File length = %d, start address = %d\n", (int) filelen, (int) startaddr);
                    } else {
                        filedump(&fp, startaddr);
                    }
                }
            }
        }

        else if (!strcmp(command, "dumpvram")) {
            if (arg0 == NULL) {
                printf("Insufficient arguments.\n");
			    printf("dumpvram [file_identifier]\n");
            } else {
                // Need to invalidate DDR cache for the VRAM region (0x0800.0000 through 0x0810.0000, total of 1MB)
                // Just invalidate the data cache, don't write back. We don't want any random junk in our data cache
                // to end up in PSX's VRAM.
                ae350_dcache_invalidate_range(0x08000000, 0x100000);

                // Check if vram dump folder exists
                int res = mkdir_p_vramdumps();
                if (res == 0) {
                    // create file, dump vram into it
                    char filepath[64] = "SD:/vramdumps/vramdump_";
                    strncat(filepath, arg0, 64-strlen(filepath)-1);
                    strncat(filepath, ".bin", 64-strlen(filepath)-1);
                    FIL fp;
                    FRESULT fres;
                    fres = f_open(&fp, filepath, FA_CREATE_ALWAYS | FA_WRITE);
                    if(fres != FR_OK) {
                        printf("File failed to open\n");
                    } else {
                        savefile(&fp, 0x08000000, 0x100000);
                    }
                }
            }
        }

        else if (!strcmp(command, "sdram2file")) {
            if( (arg0 == NULL ) || (arg1 == NULL ) || (arg2 == NULL ) ){
                printf("Insufficient arguments.\n");
			    printf("sdram2file [file_identifier] [start address] [length]\n");
            } else {
                uint32_t startaddr = (uint32_t)hexstr2uint64(arg1, 8);
                uint32_t filelen = (uint32_t)hexstr2uint64(arg2, 8);

                // Check if sdram dump folder exists
                int res = mkdir_p_sdramdumps();
                if (res == 0) {
                    // create file, dump vram into it
                    char filepath[64] = "SD:/sdramdumps/sdramdump_";
                    strncat(filepath, arg0, 64-strlen(filepath)-1);
                    strncat(filepath, ".bin", 64-strlen(filepath)-1);
                    FIL fp;
                    FRESULT fres;
                    fres = f_open(&fp, filepath, FA_CREATE_ALWAYS | FA_WRITE);
                    if(fres != FR_OK) {
                        printf("File failed to open\n");
                    } else {
                        savesdram(&fp, startaddr, filelen);
                    }
                }
            }
        }

		else if(!strcmp(command, "pg")) { // mnemonic for Psx Go
                    volatile uint32_t* psx_ctrl = (uint32_t*)(0xF8000020);

                    *psx_ctrl = 0x00;
                }

		else if(!strcmp(command, "ps")) { // mnemonic for Psx Stop
            volatile uint32_t* psx_ctrl = (uint32_t*)(0xF8000020);

            *psx_ctrl = 0x03;
        }

		else if(!strcmp(command, "pp")) { // mnemonic for Psx Pause
            volatile uint32_t* psx_ctrl = (uint32_t*)(0xF8000020);

            *psx_ctrl = 0x02;
        }

        else if(!strcmp(command, "patchbios")) {
            if((arg0 == NULL) || (arg1 == NULL)) {
                printf("Insufficient arguments. Usage:\npatchbios <initial pc hex> <initial sp/fp hex>\n");
            } else {
                uint32_t initial_pc = (uint32_t)hexstr2uint64(arg0, 8);
                uint32_t initial_sp = (uint32_t)hexstr2uint64(arg1, 8);
                patchbios(initial_pc, initial_sp);
            }
        }

		else if(!strcmp(command, "patchkernel")) {
            if(arg0 == NULL) {
                printf("Insufficient arguments. Usage:\npatchkernel <initial pc hex>\n");
            } else {
                uint32_t initial_pc = (uint32_t)hexstr2uint64(arg0, 8);
                patchkernel(initial_pc);
            }
        }

        else if (!strcmp(command, "loadfile")) {
        volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
        volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
        volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

        if ((arg0 == NULL) || (arg1 == NULL)) {
            printf("Insufficient arguments. Usage:\nloadfile <filename> <start address hex>\n");
        } else {
            // load file from sd card
            char filepath[256] = "SD:";
            strcat(filepath, arg0);
            uint32_t loadaddr = (uint32_t)hexstr2uint64(arg1, 8);

            printf("Loading file %s to address 0x%08X...\n", filepath, (unsigned int)loadaddr);
            FIL fp;
            FRESULT fres;
            fres = f_open(&fp, filepath, FA_READ);
            if(fres != FR_OK) {
            printf("File failed to open\n");
            } else {
            uint32_t filelen = f_size(&fp);

            uint32_t file_i = 0;
            BYTE buffer[128]; // does not need to be very big, writing to SDRAM has a max of 8 word FIFO
            UINT bytes_read, bytes_to_read;
            while (file_i < filelen) {
                bytes_to_read = (filelen - file_i) > 128 ? 128 : (filelen - file_i);
                fres = f_read(&fp, buffer, bytes_to_read, &bytes_read);
                if(fres != FR_OK)
                {
                printf("Error during file read\n");
                break;
                } else {
                uint8_t sdram_fifo_stat = 0;
                uint32_t sdram_address = loadaddr + file_i;
                for (uint32_t sdram_i = 0; sdram_i < bytes_read; sdram_i += 4) {
                    uint32_t new_word = ((uint32_t)(buffer[sdram_i]))
                                    + (((uint32_t)(buffer[sdram_i + 1])) << 8)
                                    + (((uint32_t)(buffer[sdram_i + 2])) << 16)
                                    + (((uint32_t)(buffer[sdram_i + 3])) << 24);
                    *sdram_fifo = new_word;
                    sdram_fifo_stat++;
                    if(sdram_fifo_stat == 8) {
                    *sdram_addr = sdram_address;
                    *sdram_ctrl = 0x72; // write 8 words
                    while (((*sdram_ctrl) & 0x02) != 0) /* sit and spin */;
                    sdram_fifo_stat = 0;
                    sdram_address += (8*4);
                    }
                }
                if(sdram_fifo_stat != 0) {
                    *sdram_addr = sdram_address;
                    *sdram_ctrl = 0x02 + ((sdram_fifo_stat-1)<<4);
                    while (((*sdram_ctrl) & 0x02) != 0) /* sit and spin */;
                }
                }
                file_i += bytes_read;
            }
            printf("Completed file load\n");
            }
        }
        }
        else if (!strcmp(command, "cmpfile")) {
            volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
            volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
            volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);
            if ((arg0 == NULL) || (arg1 == NULL)) {
                printf("Insufficient arguments. Usage:\ncmpfile <filename> <start address hex>\n");
            } else {
                // load file from sd card
                char filepath[256] = "SD:";
                strcat(filepath, arg0);
                uint32_t sdrambeginaddr = (uint32_t)hexstr2uint64(arg1, 8);
                FIL fp;
                FRESULT fres;
                fres = f_open(&fp, filepath, FA_READ);
                if(fres != FR_OK) {
                    printf("File failed to open\n");
                } else {
                    uint32_t filelen = f_size(&fp);
                    printf("Comparing file %s with length %d to SDRAM address %08X...\n", filepath, (int)filelen, (unsigned int)sdrambeginaddr);

                    uint32_t file_i = 0;
                    BYTE buffer[8*4*2]; // does not need to be very big, writing to SDRAM has a max of 8 word FIFO
                    UINT bytes_read, bytes_to_read;
                    uint32_t errcount = 0;

                    while (file_i < filelen) {
                        bytes_to_read = (filelen - file_i) > (8*4) ? (8*4) : (filelen - file_i);
                        fres = f_read(&fp, buffer, bytes_to_read, &bytes_read);
                        if(fres != FR_OK)
                        {
                            printf("Error during file read\n");
                            break;
                        } else {
                            //printf("Read %d bytes at address 0x%x\n", bytes_read, file_i);
                            uint32_t sdram_address = sdrambeginaddr + file_i;


                            *sdram_addr = sdram_address;
                            *sdram_ctrl = 0x71; // read 8 words
                            while (((*sdram_ctrl) & 0x01) != 0) /* sit and spin */;
                            for(uint_fast8_t sdram_word = 0; sdram_word < 8; sdram_word++) {
                                uint32_t sdram_data_32 = *sdram_fifo;
                                if(sdram_word < bytes_read) {
                                    for(uint_fast8_t sdram_byte = 0; sdram_byte < 4; sdram_byte++) {
                                        uint8_t sdram_data_8 = (uint8_t)((0xFFu) & (sdram_data_32 >> (sdram_byte*8)));
                                        uint8_t file_data_8 = buffer[(4*sdram_word) + sdram_byte];
                                        if (sdram_data_8 != file_data_8) {
                                            printf("Error in byte %d: expected %02x, found %02x\n", (int)(file_i + (4*sdram_word) + sdram_byte), file_data_8, sdram_data_8);
                                            errcount++;
                                        }
                                    }
                                }
                            }

                        }
                        file_i += bytes_read;

                        #ifndef SERIAL_LSR_RDR
                    	#define SERIAL_LSR_RDR 0x01
                    	#endif

                        if ((DEV_UART2->LSR & SERIAL_LSR_RDR) != 0) {
                            int c = uart_getc();
                            printf("Comparison paused. Press any key to resume or press 'q' to quit.\n");
                            c = uart_getc();
                            if (c == 'q') {
                                break;
                            }
                        }
                    }

                    printf("Comparison complete. %d errors.\n", (int)errcount);
                }
            }

        }
        else if (!strcmp(command, "usbhost")) {
            usb_host_console();
        }
        else if (!strcmp(command, "tasks")) {
            rtos_print_tasks();
        }
        else if (!strcmp(command, "osd")) {
            osd_console(arg0, line);
        }
        else if (!strcmp(command, "mcload") || !strcmp(command, "mcsave")) {
            if ((arg0 == NULL) || (arg1 == NULL) || (strcmp(arg0, "1") && strcmp(arg0, "2"))) {
                printf("Usage: %s <1|2> <filename>\n", command);
            } else if (!strcmp(command, "mcload")) {
                memcard_load((unsigned)(arg0[0] - '0'), line_arg(line, 2));
            } else {
                memcard_save((unsigned)(arg0[0] - '0'), line_arg(line, 2));
            }
        }
        else if (!strcmp(command, "cdload")) {
            if (arg0 == NULL) {
                printf("Usage: cdload <file.cue>\n");
            } else if (cd_image_load(line_arg(line, 1), true)) {
                printf("CD inserted.\n");
            }
        }
        else if (!strcmp(command, "cdswap")) {
            if (arg0 == NULL) {
                printf("Usage: cdswap <file.cue>\n");
            } else if (cd_image_load(line_arg(line, 1), false)) {
                printf("CD swapped.\n");
            }
        }
        else if (!strcmp(command, "cdeject")) {
            cd_image_eject();
            printf("CD ejected.\n");
        }
        else if (!strcmp(command, "cdlid")) {
            if ((arg0 == NULL) || (strcmp(arg0, "open") && strcmp(arg0, "close"))) {
                printf("Usage: cdlid <open|close>\n");
            } else {
                cd_image_set_lid(!strcmp(arg0, "open"));
            }
        }
        else if (!strcmp(command, "cdstat")) {
            cd_image_print_status();
        }
        else if (!strcmp(command, "ddrdbg")) {
            ddr_debug_print();
        }
        else if (!strcmp(command, "fbdbg")) {
            fb_debug_print(arg0 && !strcmp(arg0, "clear"));
        }
        else if (!strcmp(command, "ddrtest")) {
            ddr_test(arg0 ? (unsigned)strtol(arg0, NULL, 10) : 10u);
        }
        else if (!strcmp(command, "psxlog")) {
            psx_cdtest_log();
        }
        else if (!strcmp(command, "cdcheck")) {
            cd_check_ram(arg0 ? (int)strtol(arg0, NULL, 10) : 154);
        }
        else if (!strcmp(command, "loadexe")) {
            if (arg0 == NULL) {
                printf("Insufficient arguments. Usage:\nloadexe <filename>\n");
            } else {
                load_exe(line_arg(line, 1));
            }
        }
    	else {
    		printf("Invalid command. Type 'help' to see all commands.\n");
    	}

	}
}

int main(void)
{
	access_size = ASZ_Word;

	// A CPU-only reset (UART loader) restarts this program in place in DDR3. c_startup restores
	// the initialized data (DATA_RESTORE_ADDR); dropping the SD driver state here as well makes
	// sure the first mount initializes the card and controller again.
	for (BYTE d = 0; d < 4; d++)
		disk_forget(d, 0);

	uart_init(38400);
	printf("PSXTANG console program (FreeRTOS %s)\n", tskKERNEL_VERSION_NUMBER);
	printf("Compiled %s %s\n", __DATE__,__TIME__);
	printf("Oscillator frequency: %d MHz\n", OSCFREQ/1000000);
	printf("CPU frequency: %d MHz\n", CPUFREQ/1000000);

	// the tick comes from the machine timer, whose clock (50 MHz bus clock) is not the CPU clock
	uint32_t timer_hz = rtos_measure_timer_hz();
	printf("Machine timer: %u Hz\n", (unsigned)timer_hz);
	if (timer_hz < configTICK_RATE_HZ * 10u) {
		printf("Machine timer too slow for a %u Hz tick, using the %u Hz guess\n",
		       (unsigned)configTICK_RATE_HZ, (unsigned)configCPU_CLOCK_HZ);
		timer_hz = configCPU_CLOCK_HZ;
	}
	vPortSetTimerHz(timer_hz);

	cd_image_os_init();
	if (osd_init())
		printf("OSD ready (osd on / osd demo)\n");
	else
		printf("No OSD in this bitstream\n");
	if (xTaskCreate(cd_task, "cd", CD_TASK_STACK, NULL, CD_TASK_PRIO, NULL) != pdPASS ||
	    xTaskCreate(usb_task, "usb", USB_TASK_STACK, NULL, USB_TASK_PRIO, NULL) != pdPASS ||
	    xTaskCreate(console_task, "console", CONSOLE_TASK_STACK, NULL, CONSOLE_TASK_PRIO, NULL) != pdPASS) {
		printf("Could not create the tasks\n");
		for (;;) { }
	}
	// FreeRTOS traps (its task switches are ecalls, the tick is the machine timer interrupt) go to
	// its own handler from here on. The port sets mtvec only for SiFive CLINT parts, and it can not
	// be set earlier: until the first task runs, that handler would save a context through a null
	// task pointer. Interrupts are still off here; before this, the BSP's trap_entry reports traps.
	{
		extern void freertos_risc_v_trap_handler(void);
		write_csr(NDS_MTVEC, (unsigned long)&freertos_risc_v_trap_handler);
	}
	vTaskStartScheduler();
	printf("Scheduler did not start\n");
	for (;;) { }
	return 0;
}
/*
void sdram_write(uint32_t addr, uint32_t size, uint8_t* data) {
    volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
    volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
    volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

//     uint32_t size_words = size / 4;
//     uint32_t extra_bytes = size % 4;
//     uint32_t words_remain = size_words;
//     uint32_t words_done = 0;
//
//     while (words_done > size_words) {
//         uint32_t load_words = (words_remain > 8) ? 8 : words_remain;
//
//         for (uint32_t i = 0; i < load_words; i++) {
//             *sdram_fifo = data[words_done + i];
//         }
//         *sdram_addr = addr + (4*words_done);
//         *sdram_ctrl = ((load_words-1) << 4) + 0x02;
//
//         words_remain -= load_words;
//         words_done += load_words;
//     }

    uint32_t sdram_address = addr;
    for (uint32_t sdram_i = 0; sdram_i < size; sdram_i += 4) {
        uint32_t new_word = ((uint32_t)(data[sdram_i]))
                        + (((uint32_t)(data[sdram_i + 1])) << 8)
                        + (((uint32_t)(data[sdram_i + 2])) << 16)
                        + (((uint32_t)(data[sdram_i + 3])) << 24);
        *sdram_fifo = new_word;
        sdram_fifo_stat++;
        if(sdram_fifo_stat == 8) {
        *sdram_addr = sdram_address;
        *sdram_ctrl = 0x72; // write 8 words
        while (((*sdram_ctrl) & 0x02) != 0);
        sdram_fifo_stat = 0;
        sdram_address += (8*4);
        }
    }
    if(sdram_fifo_stat != 0) {
        *sdram_addr = sdram_address;
        *sdram_ctrl = 0x02 + ((sdram_fifo_stat-1)<<4);
        while (((*sdram_ctrl) & 0x02) != 0);
    }

}


void sdram_read(uint32_t addr, uint32_t size, uint32_t* data) {

}
*/

void setup_access(void) {

  printf("Select data size (press 'x' to abort):\n"
                       " 'b' - byte, 8-bit, unsigned\n"
                       " 'h' - half-word, 16-bit, unsigned\n"
                       " 'w' - word, 32-bit, unsigned\n");

  while(1) {
    printf("selection: ");
    char tmp = uart_getc();
    uart_putc(tmp);
    if ((tmp == 'b') || (tmp == 'h') || (tmp == 'w')) {
      access_size = tmp;
      printf("\n");
      return;
    }
    else if (tmp == 'x') {
      printf("\n");
      return;
    }
    else {
      printf("\nInvalid selection!\n");
    }
  }
}

/*
void test_sdram(uint32_t start_address, uint32_t size) {

  int i;
  uint32_t data_ref[4], data_res[4];

  if((start_address > SDRAM_SIZE ) || (size > SDRAMSIZE) || ((start_address + size) > SDRAMSIZE)) {
      printf("Error. Memory address out of range.\n");
      return;
  }

  printf("Testing memory access at address 0x%08X.\n", (unsigned int)address);
  exception = 0;


  printf("32-bit accesses... ");

  data_ref[0] = 0xabcd1234;

  store_unsigned_word(address, 0x00000000);
  store_unsigned_word(address, data_ref[0]);

  data_res[0] = (uint32_t)load_unsigned_word(address+0);

  if (exception) {
    return;
  }

  if (memcmp((void*)data_ref, (void*)data_res, 1*4)) {
    printf("FAILED\n");
    printf("Address      | Read data  | Expected\n");
    printf("-------------+------------+-----------\n");
    printf("[0x%x] | 0x%x | 0x%x\n", (unsigned int)address, (unsigned int)(data_res[0]), (unsigned int)(data_ref[0]));
    return;
  }
  else {
    printf("ok\n");
  }
}
*/

void test_memory(uint32_t address) {

  int i;
  uint32_t data_ref[4], data_res[4];

  printf("Testing memory access at address 0x%08X.\n", (unsigned int)address);
  exception = 0;

  // -------------------
  // byte access
  // -------------------
  printf("8-bit accesses... ");

  data_ref[0] = 0x00000078;
  data_ref[1] = 0x00000056;
  data_ref[2] = 0x00000034;
  data_ref[3] = 0x00000012;

  store_unsigned_word(address, 0x00000000);
  store_unsigned_byte(address+0, (uint8_t)data_ref[0]);
  store_unsigned_byte(address+1, (uint8_t)data_ref[1]);
  store_unsigned_byte(address+2, (uint8_t)data_ref[2]);
  store_unsigned_byte(address+3, (uint8_t)data_ref[3]);

  data_res[0] = (uint32_t)load_unsigned_byte(address+0);
  data_res[1] = (uint32_t)load_unsigned_byte(address+1);
  data_res[2] = (uint32_t)load_unsigned_byte(address+2);
  data_res[3] = (uint32_t)load_unsigned_byte(address+3);

  if (exception) {
    return;
  }

  if (memcmp((void*)data_ref, (void*)data_res, 4*4)) {
    printf("FAILED\n");
    printf("Address      | Read data  | Expected\n");
    printf("-------------+------------+-----------\n");
    for (i=0; i<4; i++) {
      printf("[0x%x] | 0x%x | 0x%x\n", (unsigned int)(address+i), (unsigned int)(data_res[i]), (unsigned int)(data_ref[i]));
    }
    return;
  }
  else {
    printf("ok\n");
  }

  // -------------------
  // half-word access
  // -------------------
  printf("16-bit accesses... ");

  data_ref[0] = 0x00006677;
  data_ref[1] = 0x00004455;

  store_unsigned_word(address, 0x00000000);
  store_unsigned_half(address+0, (uint16_t)data_ref[0]);
  store_unsigned_half(address+2, (uint16_t)data_ref[1]);

  data_res[0] = (uint32_t)load_unsigned_half(address+0);
  data_res[1] = (uint32_t)load_unsigned_half(address+2);

  if (exception) {
    return;
  }

  if (memcmp((void*)data_ref, (void*)data_res, 2*4)) {
    printf("FAILED\n");
    printf("Address      | Read data  | Expected\n");
    printf("-------------+------------+-----------\n");
    for (i=0; i<2; i++) {
      printf("[0x%x] | 0x%x | 0x%x\n", (unsigned int)(address+2*i), (unsigned int)(data_res[i]), (unsigned int)(data_ref[i]));
    }
    return;
  }
  else {
    printf("ok\n");
  }

  // -------------------
  // word access
  // -------------------
  printf("32-bit accesses... ");

  data_ref[0] = 0xabcd1234;

  store_unsigned_word(address, 0x00000000);
  store_unsigned_word(address, data_ref[0]);

  data_res[0] = (uint32_t)load_unsigned_word(address+0);

  if (exception) {
    return;
  }

  if (memcmp((void*)data_ref, (void*)data_res, 1*4)) {
    printf("FAILED\n");
    printf("Address      | Read data  | Expected\n");
    printf("-------------+------------+-----------\n");
    printf("[0x%x] | 0x%x | 0x%x\n", (unsigned int)address, (unsigned int)(data_res[0]), (unsigned int)(data_ref[0]));
    return;
  }
  else {
    printf("ok\n");
  }
}

void set_memory(uint32_t address, int value, uint32_t num) {

  if (access_size == 0) {
    printf("Configure data size using 'setup' first.\n");
    return;
  }

  exception = 0;

  uint32_t i = 0;
  for (i=0; i<num; i++) {
    if (access_size == 'b') {
      store_unsigned_byte(address, (uint8_t)value);
      address += 1;
    }
    else if (access_size == 'h') {
      store_unsigned_half(address, (uint16_t)value);
      address += 2;
    }
    else if (access_size == 'w') {
      store_unsigned_word(address, (uint32_t)value);
      address += 4;
    }
    if (exception) {
      return;
    }
    //printf("[0x%x] <= 0x%x\n", (unsigned int)address, (unsigned int)value);
  }
}

void read_memory(uint32_t address) {

  if (access_size == 0) {
    printf("Configure data size using 'setup' first.\n");
    return;
  }

  // perform read access
  printf("[0x%x] => ", (unsigned int)address);

  exception = 0;

  uint8_t mem_data_b = 0;
  uint16_t mem_data_h = 0;
  uint32_t mem_data_w = 0;
  if (access_size == 'b') { mem_data_b = (uint32_t)load_unsigned_byte(address); }
  if (access_size == 'h') { mem_data_h = (uint32_t)load_unsigned_half(address); }
  if (access_size == 'w') { mem_data_w = (uint32_t)load_unsigned_word(address); }

  // show memory content if there was no exception
  if (exception == 0) {
    printf("0x");
    if (access_size == 'b') {
      aux_print_hex_byte(mem_data_b);
    }
    if (access_size == 'h') {
      aux_print_hex_byte((uint8_t)(mem_data_h >>  8));
      aux_print_hex_byte((uint8_t)(mem_data_h >>  0));
    }
    if (access_size == 'w') {
      aux_print_hex_byte((uint8_t)(mem_data_w >> 24));
      aux_print_hex_byte((uint8_t)(mem_data_w >> 16));
      aux_print_hex_byte((uint8_t)(mem_data_w >>  8));
      aux_print_hex_byte((uint8_t)(mem_data_w >>  0));
    }
    printf("\n");
  }
}

void write_memory(uint32_t address, uint32_t data) {

  if (access_size == 0) {
    printf("Configure data size using 'setup' first.\n");
    return;
  }
  exception = 0;

  if (access_size == 'b') {
    printf("[0x%x] <= 0x", (unsigned int)address);
    aux_print_hex_byte((uint8_t)data);
  }
  if (access_size == 'h') {
    printf("[0x%x] <= 0x", (unsigned int)address);
    aux_print_hex_byte((uint8_t)(data >> 8));
    aux_print_hex_byte((uint8_t)(data >> 0));
  }
  if (access_size == 'w') {
    printf("[0x%x] <= 0x", (unsigned int)address);
    aux_print_hex_byte((uint8_t)(data >> 24));
    aux_print_hex_byte((uint8_t)(data >> 16));
    aux_print_hex_byte((uint8_t)(data >> 8));
    aux_print_hex_byte((uint8_t)(data >> 0));
  }

  // perform write access
  if (access_size == 'b') { store_unsigned_byte(address, (uint8_t)data); }
  if (access_size == 'h') { store_unsigned_half(address, (uint16_t)data); }
  if (access_size == 'w') { store_unsigned_word(address, (uint32_t)data); }

  if (exception == 0) {
    printf("\n");
  }
}

void filedump(FIL* fp, uint32_t startaddr) {

    printf("Press key to start dumping. Then, press any key to pause/resume\n");
    printf("dumping or press 'q' to quit dumping.\n");
    uart_getc(); // wait for key

    // start at 16-byte boundary
    startaddr &= 0xfffffff0UL;
    // move file pointer to the offset
    f_lseek(fp, (FSIZE_t)startaddr);
    // check file pointer moved correctly
    if (f_tell(fp) != (FSIZE_t)startaddr) {
        printf("File pointer not moved correctly. Perhaps out of range?\n");
        return;
    }

    uint8_t tmp;
    uint8_t line[16];
    uint32_t i;
    char c;
    UINT bytesread;

    while(1) {
        printf("0x%x |", (unsigned int)startaddr);
        // get 16 bytes
        f_read(fp, line, 16, &bytesread);


        // print 16 bytes as hexadecimal
        for (i=0; i<bytesread; i++) {
        uart_putc(' ');
        aux_print_hex_byte(line[i]);
        }

        printf(" | ");

        // print 16 bytes as ASCII
        for (i=0; i<bytesread; i++) {
        tmp = line[i];
        if ((tmp < 32) || (tmp > 126)) { // not printable?
            tmp = '.';
        }
        uart_putc((char)tmp);
        }

        printf("\n");

        if (bytesread < 16) {
            printf("End of file.\n");
            return;
        }
        startaddr += 16;

        #ifndef SERIAL_LSR_RDR
    	#define SERIAL_LSR_RDR 0x01
    	#endif


    	if ((DEV_UART2->LSR & SERIAL_LSR_RDR) != 0) {
            c = uart_getc();
            printf("Dumping paused. Press any key to resume or press 'q' to quit.\n");
            c = uart_getc();
            if (c == 'q') {
                return;
            }
        }
    }
}

void savefile(FIL* fp, uint32_t startaddress, uint32_t filen) {
    FRESULT fres;
    uint32_t bytes_written = 0;
    fres = f_write(fp, (void*)startaddress, filen, (unsigned int*)&bytes_written);

    if(bytes_written != filen) {
        printf("Could not write entire file. Wrote %d bytes, expected %d.\n", (int)bytes_written, (int)filen);
    }
    if(fres != FR_OK) {
        printf("Error in file write. Error code: %d\n", (int)fres);
    }

    fres = f_close(fp);
    if(fres != FR_OK) {
        printf("Error in file close. Error code: %d\n", (int)fres);
    }

}

void savesdram(FIL* fp, uint32_t startaddress, uint32_t filen) {
    FRESULT fres;
    uint32_t bytes_written = 0;
    uint8_t byte_buffer[64]; // max to read at once is 8x 32-bit words
    uint32_t* word_buffer = (uint32_t*)byte_buffer;

    volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
    volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
    volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

    while (bytes_written < filen) {
        *sdram_addr = startaddress + bytes_written;
        uint32_t bytes_expected = ((filen - bytes_written) > (4*8)) ? (4*8) : (filen - bytes_written);
        uint32_t words_expected = (bytes_expected + 3)/4;

        *sdram_ctrl = ((words_expected-1) << 4) + 0x01; // read
        while(((*sdram_ctrl) & 0x01) != 0); // sit and spin until read is done

        // pull from the fifo
        for (uint32_t i = 0; i < words_expected; i++) {
            word_buffer[i] = *sdram_fifo;
        }

        // write to the file
        uint32_t fatfs_bytes_written;
        fres = f_write(fp, (void*) byte_buffer, bytes_expected, (unsigned int*)&fatfs_bytes_written);

        if(fatfs_bytes_written != bytes_expected) {
            printf("Could not write bytes to file. Wrote %d bytes, expected %d.\n", (int)fatfs_bytes_written, (int)bytes_expected);
            break;
        }
        if(fres != FR_OK) {
            printf("Error in file write. Error code: %d\n", (int)fres);
            break;
        }

        bytes_written += bytes_expected;
    }

    fres = f_close(fp);
    if(fres != FR_OK) {
        printf("Error in file close. Error code: %d\n", (int)fres);
    }

}

void patchbios(uint32_t initial_pc, uint32_t initial_sp) {
    // Assumes a valid bios is already loaded to SDRAM at location 0x80.0000
    // Which the PSX will read when it accesses 0xBFC0.0000
    //
    // Overwrites the following areas:
    // 0x20-0x2C: loads initial SP and FP (copy of SP usually)
    // 0x30-0x3C: nops (but could be used to jump to another setup function call, like initializing IRQs)
    // 0x40-0x4C: sets initial PC to T0 and jumps to it
    //
    // These bytes are almost always just 0x00 in default bios.

    volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
    volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
    volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

    *sdram_addr = 0x00800020;
    *sdram_fifo = (0x3C1D0000) | (initial_sp >> 16); // lui $sp, initial_sp[31:16]
    *sdram_fifo = (0x37BD0000) | (initial_sp & 0xFFFF); // ori $sp, $sp, initial_sp[15:0]
    *sdram_fifo = (0x3C1E0000) | (initial_sp >> 16); // lui $fp, initial_sp[31:16]
    *sdram_fifo = (0x37DE0000) | (initial_sp & 0xFFFF); // ori $fp, $fp, initial_sp[15:0]
    *sdram_ctrl = 0x32; // write 4 words
    while((*sdram_ctrl & 0x02) != 0) ;

    *sdram_addr = 0x00800030;
    *sdram_fifo = 0x00; // nop
    *sdram_fifo = 0x00; // nop
    *sdram_fifo = 0x00; // nop
    *sdram_fifo = 0x00; // nop
    *sdram_ctrl = 0x32; // write 4 words
    while((*sdram_ctrl & 0x02) != 0) ;

    *sdram_addr = 0x00800040;
    *sdram_fifo = 0x3C080000 | (initial_pc >> 16); // lui $t0, initial_pc[31:16]
    *sdram_fifo = 0x35080000 | (initial_pc & 0xFFFF); // ori $t0, $t0, initial_pc[15:0]
    *sdram_fifo = 0x01000008; // jr $t0
    *sdram_fifo = 0x00; // nop
    *sdram_ctrl = 0x32; // write 4 words
    while((*sdram_ctrl & 0x02) != 0) ;
}


void patchkernel(uint32_t initial_pc) {
    // little different method from above
    // allows a lot of the bios to run first, then replaces the call to the shell (0x8003.0000)
    // with our selected jump address.
    // This call occurs at 0xBFC07020. Or 0x00807020 in our SDRAM address map.

    volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
    volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
    volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

    *sdram_addr = 0x0080700C; // Overwrite the call to memcpy
    *sdram_fifo = 0x00000000; // This will prevent bios from placing the shell at 80030000
    *sdram_ctrl = 0x02; // Write 1 word
    while((*sdram_ctrl & 0x02) != 0) ;

    *sdram_addr = 0x00807020;
    *sdram_fifo = 0x3C0E0000 | (initial_pc >> 16); // lui $t6, initial_pc[31:16]
    *sdram_fifo = 0x35CE0000 | (initial_pc & 0xFFFF); // ori $t6, $t6, initial_pc[15:0]
    *sdram_fifo = 0x01C00008; // jr $t6
    *sdram_fifo = 0x00000000; // nop
    *sdram_ctrl = 0x32; // write 4 words
    while((*sdram_ctrl & 0x02) != 0) ;
}

void hexdump(uint32_t address) {

  printf("Press key to start dumping. Then, press any key to pause/resume\n");
  printf("dumping or press 'q' to quit dumping.\n");
  uart_getc(); // wait for key

  // start at 16-byte boundary
  address &= 0xfffffff0UL;

  uint8_t tmp;
  uint8_t line[16];
  uint32_t i;
  char c;
  exception = 0;

  while (1) {

    printf("0x%x |", (unsigned int)address);

    // get 16 bytes
    for (i=0; i<16; i++) {
      line[i] = load_unsigned_byte(address + i);
      if (exception != 0) {
        return;
      }
    }

    // print 16 bytes as hexadecimal
    for (i=0; i<16; i++) {
      uart_putc(' ');
      aux_print_hex_byte(line[i]);
    }

    printf(" | ");

    // print 16 bytes as ASCII
    for (i=0; i<16; i++) {
      tmp = line[i];
      if ((tmp < 32) || (tmp > 126)) { // not printable?
        tmp = '.';
      }
      uart_putc((char)tmp);
    }

    printf("\n");
    address += 16;

	#ifndef SERIAL_LSR_RDR
	#define SERIAL_LSR_RDR 0x01
	#endif

    // if (neorv32_uart0_char_received()) {
	if ((DEV_UART2->LSR & SERIAL_LSR_RDR) != 0) {
      c = uart_getc();
      printf("Dumping paused. Press any key to resume or press 'q' to quit.\n");
      c = uart_getc();
      if (c == 'q') {
        return;
      }
    }
  }
}


void sdramdump(uint32_t address) {

      volatile uint32_t* sdram_ctrl = (uint32_t*)(0xF8000000);
      volatile uint32_t* sdram_addr = (uint32_t*)(0xF8000004);
      volatile uint32_t* sdram_fifo = (uint32_t*)(0xF800000C);

  printf("Press key to start dumping. Then, press any key to pause/resume\n");
  printf("dumping or press 'q' to quit dumping.\n");
  uart_getc(); // wait for key

  // start at 16-byte boundary
  address &= 0xfffffff0UL;

  uint8_t tmp;
  uint8_t line[16];
  uint32_t i, tmp_line;
  char c;
  exception = 0;

  while (1) {

    printf("0x%x |", (unsigned int)address);

    // get 16 bytes
    *sdram_addr = address;
    *sdram_ctrl = 0x31; // read 4 words
    while(((*sdram_ctrl) & 0x01) != 0);
    for (i=0; i<4; i++) {
      tmp_line = *sdram_fifo;
      line[4*i + 0] = tmp_line & 0x000000FFul;
      line[4*i + 1] = (tmp_line & 0x0000FF00ul) >> 8;
      line[4*i + 2] = (tmp_line & 0x00FF0000ul) >> 16;
      line[4*i + 3] = (tmp_line & 0xFF000000ul) >> 24;
    }
    // for (i=0; i<16; i++) {
    //   line[i] = load_unsigned_byte(address + i);
    //   if (exception != 0) {
    //     return;
    //   }
    // }

    // print 16 bytes as hexadecimal
    for (i=0; i<16; i++) {
      uart_putc(' ');
      aux_print_hex_byte(line[i]);
    }

    printf(" | ");

    // print 16 bytes as ASCII
    for (i=0; i<16; i++) {
      tmp = line[i];
      if ((tmp < 32) || (tmp > 126)) { // not printable?
        tmp = '.';
      }
      uart_putc((char)tmp);
    }

    printf("\n");
    address += 16;

	#ifndef SERIAL_LSR_RDR
	#define SERIAL_LSR_RDR 0x01
	#endif

    // if (neorv32_uart0_char_received()) {
	if ((DEV_UART2->LSR & SERIAL_LSR_RDR) != 0) {
      c = uart_getc();
      printf("Dumping paused. Press any key to resume or press 'q' to quit.\n");
      c = uart_getc();
      if (c == 'q') {
        return;
      }
    }
  }
}

void aux_print_hex_byte(uint8_t byte) {

  static const char symbols[] = "0123456789abcdef";

  uart_putc(symbols[(byte >> 4) & 0x0f]);
  uart_putc(symbols[(byte >> 0) & 0x0f]);
}

void store_unsigned_word(uint32_t address, uint32_t val) {
	uint32_t reg_addr = address;
	uint32_t reg_data = val;
	asm volatile("sw %[da], 0(%[ad])" : : [da] "r" (reg_data), [ad] "r" (reg_addr));
}
void store_unsigned_half(uint32_t address, uint16_t val) {
	uint32_t reg_addr = address;
	uint32_t reg_data = (uint32_t)val;
	asm volatile("sh %[da], 0(%[ad])" : : [da] "r" (reg_data), [ad] "r" (reg_addr));
}
void store_unsigned_byte(uint32_t address, uint8_t val){
	uint32_t reg_addr = address;
	uint32_t reg_data = (uint32_t)val;
	asm volatile("sb %[da], 0(%[ad])" : : [da] "r" (reg_data), [ad] "r" (reg_addr));
}

uint32_t load_unsigned_word(uint32_t address) {
	uint32_t reg_addr = address;
	uint32_t reg_data;
	asm volatile("lw %[da], 0(%[ad])" : [da] "=r" (reg_data) : [ad] "r" (reg_addr));
	return reg_data;
}
uint16_t load_unsigned_half(uint32_t address) {
	uint32_t reg_addr = address;
	uint16_t reg_data;
	asm volatile("lhu %[da], 0(%[ad])" : [da] "=r" (reg_data) : [ad] "r" (reg_addr));
	return reg_data;
}
uint8_t load_unsigned_byte(uint32_t address) {
	uint32_t reg_addr = address;
	uint8_t reg_data;
	asm volatile("lbu %[da], 0(%[ad])" : [da] "=r" (reg_data) : [ad] "r" (reg_addr));
	return reg_data;
}

uint64_t hexstr2uint64(char *buffer, unsigned int length) {

  uint64_t res = 0;
  uint32_t d = 0;
  char c = 0;

  // constrain max range
  if (length > 16) {
    length = 16;
  }

  while (length--) {
    c = *buffer++;

    if (c == '\0') { // end of input string
      break;
    }

    if ((c >= '0') && (c <= '9')) {
      d = (uint32_t)(c - '0');
    }
    else if ((c >= 'a') && (c <= 'f')) {
      d = (uint32_t)((c - 'a') + 10);
    }
    else if ((c >= 'A') && (c <= 'F')) {
      d = (uint32_t)((c - 'A') + 10);
    }
    else {
      d = 0;
    }

    res <<= 4;
    res += (uint64_t)d;
  }

  return res;
}

int mkdir_p_vramdumps() {
    FILINFO fno;
    FRESULT fres;

    fres = f_stat("SD:/vramdumps", &fno);

    if (fres == FR_OK) {
        // exists.
        if (fno.fattrib & AM_DIR) {
            // and is a directory?
            return 0; // yep, already exists as directory. No problemo.
        } else {
            // try to create it
            fres = f_mkdir("SD:/vramdumps");
            if (fres != FR_OK) {
                printf("Failed to create vramdumps directory\n");
                return -1;
            } else {
                return 0;
            }
        }
    } else {
        // did not exist, attempt to create
        fres = f_mkdir("SD:/vramdumps");
        if (fres != FR_OK) {
            printf("Failed to create vramdumps directory\n");
            return -1;
        } else {
            return 0;
        }
    }
}

int mkdir_p_sdramdumps() {
    FILINFO fno;
    FRESULT fres;

    fres = f_stat("SD:/sdramdumps", &fno);

    if (fres == FR_OK) {
        // exists.

        if (fno.fattrib & AM_DIR) {
            // and is a directory?
            return 0; // yep, already exists as directory. No problemo.
        } else {
            // try to create it
            fres = f_mkdir("SD:/sdramdumps");
            if (fres != FR_OK) {
                printf("Failed to create sdramdumps directory\n");
                return -1;
            } else {
                return 0;
            }
        }
    } else {
        // did not exist, attempt to create
        fres = f_mkdir("SD:/sdramdumps");
        if (fres != FR_OK) {
            printf("Failed to create sdramdumps directory\n");
            return -1;
        } else {
            return 0;
        }
    }
}


#ifndef SERIAL_LSR_RDR
#define SERIAL_LSR_RDR 0x01
#endif

// Everything from word n (0 = the command) to the end of the line, so a file name may contain
// spaces. Surrounding double quotes are removed. NULL if there are fewer words.
const char* line_arg(const char* line, int n) {
    static char arg[256];
    const char* p = line;
    for (int i = 0; ; i++) {
        while (*p == ' ') p++;
        if (*p == '\0') return NULL;
        if (i == n) break;
        while (*p && *p != ' ') p++;
    }
    strncpy(arg, p, sizeof(arg) - 1);
    arg[sizeof(arg) - 1] = '\0';
    size_t len = strlen(arg);
    while (len && arg[len - 1] == ' ') arg[--len] = '\0';
    if (len >= 2 && arg[0] == '"' && arg[len - 1] == '"') {
        arg[len - 1] = '\0';
        return arg + 1;
    }
    return arg;
}

// Diagnostics: did a disc sector reach PSX main RAM? Searches the 2 MB for the sector's 2048 user
// bytes (Mode 2 Form 1, at byte 24) and also for the whole sector after the sync (byte 12), both
// as stored and with the bytes swapped in 16 or 32 bit units, and reports what matched.
void cd_check_ram(int lba) {
    static uint8_t sec[2352] __attribute__((aligned(4)));
    static uint8_t ram[2u * 1024u * 1024u] __attribute__((aligned(4)));
    static uint8_t key[64];
    if (!cd_image_read_sector(lba, sec)) {
        printf("No disc loaded (or read error).\n");
        return;
    }
    printf("LBA %d: header %02X %02X %02X mode %02X, subheader %02X %02X %02X %02X\n", lba,
           sec[12], sec[13], sec[14], sec[15], sec[16], sec[17], sec[18], sec[19]);
    printf("User data starts: \"");
    for (int i = 24; i < 24 + 48; i++) printf("%c", (sec[i] >= ' ' && sec[i] <= '~') ? sec[i] : '.');  // no putchar in this libc
    printf("\"\nReading PSX RAM...\n");
    apb2sdram_status_t res = apb2sdram_read_bytes(0, ram, sizeof(ram));
    if (res != APB2SDRAM_OK) {
        printf("SDRAM read failed (%d)\n", (int)res);
        return;
    }
    static const char* swaps[] = { "as stored", "16-bit swapped", "32-bit swapped" };
    static const int starts[] = { 24, 12 };
    int found = 0;
    for (int st = 0; st < 2; st++) {
        for (int sw = 0; sw < 3; sw++) {
            for (int i = 0; i < 64; i++) {
                int j = i;
                if (sw == 1) j = i ^ 1;
                if (sw == 2) j = i ^ 3;
                key[i] = sec[starts[st] + j];
            }
            for (uint32_t a = 0; a + 2048 <= sizeof(ram); a += 4) {
                if (memcmp(ram + a, key, 64)) continue;
                int len = (st == 0) ? 2048 : 2340;
                if (a + len > sizeof(ram)) len = (int)(sizeof(ram) - a);
                int diff = 0, first = -1;
                for (int i = 0; i < len; i++) {
                    int j = i;
                    if (sw == 1) j = i ^ 1;
                    if (sw == 2) j = i ^ 3;
                    if (ram[a + i] != sec[starts[st] + j]) { diff++; if (first < 0) first = i; }
                }
                printf("Found at PSX RAM %06X: sector from byte %d, %s, %d of %d bytes differ", (unsigned)a,
                       starts[st], swaps[sw], diff, len);
                if (first >= 0) printf(" (first at +%d: ram %02X disc %02X)", first, ram[a + first], sec[starts[st] + first]);
                printf("\n");
                if (++found >= 8) return;
            }
        }
    }
    if (!found) {
        // partial evidence: the license text alone
        // partial evidence: the license text alone, then line it up with the sector and compare
        const char* lic = "Licensed  by";
        int p = -1;
        for (int i = 12; i + 12 <= 2352; i++)
            if (!memcmp(sec + i, lic, 12)) { p = i; break; }
        for (uint32_t a = 0; a + 12 <= sizeof(ram); a++) {
            if (memcmp(ram + a, lic, 12)) continue;
            found++;
            printf("\"%s\" at PSX RAM %06X", lic, (unsigned)a);
            if (p < 0 || a < (uint32_t)(p - 12)) { printf("\n"); continue; }
            // RAM address of sector byte i is base + i
            int32_t base = (int32_t)a - p;
            int lo = 12, hi = 2352, diff = 0, shown = 0;
            while (base + lo < 0) lo++;
            while (base + hi > (int32_t)sizeof(ram)) hi--;
            for (int i = lo; i < hi; i++) if (ram[base + i] != sec[i]) diff++;
            printf(": lined up with sector byte %d, sector byte 24 (user data) at %06X; bytes %d..%d: %d differ\n",
                   p, (unsigned)(base + 24), lo, hi - 1, diff);
            for (int i = lo; i < hi && shown < 24; i++) {
                if (ram[base + i] == sec[i]) continue;
                printf("  sector byte %4d (RAM %06X): ram %02X disc %02X\n", i, (unsigned)(base + i), ram[base + i], sec[i]);
                shown++;
            }
            // side by side: 64 bytes from the user data start
            for (int row = 0; row < 4; row++) {
                int s = 24 + row * 16;
                printf("  +%03d ram :", s - 24);
                for (int k = 0; k < 16; k++) printf(" %02X", ram[base + s + k]);
                printf("\n  +%03d disc:", s - 24);
                for (int k = 0; k < 16; k++) printf(" %02X", sec[s + k]);
                printf("\n");
            }
            if (found >= 4) break;
        }
        if (!found) printf("The sector is not in PSX RAM.\n");
    }
}

// The PSX -> DDR3 path (psx_ddr_adapter_cdc, ddr_arbiter), bit layout in top.sv. The values are read
// across clock domains without synchronization, so they only mean something while it is stuck.
void ddr_debug_print(void) {
    static const char* pstate[4] = { "IDLE", "READ_DRAIN", "READ", "READ_FLUSH" };
    uint32_t d0 = PSX_CONTROL->DDRDBG[0], d1 = PSX_CONTROL->DDRDBG[1];
    uint32_t d2 = PSX_CONTROL->DDRDBG[2], d3 = PSX_CONTROL->DDRDBG[3];
    printf("raw %08X %08X %08X %08X\n", (unsigned)d0, (unsigned)d1, (unsigned)d2, (unsigned)d3);
    printf("adapter: psx %s, ddr %s, read_wait %u, reads_in left %u, cmds_out left %u, drain_wait %u\n",
           pstate[d0 & 3], (d0 & 4) ? "READ" : "IDLE", (unsigned)((d0 >> 3) & 1),
           (unsigned)((d0 >> 16) & 0xFF), (unsigned)(d0 >> 24), (unsigned)((d0 >> 14) & 3));
    printf("  rfifo empty %u, room for reads %u | wfifo empty %u full %u | hold %u skid %u rd_latched %u\n",
           (unsigned)((d0 >> 4) & 1), (unsigned)((d0 >> 5) & 1), (unsigned)((d0 >> 6) & 1), (unsigned)((d0 >> 13) & 1),
           (unsigned)((d0 >> 7) & 1), (unsigned)((d0 >> 8) & 1), (unsigned)((d0 >> 9) & 1));
    printf("  to arbiter: wr_en %u rd_en %u busy %u\n",
           (unsigned)((d0 >> 10) & 1), (unsigned)((d0 >> 11) & 1), (unsigned)((d0 >> 12) & 1));
    printf("  read commands issued %u, read words received %u (16 bit counters)\n",
           (unsigned)(d1 & 0xFFFF), (unsigned)(d1 >> 16));
    printf("PSX side: RD %u WE %u BUSY %u DOUT_READY %u, burstcnt %u, addr %06X\n",
           (unsigned)(d2 >> 31), (unsigned)((d2 >> 30) & 1), (unsigned)((d2 >> 29) & 1), (unsigned)((d2 >> 28) & 1),
           (unsigned)((d2 >> 20) & 0xFF), (unsigned)((d2 & 0xFFFFF) << 3));
    printf("arbiter: selected port %X, reads in flight %u, port fifo empty %u, held at read limit %u; "
           "mem_busy %u cmd_ready %u data_ready %u\n",
           (unsigned)(d3 & 0xF), (unsigned)((d3 >> 4) & 0x7F), (unsigned)((d3 >> 11) & 1), (unsigned)((d3 >> 12) & 1),
           (unsigned)((d3 >> 23) & 1), (unsigned)((d3 >> 22) & 1), (unsigned)((d3 >> 21) & 1));
    printf("  requests rd/wr: fb %u/%u  ae350 %u/%u  psx %u/%u  loader %u/%u\n",
           (unsigned)((d3 >> 31) & 1), (unsigned)((d3 >> 30) & 1), (unsigned)((d3 >> 29) & 1), (unsigned)((d3 >> 28) & 1),
           (unsigned)((d3 >> 27) & 1), (unsigned)((d3 >> 26) & 1), (unsigned)((d3 >> 25) & 1), (unsigned)((d3 >> 24) & 1));
}

// Frame buffer (HDMI output) debug, apb_psx_control REG_FBDBG: page 0 the read path, page 1 the write
// path. The counters live in the HDMI, PSX video and DDR3 clock domains and are read without
// synchronization, so take two equal reads.
static uint32_t fb_debug_read(uint32_t page) {
    PSX_CONTROL->FBDBG = page;
    uint32_t a = PSX_CONTROL->FBDBG, b = PSX_CONTROL->FBDBG;
    for (int i = 0; i < 8 && a != b; i++) {
        a = b;
        b = PSX_CONTROL->FBDBG;
    }
    return a;
}

void fb_debug_print(bool clear) {
    uint32_t rd = fb_debug_read(0), wr = fb_debug_read(1);
    unsigned lat = rd & 0xFFFF, wait = (wr & 0xFF) * 8u;
    // ddr_intf_clk is 87.5 MHz: 80/7 ns per cycle
    printf("frame buffer read (DDR3 -> HDMI): %u output lines glitched (data late), longest read burst %u ns\n",
           (unsigned)(rd >> 16), lat * 80u / 7u);
    printf("  (a burst is 48 PSX pixels: the read-ahead covers about %u ns at 640 wide, %u ns at 320)\n",
           // fb_top PREFETCH_BURSTS 6: 5 bursts of display time per read
           5u * 48u * 1000u * 800u / 640u / 74u, 5u * 48u * 1000u * 800u / 320u / 74u);
    printf("frame buffer write (PSX -> DDR3): %u words lost, input FIFO up to %u of 32 words, "
           "longest write wait %u ns\n",
           (unsigned)(wr >> 16), (unsigned)((wr >> 8) & 0xFF), wait * 80u / 7u);
    printf("  (a write can wait about 2.5 bursts, %u ns at 640 wide, before words are lost)\n",
           // 23 free words of 32 beside the burst being filled: 2.5 bursts of 48 pixels at 53.69 MHz / 4
           5u * 48u * 4u * 1000u / 2u / 54u);
    if (clear) {
        PSX_CONTROL->FBDBG = 0x80000000u;
        printf("cleared\n");
    }
}

// DDR3 data check, meant to run while a game runs (DDR3 busy) and again with the PSX paused (pp).
// Fills 1 MB at 0x0700_0000 (free: the frame buffer ends by 0x0600_0000, the PSX starts at
// 0x0800_0000) with a pattern unique to each address and pass, then reads it back twice:
// wrong in both reads = stored wrong (write or address error), wrong in one = a bad read.
// Runs of consecutive bad 16-byte DDR3 words tell a single bad word (data bits) from whole bursts
// or rows (a command went to the wrong address); a frame buffer burst is 9 words.
#define DDRTEST_BASE  0x07000000ul
#define DDRTEST_WORDS (0x100000u / 4u)
#define DDRTEST_LINES (DDRTEST_WORDS / 4u) // 16-byte DDR3 words

static inline uint32_t ddrtest_pattern(uint32_t i, uint32_t seed) {
    uint32_t x = i * 0x9E3779B1u + seed * 0x85EBCA6Bu + 0x1234567u;
    x ^= x >> 15; x *= 0x2C1B3C6Du; x ^= x >> 12; x *= 0x297A2D39u; x ^= x >> 15;
    return x;
}

void ddr_test(unsigned passes) {
    static uint8_t bad[DDRTEST_LINES]; // per 16-byte word: bit 0 first read wrong, bit 1 second
    volatile uint32_t* p = (volatile uint32_t*)DDRTEST_BASE;
    unsigned tot_both = 0, tot_first = 0, tot_second = 0, tot_white = 0, shown = 0;
    unsigned runs1 = 0, runs2_8 = 0, runs9_16 = 0, runs_long = 0, max_run = 0;
    // (this printf has no 'l' length modifier: print uint32_t as (unsigned) with %X)
    printf("DDR3 test: 1 MB at %08X, %u passes (any key stops)\n", (unsigned)DDRTEST_BASE, passes);
    for (unsigned pass = 0; pass < passes; pass++) {
        uint32_t seed = pass + 1u;
        for (uint32_t i = 0; i < DDRTEST_WORDS; i++) {
            p[i] = ddrtest_pattern(i, seed);
            if ((i & 0x3FFF) == 0) background_tasks();
        }
        ae350_dcache_writeback_range(DDRTEST_BASE, DDRTEST_WORDS * 4u);
        memset(bad, 0, sizeof(bad));
        for (unsigned rd = 0; rd < 2; rd++) {
            ae350_dcache_invalidate_range(DDRTEST_BASE, DDRTEST_WORDS * 4u);
            for (uint32_t l = 0; l < DDRTEST_LINES; l++) {
                // one 16-byte DDR3 word: its four 32-bit words, lowest address first
                uint32_t want[4], got[4];
                bool wrong = false;
                for (unsigned k = 0; k < 4; k++) {
                    want[k] = ddrtest_pattern(l * 4u + k, seed);
                    got[k] = p[l * 4u + k];
                    if (got[k] != want[k]) {
                        wrong = true;
                        if (got[k] == 0xFFFFFFFFu) tot_white++;
                    }
                }
                if (wrong) {
                    bad[l] |= (uint8_t)(1u << rd);
                    if (shown < 12) {
                        shown++;
                        printf("  pass %u read %u at %08X: want %08X %08X %08X %08X\n", pass, rd + 1,
                               (unsigned)(DDRTEST_BASE + l * 16u), (unsigned)want[0], (unsigned)want[1],
                               (unsigned)want[2], (unsigned)want[3]);
                        printf("                             got %08X %08X %08X %08X\n",
                               (unsigned)got[0], (unsigned)got[1], (unsigned)got[2], (unsigned)got[3]);
                    }
                }
                if ((l & 0xFFF) == 0) background_tasks();
            }
        }
        unsigned both = 0, first = 0, second = 0, run = 0;
        for (uint32_t l = 0; l <= DDRTEST_LINES; l++) {
            uint8_t b = (l < DDRTEST_LINES) ? bad[l] : 0;
            if (b == 3) both++; else if (b == 1) first++; else if (b == 2) second++;
            if (b) { run++; continue; }
            if (run) {
                if (run == 1) runs1++; else if (run <= 8) runs2_8++; else if (run <= 16) runs9_16++; else runs_long++;
                if (run > max_run) max_run = run;
                run = 0;
            }
        }
        tot_both += both; tot_first += first; tot_second += second;
        printf("pass %u: bad 16-byte words: %u in both reads, %u first read only, %u second read only\n",
               pass, both, first, second);
        if (console_rx_ready()) { (void)uart_getc(); break; }
    }
    printf("total: %u stored wrong, %u bad reads (%u+%u); %u 32-bit words read as FFFFFFFF\n",
           tot_both, tot_first + tot_second, tot_first, tot_second, tot_white);
    printf("runs of bad 16-byte words: %u single, %u of 2-8, %u of 9-16, %u longer; longest %u\n",
           runs1, runs2_8, runs9_16, runs_long, max_run);
}

// Log written by software/psx_cdtest/cdtest.exe at PSX RAM 0x120000 (format in cdtest.s).
void psx_cdtest_log(void) {
    static uint32_t log[256];
    static const char* cmds[32] = { 0, "Getstat", "Setloc", 0, 0, 0, "ReadN", 0, 0, "Pause", "Init", 0, 0, 0, "Setmode", 0,
                                    0, "GetlocP", 0, "GetTN", "GetTD" };
    if (apb2sdram_read_words(0x120000, log, 256) != APB2SDRAM_OK) {
        printf("SDRAM read failed\n");
        return;
    }
    if (log[0] != 0x5EA70000) {
        printf("No cdtest log (first word %08X).\n", (unsigned)log[0]);
        return;
    }
    for (int i = 1; i < 256 && log[i]; i++) {
        uint32_t w = log[i], v = w & 0xFFFFFF;
        switch (w >> 24) {
        case 0x01: printf("cmd %02X %s\n", (unsigned)(v & 0xFF), (v < 32 && cmds[v]) ? cmds[v] : ""); break;
        case 0x02: printf("  INT%u (after %u polls)\n", (unsigned)(v & 0xFF), (unsigned)((v >> 8) << 12)); break;
        case 0x03: printf("    response %02X\n", (unsigned)(v & 0xFF)); break;
        case 0x04: printf("  status register %02X\n", (unsigned)(v & 0xFF)); break;
        case 0xEE: printf("  TIMEOUT waiting for %s\n", v == 1 ? "an interrupt" : v == 2 ? "the data FIFO" : "DMA"); break;
        case 0xB0: printf("data register: %u bytes read (sector 154 -> RAM 100000)\n", (unsigned)v); break;
        case 0xD0:
            printf("DMA done (sector 155 -> RAM 110000): CHCR %08X MADR %08X\n", (unsigned)log[i + 1], (unsigned)log[i + 2]);
            i += 2;
            break;
        default:
            if (w == 0xC0DEC0DE) printf("done\n");
            else printf("?? %08X\n", (unsigned)w);
        }
    }
}

bool console_rx_ready(void) {
    return (DEV_UART2->LSR & SERIAL_LSR_RDR) != 0;
}

// Long console loops call this. Under FreeRTOS the CD and USB tasks preempt the console on their
// own, so there is nothing to do; kept as the place for work that must run between loop steps.
void background_tasks(void) {
}

// OSD test command: osd on | off | clear | demo | status | print <row> <text>
void osd_console(const char* arg, const char* line) {
    if (!osd_present()) {
        printf("No OSD in this bitstream (APB 0xF8000060 ID %04X)\n", (unsigned)(OSD_REGS->CTRL >> 16));
        return;
    }
    if (!arg || !strcmp(arg, "status")) {
        printf("OSD %s; CTRL %08X\n", osd_shown() ? "shown" : "hidden", (unsigned)OSD_REGS->CTRL);
    } else if (!strcmp(arg, "on")) {
        osd_show(true);
    } else if (!strcmp(arg, "off")) {
        osd_show(false);
    } else if (!strcmp(arg, "clear")) {
        osd_clear();
        osd_update();
    } else if (!strcmp(arg, "print")) {
        const char* row = line_arg(line, 2);
        const char* text = line_arg(line, 3);
        if (!row || !text) {
            printf("osd print <row 0-%d> <text>\n", OSD_ROWS - 1);
            return;
        }
        int r = (int)strtol(row, NULL, 10);
        osd_clear_row(r);
        osd_print(r, 0, text);
        osd_update();
    } else if (!strcmp(arg, "demo")) {
        osd_clear();
        osd_print(0, 0, "         PSXTANG  MENU");
        osd_invert_row(0, true);
        osd_print(2, 2, "Load CD image");
        osd_print(3, 2, "Swap disc");
        osd_print(4, 2, "Memory cards");
        osd_print(5, 2, "BIOS");
        osd_print(6, 2, "Settings");
        osd_print(7, 2, "Reset PSX");
        osd_print(3, 0, "\x10");                   // MiSTer font: arrow
        osd_invert_row(3, true);
        osd_print(9, 0, " 0123456789 ABCDEFGHIJKLMNOPQRS");
        osd_print(10, 0, " abcdefghijklmnopqrstuvwxyz !?.");
        osd_printf(12, 0, " FreeRTOS heap %u bytes free", (unsigned)xPortGetFreeHeapSize());
        osd_print(15, 0, " up/down: move  X: select  O: back");
        osd_show(true);
    } else {
        printf("osd on | off | clear | demo | status | print <row> <text>\n");
    }
}

// The USB host stack runs in its own task from power-up; this only reports on it.
void usb_host_console(void) {
    printf("USB host runs in the background (usb task); HID gamepads drive the PSX pads.\n");
    printf("USB transactions restarted after a dropped start: port 1 %u, port 2 %u (since power-up)\n",
           (unsigned)hcd_psxtang_lost_starts(0), (unsigned)hcd_psxtang_lost_starts(1));
}

void load_exe(const char* filename) {
    char filepath[256] = "SD:";
    strncat(filepath, filename, sizeof(filepath) - strlen(filepath) - 1);

    FIL fp;
    FRESULT fres = f_open(&fp, filepath, FA_READ);
    if (fres != FR_OK) {
        printf("File failed to open (%d)\n", (int)fres);
        return;
    }

    // the whole file goes to the staging area; memorymux copies the payload from there
    uint32_t filelen = f_size(&fp);
    uint32_t file_i = 0;
    psx_exe_info_t info;
    bool header_ok = false;
    BYTE buffer[512];

    while (file_i < filelen) {
        UINT bytes_read;
        UINT bytes_to_read = (filelen - file_i) > sizeof(buffer) ? sizeof(buffer) : (filelen - file_i);
        fres = f_read(&fp, buffer, bytes_to_read, &bytes_read);
        if ((fres != FR_OK) || (bytes_read == 0)) {
            printf("Error during file read (%d)\n", (int)fres);
            f_close(&fp);
            return;
        }
        if (file_i == 0) {
            header_ok = psx_exe_parse(buffer, bytes_read, &info);
            if (!header_ok) {
                printf("%s is not a PS-X EXE.\n", filepath);
                f_close(&fp);
                return;
            }
        }
        apb2sdram_status_t res = apb2sdram_write_bytes(PSX_SDRAM_EXE_BASE + file_i, buffer, bytes_read);
        if (res != APB2SDRAM_OK) {
            printf("SDRAM write failed at offset 0x%08X (%d)\n", (unsigned int)file_i, (int)res);
            f_close(&fp);
            return;
        }
        file_i += bytes_read;
    }
    f_close(&fp);

    if (info.size + PSX_EXE_HEADER_SIZE > filelen) {
        printf("Warning: header says %u payload bytes, file only has %u.\n",
               (unsigned int)info.size, (unsigned int)(filelen - PSX_EXE_HEADER_SIZE));
    }
    printf("EXE: pc %08X gp %08X load %08X size %u sp %08X\n", (unsigned int)info.pc, (unsigned int)info.gp,
           (unsigned int)info.load_addr, (unsigned int)info.size, (unsigned int)info.sp);

    // the copy is done by the running core, which then resets its CPU into the EXE
    psx_run();
    psx_exe_start(&info);
    printf("EXE started.\n");
}

// Memory card images live in DDR3, where the PSX reads and writes them directly (see psx_intf.h).
void memcard_load(unsigned card, const char* filename) {
    char filepath[256] = "SD:";
    strncat(filepath, filename, sizeof(filepath) - strlen(filepath) - 1);
    uint32_t base = (card == 1) ? PSX_MEMCARD1_DDR_ADDR : PSX_MEMCARD2_DDR_ADDR;

    FIL fp;
    FRESULT fres = f_open(&fp, filepath, FA_READ);
    if (fres != FR_OK) {
        printf("File failed to open (%d)\n", (int)fres);
        return;
    }
    if (f_size(&fp) != PSX_MEMCARD_SIZE) {
        printf("%s is %u bytes, a memory card image is %u.\n", filepath, (unsigned int)f_size(&fp), (unsigned int)PSX_MEMCARD_SIZE);
        f_close(&fp);
        return;
    }

    // take the card out while its data changes
    psx_memcard_insert(card, false);
    UINT bytes_read = 0;
    fres = f_read(&fp, (void*)base, PSX_MEMCARD_SIZE, &bytes_read);
    f_close(&fp);
    if ((fres != FR_OK) || (bytes_read != PSX_MEMCARD_SIZE)) {
        printf("Error during file read (%d, %u bytes)\n", (int)fres, (unsigned int)bytes_read);
        return;
    }
    // the PSX reads DDR3, not the AE350 data cache
    ae350_dcache_writeback_range(base, PSX_MEMCARD_SIZE);

    const uint8_t *img = (const uint8_t*)base;
    if ((img[0] != 'M') || (img[1] != 'C')) {
        printf("Warning: no 'MC' header, the PSX will see an unformatted card.\n");
    }
    psx_memcard_clear_written(card);
    psx_memcard_insert(card, true);
    printf("Memory card %u loaded from %s and inserted.\n", card, filepath);
}

void memcard_save(unsigned card, const char* filename) {
    char filepath[256] = "SD:";
    strncat(filepath, filename, sizeof(filepath) - strlen(filepath) - 1);
    uint32_t base = (card == 1) ? PSX_MEMCARD1_DDR_ADDR : PSX_MEMCARD2_DDR_ADDR;

    // drop cached lines so the file gets what the PSX wrote to DDR3
    psx_memcard_clear_written(card);
    ae350_dcache_invalidate_range(base, PSX_MEMCARD_SIZE);

    FIL fp;
    FRESULT fres = f_open(&fp, filepath, FA_CREATE_ALWAYS | FA_WRITE);
    if (fres != FR_OK) {
        printf("File failed to open (%d)\n", (int)fres);
        return;
    }
    UINT bytes_written = 0;
    fres = f_write(&fp, (const void*)base, PSX_MEMCARD_SIZE, &bytes_written);
    FRESULT cres = f_close(&fp);
    if ((fres != FR_OK) || (cres != FR_OK) || (bytes_written != PSX_MEMCARD_SIZE)) {
        printf("Error during file write (%d / %d, %u bytes)\n", (int)fres, (int)cres, (unsigned int)bytes_written);
        return;
    }
    if (psx_memcard_written(card)) {
        printf("Warning: the PSX wrote card %u while it was being saved; save again once it is idle.\n", card);
    }
    printf("Memory card %u saved to %s.\n", card, filepath);
}
