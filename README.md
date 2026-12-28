# psxtang - PlayStation for Sipeed Tang Console 138k

psxtang implements the PlayStation console on the Tang Console 138k FPGA development board.

## Special Thanks
This needs to be put this the top, since this core would not be possible without LOTS of help. 
* Playstation for the MiSTer Platform (https://github.com/mister-devel/psx_mister)
  * Nearly all of the PSX core RTL was borrowed from the MiSTer implementation.
  * Updated to commit 4708b47 (2026-11-23)
* pocket_psx_core for the Analog Pocket (https://github.com/akoaysigod/pocket_psx_core)
  * The shrinky dink GTE in this project, "gte_small.vhd", was an absolute game changer for me. Gowin tools, or hardware, or both STRUGGGGLED with the MiSTer GTE implementation.
* All of nand2mario's work on tangcore(s). Particularly the BL616 firmware and the HDMI support.
  * https://github.com/nand2mario/tangcore/
  * https://github.com/nand2mario/snestang/
  * https://github.com/nand2mario/firmware-bl616/
* Hà Thạch's fantastic TinyUSB for gamepads (https://github.com/hathach/tinyusb)
* The lovely FatFS filesystem library by ChaN (https://elm-chan.org/fsw/ff/)
* Dan Gisselquist's SDSPI for SD card support (https://github.com/ZipCPU/sdspi)

## Features
* All PlayStation hardware is implemented on the FPGA with cycle accuracy:
  * CPU (CW33000, MIPS R3000A compatible) with 4kB I-cache, write buffer, 1kB scratchpad
  * Geometry Transformation Engine (GTE)
  * Motion Decoder (MDEC)
  * GPU and its 1 MB VRAM (implmented in DDR3 memory)
  * SPU and its 512 kB ARAM (implemented in DDR3 memory)
  * 2 MB main RAM (implemented in SDRAM memory)
  * 512 kB BIOS region (also in SDRAM)
  * CD-ROM
  * Joypads (currently only USB gamepads have been tested)
  * Memory cards (virtual, loaded files on SD card)
  * Other peripherals (DMA, timers, IRQ)

## Hardware Requirements
* Tang Console 138k is required. Core will not fit in the logic of the Tang Console 60k, and the hard RISC-V AE350 CPU on the GW5AST-138K is used in this core.
* SDRAM on 40-pin expansion board. Minimum size is 2.5 MB, so the standard Tang Console SDRAM add-on with dual Winbond W9825G6KH-6 chips (32 MB each, 64 MB total) works just fine.
* SD card big enough to hold your games.

## AI Notice
I tried. A lot. Much of this work was done without any AI tools, I even got a buggy PlayStation bootscreen logo to appear all by myself. But I'm simply not as efficient or skilled as Claude. After finally giving in, AI tools were used mainly in the following areas:
* Bugfixes, particularly clock crossings.
* Timing constraints. Special effort was required for the SDRAM.
* Finding strange undocumented Gowin issues and solving them.
  * Like the RISC-V AE350 hard processor's instability when using two different clock nets for AHB and APB (even though the example code does that).
  * Or buggy RAM inference if you have a big enough memory that it needs to multiplex over multiple block RAMs and there's a read enable signal. They don't hold the multiplexer when read enable is low. That was a fun one.
* Most of the RISC-V software work. I started it, Claude finished it.
* On-Screen Display (OSD)

## Custom (mostly human) work for this project
* DDR3 framebuffer with interlaced video support
* DDR3 arbiter
* AHB / APB bridges to memory (DDR3 and SDRAM), to PlayStation control, and to the Wishbone interface used for the SD card
* UART-based controls for the FPGA and loading DDR3 memory (e.g. the AE350's firmware)
* Converting MiSTer / Altera primitives and macros to Gowin stuff

## Usage notes

To run this core, you will need the following:
1. psxtang.bin in your SD card. Use the path "/cores/console138k/"
2. psxtang-firmware.bin in the same directory on the SD card
3. Updated BL616 firmware. See https://github.com/GyrocopterLLC/firmware-bl616 for instructions.
4. Playstation bios (please provide this yourself, search for it online it's not too hard to find) saved in the SD card at "/psx/bios". The file name should end with "*.bin" but you don't have to use any particular name for the file.
5. Games (*.cue / *.bin files) saved in "/psx/games/" on your SD card. 

## Startup instructions
1. Insert the SD card, connect an HDMI monitor, and plug in the USB-C power to your Tang Console board.
2. Select "Playstation" from the tangcore options menu. You'll need a low-speed USB controller if you're using the default tangcore "monitor.bin" bitstream.
3. After the core loads, you'll see a main menu. You can open or close the main menu by either pressing and holding Select and Start for ~1 second, or by pressing the Home button if your controller has it. 
4. Navigate to BIOS, select your bios *.bin file, and the psx core start automatically. Enjoy the classic PlayStation logo. 
5. Re-open the menu, navigate to "Load disc...", and select your game. The psx core will restart with the game inserted.
6. You can also use the menu to load a memory card file (you can bring one over from an emulator, for example) or to create a new file for a blank memory card. Default memory card location is "/psx/memcard/"

## Testing status
Only a few games have been tested so far, and none to completion.
The following games seem to be working nicely.
* Crash Bandicoot
* Spyro the Dragon
* Final Fantasy VIII
* Castlevania Symphony of the Night
* Vagrant Story

Visible bugs were seen in Tekken 3, but the game is still playable. Some character polygons clip or go transparent as the character moves closer to the camera.

## Build notes
Software available at https://www.gowinsemi.com/en/support/download_eda/
### FPGA Bitstream
Gowin IDE v1.9.12.03 was used to build this core. There is currently a newer version available (v1.9.12.04) but I found it did weird things with block ram inference, like synthesizing read-before-write memories which are not supported by place and route. Use the psxtang.gprj file and open it with Gowin IDE. In case it loses all the user settings, make sure to set the following different from defaults:
* Synthesize / General:
  * Top Module/Entity: top
  * Verilog Language: System Verilog 2017
  * VHDL Language: VHDL 2019
* Place & Route / General:
  * All values "True" except "Generate Plain Text Timing Report", "Show All Warnings", and "Convert SDP32/36 to SDP16/18"
* Place & Route / Dual-Purpose Pin:
  * Check "Use SSPI as regular IO" and "Use CPU as regular IO"

Note that it takes a while to build this core. My meh computer chugs through it in about 30 minutes.

### RISC-V AE350 software 
The RISC-V code was compiled with the Gowin-provided AE350 RDS IDE download, but not necessary with the IDE. The download includes a loosely redecorated Eclipse IDE which requires a license to use. But it also includes a handful of Cygwin-based GCC compilers. To build, install the IDE, load the "cygwin-andes.bat" under "AndeSight_RDS_v511\toolchains\nds32le-elf-mculib-v5" to start a Cygwin terminal, navigate to the "software/psxtang-firmware" folder in this project, and execute "make".

The BL616 firmware lives in another GitHub repository: https://github.com/GyrocopterLLC/firmware-bl616
