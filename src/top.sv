

//`define DISABLE_PSX

module top(
input           CLK, // V22 - 50MHz
input           RESETN, // AA13 - S1 - active low

input           LOADER_RXD, // V14 - connected to BL616 Tx
output          LOADER_TXD, // U15 - connected to BL616 Rx

input           UART2_RXD, // R19 - SDRAM1 D0 (Pin 1)
output          UART2_TXD, // P19 - SDRAM1 D1 (Pin 2)

// SD card
inout           SD_CMD,
inout [3:0]     SD_DATA,
output          SD_CLK,

// USB 1.1 host port (full / low speed, soft PHY)
inout           USB1_P,
inout           USB1_N,

inout           USB2_P,
inout           USB2_N,

// USB 2.0 Type-C. Unused, set as input with PULL=NONE
input           USB_RXDN,
input           USB_RXDP,
input           USB_TXDP,
input           USB_TXDN,
input           USB_TERM_RXDP,
input           USB_TERM_RXDN,
input           USB_DP_PULL,

// DDR3 Memory
// output      DDR3_INIT,
output [2:0]    DDR3_BANK,
output          DDR3_CS_N,
output          DDR3_RAS_N,
output          DDR3_CAS_N,
output          DDR3_WE_N,
output          DDR3_CK,
output          DDR3_CK_N,
output          DDR3_CKE,
output          DDR3_RESET_N,
output          DDR3_ODT,
output [14:0]   DDR3_ADDR,
output [1:0]    DDR3_DM,
inout [15:0]    DDR3_DQ,
inout [1:0]     DDR3_DQS,
inout [1:0]     DDR3_DQS_N,

// JTAG
input           TCK_IN, // V20 - SDRAM1_A12 (Pin 19)
input           TMS_IN, // W21 - SDRAM1 D12 (Pin 14) (next to ground)
input           TRST_IN,// Y21 - SDRAM1 A11 (Pin 22)
input           TDI_IN, // W22 - SDRAM1 D13 (Pin 13) (next to +5V)
output          TDO_OUT,// Y22 - SDRAM1 A9  (Pin 21)

// HDMI video out
output          tmds_clk_p,
output          tmds_clk_n,
output [2:0]    tmds_d_p,
output [2:0]    tmds_d_n,

// GPIO from PSX for testing
//inout       [7:0]   PSX_GPIO, // SDRAM_D2, D3, D4, D5, D6, D7, D15, D14 (U21, T21, R17, P16, T18, R18, W17, V17)

// SDRAM
inout      [15:0]   SDRAM_DQ,    // 16 bit bidirectional data bus
output     [12:0]   SDRAM_A,     // 13 bit multiplexed address bus
output              SDRAM_DQML,  // two byte masks
output              SDRAM_DQMH,  //
output      [1:0]   SDRAM_BA,    // two banks
output              SDRAM_nCS,   // a single chip select
output              SDRAM_nWE,   // write enable
output              SDRAM_nRAS,  // row address select
output              SDRAM_nCAS,  // columns address select
output              SDRAM_CLK,   // clock for chip

output              TEST_DDR3_INIT_DONE

);

`default_nettype none

//assign USB1_P_CLONE = USB1_P;
//assign USB1_N_CLONE = USB1_N;

// assign LOADER_TXD = 1'b1; // Idle (high) because we don't send anything

localparam VIDEOID = 4;
localparam VIDEO_REFRESH = 60.0;
localparam CLKFRQ = 74250;
localparam AUDIO_BIT_WIDTH = 16;
localparam AUDIO_OUT_RATE = 44100;
//localparam AUDIO_DELAY = CLKFRQ * 1000 / AUDIO_OUT_RATE / 2;


logic CORE_CLK;
logic DDR_CLK;
logic AHB_CLK;
logic APB_CLK;
logic RTC_CLK;

logic DDR3_MEMORY_CLK; // 350 MHz
logic DDR3_CLK_IN;     // 50 MHz used for initialization of DDR3
logic DDR3_LOCK;       // DDR3 PLL is ready and locked
logic DDR3_STOP;       // DDR3 clock commanded to stop by DDR3 controller

logic psx_clk1x;
logic psx_clk2x;
logic psx_clk3x;
logic psx_clk3x_p;
logic psx_pll_lock;

logic               psx_clkvid /* synthesis syn_keep = 1 */; // PSX video clock (53.75)

logic               clk27 /* synthesis syn_keep = 1 */;
logic               clkhdmi /* synthesis syn_keep = 1 */; // HDMI clock (74.25)
logic               clkhdmi_x5 /* synthesis syn_keep = 1 */; // tmds clock (371.25)

// APB to SDRAM bridge signals
logic   [26:0]      sdr_bridge_addr;
logic   [31:0]      sdr_bridge_rd_dat;
logic   [31:0]      sdr_bridge_wr_dat;
logic               sdr_bridge_ack;
logic               sdr_bridge_rnw;
logic               sdr_bridge_req;


// PSX to SDRAM signals
logic               sdr_refresh;
logic   [31:0]      sdr_sdram_din;
logic   [31:0]      sdr_sdram_dout32;
logic   [24:0]      sdram_addr;
logic   [1:0]       sdram_cntDMA;
logic   [3:0]       sdram_be;
logic               sdram_req;
logic               sdram_ack;
logic               sdram_readack;
logic               sdram_writeack;
logic               sdram_rnw;
logic               sdram_dma;
logic               sdram_cache;
logic   [3:0]       cache_wr;
logic   [31:0]      cache_data;
logic   [7:0]       cache_addr;
logic               dma_wr;
logic               dma_reqprocessed;
logic   [31:0]      dma_data;

logic   [22:0]      sdram_dmafifo_adr;
logic   [31:0]      sdram_dmafifo_data;
logic               sdram_dmafifo_empty;
logic               sdram_dmafifo_read;

assign sdram_ack = sdram_readack | sdram_writeack;

logic               psx_reset;


logic               cpu_controlled_reset;
logic               isPaused;
logic               paused;
logic               loadExe;
logic   [31:0]      exe_initial_pc;
logic   [31:0]      exe_initial_gp;
logic   [31:0]      exe_load_address;
logic   [31:0]      exe_file_size;
logic   [31:0]      exe_stackpointer;
logic               fastboot;
logic               ram8mb;

assign psx_reset = (~RESETN) || (~ddr_init_done) || (~APB_PRSTN) || cpu_controlled_reset;

logic               rv_reset;

logic               ddr_init_done;
logic               ddr3_memory_clk_div4; // ddr phy interface clock (87.5 MHz)
logic               ddr_cmd_ready;
logic               ddr_cmd;
logic               ddr_cmd_en;
logic   [31:0]      ddr_cmd_addr;
logic               ddr_data_ready;
logic   [127:0]     ddr_wr_data;
logic               ddr_wdata_en;
logic   [ 15:0]     ddr_wdata_mask;
logic   [127:0]     ddr_rd_data;
logic               ddr_rd_valid;
logic               ddr_rd_end;

logic               mem_busy;
logic               mem_wr_en;
logic               mem_rd_en;
logic   [15:0]      mem_be;

logic   [63:0]      DDR_HRDATA; // RISC-V input
logic               DDR_HREADY; // RISC-V input
logic   [1:0]       DDR_HRESP;  // RISC-V input
logic   [31:0]      DDR_HADDR;  // RISC-V output
logic   [2:0]       DDR_HBURST; // RISC-V output
logic   [3:0]       DDR_HPROT;  // RISC-V output
logic   [2:0]       DDR_HSIZE;  // RISC-V output
logic   [1:0]       DDR_HTRANS; // RISC-V output
logic   [63:0]      DDR_HWDATA; // RISC-V output
logic               DDR_HWRITE; // RISC-V output
logic               DDR_HCLK;   // RISC-V output
logic               DDR_HRSTN;  // RISC-V output

logic   [31:0]      APB_PRDATA;     // RISC-V input
logic               APB_PREADY;     // RISC-V input
logic               APB_PSLVERR;    // RISC-V input
logic   [31:0]      APB_PADDR;      // RISC-V output
logic               APB_PENABLE;    // RISC-V output
logic               APB_PSEL;       // RISC-V output
logic   [31:0]      APB_PWDATA;     // RISC-V output
logic               APB_PWRITE;     // RISC-V output
logic   [2:0]       APB_PPROT;      // RISC-V output
logic   [3:0]       APB_PSTRB;      // RISC-V output
logic               APB_PCLK;       // RISC-V output
logic               APB_PRSTN;      // RISC-V output

logic               apb2sdram_psel;
logic   [31:0]      apb2sdram_prdata;
logic               apb2sdram_pslverr;
logic               apb2sdram_pready;
logic               apb_psx_control_psel;
logic   [31:0]      apb_psx_control_prdata;
logic               osd_psel;               // OSD at APB offset 0x60..0x7F (osd_apb)
logic   [31:0]      osd_prdata;
logic               con_psel;               // console at APB offset 0x80..0x9F (apb_console)
logic   [31:0]      con_prdata;
logic               con_irq;
logic               apb_psx_control_pslverr;
logic               apb_psx_control_pready;
logic   [6:0]       apb_psx_control_paddr;  // APB_PADDR - 0x20: offset within its 64 byte window
logic   [31:0]      pad1_state;             // controller ports, APB_PCLK domain (see apb_psx_control.sv)
logic   [31:0]      pad1_analog;
logic   [31:0]      pad2_state;
logic   [31:0]      pad2_analog;
logic               memcard1_available;     // APB_PCLK domain, from apb_psx_control
logic               memcard2_available;
logic               memcard1_written_psx;   // psx_clk2x pulse per PSX write to the card data
logic               memcard2_written_psx;
logic               memcard1_written_apb;   // the same, in APB_PCLK
logic               memcard2_written_apb;

// PSX video
logic               psx_vsync, psx_hsync, psx_de, psx_ce;
logic               psx_interlace;
logic   [7:0]       psx_r, psx_g, psx_b;
logic               psx_hblank, psx_vblank;
assign psx_de = (~psx_hblank) & (~psx_vblank);

// PSX audio
logic [AUDIO_BIT_WIDTH-1:0] psx_audio_l;
logic [AUDIO_BIT_WIDTH-1:0] psx_audio_r;
logic                       psx_audio_clock;    // steady sample rate square wave (psx_clk1x domain)
logic                       psx_audio_valid;    // new psx_audio_l/r pair (psx_clk1x domain)

// HDMI audio (clkhdmi domain)
logic [AUDIO_BIT_WIDTH-1:0] hdmi_audio_l = '0;
logic [AUDIO_BIT_WIDTH-1:0] hdmi_audio_r = '0;
logic                       hdmi_audio_clock;

logic   [10:0]      psx_vid_width;
logic   [9:0]       psx_vid_height;

// frame buffer video output
logic               vout_de, vout_hs, vout_vs;
logic   [7:0]       vout_r, vout_g, vout_b;
logic   [10:0]      cx; // currently outputting x coordinate
logic   [ 9:0]      cy; // currently outputting y coordinate
// after the OSD (osd_apb: the frame buffer's video 4 clocks later, menu drawn in), to fb_to_hdmi
logic               hdmi_de, hdmi_hs, hdmi_vs;
logic   [7:0]       hdmi_r, hdmi_g, hdmi_b;
logic   [10:0]      hdmi_cx;
logic   [ 9:0]      hdmi_cy;

// logic               clk_audio; // 32kHz enable signal (not actually a clock)
// logic [$clog2(AUDIO_DELAY)-1:0] audio_divider;
// logic [AUDIO_BIT_WIDTH-1:0] audio_sample;
// logic               audio_ena;

// super easy APB address mapping
// and control signal routing based on the active PSEL, with a default fallback
//
// PREADY and PSLVERR are constants. Both slaves are zero wait state (they raise PREADY in the first
// access phase cycle of every transfer and never signal an error), so this is what the AE350 saw
// before. Inside the AE350 PREADY reaches the EXTS AHB outputs combinationally, so a decoded PREADY
// put this mux in series with the SD card controller in one ahb_clk cycle (the worst ahb_clk paths).
// A slave that needs wait states or errors has to bring the decode back.
assign APB_PREADY  = 1'b1;
assign APB_PSLVERR = 1'b0;

always_comb begin
    apb2sdram_psel = 0;
    apb_psx_control_psel = 0;
    osd_psel = 0;
    con_psel = 0;
    if(APB_PSEL && (APB_PADDR[7:5] == 3'b000)) begin // APB2SDRAM at offset 0x00
        apb2sdram_psel = 1;
        APB_PRDATA = apb2sdram_prdata;
    end else if(APB_PSEL && (APB_PADDR[7:5] == 3'b001 || APB_PADDR[7:5] == 3'b010)) begin // APB_PSX_CONTROL at offset 0x20..0x5F
        apb_psx_control_psel = 1;
        APB_PRDATA = apb_psx_control_prdata;
    end else if(APB_PSEL && (APB_PADDR[7:5] == 3'b011)) begin // OSD at offset 0x60..0x7F
        osd_psel = 1;
        APB_PRDATA = osd_prdata;
    end else if(APB_PSEL && (APB_PADDR[7:5] == 3'b100)) begin // console at offset 0x80..0x9F
        con_psel = 1;
        APB_PRDATA = con_prdata;
    end else begin
        APB_PRDATA = 32'h0;
    end
end

logic   [31:0]      EXTS_HRDATA;    // RISC-V input
logic               EXTS_HREADYIN;  // RISC-V input
logic               EXTS_HRESP;     // RISC-V input
logic   [31:0]      EXTS_HADDR;     // RISC-V output
logic   [2:0]       EXTS_HBURST;    // RISC-V output
logic   [3:0]       EXTS_HPROT;     // RISC-V output
logic               EXTS_HSEL;      // RISC-V output
logic   [2:0]       EXTS_HSIZE;     // RISC-V output
logic   [1:0]       EXTS_HTRANS;    // RISC-V output
logic   [31:0]      EXTS_HWDATA;    // RISC-V output
logic               EXTS_HWRITE;    // RISC-V output
logic               EXTS_HCLK;      // RISC-V output
logic               EXTS_HRSTN;     // RISC-V output

// SD controller wishbone b4 pipelined bus
logic               sd_cyc;         // sd controller input
logic               sd_stb;         // sd controller input
logic               sd_we;          // sd controller input
logic   [31:0]      sd_ahb_bus_addr;// sd controller input (full 32 bit width AHB bus address)
logic   [2:0]       sd_addr;        // sd controller input
logic   [31:0]      sd_wdata;       // sd controller input
logic   [3:0]       sd_sel;         // sd controller input
logic               sd_stall;       // sd controller output
logic               sd_ack;         // sd controller output
logic   [31:0]      sd_rdata;       // sd controller output

// EXTS wishbone bus from ahb2wb, shared by the SD controller (offset 0x0000), the USB hosts
// (port 1 at offset 0x1000, port 2 at 0x2000) and the CD image bridge (0x3000)
logic               exts_wb_cyc;
logic               exts_wb_stb;
logic               exts_wb_we;
logic   [31:0]      exts_wb_wdata;
logic   [3:0]       exts_wb_sel;
logic               exts_wb_stall;
logic               exts_wb_ack;
logic   [31:0]      exts_wb_rdata;

// USB host
logic               usb_clk;        // 48 MHz
logic               usb_pll_lock;
logic               usb_rst;
logic               usb_cyc;
logic               usb_stb;
logic               usb_stall;
logic               usb_ack;
logic   [31:0]      usb_rdata;
logic               usb_irq;
logic               usb2_cyc;
logic               usb2_stb;
logic               usb2_stall;
logic               usb2_ack;
logic   [31:0]      usb2_rdata;
logic               usb2_irq;

// CD image bridge (EXTS offset 0x3000, see cd_bridge.vhd)
logic               cd_cyc;
logic               cd_stb;
logic               cd_stall;
logic               cd_ack;
logic   [31:0]      cd_rdata;
logic               cd_irq;
logic               cd_has_cd;          // psx_clk1x domain, from cd_bridge
logic               cd_lid_open;
logic               cd_fast;
logic   [31:0]      cd_trackinfo_data;
logic   [8:0]       cd_trackinfo_addr;
logic               cd_trackinfo_write;
logic               cd_hps_req;         // psx_clk1x domain, from cd_top
logic   [31:0]      cd_hps_lba;
logic               cd_hps_ack;
logic               cd_hps_write;
logic   [15:0]      cd_hps_data;

// AE350 user interrupts (PLIC sources GP0..GP15 for EXT_INT[0..15])
logic   [15:0]      ext_int;

logic               rv_mem_busy; // RISC-V memory bus
logic               rv_mem_wren;
logic               rv_mem_rden;
logic   [31:0]      rv_mem_addr;
logic   [127:0]     rv_mem_wdata;
logic   [15:0]      rv_mem_be;
logic   [127:0]     rv_mem_rdata;
logic               rv_mem_rd_valid;
logic               ldr_mem_busy; // loader memory bus
logic               ldr_mem_wren;
logic   [31:0]      ldr_mem_addr;
logic   [127:0]     ldr_mem_wdata;
logic               ldr_mem_rden;
logic   [127:0]     ldr_mem_rdata;
logic               ldr_mem_rdvalid;


// PSX DDR memory bus
logic psx_mem_busy, psx_mem_wren, psx_mem_rden, psx_mem_rdvalid;
logic [127:0] psx_mem_wrdata, psx_mem_rddata;
logic [31:0] psx_mem_addr;
logic [15:0] psx_mem_wrstrb;

// Frame buffer DDR memory bus
logic fb_mem_busy, fb_mem_wren, fb_mem_rden, fb_mem_rdvalid;
logic [127:0] fb_mem_wrdata, fb_mem_rddata;
logic [31:0] fb_mem_addr;
logic [15:0] fb_mem_wrstrb;
assign fb_mem_wrstrb = 16'hFFFF; // always writes full words
assign fb_mem_addr[3:0] = 4'b0000; // align to 16-byte words (128-bit)
assign fb_mem_addr[31:24] = 8'b00000100; // offset memory address by 64 MB (0x0400.0000)

logic               sd_cmd_in, sd_cmd_out, sd_cmd_t;
logic [3:0]         sd_data_in, sd_data_out, sd_data_t;

assign mem_busy = !(ddr_cmd_ready && ddr_data_ready);

assign ddr_cmd_en = (mem_wr_en || mem_rd_en) & (!mem_busy);
assign ddr_wdata_en = (mem_wr_en) && (!mem_busy);
assign ddr_wdata_mask = ~mem_be;
assign ddr_cmd = mem_rd_en;

// DDR3 path debug words (see the ddr_arbiter instance)
logic   [31:0]      ddr_dbg0, ddr_dbg1, ddr_dbg2, ddr_dbg3;
logic   [15:0]      arb_dbg;
// frame buffer read path debug (apb_psx_control REG_FBDBG)
logic               fb_dbg_clear;
logic   [15:0]      fb_dbg_underrun_lines, fb_dbg_max_rd_latency;
logic   [31:0]      fb_dbg_wr;

// PSX DDR memory bus
logic               PSXDDR_BUSY;
logic   [63:0]      PSXDDR_DOUT;
logic               PSXDDR_DOUT_READY;
logic   [ 7:0]      PSXDDR_BURSTCNT;
logic   [27:0]      PSXDDR_ADDR;
logic   [63:0]      PSXDDR_DIN;
logic   [ 7:0]      PSXDDR_BE;
logic               PSXDDR_WE;
logic               PSXDDR_RD;

//logic   [ 7:0]      psx_gpio_out;
//logic   [ 7:0]      psx_gpio_in;
//logic   [ 7:0]      psx_gpio_tris;

// PLL_AE350 - clocks for the RISC-V hardware processor
Gowin_PLL_AE350_200M u_Gowin_PLL_AE350
(
    .clkout0(DDR_CLK),          // 50MHz    - for test
    .clkout1(CORE_CLK),         // 200MHz
    .clkout2(),                 // 50MHz    - for test
    .clkout3(),                 // 50MHz    - for test
    .clkout4(RTC_CLK),          // 10MHz
    .clkin(CLK),
    .init_clk(CLK),
    .enclk0(1'b1),
    .enclk1(1'b1),
    .enclk2(1'b1),
    .enclk3(1'b1),
    .enclk4(1'b1)
);

// For ease of routing, reduce clock inter-skew by wiring to same 50 MHz clock
// May have led to instability due to AE350 core expecting AHB = APB (APB2AHB_CE = 1)
assign AHB_CLK = DDR_CLK;
assign APB_CLK = DDR_CLK;

// PLL_DDR3 - specific for the DDR3 external memory
Gowin_PLL_DDR3 u_Gowin_PLL_DDR3
(
    .lock(DDR3_LOCK),
    .clkout0(DDR3_CLK_IN),          // 50MHz
    .clkout2(DDR3_MEMORY_CLK),      // 350MHz
    .clkin(CLK),
    .init_clk(CLK),
    .reset(1'b0),                   // Enforce
    .enclk0(1'b1),
    .enclk2(DDR3_STOP)
);

Gowin_PLL_PSX u_Gowin_PLL_PSX
(
    .clkin(CLK), //input  clkin
    .init_clk(CLK), //input  init_clk
    .enclk0(1'b1), //input  enclk0
    .enclk1(1'b1), //input  enclk1
    .enclk2(1'b1), //input  enclk2
    .enclk3(1'b1), //input  enclk3
    .clkout0(psx_clk1x), //output  clkout0 (33.8542)
    .clkout1(psx_clk2x), //output  clkout1 (67.7083)
    .clkout2(psx_clk3x), //output  clkout2 (101.5625)
    .clkout3(psx_clk3x_p), //output  clkout3 (101.5625), phase 90deg
    .lock(psx_pll_lock), //output  lock
    .reset(1'b0) //input  reset
);

pll_clkvid u_pll_clkvid(
    .clkin(CLK), //input  clkin
    .init_clk(CLK), //input  init_clk
    .enclk0(1'b1), //input  enclk0
    .clkout0(psx_clkvid), //output  clkout0 (clkin * 43 / 40 = 53.75)
    .lock(), //output  lock
    .reset(1'b0) //input  reset
);

pll_27 u_pll_27(
    .clkin(CLK), //input  clkin
    .init_clk(CLK), //input  init_clk
    .enclk0(1'b1), //input  enclk0
    .clkout0(clk27), //output  clkout0
    .lock(), //output  lock
    .reset(1'b0) //input  reset
);

pll_hdmi u_pll_hdmi(
    .clkin(clk27), //input  clkin
    .init_clk(CLK), //input  init_clk
    .enclk0(1'b1), //input  enclk0
    .enclk1(1'b1), //input  enclk1
    .clkout0(clkhdmi), //output  clkout0 (clkin * 41.25 / 15 = 74.25)
    .clkout1(clkhdmi_x5), // output  clkout1 (clkin * 41.25 / 3 = 371.25)
    .lock(), //output  lock
    .reset(1'b0) //input  reset
);

DDR3_Memory_Interface_Top u_ddr3
(
    .memory_clk              (DDR3_MEMORY_CLK),
    .pll_stop                (DDR3_STOP),
    .clk                     (DDR3_CLK_IN),
    .pll_lock                (DDR3_LOCK),
    .rst_n                   (RESETN),
    .cmd_ready               (ddr_cmd_ready),
    .cmd                     ({2'b00,ddr_cmd}),
    .cmd_en                  (ddr_cmd_en),
	.addr                    ({ddr_cmd_addr[29:1]}), // AHB is byte-addressed, but DDR is 16-bit. Drop the lowest address bit.
	.wr_data_rdy             (ddr_data_ready),
	.wr_data                 (ddr_wr_data),
	.wr_data_en              (ddr_wdata_en),
	.wr_data_end             (ddr_wdata_en),
    .wr_data_mask            (ddr_wdata_mask),
    .rd_data                 (ddr_rd_data),
    .rd_data_valid           (ddr_rd_valid),
    .rd_data_end             (ddr_rd_end),
    .sr_req                  (1'b0),
    .ref_req                 (1'b0),
	.sr_ack                  (),  // output, nc
    .ref_ack                 (),  // output, nc
	.init_calib_complete     (ddr_init_done),
	.clk_out                 (ddr3_memory_clk_div4),
	.ddr_rst                 (),  // output, nc
    .burst                   (1'b1),
	.O_ddr_addr              (DDR3_ADDR),
    .O_ddr_ba                (DDR3_BANK),
    .O_ddr_cs_n              (DDR3_CS_N),
    .O_ddr_ras_n             (DDR3_RAS_N),
    .O_ddr_cas_n             (DDR3_CAS_N),
    .O_ddr_we_n              (DDR3_WE_N),
    .O_ddr_clk               (DDR3_CK),
    .O_ddr_clk_n             (DDR3_CK_N),
    .O_ddr_cke               (DDR3_CKE),
    .O_ddr_odt               (DDR3_ODT),
    .O_ddr_reset_n           (DDR3_RESET_N),
    .O_ddr_dqm               (DDR3_DM),
    .IO_ddr_dq               (DDR3_DQ),
    .IO_ddr_dqs              (DDR3_DQS),
    .IO_ddr_dqs_n            (DDR3_DQS_N)
);
//assign DDR3_ADDR[14] = 1'b0;

RiscV_AE350_SOC_Top u_riscv(
    // Force a single instruction:
    // JALR x0, 0(x0)
    // 0x0000_0067
    // unconditional jump to address 0
    .ROM_HRDATA(32'h0000_0067),
    .ROM_HREADY(1'b1),
    .ROM_HRESP(1'b0),
    .ROM_HADDR(),
    .ROM_HTRANS(),
    .ROM_HWRITE(),
    .ROM_HCLK(),
    .ROM_HRSTN(),

    .DDR_HRDATA,
    .DDR_HREADY,
    .DDR_HRESP(DDR_HRESP[0]),
    .DDR_HADDR,
    .DDR_HBURST,
    .DDR_HPROT,
    .DDR_HSIZE,
    .DDR_HTRANS,
    .DDR_HWDATA,
    .DDR_HWRITE,
    .DDR_HCLK,
    .DDR_HRSTN,

    .EXTS_HRDATA,
    .EXTS_HREADYIN,
    .EXTS_HRESP,
    .EXTS_HADDR,
    .EXTS_HBURST,
    .EXTS_HPROT,
    .EXTS_HSEL,
    .EXTS_HSIZE,
    .EXTS_HTRANS,
    .EXTS_HWDATA,
    .EXTS_HWRITE,
    .EXTS_HCLK,
    .EXTS_HRSTN,

    .TCK_IN,
    .TMS_IN,
    .TRST_IN,
    .TDI_IN,
    .TDO_OUT,
    .TDO_OE(),

    .UART2_TXD(UART2_TXD),
    .UART2_RTSN(),
    .UART2_RXD(UART2_RXD),
    .UART2_CTSN(1'b0),
    .UART2_DCDN(1'b0),
    .UART2_DSRN(1'b0),
    .UART2_RIN(1'b0),
    .UART2_DTRN(),
    .UART2_OUT1N(),
    .UART2_OUT2N(),

    .APB_PRDATA,
    .APB_PREADY,
    .APB_PSLVERR,
    .APB_PADDR,
    .APB_PENABLE,
    .APB_PSEL,
    .APB_PWDATA,
    .APB_PWRITE,
    .APB_PPROT,
    .APB_PSTRB,
    .APB_PCLK,
    .APB_PRSTN,

    .EXT_INT(ext_int),

    .CORE_CLK,
    .DDR_CLK,
    .AHB_CLK,
    .APB_CLK,
    .RTC_CLK,
    .POR_RSTN(!rv_reset),
    .HW_RSTN(!rv_reset)
);

ahb_to_mem_adapter u_ahb_mem_adpt(
    .hclk(DDR_HCLK),
    .hresetn(DDR_HRSTN),
    .haddr(DDR_HADDR),
    .hsize(DDR_HSIZE),
    .htrans(DDR_HTRANS),
    .hwstrb(8'b11111111),
    .hwdata(DDR_HWDATA),
    .hwrite(DDR_HWRITE),
    .hsel(1'b1),
    .hready(1'b1),
    .hrdata(DDR_HRDATA),
    .hreadyout(DDR_HREADY),
    .hresp(DDR_HRESP),

    .mem_clk_i(ddr3_memory_clk_div4),
    .mem_resetn_i(ddr_init_done),
    .mem_busy_i(rv_mem_busy),
    .mem_wr_en_o(rv_mem_wren),
    .mem_rd_en_o(rv_mem_rden),
    .mem_addr_o(rv_mem_addr),
    .mem_byte_enable_o(rv_mem_be),
    .mem_wr_data_o(rv_mem_wdata),
    .mem_rd_data_i(rv_mem_rdata),
    .mem_rd_data_valid_i(rv_mem_rd_valid)
);

psx_ddr_adapter_cdc u_psx_ddr_adapter_cdc
(
    .rstn_i(ddr_init_done),
    .psx_reset_i(psx_reset),    // a PSX reset also ends a stuck PSX side request (see the adapter)

    .psx_clk_i(psx_clk2x),
    .psx_busy_o(PSXDDR_BUSY),
    .psx_wr_en_i(PSXDDR_WE),
    .psx_rd_en_i(PSXDDR_RD),
    .psx_addr_i({5'b00001, PSXDDR_ADDR[26:0]}), // ignore the uppermost bit from PSX(bit 27, offset 128MB) and always set it
    .psx_burstcnt_i(PSXDDR_BURSTCNT),
    .psx_byte_enable_i(PSXDDR_BE),
    .psx_wr_data_i(PSXDDR_DIN),
    .psx_rd_data_o(PSXDDR_DOUT),
    .psx_rd_data_valid_o(PSXDDR_DOUT_READY),

    .ddr_clk_i(ddr3_memory_clk_div4),
    .ddr_busy_i(psx_mem_busy),
    .ddr_wr_en_o(psx_mem_wren),
    .ddr_rd_en_o(psx_mem_rden),
    .ddr_addr_o(psx_mem_addr),
    .ddr_wr_data_o(psx_mem_wrdata),
    .ddr_byte_enable_o(psx_mem_wrstrb),
    .ddr_rd_data_i(psx_mem_rddata),
    .ddr_rd_data_valid_i(psx_mem_rdvalid),

    .dbg_state_o(ddr_dbg0),
    .dbg_count_o(ddr_dbg1)
);

ddr_arbiter u_arb
(
    .rstn_i(ddr_init_done),
    .ddr_clk_i(ddr3_memory_clk_div4),

    .ddr1_busy_o(fb_mem_busy),
    .ddr1_wr_en_i(fb_mem_wren),
    .ddr1_rd_en_i(fb_mem_rden),
    .ddr1_addr_i(fb_mem_addr),
    .ddr1_wr_data_i(fb_mem_wrdata),
    .ddr1_wr_strb_i(fb_mem_wrstrb),
    .ddr1_rd_data_o(fb_mem_rddata),
    .ddr1_rd_data_valid_o(fb_mem_rdvalid),

    .ddr2_busy_o(rv_mem_busy),
    .ddr2_wr_en_i(rv_mem_wren),
    .ddr2_rd_en_i(rv_mem_rden),
    .ddr2_addr_i(rv_mem_addr),
    .ddr2_wr_data_i(rv_mem_wdata),
    .ddr2_wr_strb_i(rv_mem_be),
    .ddr2_rd_data_o(rv_mem_rdata),
    .ddr2_rd_data_valid_o(rv_mem_rd_valid),

// lol no ddr for you
//    .ddr3_busy_o(psx_mem_busy),
//    .ddr3_wr_en_i(1'b0),
//    .ddr3_rd_en_i(1'b0),
//    .ddr3_addr_i(32'b0),
//    .ddr3_wr_data_i(128'b0),
//    .ddr3_wr_strb_i(16'b0),
//    .ddr3_rd_data_o(psx_mem_rddata),
//    .ddr3_rd_data_valid_o(psx_mem_rdvalid),

    .ddr3_busy_o(psx_mem_busy),
    .ddr3_wr_en_i(psx_mem_wren),
    .ddr3_rd_en_i(psx_mem_rden),
    .ddr3_addr_i(psx_mem_addr),
    .ddr3_wr_data_i(psx_mem_wrdata),
    .ddr3_wr_strb_i(psx_mem_wrstrb),
    .ddr3_rd_data_o(psx_mem_rddata),
    .ddr3_rd_data_valid_o(psx_mem_rdvalid),

    .ddr4_busy_o(ldr_mem_busy),
    .ddr4_wr_en_i(ldr_mem_wren),
    .ddr4_rd_en_i(ldr_mem_rden),
    .ddr4_addr_i(ldr_mem_addr),
    .ddr4_wr_data_i(ldr_mem_wdata),
    .ddr4_wr_strb_i(16'hFFFF),
    .ddr4_rd_data_o(ldr_mem_rdata),
    .ddr4_rd_data_valid_o(ldr_mem_rdvalid),

    .ddr_busy_i(mem_busy),
    .ddr_wr_en_o(mem_wr_en),
    .ddr_rd_en_o(mem_rd_en),
    .ddr_addr_o(ddr_cmd_addr),
    .ddr_wr_data_o(ddr_wr_data),
    .ddr_wr_strb_o(mem_be),
    .ddr_rd_data_i(ddr_rd_data),
    .ddr_rd_data_valid_i(ddr_rd_valid),

    .dbg_o(arb_dbg)
);

// DDR3 path debug words for the AE350 (apb_psx_control DDRDBG0..3, firmware "ddrdbg"). Read without
// synchronization: they only make sense while the path is stuck.
//   DDRDBG0: psx_ddr_adapter_cdc state (see its dbg_state_o)
//   DDRDBG1: [15:0] read commands issued by the adapter, [31:16] read words it received
//   DDRDBG2: [31] RD [30] WE [29] BUSY [28] DOUT_READY [27:20] BURSTCNT [19:0] ADDR[22:3] (PSX side)
//   DDRDBG3: [31:24] rd/wr request of fb, AE350, psx, loader ports, [23] mem_busy [22] cmd_ready
//            [21] data_ready, [15:0] arbiter (selected port, reads in flight, port FIFO empty)
assign ddr_dbg2 = {PSXDDR_RD, PSXDDR_WE, PSXDDR_BUSY, PSXDDR_DOUT_READY, PSXDDR_BURSTCNT, PSXDDR_ADDR[22:3]};
assign ddr_dbg3 = {fb_mem_rden, fb_mem_wren, rv_mem_rden, rv_mem_wren, psx_mem_rden, psx_mem_wren,
                   ldr_mem_rden, ldr_mem_wren, mem_busy, ddr_cmd_ready, ddr_data_ready, 5'd0, arb_dbg};

logic adc_lrc_rstn, adc_lrc_adcreq, adc_lrc_adcrdy;
logic [13:0] adc_lrc_adcvalue;
logic [9:0] adc_lrc_fscal;
logic [11:0] adc_lrc_offset;
logic [13:0] adc_value_out;

adc_control #(
    .ADC_FSCAL(10'd730),
    .ADC_OFFSET(-1180)
)
adc_lrc_control
(
    .clk_i(AHB_CLK),
    .rst_i(!RESETN),
    .data_o(adc_value_out),
    .adcrstn_o(adc_lrc_rstn),
    .adcreq_o(adc_lrc_adcreq),
    .fscal_o(adc_lrc_fscal),
    .offset_o(adc_lrc_offset),
    .adcrdy_i(adc_lrc_adcrdy),
    .adcvalue_i(adc_lrc_adcvalue)
);

Gowin_ADC_LRC u_adc_lrc(
    .adcrdy(adc_lrc_adcrdy), //output adcrdy
    .adcvalue(adc_lrc_adcvalue), //output [13:0] adcvalue
    .drstn(adc_lrc_rstn), //input drstn
    .adcreqi(adc_lrc_adcreq), //input adcreqi
    .fscal_value(adc_lrc_fscal), //input [9:0] fscal_value
    .offset_value(adc_lrc_offset) //input [11:0] offset_value
);

//assign adc_value_out = 14'd0;

// The UART to the BL616 is shared: uart_link passes loader frames to u_loader and everything
// else to the AE350 console (apb_console), and merges both on the way out.
logic       ldr_rx_valid, ldr_rx_abort, ldr_tx_start, ldr_tx_busy, ldr_tx_frame;
logic [7:0] ldr_rx_data, ldr_tx_data;
logic       con_rx_valid, con_tx_valid, con_tx_pop;
logic [7:0] con_rx_data, con_tx_data;

uart_link #(
    .ClkFrequency(50_000_000),
    .Baud(2_000_000)     // the BL616 (TangCore psx.cpp) and loader_gui.py both use 2 Mbaud
) u_uart_link (
    .clk_i(AHB_CLK),
    .rstn_i(ddr_init_done),
    .RxD_i(LOADER_RXD),
    .TxD_o(LOADER_TXD),
    .ldr_rx_valid_o(ldr_rx_valid),
    .ldr_rx_data_o(ldr_rx_data),
    .ldr_rx_abort_o(ldr_rx_abort),
    .ldr_tx_start_i(ldr_tx_start),
    .ldr_tx_data_i(ldr_tx_data),
    .ldr_tx_busy_o(ldr_tx_busy),
    .ldr_tx_frame_i(ldr_tx_frame),
    .con_rx_valid_o(con_rx_valid),
    .con_rx_data_o(con_rx_data),
    .con_tx_valid_i(con_tx_valid),
    .con_tx_data_i(con_tx_data),
    .con_tx_pop_o(con_tx_pop)
);

apb_console u_console (
    .PCLK(APB_PCLK),
    .PRESETn(APB_PRSTN),
    .PSEL(con_psel),
    .PENABLE(APB_PENABLE),
    .PWRITE(APB_PWRITE),
    .PADDR(APB_PADDR[4:0]),
    .PWDATA(APB_PWDATA),
    .PRDATA(con_prdata),
    .irq_o(con_irq),
    .rx_valid_i(con_rx_valid),
    .rx_data_i(con_rx_data),
    .tx_valid_o(con_tx_valid),
    .tx_data_o(con_tx_data),
    .tx_pop_i(con_tx_pop)
);

uart_loader #(
    .ClkFrequency(50_000_000)
)
u_loader
(
    .rstn_i(ddr_init_done),
    .sys_clk_i(AHB_CLK),
    .rx_valid_i(ldr_rx_valid),
    .rx_data_i(ldr_rx_data),
    .rx_abort_i(ldr_rx_abort),
    .tx_start_o(ldr_tx_start),
    .tx_data_o(ldr_tx_data),
    .tx_busy_i(ldr_tx_busy),
    .tx_frame_o(ldr_tx_frame),
    .cpu_reset_o(rv_reset),
    .mem_clk_i(ddr3_memory_clk_div4),
    .mem_busy_i(ldr_mem_busy),
    .mem_wr_en_o(ldr_mem_wren),
    .mem_rd_en_o(ldr_mem_rden),
    .mem_addr_o(ldr_mem_addr),
    .mem_wr_data_o(ldr_mem_wdata),
    .mem_rd_data_i(ldr_mem_rdata),
    .mem_rd_data_valid_i(ldr_mem_rdvalid),
    .adc_lrc_result_i(adc_value_out),
    .adc_ulc_result_i(adc_value_out)
);

sdio_top #(
    .LGFIFO(11),
    .NUMIO(4),
    .ADDRESS_WIDTH(32),
    .DW(64),
    .SW(32),
    .OPT_DMA(0),
    .OPT_LITTLE_ENDIAN(1),
    .OPT_EMMC(0),
    .OPT_SERDES(0),
    .OPT_DDR(0),
    .OPT_1P8V(0)
) u_sdio_top (
    .i_clk(EXTS_HCLK),
    .i_reset(~EXTS_HRSTN),
    .i_hsclk(1'b0), // used only for high speed serial i/o

    .i_wb_cyc(sd_cyc),
    .i_wb_stb(sd_stb),
    .i_wb_we(sd_we),
    .i_wb_addr(sd_addr),
    .i_wb_data(sd_wdata),
    .i_wb_sel(sd_sel),
    .o_wb_stall(sd_stall),
    .o_wb_ack(sd_ack),
    .o_wb_data(sd_rdata),

    .o_dma_cyc(),
    .o_dma_stb(),
    .o_dma_we(),
    .o_dma_addr(),
    .o_dma_data(),
    .o_dma_sel(),
    .i_dma_stall(1'b0),
    .i_dma_ack(1'b0),
    .i_dma_data('0),
    .i_dma_err(1'b0),

    .s_valid(1'b0),
    .s_ready(),
    .s_data('0),
    .m_valid(),
    .m_ready(1'b0),
    .m_data(),
    .m_last(),

    .i_ds(1'b0),

    .o_ck(SD_CLK),

    .io_cmd_tristate(sd_cmd_t),
    .o_cmd(sd_cmd_out),
    .i_cmd(sd_cmd_in),

    .io_dat_tristate(sd_data_t),
    .o_dat(sd_data_out),
    .i_dat(sd_data_in),


/*
    .o_ck(),

    .io_cmd_tristate(),
    .o_cmd(),
    .i_cmd(1'b1),

    .io_dat_tristate(),
    .o_dat(),
    .i_dat(4'b1111),
*/

    .i_card_detect(1'b1),
    .o_hwreset_n(),
    .o_1p8v(),
    .i_1p8v(1'b0),
    .o_int(),
    .o_debug()

);

ahb2wb_pipelined #(.AW(32), .DW(32)) u_ahb2wb (
    .HCLK(EXTS_HCLK),
    .HRSTN(EXTS_HRSTN),
    .HSEL(EXTS_HSEL),
    .HREADY(1'b1),
    .HADDR(EXTS_HADDR),
    .HWRITE(EXTS_HWRITE),
    .HBURST(EXTS_HBURST),
    .HPROT(EXTS_HPROT),
    .HSIZE(EXTS_HSIZE),
    .HTRANS(EXTS_HTRANS),
    .HWDATA(EXTS_HWDATA),
    .HRESP(EXTS_HRESP),
    .HRDATA(EXTS_HRDATA),
    .HREADYOUT(EXTS_HREADYIN),
    .clk_o(),
    .cyc_o(exts_wb_cyc),
    .stb_o(exts_wb_stb),
    .we_o(exts_wb_we),
    .addr_o(sd_ahb_bus_addr),
    .data_o(exts_wb_wdata),
    .sel_o(exts_wb_sel),
    .stall_i(exts_wb_stall),
    .ack_i(exts_wb_ack),
    .data_i(exts_wb_rdata)
);

// EXTS address decode: bits [13:12] select the target, 0 SD card, 1 USB port 1, 2 USB port 2,
// 3 CD image bridge. ahb2wb_pipelined registers every request, so stb / address come from
// flops, but the address can already show the next access when the ack comes back;
// the target is latched when the request is accepted and ack / read data are routed by it.
localparam logic [1:0] EXTS_SD = 2'd0, EXTS_USB1 = 2'd1, EXTS_USB2 = 2'd2, EXTS_CD = 2'd3;
logic [1:0] exts_addr_sel;
logic [1:0] exts_route = EXTS_SD;
assign exts_addr_sel = sd_ahb_bus_addr[13:12];

always_ff @(posedge EXTS_HCLK)
    if (exts_wb_stb && !exts_wb_stall)
        exts_route <= exts_addr_sel;

// cyc follows the addressed target while a request is offered, then the routed one
logic [1:0] exts_cyc_target;
assign exts_cyc_target = exts_wb_stb ? exts_addr_sel : exts_route;

assign sd_stb   = exts_wb_stb && (exts_addr_sel == EXTS_SD);
assign sd_cyc   = exts_wb_cyc && (exts_cyc_target == EXTS_SD);
assign sd_we    = exts_wb_we;
assign sd_wdata = exts_wb_wdata;
assign sd_sel   = exts_wb_sel;

assign usb_stb  = exts_wb_stb && (exts_addr_sel == EXTS_USB1);
assign usb_cyc  = exts_wb_cyc && (exts_cyc_target == EXTS_USB1);
assign usb2_stb = exts_wb_stb && (exts_addr_sel == EXTS_USB2);
assign usb2_cyc = exts_wb_cyc && (exts_cyc_target == EXTS_USB2);
assign cd_stb   = exts_wb_stb && (exts_addr_sel == EXTS_CD);
assign cd_cyc   = exts_wb_cyc && (exts_cyc_target == EXTS_CD);

always_comb begin
    case (exts_addr_sel)
        EXTS_USB1: exts_wb_stall = usb_stall;
        EXTS_USB2: exts_wb_stall = usb2_stall;
        EXTS_CD:   exts_wb_stall = cd_stall;
        default:   exts_wb_stall = sd_stall;
    endcase
    case (exts_route)
        EXTS_USB1: begin exts_wb_ack = usb_ack;  exts_wb_rdata = usb_rdata;  end
        EXTS_USB2: begin exts_wb_ack = usb2_ack; exts_wb_rdata = usb2_rdata; end
        EXTS_CD:   begin exts_wb_ack = cd_ack;   exts_wb_rdata = cd_rdata;   end
        default:   begin exts_wb_ack = sd_ack;   exts_wb_rdata = sd_rdata;   end
    endcase
end

// AE350 PLIC interrupts: EXT_INT[0] (GP0) USB port 1 DONE, EXT_INT[1] (GP1) USB port 2 DONE,
// EXT_INT[2] (GP2) CD sector request, EXT_INT[3] (GP3) console byte received
assign ext_int = {12'd0, con_irq, cd_irq, usb2_irq, usb_irq};

// CD image bridge: the AE350 answers cd_top's sector requests from the disc image on the SD card
cd_bridge u_cd_bridge (
    .wb_clk_i(EXTS_HCLK),
    .wb_rst_i(~EXTS_HRSTN),
    .wb_cyc_i(cd_cyc),
    .wb_stb_i(cd_stb),
    .wb_we_i(exts_wb_we),
    .wb_adr_i(sd_ahb_bus_addr[11:0]),
    .wb_dat_i(exts_wb_wdata),
    .wb_stall_o(cd_stall),
    .wb_ack_o(cd_ack),
    .wb_dat_o(cd_rdata),
    .irq_o(cd_irq),

    .clk1x(psx_clk1x),
    .psx_reset_i(psx_reset),

    .hasCD_o(cd_has_cd),
    .LIDopen_o(cd_lid_open),
    .fastCD_o(cd_fast),

    .trackinfo_data_o(cd_trackinfo_data),
    .trackinfo_addr_o(cd_trackinfo_addr),
    .trackinfo_write_o(cd_trackinfo_write),

    .cd_hps_req_i(cd_hps_req),
    .cd_hps_lba_i(cd_hps_lba),
    .cd_hps_ack_o(cd_hps_ack),
    .cd_hps_write_o(cd_hps_write),
    .cd_hps_data_o(cd_hps_data)
);

assign sd_addr = sd_ahb_bus_addr[4:2]; // 3 bit address, and word-aligned. So we should drop the two lowest bits.

// USB 1.1 hosts (registers at EXTS offset 0x1000 and 0x2000, see usb_host_wb.sv)
pll_usb u_pll_usb(
    .clkin(CLK),            //input  clkin
    .init_clk(CLK),         //input  init_clk
    .enclk0(1'b1),          //input  enclk0
    .clkout0(usb_clk),      //output clkout0 (clkin * 24 / 25 = 48 MHz)
    .lock(usb_pll_lock),    //output lock
    .reset(1'b0)            //input  reset
);

logic [1:0] usb_rst_q = 2'b11;
always_ff @(posedge usb_clk)
    usb_rst_q <= {usb_rst_q[0], ~(usb_pll_lock & RESETN)};
assign usb_rst = usb_rst_q[1];

usb_host_wb #(.USB_CLK_MHZ(48)) u_usb_host (
    .wb_clk_i(EXTS_HCLK),
    .wb_rst_i(~EXTS_HRSTN),
    .wb_cyc_i(usb_cyc),
    .wb_stb_i(usb_stb),
    .wb_we_i(exts_wb_we),
    .wb_adr_i(sd_ahb_bus_addr[4:0]),
    .wb_dat_i(exts_wb_wdata),
    .wb_stall_o(usb_stall),
    .wb_ack_o(usb_ack),
    .wb_dat_o(usb_rdata),
    .irq_o(usb_irq),
    .usb_clk_i(usb_clk),
    .usb_rst_i(usb_rst),
    .usb_dp_io(USB1_P),
    .usb_dn_io(USB1_N)
);

usb_host_wb #(.USB_CLK_MHZ(48)) u_usb_host2 (
    .wb_clk_i(EXTS_HCLK),
    .wb_rst_i(~EXTS_HRSTN),
    .wb_cyc_i(usb2_cyc),
    .wb_stb_i(usb2_stb),
    .wb_we_i(exts_wb_we),
    .wb_adr_i(sd_ahb_bus_addr[4:0]),
    .wb_dat_i(exts_wb_wdata),
    .wb_stall_o(usb2_stall),
    .wb_ack_o(usb2_ack),
    .wb_dat_o(usb2_rdata),
    .irq_o(usb2_irq),
    .usb_clk_i(usb_clk),
    .usb_rst_i(usb_rst),
    .usb_dp_io(USB2_P),
    .usb_dn_io(USB2_N)
);

IOBUF u_iobuf_sd_cmd
(
    .I(sd_cmd_out),
    .O(sd_cmd_in),
    .OEN(sd_cmd_t),
    .IO(SD_CMD)
);

genvar sd_i;
generate
    for (sd_i = 0; sd_i < 4; sd_i = sd_i + 1) begin: sd_data_iobuf
    IOBUF u_iobuf_sd_data
    (
        .I(sd_data_out[sd_i]),
        .O(sd_data_in[sd_i]),
        .OEN(sd_data_t[sd_i]),
        .IO(SD_DATA[sd_i])
    );
    end
endgenerate

sdram u_sdram
(
    .init(~psx_pll_lock),
    .clk(psx_clk3x),
//    .clk_p(psx_clk3x_p),
    .clk_base(psx_clk1x),

    .SDRAM_EN(1'b1),

    .SDRAM_DQ,
    .SDRAM_A,
    .SDRAM_DQML,
    .SDRAM_DQMH,
    .SDRAM_BA,
    .SDRAM_nCS,
    .SDRAM_nWE,
    .SDRAM_nRAS,
    .SDRAM_nCAS,
    .SDRAM_CLK,
    .SDRAM_CKE(), // no physical pin for this, forced high on the SDRAM chips

    .refreshForce(sdr_refresh),
    .ram_idle(),

    .ch1_addr(sdram_addr),
    .ch1_dout(),
    .ch1_dout32(sdr_sdram_dout32),
    .ch1_din('0),
    .ch1_req(sdram_req & sdram_rnw),
    .ch1_rnw(1'b1),
    .ch1_dma(sdram_dma),
    .ch1_cntDMA(sdram_cntDMA),
    .ch1_cache(sdram_cache),
    .ch1_ready(sdram_readack),
    .cache_wr(cache_wr),
    .cache_data(cache_data),
    .cache_addr(cache_addr),
    .dma_wr(dma_wr),
    .dma_reqprocessed(dma_reqprocessed),
    .dma_data(dma_data),

    .ch2_addr(sdram_addr),
    .ch2_dout(),
    .ch2_din(sdr_sdram_din),
    .ch2_req(sdram_req & ~sdram_rnw),
    .ch2_rnw(1'b0),
    .ch2_be(sdram_be),
    .ch2_ready(sdram_writeack),

    .ch3_addr(sdr_bridge_addr),
    .ch3_dout(sdr_bridge_rd_dat),
    .ch3_din(sdr_bridge_wr_dat),
    .ch3_req(sdr_bridge_req),
    .ch3_rnw(sdr_bridge_rnw),
    .ch3_be(4'b1111),
    .ch3_ready(sdr_bridge_ack),

    .dmafifo_adr(sdram_dmafifo_adr),
    .dmafifo_data(sdram_dmafifo_data),
    .dmafifo_empty(sdram_dmafifo_empty),
    .dmafifo_read(sdram_dmafifo_read)

);

apb2sdram u_apb2sdram
(
    .APB_PCLK,
    .APB_PRSTN,
    .APB_PENABLE,
    .APB_PSEL(apb2sdram_psel),
    .APB_PADDR(APB_PADDR[3:0]),
    .APB_PPROT,
    .APB_PWRITE,
    .APB_PSTRB,
    .APB_PWDATA,
    .APB_PRDATA(apb2sdram_prdata),
    .APB_PSLVERR(apb2sdram_pslverr),
    .APB_PREADY(apb2sdram_pready),

    .sdram_clk_i(psx_clk1x),
    .sdram_addr_o(sdr_bridge_addr),
    .sdram_rnw_o(sdr_bridge_rnw),
    .sdram_req_o(sdr_bridge_req),
    .sdram_data_o(sdr_bridge_wr_dat),
    .sdram_data_i(sdr_bridge_rd_dat),
    .sdram_ack_i(sdr_bridge_ack)
);

apb_psx_control u_apb_psx_control
(
    .APB_PCLK,
    .APB_PRSTN,
    .APB_PENABLE,
    .APB_PSEL(apb_psx_control_psel),
    .APB_PADDR(apb_psx_control_paddr[5:0]),
    .APB_PPROT,
    .APB_PWRITE,
    .APB_PSTRB,
    .APB_PWDATA,
    .APB_PRDATA(apb_psx_control_prdata),
    .APB_PSLVERR(apb_psx_control_pslverr),
    .APB_PREADY(apb_psx_control_pready),

    .psx_reset_o(cpu_controlled_reset),
    .pause_o(paused),
    .loadExe_o(loadExe),
    .exe_initial_pc_o(exe_initial_pc),
    .exe_initial_gp_o(exe_initial_gp),
    .exe_load_address_o(exe_load_address),
    .exe_file_size_o(exe_file_size),
    .exe_stackpointer_o(exe_stackpointer),
    .fastboot_o(fastboot),
    .ram8mb_o(ram8mb),
    .pad1_state_o(pad1_state),
    .pad1_analog_o(pad1_analog),
    .pad2_state_o(pad2_state),
    .pad2_analog_o(pad2_analog),
    .memcard1_available_o(memcard1_available),
    .memcard2_available_o(memcard2_available),
    .memcard1_written_i(memcard1_written_apb),
    .memcard2_written_i(memcard2_written_apb),

    .ddr_dbg0_i(ddr_dbg0),
    .ddr_dbg1_i(ddr_dbg1),
    .ddr_dbg2_i(ddr_dbg2),
    .ddr_dbg3_i(ddr_dbg3),

    .fb_dbg_i({fb_dbg_underrun_lines, fb_dbg_max_rd_latency}),
    .fb_dbg_wr_i(fb_dbg_wr),
    .fb_dbg_clear_o(fb_dbg_clear)
);

// PSX card writes to the APB side's dirty flags. A card save writes one byte at a time over the serial
// link, tens of microseconds apart, so the toggle based cdc_pulse cannot see two writes merge.
cdc_pulse u_mc1_written_cdc
(
    .rstn_i(APB_PRSTN),
    .clk_src_i(psx_clk2x),
    .clk_dest_i(APB_PCLK),
    .pulse_src_i(memcard1_written_psx),
    .pulse_dest_o(memcard1_written_apb)
);

cdc_pulse u_mc2_written_cdc
(
    .rstn_i(APB_PRSTN),
    .clk_src_i(psx_clk2x),
    .clk_dest_i(APB_PCLK),
    .pulse_src_i(memcard2_written_psx),
    .pulse_dest_o(memcard2_written_apb)
);

assign apb_psx_control_paddr = APB_PADDR[6:0] - 7'h20;

`ifdef DISABLE_PSX
assign isPaused = '0;
assign sdr_refresh = '0;
assign sdr_sdram_din = '0;
assign sdram_addr = '0;
assign sdram_cntDMA = '0;
assign sdram_be = '0;
assign sdram_rnw = '0;
assign sdram_req = '0;
assign sdram_dma = '0;
assign sdram_cache = '0;
assign sdram_dmafifo_adr = '0;
assign sdram_dmafifo_data = '0;
assign sdram_dmafifo_empty = 1'b1; // !!!! this always gets me. Should be 1 to be idle.
assign PSXDDR_BURSTCNT = '0;
assign PSXDDR_ADDR = '0;
assign PSXDDR_DIN = '0;
assign PSXDDR_BE = '0;
assign PSXDDR_WE = '0;
assign PSXDDR_RD = '0;
assign psx_hsync = '0;
assign psx_vsync = '0;
assign psx_hblank = '0;
assign psx_vblank = '0;
assign psx_vid_width = '0;
assign psx_vid_height = '0;
assign psx_ce = '0;
assign psx_interlace = '0;
assign psx_r = '0;
assign psx_g = '0;
assign psx_b = '0;
assign memcard1_written_psx = 1'b0;
assign memcard2_written_psx = 1'b0;
assign cd_hps_req = 1'b0;
assign cd_hps_lba = '0;
`else

typedef struct {
   logic PadPortEnable;
   logic PadPortDigital;
   logic PadPortAnalog;
   logic PadPortMouse;
   logic PadPortGunCon;
   logic PadPortNeGcon;
   logic PadPortJustif;
   logic PadPortDS;
   logic PadPortStick;
   logic PadPortPopn;

   logic WheelMap;
   logic ToggleDS;

   logic KeyTriangle;
   logic KeyCircle;
   logic KeyCross;
   logic KeySquare;
   logic KeySelect;
   logic KeyStart;
   logic KeyRight;
   logic KeyLeft;
   logic KeyUp;
   logic KeyDown;
   logic KeyR1;
   logic KeyR2;
   logic KeyR3;
   logic KeyL1;
   logic KeyL2;
   logic KeyL3;
   logic [7:0] Analog1X;
   logic [7:0] Analog1Y;
   logic [7:0] Analog2X;
   logic [7:0] Analog2Y;
} joypad_t;

joypad_t joyinput = '{0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0};

// Controller ports 1 and 2 from apb_psx_control. The registers are static levels written by the
// AE350, so a two flop synchronizer per bit is enough: a bit caught mid-change is right a cycle
// later, long before the pad protocol samples it.
logic [31:0] pad1_state_m, pad1_state_s, pad1_analog_m, pad1_analog_s;
logic [31:0] pad2_state_m, pad2_state_s, pad2_analog_m, pad2_analog_s;

always_ff @(posedge psx_clk1x) begin
    pad1_state_m <= pad1_state;
    pad1_state_s <= pad1_state_m;
    pad1_analog_m <= pad1_analog;
    pad1_analog_s <= pad1_analog_m;
    pad2_state_m <= pad2_state;
    pad2_state_s <= pad2_state_m;
    pad2_analog_m <= pad2_analog;
    pad2_analog_s <= pad2_analog_m;
end

// unpack into the core's joypad record (field layout in apb_psx_control.sv)
joypad_t joypad1_in, joypad2_in;

// memory card "inserted" bits (static levels from apb_psx_control) into the joypad's clk1x domain
logic memcard1_available_m, memcard1_available_s, memcard2_available_m, memcard2_available_s;
always_ff @(posedge psx_clk1x) begin
    memcard1_available_m <= memcard1_available;
    memcard1_available_s <= memcard1_available_m;
    memcard2_available_m <= memcard2_available;
    memcard2_available_s <= memcard2_available_m;
end
always_comb begin
    joypad1_in.PadPortEnable  = pad1_state_s[16];
    joypad1_in.PadPortDigital = pad1_state_s[17];
    joypad1_in.PadPortAnalog  = pad1_state_s[18];
    joypad1_in.PadPortMouse   = pad1_state_s[19];
    joypad1_in.PadPortGunCon  = pad1_state_s[20];
    joypad1_in.PadPortNeGcon  = pad1_state_s[21];
    joypad1_in.PadPortJustif  = pad1_state_s[22];
    joypad1_in.PadPortDS      = pad1_state_s[23];
    joypad1_in.PadPortStick   = pad1_state_s[24];
    joypad1_in.PadPortPopn    = pad1_state_s[25];
    joypad1_in.WheelMap       = pad1_state_s[26];
    joypad1_in.ToggleDS       = pad1_state_s[27];
    joypad1_in.KeySelect      = pad1_state_s[0];
    joypad1_in.KeyL3          = pad1_state_s[1];
    joypad1_in.KeyR3          = pad1_state_s[2];
    joypad1_in.KeyStart       = pad1_state_s[3];
    joypad1_in.KeyUp          = pad1_state_s[4];
    joypad1_in.KeyRight       = pad1_state_s[5];
    joypad1_in.KeyDown        = pad1_state_s[6];
    joypad1_in.KeyLeft        = pad1_state_s[7];
    joypad1_in.KeyL2          = pad1_state_s[8];
    joypad1_in.KeyR2          = pad1_state_s[9];
    joypad1_in.KeyL1          = pad1_state_s[10];
    joypad1_in.KeyR1          = pad1_state_s[11];
    joypad1_in.KeyTriangle    = pad1_state_s[12];
    joypad1_in.KeyCircle      = pad1_state_s[13];
    joypad1_in.KeyCross       = pad1_state_s[14];
    joypad1_in.KeySquare      = pad1_state_s[15];
    joypad1_in.Analog1X       = pad1_analog_s[7:0];
    joypad1_in.Analog1Y       = pad1_analog_s[15:8];
    joypad1_in.Analog2X       = pad1_analog_s[23:16];
    joypad1_in.Analog2Y       = pad1_analog_s[31:24];

    joypad2_in.PadPortEnable  = pad2_state_s[16];
    joypad2_in.PadPortDigital = pad2_state_s[17];
    joypad2_in.PadPortAnalog  = pad2_state_s[18];
    joypad2_in.PadPortMouse   = pad2_state_s[19];
    joypad2_in.PadPortGunCon  = pad2_state_s[20];
    joypad2_in.PadPortNeGcon  = pad2_state_s[21];
    joypad2_in.PadPortJustif  = pad2_state_s[22];
    joypad2_in.PadPortDS      = pad2_state_s[23];
    joypad2_in.PadPortStick   = pad2_state_s[24];
    joypad2_in.PadPortPopn    = pad2_state_s[25];
    joypad2_in.WheelMap       = pad2_state_s[26];
    joypad2_in.ToggleDS       = pad2_state_s[27];
    joypad2_in.KeySelect      = pad2_state_s[0];
    joypad2_in.KeyL3          = pad2_state_s[1];
    joypad2_in.KeyR3          = pad2_state_s[2];
    joypad2_in.KeyStart       = pad2_state_s[3];
    joypad2_in.KeyUp          = pad2_state_s[4];
    joypad2_in.KeyRight       = pad2_state_s[5];
    joypad2_in.KeyDown        = pad2_state_s[6];
    joypad2_in.KeyLeft        = pad2_state_s[7];
    joypad2_in.KeyL2          = pad2_state_s[8];
    joypad2_in.KeyR2          = pad2_state_s[9];
    joypad2_in.KeyL1          = pad2_state_s[10];
    joypad2_in.KeyR1          = pad2_state_s[11];
    joypad2_in.KeyTriangle    = pad2_state_s[12];
    joypad2_in.KeyCircle      = pad2_state_s[13];
    joypad2_in.KeyCross       = pad2_state_s[14];
    joypad2_in.KeySquare      = pad2_state_s[15];
    joypad2_in.Analog1X       = pad2_analog_s[7:0];
    joypad2_in.Analog1Y       = pad2_analog_s[15:8];
    joypad2_in.Analog2X       = pad2_analog_s[23:16];
    joypad2_in.Analog2Y       = pad2_analog_s[31:24];
end

psx_top upsx
(
    .clk1x(psx_clk1x),
    .clk2x(psx_clk2x),
    .clk3x(psx_clk3x),
    .clkvid(psx_clkvid),
    .reset(psx_reset),
    .isPaused(isPaused),

    .pause(paused),
    .hps_busy(1'b0),
    .loadExe(loadExe),
    .exe_initial_pc(exe_initial_pc),
    .exe_initial_gp(exe_initial_gp),
    .exe_load_address(exe_load_address),
    .exe_file_size(exe_file_size),
    .exe_stackpointer(exe_stackpointer),
    .fastboot(fastboot),
    .ram8mb(ram8mb),

    .TURBO_MEM(1'b0),
    .TURBO_COMP(1'b0),
    .TURBO_CACHE(1'b0),
    .TURBO_CACHE50(1'b0),
    .REPRODUCIBLEGPUTIMING(1'b0),
    .INSTANTSEEK(1'b0),
    .FORCECDSPEED(1'b0),
    .LIMITREADSPEED(1'b0),
    .IGNORECDDMATIMING(1'b0),
    .ditherOff(1'b0),
    .interlaced480pHack(1'b0),
    .showGunCrosshairs(1'b0),
    .enableNeGconRumble(1'b0),
    .fpscountOn(1'b0),
    .cdslowOn(1'b0),
    .testSeek(1'b0),
    .pauseOnCDSlow(1'b0),
    .errorOn(1'b0),
    .LBAOn(1'b0),
    .PATCHSERIAL(1'b0),
    .noTexture(1'b0),
    .textureFilter(2'b00),
    .textureFilterStrength(2'b00),
    .textureFilter2DOff(1'b0),
    .dither24(1'b0),
    .render24(1'b0),
    .drawSlow(1'b0),
    .syncVideoOut(1'b0),
    .syncInterlace(1'b0),
    .rotate180(1'b0),
    .fixedVBlank(1'b0),
    .vCrop(2'b00),
    .hCrop(1'b0),
    .SPUon(1'b1),
    .SPUIRQTrigger(1'b0),
    .SPUSDRAM(1'b0),
    .REVERBOFF(1'b0),
    .REPRODUCIBLESPUDMA(1'b0),
    .WIDESCREEN(2'b00),
    .oldGPU(1'b0),

    .biosregion(2'b00), // default to US
    .ram_refresh(sdr_refresh),
    .ram_dataWrite(sdr_sdram_din),
    .ram_dataRead32(sdr_sdram_dout32),
    .ram_Adr(sdram_addr),
    .ram_cntDMA(sdram_cntDMA),
    .ram_be(sdram_be),
    .ram_rnw(sdram_rnw),
    .ram_ena(sdram_req),
    .ram_dma(sdram_dma),
    .ram_cache(sdram_cache),
    .ram_done(sdram_ack),
    .ram_dmafifo_adr(sdram_dmafifo_adr),
    .ram_dmafifo_data(sdram_dmafifo_data),
    .ram_dmafifo_empty(sdram_dmafifo_empty),
    .ram_dmafifo_read(sdram_dmafifo_read),
    .cache_wr(cache_wr),
    .cache_data(cache_data),
    .cache_addr(cache_addr),
    .dma_wr(dma_wr),
    .dma_reqprocessed(dma_reqprocessed),
    .dma_data(dma_data),

    .ddr3_BUSY(PSXDDR_BUSY),
    .ddr3_DOUT(PSXDDR_DOUT),
    .ddr3_DOUT_READY(PSXDDR_DOUT_READY),
    .ddr3_BURSTCNT(PSXDDR_BURSTCNT),
    .ddr3_ADDR(PSXDDR_ADDR),
    .ddr3_DIN(PSXDDR_DIN),
    .ddr3_BE(PSXDDR_BE),
    .ddr3_WE(PSXDDR_WE),
    .ddr3_RD(PSXDDR_RD),

    .region(2'b00),
    .region_out(),
    .hasCD(cd_has_cd),
    .fastCD(cd_fast),
    .LIDopen(cd_lid_open),
    .trackinfo_data(cd_trackinfo_data),
    .trackinfo_addr(cd_trackinfo_addr),
    .trackinfo_write(cd_trackinfo_write),
    .resetFromCD(),
    .cd_hps_req(cd_hps_req),
    .cd_hps_lba(cd_hps_lba),
    .cd_hps_lba_sim(),
    .cd_hps_ack(cd_hps_ack),
    .cd_hps_write(cd_hps_write),
    .cd_hps_data(cd_hps_data),

    .spuram_dataWrite(),
    .spuram_Adr(),
    .spuram_be(),
    .spuram_rnw(),
    .spuram_ena(),
    .spuram_dataRead(32'h0),
    .spuram_done(1'b0),

    .memcard_changed(),
    .saving_memcard(),
    .memcard1_load(1'b0),
    .memcard2_load(1'b0),
    .memcard_save(1'b0),
    .memcard1_mounted(1'b0),
    .memcard1_available(memcard1_available_s),
    .memcard1_rd(),
    .memcard1_wr(),
    .memcard1_lba(),
    .memcard1_ack(1'b0),
    .memcard1_write(1'b0),
    .memcard1_addr(9'h0),
    .memcard1_dataIn(16'h0),
    .memcard1_dataOut(),
    .memcard2_mounted(1'b0),
    .memcard2_available(memcard2_available_s),
    .memcard2_rd(),
    .memcard2_wr(),
    .memcard2_lba(),
    .memcard2_ack(1'b0),
    .memcard2_write(1'b0),
    .memcard2_addr(9'h0),
    .memcard2_dataIn(16'h0),
    .memcard2_dataOut(),
    .memcard1_written(memcard1_written_psx),
    .memcard2_written(memcard2_written_psx),

    .videoout_on(1'b1),
    .isPal(1'b0),
    .pal60(1'b0),
    .hsync(psx_hsync),
    .vsync(psx_vsync),
    .hblank(psx_hblank),
    .vblank(psx_vblank),
    .DisplayWidth(psx_vid_width),
    .DisplayHeight(psx_vid_height),
    .DisplayOffsetX(),
    .DisplayOffsetY(),
    .video_ce(psx_ce),
    .video_interlace(psx_interlace),
    .video_r(psx_r),
    .video_g(psx_g),
    .video_b(psx_b),
    .video_isPal(),
    .video_fbmode(),
    .video_fb24(),
    .video_hResMode(),
    .video_frameindex(),

    .DSAltSwitchMode(1'b0),
    .joypad1(joypad1_in),
    .joypad2(joypad2_in),
    .joypad3(joyinput),
    .joypad4(joyinput),
    .multitap(1'b0),
    .multitapDigital(1'b0),
    .multitapAnalog(1'b0),
    .neGconRumble(1'b0),
    .joypad1_rumble(),
    .joypad2_rumble(),
    .joypad3_rumble(),
    .joypad4_rumble(),
    .padMode(),

    .MouseEvent(1'b0),
    .MouseLeft(1'b0),
    .MouseRight(1'b0),
    .MouseX(9'h00),
    .MouseY(9'h00),

    .snacPort1(1'b0),
    .snacPort2(1'b0),
    .irq10Snac(1'b0),
    .actionNextSnac(1'b0),
    .receiveValidSnac(1'b0),
    .ackSnac(1'b0),
    .snacMC(1'b0),
    .receiveBufferSnac(8'h00),
    .transmitValueSnac(),
    .selectedPort1Snac(),
    .selectedPort2Snac(),
    .clk9Snac(),
    .beginTransferSnac(),

    .sound_out_left(psx_audio_l),
    .sound_out_right(psx_audio_r),
    .audio_clock_out(psx_audio_clock),
    .sound_out_valid(psx_audio_valid),

    .increaseSSHeaderCount(1'b0),
    .save_state(1'b0),
    .load_state(1'b0),
    .savestate_number('0),
    .state_loaded(),
    .validSStates(),
    .rewind_on(1'b0),
    .rewind_active(1'b0),

    .cheat_clear(1'b0),
    .cheats_enabled(1'b0),
    .cheat_on(1'b0),
    .cheat_in(128'h0),
    .cheats_active(),

    .Cheats_BusAddr(),
    .Cheats_BusRnW(),
    .Cheats_BusByteEnable(),
    .Cheats_BusWriteData(),
    .Cheats_Bus_ena(),
    .Cheats_BusReadData(32'h0),
    .Cheats_BusDone(1'b0)

);

`endif

// Frame buffer
frame_buffer_top
#(.ADDR_WIDTH(20), .BURST_SIZE(48), .BACKGROUND_TYPE("SOLID"))
u_fb (
   .rstn_i(ddr_init_done),
    .vin_clk_i(psx_clkvid),

    .vin_hsync_i(psx_hsync),
    .vin_vsync_i(psx_vsync),
    .vin_de_i(psx_de),
    .vin_ce_i(psx_ce),
    .vin_r_i(psx_r),
    .vin_g_i(psx_g),
    .vin_b_i(psx_b),
    .vin_il_frame_i(psx_interlace),
    .vin_width_i(psx_vid_width),
    .vin_height_i(psx_vid_height),

    .vout_clk_i(clkhdmi),
    .vout_width_i(1260),
    .vout_height_i(700),
    .vout_bg_color_i(24'h0c0c0c),
    .vout_hsync_o(vout_hs),
    .vout_vsync_o(vout_vs),
    .vout_de_o(vout_de),
    .vout_r_o(vout_r),
    .vout_g_o(vout_g),
    .vout_b_o(vout_b),
    .vout_h_count_o(cx),
    .vout_v_count_o(cy),

    .mem_clk_i(ddr3_memory_clk_div4),
    .mem_busy_i(fb_mem_busy),
    .mem_wr_en_o(fb_mem_wren),
    .mem_rd_en_o(fb_mem_rden),
    .mem_addr_o(fb_mem_addr[23:4]), // 128 bit addressing (16-byte increments)
    .mem_wr_data_o(fb_mem_wrdata),
    .mem_rd_data_i(fb_mem_rddata),
    .mem_rd_data_valid_i(fb_mem_rdvalid),

    .dbg_clear_i(fb_dbg_clear),
    .dbg_underrun_lines_o(fb_dbg_underrun_lines),
    .dbg_max_rd_latency_o(fb_dbg_max_rd_latency),
    .dbg_wr_o(fb_dbg_wr)
);

// Audio simulator
/*
sine_1kHz u_audio_gen(
    .clk(clkhdmi),
    .clk_ena(audio_ena),
    .audio(audio_sample)
);

always_ff @(posedge clkhdmi) begin
    if (RESETN) begin
        audio_ena <= 1'b0;
        if (audio_divider != (AUDIO_DELAY - 1))
            audio_divider <= audio_divider + 1;
        else begin
            audio_divider <= 0;
            clk_audio = ~clk_audio;     // generate audio clock @ 32Khz
            if(clk_audio) // get new sample on falling edge
                audio_ena <= 1'b1;
        end
    end
end
*/

// PSX audio to the HDMI clock domain.
// The SPU finishes a sample pair at a varying point in each sample period, and after it falls
// behind (DDR3 latency) it catches up with several pairs in a burst. Each finished pair goes
// into a FIFO; the HDMI side takes one pair per period of the SPU's steady sample clock.
// Prefilling to half the FIFO absorbs the bursts (the SPU stashes at most 15 samples).
localparam int AUDIO_FIFO_DEPTH   = 64;
localparam int AUDIO_FIFO_PREFILL = 32;

logic [2*AUDIO_BIT_WIDTH-1:0]           audio_fifo_q;
logic                                   audio_fifo_empty;
logic [$clog2(AUDIO_FIFO_DEPTH):0]      audio_fifo_rnum;
logic                                   audio_fifo_rden;

cdc_fifo_ssram #(
    .RD_D_SIZE(2*AUDIO_BIT_WIDTH),
    .WR_D_SIZE(2*AUDIO_BIT_WIDTH),
    .RD_DEPTH(AUDIO_FIFO_DEPTH),
    .WR_DEPTH(AUDIO_FIFO_DEPTH)
)
u_audio_fifo
(
    .Data({psx_audio_l, psx_audio_r}),
    .WrClk(psx_clk1x),
    .RdClk(clkhdmi),
    .WrEn(psx_audio_valid),
    .RdEn(audio_fifo_rden),
    .Reset(psx_reset),
    .AlmostEmptySetTh('0),
    .AlmostEmptyClrTh('0),
    .AlmostFullSetTh('0),
    .AlmostFullClrTh('0),
    .Wnum(),
    .Rnum(audio_fifo_rnum),
    .Almost_Empty(),
    .Almost_Full(),
    .Q(audio_fifo_q),
    .Empty(audio_fifo_empty),
    .Full()
);

// Sample clock into clkhdmi: two synchronizer flops, then edge detect
logic [2:0] audio_tick_sync = '0;
logic       audio_tick_rise;
logic [2:0] audio_tick_delay = '0;
logic       audio_playing = 1'b0;     // FIFO was prefilled; cleared again on an underrun

// debug counters (clkhdmi domain), for GAO
logic [15:0] audio_underruns = '0 /* synthesis syn_keep = 1 */;

always_ff @(posedge clkhdmi) begin
    audio_tick_sync <= {audio_tick_sync[1:0], psx_audio_clock};
end
assign audio_tick_rise = audio_tick_sync[1] & ~audio_tick_sync[2];

always_ff @(posedge clkhdmi) begin
    audio_fifo_rden <= 1'b0;

    if (audio_tick_rise) begin
        if (!audio_playing) begin
            // wait for the prefill, holding the last pair (silence after power up) so the
            // output does not jump
            if (audio_fifo_rnum >= AUDIO_FIFO_PREFILL)
                audio_playing <= 1'b1;
        end else if (!audio_fifo_empty) begin
            {hdmi_audio_l, hdmi_audio_r} <= audio_fifo_q;
            audio_fifo_rden <= 1'b1;
        end else begin
            // underrun: hold the last pair and prefill again
            audio_playing   <= 1'b0;
            audio_underruns <= audio_underruns + 1'b1;
        end
    end
end

// The HDMI core latches the sample on the rising edge of its audio clock, so raise it a few
// cycles after hdmi_audio_l/r were updated. Same period and duty as the SPU sample clock.
always_ff @(posedge clkhdmi) begin
    audio_tick_delay <= {audio_tick_delay[1:0], audio_tick_sync[2]};
end
assign hdmi_audio_clock = audio_tick_delay[2];

// On-screen display (menus from the AE350) over the frame buffer's picture
osd_apb u_osd (
    .APB_PCLK,
    .APB_PRSTN,
    .APB_PSEL(osd_psel),
    .APB_PENABLE,
    .APB_PWRITE,
    .APB_PADDR(APB_PADDR[4:0]),
    .APB_PWDATA,
    .APB_PRDATA(osd_prdata),

    .clk_video(clkhdmi),
    .r_i(vout_r),
    .g_i(vout_g),
    .b_i(vout_b),
    .de_i(vout_de),
    .hs_i(vout_hs),
    .vs_i(vout_vs),
    .cx_i(cx),
    .cy_i(cy),
    .r_o(hdmi_r),
    .g_o(hdmi_g),
    .b_o(hdmi_b),
    .de_o(hdmi_de),
    .hs_o(hdmi_hs),
    .vs_o(hdmi_vs),
    .cx_o(hdmi_cx),
    .cy_o(hdmi_cy)
);

// HDMI output.
logic [2:0] tmds;
logic tmdsClk;

fb_to_hdmi #(
    .VIDEO_ID_CODE(VIDEOID),
    .DVI_OUTPUT(0),
    .VIDEO_REFRESH_RATE(VIDEO_REFRESH),
    .IT_CONTENT(1),
    .AUDIO_RATE(AUDIO_OUT_RATE),
    .AUDIO_BIT_WIDTH(AUDIO_BIT_WIDTH),
    .START_X(0),
    .START_Y(0)
)
u_hdmi
(
    .clk_pixel_x5(clkhdmi_x5),
    .clk_pixel(clkhdmi),
    .clk_audio(hdmi_audio_clock),
//    .rgb({r, g, b}),
    .pixel_r(hdmi_r),
    .pixel_g(hdmi_g),
    .pixel_b(hdmi_b),
    .reset(~(RESETN)),
    .audio_sample_word('{hdmi_audio_l, hdmi_audio_r}),
    .tmds(tmds),
    .tmds_clock(tmdsClk),
    .cx(hdmi_cx),
    .cy(hdmi_cy),
    .hsync(hdmi_hs),
    .vsync(hdmi_vs),
    .frame_width(),
    .frame_height(),
    .screen_width(),
    .screen_height()
);

// Gowin LVDS output buffer
ELVDS_OBUF tmds_bufds [3:0] (
    .I({tmdsClk, tmds}),
    .O({tmds_clk_p, tmds_d_p}),
    .OB({tmds_clk_n, tmds_d_n})
);

//genvar psx_gpio_i;
//generate
//    for (psx_gpio_i = 0; psx_gpio_i < 8; psx_gpio_i = psx_gpio_i + 1) begin: psx_gpio_iobuf
//        IOBUF u_iobuf_psx_gpio
//        (
//            .I(psx_gpio_out[psx_gpio_i]),
//            .O(psx_gpio_in[psx_gpio_i]),
//            .OEN(psx_gpio_tris[psx_gpio_i]),
//            .IO(PSX_GPIO[psx_gpio_i])
//        );
//    end
//endgenerate

assign TEST_DDR3_INIT_DONE = ddr_init_done;

endmodule
`default_nettype wire
