library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;


entity gpu_top is
port
(
    clk1x                       : in  std_logic;
    clk2x                       : in  std_logic;
    clk2xIndex                  : in  std_logic;
    clkvid                      : in  std_logic;
    ce                          : in  std_logic;
    reset                       : in  std_logic;

    -- vram_BUSY                   : in  std_logic;
    -- vram_DOUT                   : in  std_logic_vector(63 downto 0);
    -- vram_DOUT_READY             : in  std_logic;
    -- vram_BURSTCNT               : out std_logic_vector(7 downto 0) := (others => '0');
    -- vram_ADDR                   : out std_logic_vector(27 downto 0) := (others => '0');
    -- vram_DIN                    : out std_logic_vector(63 downto 0) := (others => '0');
    -- vram_BE                     : out std_logic_vector(7 downto 0) := (others => '0');
    -- vram_WE                     : out std_logic := '0';
    -- vram_RD                     : out std_logic := '0';
    vram_HADDR                  : out std_logic_vector(31 downto 0);
    vram_HTRANS                 : out std_logic_vector(1 downto 0);
    vram_HWRITE                 : out std_logic;
    vram_HSIZE                  : out std_logic_vector(2 downto 0);
    vram_HBURST                 : out std_logic_vector(2 downto 0);
    vram_HWSTRB                 : out std_logic_vector(7 downto 0);
    vram_HWDATA                 : out std_logic_vector(63 downto 0);
    vram_HRDATA                 : in  std_logic_vector(63 downto 0);
    vram_HREADY                 : in  std_logic;
    vram_HRESP                  : in  std_logic_vector(1 downto 0);

    bus_addr                    : in  unsigned(3 downto 0);
    bus_dataWrite               : in  std_logic_vector(31 downto 0);
    bus_read                    : in  std_logic;
    bus_write                   : in  std_logic;
    bus_dataRead                : out std_logic_vector(31 downto 0);
    bus_stall                   : out std_logic;

    video_hsync                 : out std_logic;
    video_vsync                 : out std_logic;
    video_hblank                : out std_logic;
    video_vblank                : out std_logic;
    video_ce                    : out std_logic;
    video_r                     : out std_logic_vector(7 downto 0);
    video_g                     : out std_logic_vector(7 downto 0);
    video_b                     : out std_logic_vector(7 downto 0)
);
end entity;

architecture arch of gpu_top is
    signal resetn               : std_logic;

    signal vram_BUSY            : std_logic;                    
    signal vram_DOUT            : std_logic_vector(63 downto 0);
    signal vram_DOUT_READY      : std_logic;
    signal vram_BURSTCNT        : std_logic_vector(7 downto 0); 
    signal vram_ADDR            : std_logic_vector(28 downto 0);                       
    signal vram_DIN             : std_logic_vector(63 downto 0);
    signal vram_BE              : std_logic_vector(7 downto 0); 
    signal vram_WE              : std_logic;
    signal vram_RD              : std_logic; 
begin

    resetn <= not reset;
    vram_ADDR(28) <= '0';

i_gpu: entity work.gpu
port map(
clk1x                   => clk1x,
clk2x                   => clk2x,
clk2xIndex              => clk2xIndex,
clkvid                  => clkvid,
ce                      => ce,
reset                   => reset,

allowunpause            => open,
savestate_busy          => '0',
system_paused           => '0',

ditherOff               => '0',
interlaced480pHack      => '0',
REPRODUCIBLEGPUTIMING   => '0',
videoout_on             => '1',
isPal                   => '0',
pal60                   => '0',
fpscountOn              => '0',
noTexture               => '0',
textureFilter           => (others => '0'),
textureFilterStrength   => (others => '0'),
textureFilter2DOff      => '0',
dither24                => '0',
render24                => '0',
drawSlow                => '0',
debugmodeOn             => '0',
syncVideoOut            => '0',
syncInterlace           => '0',
rotate180               => '0',
fixedVBlank             => '0',
vCrop                   => (others => '0'),
hCrop                   => '0',
oldGPU                  => '0',

Gun1CrosshairOn         => '0',
Gun1X                   => (others => '0'),
Gun1Y_scanlines         => (others => '0'),
Gun1offscreen           => '0',
Gun1IRQ10               => open,
Gun2CrosshairOn         => '0',
Gun2X                   => (others => '0'),
Gun2Y_scanlines         => (others => '0'),
Gun2offscreen           => '0',
Gun2IRQ10               => open,
cdSlow                  => '0',
errorOn                 => '0',
errorEna                => '0',
errorCode               => (others => '0'),
LBAOn                   => '0',
LBAdisplay              => (others => '0'),

errorLINE               => open,
errorRECT               => open,
errorPOLY               => open,
errorGPU                => open,
errorMASK               => open,
errorFIFO               => open,

bus_addr                => bus_addr,
bus_dataWrite           => bus_dataWrite,
bus_read                => bus_read,
bus_write               => bus_write,
bus_dataRead            => bus_dataRead,
bus_stall               => bus_stall,

dmaOn                   => '0',
gpu_dmaRequest          => open,
DMA_GPU_waiting         => '0',
DMA_GPU_writeEna        => '0',
DMA_GPU_readEna         => '0',
DMA_GPU_write           => (others => '0'),
DMA_GPU_read            => open,

irq_VBLANK              => open,
irq_GPU                 => open,

vram_pause              => '0',
vram_paused             => open,
vram_BUSY               => vram_BUSY,
vram_DOUT               => vram_DOUT,
vram_DOUT_READY         => vram_DOUT_READY,
vram_BURSTCNT           => vram_BURSTCNT,
vram_ADDR               => vram_ADDR(27 downto 0),
vram_DIN                => vram_DIN,
vram_BE                 => vram_BE,
vram_WE                 => vram_WE,
vram_RD                 => vram_RD,

hblank_tmr              => open,
vblank_tmr              => open,
dotclock                => open,

video_hsync             => video_hsync,
video_vsync             => video_vsync,
video_hblank            => video_hblank,
video_vblank            => video_vblank,
video_DisplayWidth      => open,
video_DisplayHeight     => open,
video_DisplayOffsetX    => open,
video_DisplayOffsetY    => open,
video_ce                => video_ce,
video_interlace         => open,
video_r                 => video_r,
video_g                 => video_g,
video_b                 => video_b,
video_isPal             => open,
video_fbmode            => open,
video_fb24              => open,
video_hResMode          => open,
video_frameindex        => open,

export_gtm              => open,
export_line             => open,
export_gpus             => open,
export_gobj             => open,

loading_savestate       => '0',
SS_reset                => '0',
SS_DataWrite            => (others => '0'),
SS_Adr                  => (others => '0'),
SS_wren_GPU             => '0',
SS_wren_Timing          => '0',
SS_rden_GPU             => '0',
SS_rden_Timing          => '0',
SS_DataRead_GPU         => open,
SS_DataRead_Timing      => open,
SS_Idle                 => open
);

i_ddrtoahb: entity work.psxddr_to_ahb
port map(
RESETN                  => resetn,

DDRAM_CLK               => clk2x,
DDRAM_BUSY              => vram_BUSY,
DDRAM_BURSTCNT          => vram_BURSTCNT,
DDRAM_ADDR              => vram_ADDR,
DDRAM_DIN               => vram_DIN,
DDRAM_BE                => vram_BE,
DDRAM_WE                => vram_WE,
DDRAM_RD                => vram_RD,
DDRAM_DOUT              => vram_DOUT,
DDRAM_DOUT_READY        => vram_DOUT_READY,

HCLK                    => open,
HADDR                   => vram_HADDR,
HTRANS                  => vram_HTRANS,
HWRITE                  => vram_HWRITE,
HSIZE                   => vram_HSIZE,
HBURST                  => vram_HBURST,
HWSTRB                  => vram_HWSTRB,
HWDATA                  => vram_HWDATA,
HRDATA                  => vram_HRDATA,
HREADY                  => vram_HREADY,
HRESP                   => vram_HRESP
);

end architecture;
