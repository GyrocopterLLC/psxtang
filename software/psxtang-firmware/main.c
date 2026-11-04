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
#include <stdbool.h>
#include <stdint.h>
#include "ff.h"
#include "diskio.h"
#include "apb2sdram.h"
#include "psx_control.h"
#include "psx_intf.h"
#include "usb_app.h"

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
void load_exe(const char* filename);
void memcard_load(unsigned card, const char* filename);
void memcard_save(unsigned card, const char* filename);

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

int main(void)
{
	char buffer[64];
	char strtok_delimiter[] = " ";
	int length = 0;

	access_size = ASZ_Word;

	uart_init(38400);
	printf("PSXTANG console program\n");
	printf("Compiled %s %s\n", __DATE__,__TIME__);
	printf("Oscillator frequency: %d MHz\n", OSCFREQ/1000000);
	printf("CPU frequency: %d MHz\n", CPUFREQ/1000000);
	for(;;) {
		printf("BUS_EXPLORER:> ");
		length = uart_scan(buffer, 64, 1);
		printf("\n");
		if(!length) continue; // nothing to be done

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
			" usbhost                      - run the USB host stack, print HID reports (any key stops)\n"
			" loadexe [file]               - load a PS-X EXE from the SD card and boot it\n"
			" mcload [1|2] [file]          - load a 128 KB .mcd memory card image and insert it\n"
			" mcsave [1|2] [file]          - save memory card 1 or 2 to a file on the SD card\n"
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
        fres = f_opendir(&dir, "SD:");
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
                printf("Insufficient arguments. Usage:\nloadfile <filename> <start address hex>\n");
            } else {
                // load file from sd card
                char filepath[64] = "SD:";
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
            char filepath[64] = "SD:";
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
                char filepath[64] = "SD:";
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
        else if (!strcmp(command, "mcload") || !strcmp(command, "mcsave")) {
            if ((arg0 == NULL) || (arg1 == NULL) || (strcmp(arg0, "1") && strcmp(arg0, "2"))) {
                printf("Usage: %s <1|2> <filename>\n", command);
            } else if (!strcmp(command, "mcload")) {
                memcard_load((unsigned)(arg0[0] - '0'), arg1);
            } else {
                memcard_save((unsigned)(arg0[0] - '0'), arg1);
            }
        }
        else if (!strcmp(command, "loadexe")) {
            if (arg0 == NULL) {
                printf("Insufficient arguments. Usage:\nloadexe <filename>\n");
            } else {
                load_exe(arg0);
            }
        }
    	else {
    		printf("Invalid command. Type 'help' to see all commands.\n");
    	}

	}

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


void usb_host_console(void) {
    if (!usb_app_init()) {
        printf("USB host stack failed to start.\n");
        return;
    }
    printf("USB host running. Press any key to stop.\n");

    #ifndef SERIAL_LSR_RDR
    #define SERIAL_LSR_RDR 0x01
    #endif

    // the stack stays initialized; running this again picks up where it left off
    while ((DEV_UART2->LSR & SERIAL_LSR_RDR) == 0) {
        usb_app_task();
    }
    (void)uart_getc();
    printf("USB host stopped.\n");
}

void load_exe(const char* filename) {
    char filepath[64] = "SD:";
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
    char filepath[64] = "SD:";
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
    char filepath[64] = "SD:";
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
