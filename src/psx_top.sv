module psx_top
(
    input  logic                clk1x,
    input  logic                clk2x,
    input  logic                clk3x,
    input  logic                clkvid, // 53'ish MHz video clock
    input  logic                reset,
    output logic                isPaused,

    input  logic                pause,
    input  logic                loadExe,
    input  logic [31:0]         exe_initial_pc,
    input  logic [31:0]         exe_initial_gp,
    input  logic [31:0]         exe_load_address,
    input  logic [31:0]         exe_file_size,
    input  logic [31:0]         exe_stackpointer,
    input  logic                fastboot,
    input  logic                ram8mb,
    // RAM/BIOS interface
    input  logic [1:0]          biosregion,
    output logic                ram_refresh,
    output logic [31:0]         ram_dataWrite,
    input  logic [31:0]         ram_dataRead32,
    output logic [24:0]         ram_Adr,
    output logic [1:0]          ram_cntDMA,
    output logic [3:0]          ram_be,
    output logic                ram_rnw,
    output logic                ram_ena,
    output logic                ram_dma,
    output logic                ram_cache,
    input  logic                ram_done,
    output logic [22:0]         ram_dmafifo_adr,
    output logic [31:0]         ram_dmafifo_data,
    output logic                ram_dmafifo_empty,
    input  logic                ram_dmafifo_read,
    input  logic [3:0]          cache_wr,
    input  logic [31:0]         cache_data,
    input  logic [7:0]          cache_addr,
    input  logic                dma_wr,
    input  logic                dma_reqprocessed,
    input  logic [31:0]         dma_data,

    // vram/savestate interface
    input  logic                ddr3_BUSY,
    input  logic [63:0]         ddr3_DOUT,
    input  logic                ddr3_DOUT_READY,
    output logic [7:0]          ddr3_BURSTCNT,
    output logic [27:0]         ddr3_ADDR,
    output logic [63:0]         ddr3_DIN,
    output logic [7:0]          ddr3_BE,
    output logic                ddr3_WE,
    output logic                ddr3_RD,

    // GPU i/o
    output logic                hsync,
    output logic                vsync,
    output logic                hblank,
    output logic                vblank,
    output logic [10:0]         DisplayWidth,
    output logic [9:0]          DisplayHeight,
    output logic [9:0]          DisplayOffsetX,
    output logic [8:0]          DisplayOffsetY,
    output logic                video_ce,
    output logic                video_interlace,
    output logic [7:0]          video_r,
    output logic [7:0]          video_g,
    output logic [7:0]          video_b,
    output logic                video_isPal,
    output logic                video_fbmode,
    output logic                video_fb24,
    output logic [2:0]          video_hResMode,
    output logic [3:0]          video_frameindex,

    // SPU
    output logic [15:0]         sound_out_left,
    output logic [15:0]         sound_out_right,
    output logic                sound_tick

    // output logic [7:0]          gpio_out,
    // output logic [7:0]          gpio_tris,
    // input  logic [7:0]          gpio_in
);

// internal signals
logic                           ce;
logic                           clk1xToggle;
logic                           clk1xToggle2x;
logic                           clk2xIndex;
logic                           clk1xToggle3x;
logic                           clk1xToggle3x_1;
logic                           clk3xIndex;
logic                           reset_in;
logic                           reset_intern;
logic                           pausing;
logic                           dmaStallCPU;
logic                           cpuPaused;

logic                           mem_request;
logic                           mem_rnw;
logic                           mem_isData;
logic                           mem_isCache;
logic   [3:0]                   mem_oldtagvalids;
logic  [31:0]                   mem_addressInstr;
logic  [31:0]                   mem_addressData;
logic   [1:0]                   mem_reqsize;
logic   [3:0]                   mem_writeMask;
logic  [31:0]                   mem_dataWrite;
logic  [31:0]                   mem_dataRead;
logic                           mem_done;
logic                           mem_fifofull;
logic   [3:0]                   mem_tagvalids;

logic                           stallNext;

logic                           ram_cpu_rnw;
logic                           ram_cpu_done;

// GTE
logic                           gte_busy;
logic                           gte_readEna;
logic   [5:0]                   gte_readAddr;
logic  [31:0]                   gte_readData;
logic   [5:0]                   gte_writeAddr;
logic  [31:0]                   gte_writeData;
logic                           gte_writeEna;
logic  [31:0]                   gte_cmdData;
logic                           gte_cmdEna;

// irq
logic                           irqRequest;
logic                           irq_VBLANK;
logic                           irq_GPU;
logic                           irq_CDROM;
logic                           irq_DMA;
logic                           irq_TIMER0;
logic                           irq_TIMER1;
logic                           irq_TIMER2;
logic                           irq_PAD;
logic                           irq_SIO;
logic                           irq_SPU;
logic                           irq_LIGHTPEN;

assign irq_CDROM = 1'b0;
assign irq_PAD = 1'b0;
assign irq_SIO = 1'b0;
assign irq_LIGHTPEN = 1'b0;

logic                           dmaRequest;
logic                           canDMA;
logic                           memMuxIdle;
logic                           reset_exe;

logic  [31:0]                   ram_cpu_dataWrite;
logic  [24:0]                   ram_cpu_Adr;
logic   [3:0]                   ram_cpu_be;
logic                           ram_cpu_ena;
logic                           ram_cpu_cache;

logic                           ram_dma_ena;
logic  [22:0]                   ram_dma_Adr;

logic  [20:0]                   dma_cache_Adr;
logic  [31:0]                   dma_cache_data;
logic                           dma_cache_write;

logic                           dma_spu_timing_on;
logic   [3:0]                   dma_spu_timing_value;

logic  [13:0]                   ex1_memctrl;
logic                           bus_exp1_read;
logic   [7:0]                   bus_exp1_dataRead;
logic   [5:0]                   bus_memc_addr;
logic  [31:0]                   bus_memc_dataWrite;
logic                           bus_memc_read;
logic                           bus_memc_write;
logic  [31:0]                   bus_memc_dataRead;
logic   [3:0]                   bus_memc2_addr;
logic  [31:0]                   bus_memc2_dataWrite;
logic                           bus_memc2_read;
logic                           bus_memc2_write;
logic  [31:0]                   bus_memc2_dataRead;

logic   [6:0]                   bus_dma_addr;
logic  [31:0]                   bus_dma_dataWrite;
logic                           bus_dma_read;
logic                           bus_dma_write;
logic  [31:0]                   bus_dma_dataRead;

logic   [5:0]                   bus_tmr_addr;
logic  [31:0]                   bus_tmr_dataWrite;
logic                           bus_tmr_read;
logic                           bus_tmr_write;
logic  [31:0]                   bus_tmr_dataRead;

logic   [3:0]                   bus_irq_addr;
logic  [31:0]                   bus_irq_dataWrite;
logic                           bus_irq_read;
logic                           bus_irq_write;
logic  [31:0]                   bus_irq_dataRead;

logic  [13:0]                   cd_memctrl;

logic  [3:0]                    bus_gpu_addr;
logic  [31:0]                   bus_gpu_dataWrite;
logic                           bus_gpu_read;
logic                           bus_gpu_write;
logic  [31:0]                   bus_gpu_dataRead;
logic                           bus_gpu_stall;

logic   [3:0]                   bus_mdec_addr;
logic  [31:0]                   bus_mdec_dataWrite;
logic                           bus_mdec_read;
logic                           bus_mdec_write;
logic  [31:0]                   bus_mdec_dataRead;


logic  [13:0]                   bios_memctrl;
logic  [13:0]                   spu_memctrl;
logic  [13:0]                   ex2_memctrl;
logic  [12:0]                   bus_exp2_addr;
logic   [7:0]                   bus_exp2_dataWrite;
logic                           bus_exp2_read;
logic                           bus_exp2_write;
logic   [7:0]                   bus_exp2_dataRead;
logic  [13:0]                   ex3_memctrl;
logic                           bus_exp3_read;
logic  [15:0]                   bus_exp3_dataRead;
logic   [3:0]                   com0_delay;
logic   [3:0]                   com1_delay;
logic   [3:0]                   com2_delay;
logic   [3:0]                   com3_delay;

logic                           gpu_dmaRequest;
logic                           DMA_GPU_waiting;
logic                           DMA_GPU_writeEna;
logic                           DMA_GPU_readEna;
logic  [31:0]                   DMA_GPU_write;
logic  [31:0]                   DMA_GPU_read;

logic                           mdec_dmaWriteRequest;
logic                           mdec_dmaReadRequest;
logic                           DMA_MDEC_writeEna;
logic                           DMA_MDEC_readEna;
logic  [31:0]                   DMA_MDEC_write;
logic  [31:0]                   DMA_MDEC_read;

logic                           spu_dmaRequest;
logic                           DMA_SPU_readEna;
logic  [15:0]                   DMA_SPU_read;
logic                           DMA_SPU_writeEna;
logic  [15:0]                   DMA_SPU_write;

// gpu timers
logic                           vblank_tmr;
logic                           hblank_tmr;
logic                           dotclock;

// spu
logic                           spu_tick;
logic  [15:0]                   cd_left;
logic  [15:0]                   cd_right;

// ddr3 arbiter

// gpu
logic                           vram_pause;
logic                           vram_paused;
logic  [7:0]                    vram_BURSTCNT;
logic  [27:0]                   vram_ADDR;
logic  [63:0]                   vram_DIN;
logic  [7:0]                    vram_BE;
logic                           vram_WE;
logic                           vram_RD;

typedef enum {
    ARBITERIDLE,
    WAITGPUPAUSED,
    REQUEST,
    WAITDONE
} tddr3State;

tddr3State                      ddr3state;
logic                           arbiter_active;

logic                           memDDR3card1_acknext;
logic                           memDDR3card2_acknext;
logic                           memHPScard1_acknext;
logic                           memHPScard2_acknext;
logic                           memSPU_acknext;

logic  [7:0]                    arbiter_BURSTCNT;
logic  [27:0]                   arbiter_ADDR;
logic  [63:0]                   arbiter_DIN;
logic  [7:0]                    arbiter_BE;
logic                           arbiter_WE;
logic                           arbiter_RD;

logic                           memDDR3card1_request = '0;
logic                           memDDR3card1_ack;
logic  [7:0]                    memDDR3card1_BURSTCNT = '0;
logic  [19:0]                   memDDR3card1_ADDR = '0;
logic  [63:0]                   memDDR3card1_DIN = '0;
logic  [7:0]                    memDDR3card1_BE = '0;
logic                           memDDR3card1_WE = '0;
logic                           memDDR3card1_RD = '0;

logic                           memDDR3card2_request = '0;
logic                           memDDR3card2_ack;
logic  [7:0]                    memDDR3card2_BURSTCNT = '0;
logic  [19:0]                   memDDR3card2_ADDR = '0;
logic  [63:0]                   memDDR3card2_DIN = '0;
logic  [7:0]                    memDDR3card2_BE = '0;
logic                           memDDR3card2_WE = '0;
logic                           memDDR3card2_RD = '0;

logic                           memSPU_request;
logic                           memSPU_ack;
logic  [7:0]                    memSPU_BURSTCNT;
logic  [19:0]                   memSPU_ADDR;
logic  [63:0]                   memSPU_DIN;
logic  [7:0]                    memSPU_BE;
logic                           memSPU_WE;
logic                           memSPU_RD;

logic                           memHPScard1_request = '0;
logic                           memHPScard1_ack;
logic  [7:0]                    memHPScard1_BURSTCNT = '0;
logic  [19:0]                   memHPScard1_ADDR = '0;
logic  [63:0]                   memHPScard1_DIN = '0;
logic  [7:0]                    memHPScard1_BE = '0;
logic                           memHPScard1_WE = '0;
logic                           memHPScard1_RD = '0;

logic                           memHPScard2_request = '0;
logic                           memHPScard2_ack;
logic  [7:0]                    memHPScard2_BURSTCNT = '0;
logic  [19:0]                   memHPScard2_ADDR = '0;
logic  [63:0]                   memHPScard2_DIN = '0;
logic  [7:0]                    memHPScard2_BE = '0;
logic                           memHPScard2_WE = '0;
logic                           memHPScard2_RD = '0;


// Reset
always_ff @(posedge clk1x) begin
    reset_in <= reset || reset_exe;
end

// clock index
always_ff @(posedge clk1x) begin
    clk1xToggle <= ~clk1xToggle;
end

always_ff @(posedge clk2x) begin
    clk1xToggle2x <= clk1xToggle;
    clk2xIndex    <= 0;
    if (clk1xToggle2x == clk1xToggle) begin
        clk2xIndex <= 1;
    end
end

always_ff @(posedge clk3x) begin
    clk1xToggle3x   <= clk1xToggle;
    clk1xToggle3x_1 <= clk1xToggle3x;
    clk3xIndex      <= 0;
    if (clk1xToggle3x_1 == clk1xToggle) begin
        clk3xIndex <= 1;
    end
end

// Fake busses
always_ff @(posedge clk1x) begin
    bus_exp1_dataRead <= '0;
    bus_exp2_dataRead <= '0;
    bus_exp3_dataRead <= '0;
    if (bus_exp1_read) bus_exp1_dataRead <= {$bits(bus_exp1_dataRead){1'b1}};
    if (bus_exp2_read) bus_exp2_dataRead <= {$bits(bus_exp2_dataRead){1'b1}};
    if (bus_exp3_read) bus_exp3_dataRead <= {$bits(bus_exp3_dataRead){1'b1}};
end

// ce generation
logic savestate_pause;
logic memcard1_pause;
logic memcard2_pause;
logic pauseCD;
logic allowunpause;
assign memcard1_pause = 0;
assign memcard2_pause = 0;
assign pauseCD = 0;


logic pausingSS;
logic SS_idle;
logic Pause_Idle;
logic SS_idle_cpu;
logic SS_idle_gpu;
logic SS_idle_dma;
logic SS_idle_irq;
logic SS_idle_gte;
logic SS_idle_spu;
logic dmaOn;
assign SS_idle = SS_idle_gpu && /* SS_Idle_mdec && SS_Idle_cd && */ SS_idle_spu && /* SS_idle_pad && */ SS_idle_irq && SS_idle_cpu && SS_idle_gte && SS_idle_dma  ;
assign Pause_Idle = SS_idle_gpu && /* SS_Idle_mdec && Pause_idle_cd && */ SS_idle_spu && /* SS_idle_pad && */ SS_idle_irq && SS_idle_cpu && SS_idle_gte && SS_idle_dma  ;
assign canDMA = memMuxIdle;
assign isPaused = pausing;
always_ff @(posedge clk1x) begin
    if(reset || pausing) begin
        ce <= 0;
        if (reset_intern)   cpuPaused <= 0;
        if (pause)
            pausing <= 1;
        if ((!pause) && (!savestate_pause) && (!memcard1_pause) && (!memcard2_pause) && (!pauseCD) &&  (!allowunpause)) begin
            pausing <= 0;
            pausingSS <= 0;
        end
        if(savestate_pause && (!pausingSS) && allowunpause)
            pausing <= 0;

    end else begin
        ce <= 1;
        if (reset_intern) begin
            cpuPaused <= 0;
        end else begin
            // switch to pause when CD data fetch is slow
            if (pauseCD && (!cpuPaused) && (!dmaRequest) && canDMA && (!stallNext) && Pause_Idle) begin
                pausing <= 1;
                ce <= 0;
            end
            // switch to pause/savestate pausing
            else if((pause || savestate_pause || memcard1_pause || memcard2_pause) && (!cpuPaused) && (!dmaRequest) && canDMA && (!stallNext) && SS_idle) begin
                pausing <= 1;
                pausingSS <= 1;
                ce <= 0;
            end
            else if((cpuPaused && dmaOn) || (dmaRequest && canDMA)) begin // switch to dma
                cpuPaused <= 1;
            end
            else if(!dmaOn ) begin // switch to cpu
                cpuPaused <= 0;
            end
        end
    end
    if (reset_in) begin
        pausing   <= 0;
        pausingSS <= 0;
    end
end

// SDRAM arbitration
always_comb begin

    ram_refresh = reset_intern;
    ram_dataWrite = ram_cpu_dataWrite;
    ram_be = ram_cpu_be;
    if(cpuPaused) begin
        ram_rnw = 1;
        ram_ena = ram_dma_ena;
        ram_dma = 1;
        ram_cache = 0;
        if (ram8mb)
            ram_Adr = {2'b00, ram_dma_Adr[22:0]};
        else
            ram_Adr = {4'b0000, ram_dma_Adr[20:0]};
    end
    else begin
        ram_rnw = ram_cpu_rnw;
        ram_ena = ram_cpu_ena;
        ram_dma = 0;
        ram_cache = ram_cpu_cache;
        if (ram8mb)
            ram_Adr = {ram_cpu_Adr[24:23], ram_cpu_Adr[22:0]};
        else
            ram_Adr = {ram_cpu_Adr[24:23], 2'b00, ram_cpu_Adr[20:0]};
    end
end

logic ram_next_cpu;
always_ff @(posedge clk1x) begin
    if (ram_ena) begin
        ram_next_cpu <= 0;
        if(!cpuPaused) begin
            ram_next_cpu <= 1;
        end
    end
end

assign ram_cpu_done = ram_done && ram_next_cpu;

cpu icpu(

    .clk1x             ( clk1x    ),
    .clk2x             ( clk2x    ),
    .clk3x             ( clk3x    ),
    .ce                ( ce   ),//
    .reset             ( reset_intern ),//

    .TURBO             ( '0    ),
    .TURBO_CACHE       ( '0    ),
    .TURBO_CACHE50     ( '0    ),

    .irqRequest        ( irqRequest   ),//
    .dmaStallCPU       ( dmaStallCPU  ),//
    .cpuPaused         ( cpuPaused    ),//

    .error             (      ),//
    .error2            (     ),//

    .mem_request       ( mem_request  ),//
    .mem_rnw           ( mem_rnw      ),//
    .mem_isData        ( mem_isData   ),//
    .mem_isCache       ( mem_isCache  ),//
    .mem_oldtagvalids  ( mem_oldtagvalids ),//
    .mem_addressInstr  ( mem_addressInstr ),//
    .mem_addressData   ( mem_addressData  ),//
    .mem_reqsize       ( mem_reqsize  ),//
    .mem_writeMask     ( mem_writeMask    ),//
    .mem_dataWrite     ( mem_dataWrite    ),//
    .mem_dataRead      ( mem_dataRead ),//
    .mem_done          ( mem_done ),//
    .mem_fifofull      ( mem_fifofull ),//
    .mem_tagvalids     ( mem_tagvalids    ),//

    .cache_wr          ( cache_wr ),
    .cache_data        ( cache_data   ),
    .cache_addr        ( cache_addr   ),

    .stallNext         ( stallNext    ),//

    .dma_cache_Adr     ( dma_cache_Adr ),//
    .dma_cache_data    ( dma_cache_data ),//
    .dma_cache_write   ( dma_cache_write ),//

    .ram_dataRead      ( ram_dataRead32 ),
    .ram_rnw           ( ram_cpu_rnw    ),//
    .ram_done          ( ram_cpu_done   ),//

    .gte_busy          ( gte_busy       ),
    .gte_readEna       ( gte_readEna    ),
    .gte_readAddr      ( gte_readAddr   ),
    .gte_readData      ( gte_readData   ),
    .gte_writeAddr     ( gte_writeAddr  ),
    .gte_writeData     ( gte_writeData  ),
    .gte_writeEna      ( gte_writeEna   ),
    .gte_cmdData       ( gte_cmdData    ),
    .gte_cmdEna        ( gte_cmdEna     ),

    .SS_reset          ( SS_reset ),
    .SS_DataWrite      ( '0  ),
    .SS_Adr            ( '0  ),
    .SS_wren_CPU       ( '0  ),
    .SS_wren_SCP       ( '0  ),
    .SS_rden_CPU       ( '0  ),
    .SS_rden_SCP       ( '0  ),
    .SS_DataRead_CPU   (    ),
    .SS_DataRead_SCP   (    ),
    .SS_idle           ( SS_idle_cpu ),

    .debug_firstGTE    ('0)
);

gte u_gte(
    .clk1x             ( clk1x      ),
    .clk2x             ( clk2x      ),
    .clk2xIndex        ( clk2xIndex ),
    .ce                ( ce         ),
    .reset             ( reset_intern ),

    .WIDESCREEN        (2'b00       ),
    .TURBO             (1'b0        ),

    .gte_busy          ( gte_busy   ),
    .gte_readAddr      ( gte_readAddr ),
    .gte_readData      ( gte_readData ),
    .gte_readEna       ( gte_readEna ),
    .gte_writeAddr_in  ( gte_writeAddr ),
    .gte_writeData_in  ( gte_writeData ),
    .gte_writeEna_in   ( gte_writeEna ),
    .gte_cmdData       ( gte_cmdData ),
    .gte_cmdEna        ( gte_cmdEna ),

    .loading_savestate ( '0         ),
    .SS_reset          ( SS_reset   ),
    .SS_DataWrite      ( '0         ),
    .SS_Adr            ( '0         ),
    .SS_wren           ( '0         ),
    .SS_rden           ( '0         ),
    .SS_DataRead       (            ),
    .SS_idle           ( SS_idle_gte ),

    .debug_firstGTE    (            )
);

memorymux imemorymux
(
    .clk1x                ( clk1x),
    .clk2x                ( clk2x),
    .ce                   ( ce),//
    .reset                ( reset_intern),//

    .pauseNext            ( cpuPaused || (dmaRequest && canDMA)),//
    .isIdle               ( memMuxIdle),//

    .loadExe              ( loadExe),
    .exe_initial_pc       ( exe_initial_pc),
    .exe_initial_gp       ( exe_initial_gp),
    .exe_load_address     ( exe_load_address),
    .exe_file_size        ( exe_file_size),
    .exe_stackpointer     ( exe_stackpointer),
    .reset_exe            ( reset_exe),//

    .fastboot             ( fastboot),
    .TURBO                ( '0),
    .region_in            ( biosregion),
    .PATCHSERIAL          ( '0),

    .ram_dataWrite        ( ram_cpu_dataWrite),//
    .ram_dataRead         ( ram_dataRead32),//
    .ram_Adr              ( ram_cpu_Adr),//
    .ram_be               ( ram_cpu_be),//
    .ram_rnw              ( ram_cpu_rnw),//
    .ram_ena              ( ram_cpu_ena),//
    .ram_cache            ( ram_cpu_cache),//
    .ram_done             ( ram_cpu_done),//

    .mem_in_request       ( mem_request),//
    .mem_in_rnw           ( mem_rnw),//
    .mem_in_isData        ( mem_isData),//
    .mem_in_isCache       ( mem_isCache),//
    .mem_in_oldtagvalids  ( mem_oldtagvalids),//
    .mem_in_addressInstr  ( mem_addressInstr),//
    .mem_in_addressData   ( mem_addressData),//
    .mem_in_reqsize       ( mem_reqsize),//
    .mem_in_writeMask     ( mem_writeMask),//
    .mem_in_dataWrite     ( mem_dataWrite),//
    .mem_dataRead         ( mem_dataRead),//
    .mem_done             ( mem_done),//
    .mem_fifofull         ( mem_fifofull),//
    .mem_tagvalids        ( mem_tagvalids),//

    .bios_memctrl         ( bios_memctrl),//

    .ex1_memctrl          ( ex1_memctrl),//
    //.bus_exp1_addr        ( bus_exp1_addr),
    //.bus_exp1_dataWrite   ( bus_exp1_dataWrite),
    .bus_exp1_read        ( bus_exp1_read),//
    //.bus_exp1_write       ( bus_exp1_write),
    .bus_exp1_dataRead    ( bus_exp1_dataRead),//

    .bus_memc_addr        ( bus_memc_addr),//
    .bus_memc_dataWrite   ( bus_memc_dataWrite),//
    .bus_memc_read        ( bus_memc_read),//
    .bus_memc_write       ( bus_memc_write),//
    .bus_memc_dataRead    ( bus_memc_dataRead),//

    .bus_pad_addr         ( ),
    .bus_pad_dataWrite    ( ),
    .bus_pad_read         ( ),
    .bus_pad_write        ( ),
    .bus_pad_writeMask    ( ),
    .bus_pad_dataRead     ( '0),

    .bus_sio_addr         ( ),
    .bus_sio_dataWrite    ( ),
    .bus_sio_read         ( ),
    .bus_sio_write        ( ),
    .bus_sio_writeMask    ( ),
    .bus_sio_dataRead     ( '0),

    .bus_memc2_addr       ( bus_memc2_addr),//
    .bus_memc2_dataWrite  ( bus_memc2_dataWrite),//
    .bus_memc2_read       ( bus_memc2_read),//
    .bus_memc2_write      ( bus_memc2_write),//
    .bus_memc2_dataRead   ( bus_memc2_dataRead),//

    .bus_irq_addr         ( bus_irq_addr ),
    .bus_irq_dataWrite    ( bus_irq_dataWrite ),
    .bus_irq_read         ( bus_irq_read ),
    .bus_irq_write        ( bus_irq_write ),
    .bus_irq_dataRead     ( bus_irq_dataRead ),

    .bus_dma_addr         ( bus_dma_addr ),
    .bus_dma_dataWrite    ( bus_dma_dataWrite ),
    .bus_dma_read         ( bus_dma_read ),
    .bus_dma_write        ( bus_dma_write ),
    .bus_dma_dataRead     ( bus_dma_dataRead ),

    .bus_tmr_addr         ( bus_tmr_addr ),
    .bus_tmr_dataWrite    ( bus_tmr_dataWrite ),
    .bus_tmr_read         ( bus_tmr_read ),
    .bus_tmr_write        ( bus_tmr_write ),
    .bus_tmr_dataRead     ( bus_tmr_dataRead ),

    .cd_memctrl           ( cd_memctrl),//
    .bus_cd_addr          ( ),
    .bus_cd_dataWrite     ( ),
    .bus_cd_read          ( ),
    .bus_cd_write         ( ),
    .bus_cd_dataRead      ( '0),

    .bus_gpu_addr         ( bus_gpu_addr ),
    .bus_gpu_dataWrite    ( bus_gpu_dataWrite ),
    .bus_gpu_read         ( bus_gpu_read ),
    .bus_gpu_write        ( bus_gpu_write ),
    .bus_gpu_dataRead     ( bus_gpu_dataRead ),
    .bus_gpu_stall        ( bus_gpu_stall ),

    .bus_mdec_addr        ( bus_mdec_addr ),
    .bus_mdec_dataWrite   ( bus_mdec_dataWrite ),
    .bus_mdec_read        ( bus_mdec_read ),
    .bus_mdec_write       ( bus_mdec_write ),
    .bus_mdec_dataRead    ( bus_mdec_dataRead ),

    .spu_memctrl          ( spu_memctrl),//
    .bus_spu_addr         ( ),
    .bus_spu_dataWrite    ( ),
    .bus_spu_read         ( ),
    .bus_spu_write        ( ),
    .bus_spu_dataRead     ( '0),

    .ex2_memctrl          ( ex2_memctrl),//
    .bus_exp2_addr        ( bus_exp2_addr),
    .bus_exp2_dataWrite   ( bus_exp2_dataWrite),
    .bus_exp2_read        ( bus_exp2_read),
    .bus_exp2_write       ( bus_exp2_write),
    .bus_exp2_dataRead    ( bus_exp2_dataRead),

    .ex3_memctrl          ( ex3_memctrl),//
    //.bus_exp3_dataWrite   ( bus_exp3_dataWrite),
    .bus_exp3_read        ( bus_exp3_read),//
    //.bus_exp3_write       ( bus_exp3_write),
    .bus_exp3_dataRead    ( bus_exp3_dataRead),//

    .com0_delay           ( com0_delay),//
    .com1_delay           ( com1_delay),//
    .com2_delay           ( com2_delay),//
    .com3_delay           ( com3_delay),//

    .loading_savestate    ( '0),
    .SS_reset             ( SS_reset),
    .SS_DataWrite         ( '0),
    .SS_Adr               ( '0),
    .SS_wren_SDRam        ( '0),
    .SS_rden_SDRam        ( '0)
);

dma idma
(
    .clk1x                ( clk1x),
    .clk3x                ( clk3x),
    .clk3xIndex           ( clk3xIndex),
    .ce                   ( ce),
    .reset                ( reset_intern),

    .errorCHOP            ( ),
    .errorDMACPU          ( ),
    .errorDMAFIFO         ( ),

    .TURBO                ( '0),
    .TURBO_CACHE          ( '0),
    .ram8mb               ( ram8mb),
    .ignoreCDTiming       ( '0),

    .canDMA               ( canDMA),
    .cpuPaused            ( cpuPaused),
    .dmaRequest           ( dmaRequest),
    .dmaStallCPU          ( dmaStallCPU ),
    .dmaOn                ( dmaOn),
    .irqOut               ( irq_DMA),

    .ram_Adr              ( ram_dma_Adr),
    .ram_cnt              ( ram_cntDMA),
    .ram_ena              ( ram_dma_ena),

    .dma_wr               ( dma_wr),
    .dma_reqprocessed     ( dma_reqprocessed),
    .dma_data             ( dma_data),

    .ram_dmafifo_adr      ( ram_dmafifo_adr),
    .ram_dmafifo_data     ( ram_dmafifo_data),
    .ram_dmafifo_empty    ( ram_dmafifo_empty),
    .ram_dmafifo_read     ( ram_dmafifo_read),

    .dma_cache_Adr        ( dma_cache_Adr),
    .dma_cache_data       ( dma_cache_data),
    .dma_cache_write      ( dma_cache_write),

    .gpu_dmaRequest       ( gpu_dmaRequest ),
    .DMA_GPU_waiting      ( DMA_GPU_waiting),
    .DMA_GPU_writeEna     ( DMA_GPU_writeEna),
    .DMA_GPU_readEna      ( DMA_GPU_readEna),
    .DMA_GPU_write        ( DMA_GPU_write),
    .DMA_GPU_read         ( DMA_GPU_read ),

    .mdec_dmaWriteRequest ( mdec_dmaWriteRequest ),
    .mdec_dmaReadRequest  ( mdec_dmaReadRequest ),
    .DMA_MDEC_writeEna    ( DMA_MDEC_writeEna ),
    .DMA_MDEC_readEna     ( DMA_MDEC_readEna ),
    .DMA_MDEC_write       ( DMA_MDEC_write ),
    .DMA_MDEC_read        ( DMA_MDEC_read ),

    .cd_memctrl           ( cd_memctrl),
    .com0_delay           ( com0_delay),
    .DMA_CD_readEna       ( ),
    .DMA_CD_read          ( '0 ),

    .spu_timing_on        ( dma_spu_timing_on),
    .spu_timing_value     ( dma_spu_timing_value),

    .spu_dmaRequest       ( spu_dmaRequest  ),
    .DMA_SPU_writeEna     ( DMA_SPU_writeEna ),
    .DMA_SPU_readEna      ( DMA_SPU_readEna ),
    .DMA_SPU_write        ( DMA_SPU_write),
    .DMA_SPU_read         ( DMA_SPU_read   ),

    .bus_addr             ( bus_dma_addr ),
    .bus_dataWrite        ( bus_dma_dataWrite ),
    .bus_read             ( bus_dma_read ),
    .bus_write            ( bus_dma_write ),
    .bus_dataRead         ( bus_dma_dataRead ),

    .loading_savestate    ( '0 ),
    .SS_reset             ( SS_reset ),
    .SS_DataWrite         ( '0 ),
    .SS_Adr               ( '0 ),
    .SS_wren              ( '0 ),
    .SS_rden              ( '0 ),
    .SS_DataRead          ( ),
    .SS_idle              ( SS_idle_dma )
);

timer itimer
(
    .clk1x                ( clk1x ),
    .ce                   ( ce ),
    .reset                ( reset_intern ),

    .error                (  ),

    .dotclock             ( dotclock ),
    .hblank               ( hblank_tmr),
    .vblank               ( vblank_tmr ),

    .irqRequest0          ( irq_TIMER0 ),
    .irqRequest1          ( irq_TIMER1 ),
    .irqRequest2          ( irq_TIMER2 ),

    .bus_addr             ( bus_tmr_addr ),
    .bus_dataWrite        ( bus_tmr_dataWrite ),
    .bus_read             ( bus_tmr_read ),
    .bus_write            ( bus_tmr_write ),
    .bus_dataRead         ( bus_tmr_dataRead ),

    .loading_savestate    ( '0 ),
    .SS_reset             ( SS_reset ),
    .SS_DataWrite         ( '0 ),
    .SS_Adr               ( '0 ),
    .SS_wren              ( '0 ),
    .SS_rden              ( '0 ),
    .SS_DataRead          (  )
);

irq iirq

(
    .clk1x                ( clk1x ),
    .ce                   ( ce ),
    .reset                ( reset_intern ) ,

    .irq_VBLANK           ( irq_VBLANK ),
    .irq_GPU              ( irq_GPU ),
    .irq_CDROM            ( irq_CDROM ),
    .irq_DMA              ( irq_DMA ),
    .irq_TIMER0           ( irq_TIMER0 ),
    .irq_TIMER1           ( irq_TIMER1 ),
    .irq_TIMER2           ( irq_TIMER2 ),
    .irq_PAD              ( irq_PAD ),
    .irq_SIO              ( irq_SIO ),
    .irq_SPU              ( irq_SPU ),
    .irq_LIGHTPEN         ( irq_LIGHTPEN ) ,

    .bus_addr             ( bus_irq_addr ),
    .bus_dataWrite        ( bus_irq_dataWrite ),
    .bus_read             ( bus_irq_read ),
    .bus_write            ( bus_irq_write ),
    .bus_dataRead         ( bus_irq_dataRead ) ,

    .irqRequest           ( irqRequest ) ,

    .SS_reset             ( SS_reset ),
    .SS_DataWrite         ( '0 ),
    .SS_Adr               ( '0 ),
    .SS_wren              ( '0 ),
    .SS_rden              ( '0 ),
    .SS_DataRead          (  ),
    .SS_idle              ( SS_idle_irq )
);

memctrl imemctrl
(
    .clk1x                ( clk1x),
    .ce                   ( ce),
    .reset                ( reset_intern),

    .bus_addr             ( bus_memc_addr),
    .bus_dataWrite        ( bus_memc_dataWrite),
    .bus_read             ( bus_memc_read),
    .bus_write            ( bus_memc_write),
    .bus_dataRead         ( bus_memc_dataRead),

    .bus2_addr            ( bus_memc2_addr),
    .bus2_dataWrite       ( bus_memc2_dataWrite),
    .bus2_read            ( bus_memc2_read),
    .bus2_write           ( bus_memc2_write),
    .bus2_dataRead        ( bus_memc2_dataRead),

    .errorBuswidth        (     ),

    .spu_memctrl          ( spu_memctrl),
    .cd_memctrl           ( cd_memctrl),
    .bios_memctrl         ( bios_memctrl),
    .ex1_memctrl          ( ex1_memctrl),
    .ex2_memctrl          ( ex2_memctrl),
    .ex3_memctrl          ( ex3_memctrl),

    .com0_delay           ( com0_delay),
    .com1_delay           ( com1_delay),
    .com2_delay           ( com2_delay),
    .com3_delay           ( com3_delay),

    .dma_spu_timing_on    ( dma_spu_timing_on ),
    .dma_spu_timing_value ( dma_spu_timing_value ),

    .loading_savestate    ( '0   ),
    .SS_reset             ( SS_reset),
    .SS_DataWrite         ( '0   ),
    .SS_Adr               ( '0   ),
    .SS_wren              ( '0   ),
    .SS_rden              ( '0   ),
    .SS_DataRead          (     )
);

savestates_stub #(
    .FASTSIM(0),
    .Softmap_SaveState_ADDR(58720256) // 0x0380.0000
)
isavestates
(
    .clk1x                   ( clk1x),
    .clk2x                   ( clk2x),
    .clk2xIndex              ( clk2xIndex),
    .ce                      ( ce),
    .reset_in                ( reset_in),
    .reset_out               ( reset_intern),
    .ss_reset                ( SS_reset),

    .hps_busy                ( '0 ),
    .loadExe                 ( loadExe),

    .load_done               ( ),
    .validSStates            ( ),

    .savestate_number        ( '0 ),
    .increaseSSHeaderCount   ( '0 ),
    .save                    ( '0 ),
    .load                    ( '0 ),
    .savestate_address       ( '0 ),
    .savestate_busy          ( ),

    .SS_idle                 ( SS_idle),
    .system_paused           ( pausingSS),
    .savestate_pause         ( savestate_pause),
    .ddr3_savestate          ( ),

    .useSPUSDRAM             ( '0 ),

    .SS_DataWrite            ( ),
    .SS_Adr                  ( ),
    .SS_wren                 ( ),
    .SS_rden                 ( ),
    .SS_DataRead_CPU         ( '0 ),
    .SS_DataRead_GPU         ( '0 ),
    .SS_DataRead_GPUTiming   ( '0 ),
    .SS_DataRead_DMA         ( '0 ),
    .SS_DataRead_GTE         ( '0 ),
    .SS_DataRead_JOYPAD      ( '0 ),
    .SS_DataRead_MDEC        ( '0 ),
    .SS_DataRead_MEMORY      ( '0 ),
    .SS_DataRead_TIMER       ( '0 ),
    .SS_DataRead_SOUND       ( '0 ),
    .SS_DataRead_IRQ         ( '0 ),
    .SS_DataRead_SIO         ( '0 ),
    .SS_DataRead_SCP         ( '0 ),
    .SS_DataRead_CD          ( '0 ),

    .sdram_done              ( ram_done),

    .loading_savestate       ( ),
    .saving_savestate        ( ),

    .ddr3_BUSY               ( '0 ),
    .ddr3_DOUT               ( '0 ),
    .ddr3_DOUT_READY         ( '0 ),
    .ddr3_BURSTCNT           ( ),
    .ddr3_ADDR               ( ),
    .ddr3_DIN                ( ),
    .ddr3_BE                 ( ),
    .ddr3_WE                 ( ),
    .ddr3_RD                 ( ),

    .ram_done                ( ram_cpu_done),
    .ram_data                ( ram_dataRead32),

    .SS_SPURAM_dataWrite     ( ),
    .SS_SPURAM_Adr           ( ),
    .SS_SPURAM_request       ( ),
    .SS_SPURAM_rnw           ( ),
    .SS_SPURAM_dataRead      ( '0 ),
    .SS_SPURAM_done          ( '0 )
);

gpu u_gpu
(
   .clk1x                ( clk1x    ),
   .clk2x                ( clk2x    ),
   .clk2xIndex           ( clk2xIndex   ),
   .clkvid               ( clkvid   ),
   .ce                   ( ce ),
   .reset                ( reset_intern ),

   .allowunpause         ( allowunpause ),
   .savestate_busy       ( 1'b0   ),
   .system_paused        ( pausing ),

   .ditherOff            ( '0 ),
   .interlaced480pHack   ( '0 ),
   .REPRODUCIBLEGPUTIMING( '0 ),
   .videoout_on          ( 1'b1 ),
   .isPal                ( '0 ),
   .pal60                ( '0 ),
   .fpscountOn           ( '0 ),
   .noTexture            ( '0 ),
   .textureFilter        ( '0 ),
   .textureFilterStrength( '0 ),
   .textureFilter2DOff   ( '0 ),
   .dither24             ( '0 ),
   .render24             ( '0 ),
   .drawSlow             ( '0 ),
   .debugmodeOn          ( '0 ),
   .syncVideoOut         ( '0 ),
   .syncInterlace        ( '0 ),
   .rotate180            ( '0 ),
   .fixedVBlank          ( '0 ),
   .vCrop                ( '0 ),
   .hCrop                ( '0 ),

   .oldGPU               ( '0 ),

   .Gun1CrosshairOn      ( '0 ),
   .Gun1X                ( '0 ),
   .Gun1Y_scanlines      ( '0 ),
   .Gun1offscreen        ( '0 ),
   .Gun1IRQ10            (  ),

   .Gun2CrosshairOn      ( '0 ),
   .Gun2X                ( '0 ),
   .Gun2Y_scanlines      ( '0 ),
   .Gun2offscreen        ( '0 ),
   .Gun2IRQ10            (  ),

   .cdSlow               ( '0 ),

   .errorOn              ( '0 ),
   .errorEna             ( '0 ),
   .errorCode            ( '0 ),

   .LBAOn                ( '0 ),
   .LBAdisplay           ( '0 ),

   .errorLINE            (      ),
   .errorRECT            (      ),
   .errorPOLY            (      ),
   .errorGPU             (      ),
   .errorMASK            (      ),
   .errorFIFO            (      ),

   .bus_addr             ( bus_gpu_addr    ),
   .bus_dataWrite        ( bus_gpu_dataWrite),
   .bus_read             ( bus_gpu_read    ),
   .bus_write            ( bus_gpu_write   ),
   .bus_dataRead         ( bus_gpu_dataRead),
   .bus_stall            ( bus_gpu_stall   ),

   .dmaOn                ( dmaOn ),
   .gpu_dmaRequest       ( gpu_dmaRequest ),
   .DMA_GPU_waiting      ( DMA_GPU_waiting  ),
   .DMA_GPU_writeEna     ( DMA_GPU_writeEna ),
   .DMA_GPU_readEna      ( DMA_GPU_readEna  ),
   .DMA_GPU_write        ( DMA_GPU_write  ),
   .DMA_GPU_read         ( DMA_GPU_read ),

   .irq_VBLANK           ( irq_VBLANK ),
   .irq_GPU              ( irq_GPU    ),

   .vram_pause           ( vram_pause ),
   .vram_paused          ( vram_paused ),
   .vram_BUSY            ( ddr3_BUSY    ),
   .vram_DOUT            ( ddr3_DOUT  ),
   .vram_DOUT_READY      ( ddr3_DOUT_READY  ),
   .vram_BURSTCNT        ( vram_BURSTCNT    ),
   .vram_ADDR            ( vram_ADDR    ),
   .vram_DIN             ( vram_DIN ),
   .vram_BE              ( vram_BE  ),
   .vram_WE              ( vram_WE  ),
   .vram_RD              ( vram_RD  ),

   .hblank_tmr           ( hblank_tmr ),
   .vblank_tmr           ( vblank_tmr ),
   .dotclock             ( dotclock   ),

   .video_hsync          ( hsync    ),
   .video_vsync          ( vsync    ),
   .video_hblank         ( hblank   ),
   .video_vblank         ( vblank   ),
   .video_DisplayWidth   ( DisplayWidth   ),
   .video_DisplayHeight  ( DisplayHeight  ),
   .video_DisplayOffsetX ( DisplayOffsetX ),
   .video_DisplayOffsetY ( DisplayOffsetY ),
   .video_ce             ( video_ce ),
   .video_interlace      ( video_interlace  ),
   .video_r              ( video_r  ),
   .video_g              ( video_g  ),
   .video_b              ( video_b  ),
   .video_isPal          ( video_isPal ),
   .video_fbmode         ( video_fbmode ),
   .video_fb24           ( video_fb24 ),
   .video_hResMode       ( video_hResMode ),
   .video_frameindex     ( video_frameindex ),

/*synthesis translate_off*/
   export_gtm           (  ),
   export_line          (  ),
   export_gpus          (  ),
   export_gobj          (  ),
/*synthesis translate_on*/

   .loading_savestate    ( '0 ),
   .SS_reset             ( SS_reset ),
   .SS_DataWrite         ( '0 ),
   .SS_Adr               ( '0 ),
   .SS_wren_GPU          ( '0 ),
   .SS_wren_Timing       ( '0 ),
   .SS_rden_GPU          ( '0 ),
   .SS_rden_Timing       ( '0 ),
   .SS_DataRead_GPU      (    ),
   .SS_DataRead_Timing   (    ),
   .SS_Idle              ( SS_idle_gpu )
);

spu ispu
(
    .clk1x                ( clk1x),
    .clk2x                ( clk2x),
    .clk2xIndex           ( clk2xIndex),
    .ce                   ( ce),
    .reset                ( reset_intern),

    .SPUon                ( 1'b1 ),
    .SPUIRQTrigger        ( 1'b0 ),
    .useSDRAM             ( 1'b0 ),
    .REPRODUCIBLESPUIRQ   ( 1'b0 ),
    .REPRODUCIBLESPUDMA   ( 1'b0 ),
    .REVERBOFF            ( 1'b0 ),

    .cpuPaused            ( cpuPaused),

    .spu_tick             ( spu_tick),
    .cd_left              ( cd_left ),
    .cd_right             ( cd_right ),

    .irqOut               ( irq_SPU ),

    .sound_timeout        ( ),

    .sound_out_left       ( sound_out_left ), //
    .sound_out_right      ( sound_out_right ), //

    .bus_addr             ( bus_spu_addr),
    .bus_dataWrite        ( bus_spu_dataWrite),
    .bus_read             ( bus_spu_read),
    .bus_write            ( bus_spu_write),
    .bus_dataRead         ( bus_spu_dataRead),

    .spu_dmaRequest       ( spu_dmaRequest),
    .dma_read             ( DMA_SPU_readEna),
    .dma_readdata         ( DMA_SPU_read),
    .dma_write            ( DMA_SPU_writeEna),
    .dma_writedata        ( DMA_SPU_write),

    .sdram_dataWrite      (  ),
    .sdram_dataRead       ( '0 ),
    .sdram_Adr            (  ),
    .sdram_be             (  ),
    .sdram_rnw            (  ),
    .sdram_ena            (  ),
    .sdram_done           ( '0 ),

    .mem_request          ( memSPU_request),
    .mem_BURSTCNT         ( memSPU_BURSTCNT),
    .mem_ADDR             ( memSPU_ADDR),
    .mem_DIN              ( memSPU_DIN),
    .mem_BE               ( memSPU_BE),
    .mem_WE               ( memSPU_WE),
    .mem_RD               ( memSPU_RD),
    .mem_ack              ( memSPU_ack),
    .mem_DOUT             ( ddr3_DOUT),
    .mem_DOUT_READY       ( ddr3_DOUT_READY),

    .SS_reset             ( SS_reset),
    .loading_savestate    ( '0 ),
    .SS_DataWrite         ( '0 ),
    .SS_Adr               ( '0 ),
    .SS_wren              ( '0 ),
    .SS_rden              ( '0 ),
    .SS_DataRead          (    ),
    .SS_idle              ( SS_idle_spu),

    .SS_RAM_dataWrite     ( '0 ),
    .SS_RAM_Adr           ( '0 ),
    .SS_RAM_request       ( '0 ),
    .SS_RAM_rnw           ( '0 ),
    .SS_RAM_dataRead      (    ),
    .SS_RAM_done          (    )
);

assign sound_tick = spu_tick;


// Sorry no more simple gpio. Now we have MDEC attached!

mdec imdec
(
    .clk1x                ( clk1x ),
    .clk2x                ( clk2x ),
    .clk2xIndex           ( clk2xIndex ),
    .ce                   ( ce ),
    .reset                ( reset_intern ),

    .bus_addr             ( bus_mdec_addr ),
    .bus_dataWrite        ( bus_mdec_dataWrite ),
    .bus_read             ( bus_mdec_read ),
    .bus_write            ( bus_mdec_write ),
    .bus_dataRead         ( bus_mdec_dataRead ),

    .dmaWriteRequest      ( mdec_dmaWriteRequest ),
    .dmaReadRequest       ( mdec_dmaReadRequest ),
    .dma_write            ( DMA_MDEC_writeEna ),
    .dma_writedata        ( DMA_MDEC_write ),
    .dma_read             ( DMA_MDEC_readEna ),
    .dma_readdata         ( DMA_MDEC_read ),

    .SS_reset             ( SS_reset ),
    .SS_DataWrite         ( '0 ),
    .SS_Adr               ( '0 ),
    .SS_wren              ( '0 ),
    .SS_rden              ( '0 ),
    .SS_DataRead          (  ),
    .SS_Idle              ( SS_Idle_mdec )
);
// simple_gpio isimple_gpio
// (
//     .clk1x( clk1x ),
//     .ce( ce ),
//     .reset( reset_intern ),
//     .bus_gpio_addr( bus_mdec_addr ),
//     .bus_gpio_dataWrite( bus_mdec_dataWrite ),
//     .bus_gpio_read( bus_mdec_read ),
//     .bus_gpio_write( bus_mdec_write ),
//     .bus_gpio_dataRead( bus_mdec_dataRead ),
//     .gpio_out( gpio_out ),
//     .gpio_in( gpio_in ),
//     .gpio_tris( gpio_tris )
// );

// DDR3 arbiter

always_ff @(posedge clk2x)
begin
    memDDR3card1_ack    <= 1'b0;
    memDDR3card2_ack    <= 1'b0;
    memHPScard1_ack     <= 1'b0;
    memHPScard2_ack     <= 1'b0;
    memSPU_ack          <= 1'b0;

    if (reset_intern) begin
        arbiter_active    <= 1'b0;
        vram_pause        <= 1'b0;
        ddr3state         <= ARBITERIDLE;

        memDDR3card1_acknext  <= 1'b0;
        memDDR3card2_acknext  <= 1'b0;
        memHPScard1_acknext   <= 1'b0;
        memHPScard2_acknext   <= 1'b0;
        memSPU_acknext        <= 1'b0;
    end else begin
        case (ddr3state)
        ARBITERIDLE: begin
            memDDR3card1_acknext  <= 1'b0;
            memDDR3card2_acknext  <= 1'b0;
            memHPScard1_acknext   <= 1'b0;
            memHPScard2_acknext   <= 1'b0;
            memSPU_acknext        <= 1'b0;
            if (memDDR3card1_request || memDDR3card2_request || memHPScard1_request || memHPScard2_request || memSPU_request) begin
                vram_pause <= 1'b1;
                ddr3state  <= WAITGPUPAUSED;
            end
        end
        WAITGPUPAUSED: begin
            if (vram_paused) begin
                ddr3state      <= REQUEST;
                arbiter_active <= 1'b1;
                if (memDDR3card1_request) begin
                    memDDR3card1_acknext <= 1'b1;
                    arbiter_BURSTCNT     <= memDDR3card1_BURSTCNT;
                    arbiter_ADDR         <= {8'h01, memDDR3card1_ADDR};
                    arbiter_DIN          <= memDDR3card1_DIN;
                    arbiter_BE           <= memDDR3card1_BE;
                    arbiter_WE           <= memDDR3card1_WE;
                    arbiter_RD           <= memDDR3card1_RD;
                end else if (memDDR3card2_request) begin
                    memDDR3card2_acknext <= 1'b1;
                    arbiter_BURSTCNT     <= memDDR3card2_BURSTCNT;
                    arbiter_ADDR         <= {8'h02, memDDR3card2_ADDR};
                    arbiter_DIN          <= memDDR3card2_DIN;
                    arbiter_BE           <= memDDR3card2_BE;
                    arbiter_WE           <= memDDR3card2_WE;
                    arbiter_RD           <= memDDR3card2_RD;
                end else if (memHPScard1_request) begin
                    memHPScard1_acknext <= 1'b1;
                    arbiter_BURSTCNT     <= memHPScard1_BURSTCNT;
                    arbiter_ADDR         <= {8'h01, memHPScard1_ADDR};
                    arbiter_DIN          <= memHPScard1_DIN;
                    arbiter_BE           <= memHPScard1_BE;
                    arbiter_WE           <= memHPScard1_WE;
                    arbiter_RD           <= memHPScard1_RD;
                end else if (memHPScard2_request) begin
                    memHPScard2_acknext <= 1'b1;
                    arbiter_BURSTCNT     <= memHPScard2_BURSTCNT;
                    arbiter_ADDR         <= {8'h02, memHPScard2_ADDR};
                    arbiter_DIN          <= memHPScard2_DIN;
                    arbiter_BE           <= memHPScard2_BE;
                    arbiter_WE           <= memHPScard2_WE;
                    arbiter_RD           <= memHPScard2_RD;
                end else if (memSPU_request) begin
                    memSPU_acknext       <= 1'b1;
                    arbiter_BURSTCNT     <= memSPU_BURSTCNT;
                    arbiter_ADDR         <= {8'h03, memSPU_ADDR};
                    arbiter_DIN          <= memSPU_DIN;
                    arbiter_BE           <= memSPU_BE;
                    arbiter_WE           <= memSPU_WE;
                    arbiter_RD           <= memSPU_RD;
                end
            end
        end
        REQUEST: begin
            if (!ddr3_BUSY) begin
                ddr3state  <= WAITDONE;
                arbiter_WE <= 1'b0;
                arbiter_RD <= 1'b0;
                if (memDDR3card1_acknext)  memDDR3card1_ack   <= 1'b1;
                if (memDDR3card2_acknext)  memDDR3card2_ack   <= 1'b1;
                if (memHPScard1_acknext )  memHPScard1_ack    <= 1'b1;
                if (memHPScard2_acknext )  memHPScard2_ack    <= 1'b1;
                if (memSPU_acknext      )  memSPU_ack         <= 1'b1;
            end
        end
        WAITDONE: begin
            if (
                (!(memDDR3card1_request & memDDR3card1_acknext)) &&
                (!(memDDR3card2_request & memDDR3card2_acknext)) &&
                (!(memHPScard1_request  & memHPScard1_acknext )) &&
                (!(memHPScard2_request  & memHPScard2_acknext )) &&
                (!(memSPU_request       & memSPU_acknext      ))
                ) begin
                ddr3state      <= ARBITERIDLE;
                arbiter_active <= 1'b0;
                vram_pause     <= 1'b0;
            end
        end
        endcase
    end
end

// assign memDDR3card1_request = '0;
// assign memDDR3card2_request = '0;
// assign memHPScard1_request = '0;
// assign memHPScard2_request = '0;

assign ddr3_BURSTCNT = arbiter_active ? arbiter_BURSTCNT :  vram_BURSTCNT;
assign ddr3_ADDR     = arbiter_active ? arbiter_ADDR     :  vram_ADDR;
assign ddr3_DIN      = arbiter_active ? arbiter_DIN      :  vram_DIN;
assign ddr3_BE       = arbiter_active ? arbiter_BE       :  vram_BE;
assign ddr3_WE       = arbiter_active ? arbiter_WE       :  vram_WE;
assign ddr3_RD       = arbiter_active ? arbiter_RD       :  vram_RD;

endmodule
