-- Testbench top for test_cd_bridge.py: the real cd_top fed by cd_bridge.
-- Clocks are made here (cocotb only waits on events, which keeps long runs fast):
--   clk1x  33.8688 MHz (PSX clock, cd_top and the bridge's PSX side)
--   wb_clk 100 MHz (AE350 EXTS side)
-- cocotb plays the AE350 firmware on the wishbone port and the PSX CPU on cd_top's bus port.

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity cd_bridge_tb is
   port
   (
      clk1x          : out std_logic;
      wb_clk         : out std_logic;

      wb_rst         : in  std_logic;
      psx_reset      : in  std_logic;
      SS_reset       : in  std_logic;
      INSTANTSEEK    : in  std_logic;

      -- AE350 side
      wb_cyc         : in  std_logic;
      wb_stb         : in  std_logic;
      wb_we          : in  std_logic;
      wb_adr         : in  std_logic_vector(11 downto 0);
      wb_dat_w       : in  std_logic_vector(31 downto 0);
      wb_stall       : out std_logic;
      wb_ack         : out std_logic;
      wb_dat_r       : out std_logic_vector(31 downto 0);
      cd_irq         : out std_logic;

      -- PSX CPU side of cd_top
      bus_addr       : in  std_logic_vector(3 downto 0);
      bus_dataWrite  : in  std_logic_vector(7 downto 0);
      bus_read       : in  std_logic;
      bus_write      : in  std_logic;
      bus_dataRead   : out std_logic_vector(7 downto 0);
      irqOut         : out std_logic;

      -- watched by the test
      cd_hps_req     : out std_logic;
      cd_hps_lba     : out std_logic_vector(31 downto 0);
      cd_hps_ack     : out std_logic;
      cd_hps_write   : out std_logic;
      cd_hps_data    : out std_logic_vector(15 downto 0);
      trackinfo_write: out std_logic;
      trackinfo_addr : out std_logic_vector(8 downto 0);
      trackinfo_data : out std_logic_vector(31 downto 0);
      hasCD          : out std_logic
   );
end entity;

architecture sim of cd_bridge_tb is

   signal clk1x_i       : std_logic := '0';
   signal wb_clk_i      : std_logic := '0';

   signal hasCD_i       : std_logic;
   signal LIDopen_i     : std_logic;
   signal fastCD_i      : std_logic;
   signal ti_data       : std_logic_vector(31 downto 0);
   signal ti_addr       : std_logic_vector(8 downto 0);
   signal ti_write      : std_logic;
   signal req_i         : std_logic;
   signal lba_i         : std_logic_vector(31 downto 0);
   signal ack_i         : std_logic;
   signal write_i       : std_logic;
   signal data_i        : std_logic_vector(15 downto 0);
   signal dma_readdata  : std_logic_vector(7 downto 0);

begin

   clk1x_i  <= not clk1x_i  after 14763 ps;   -- 29.526 ns
   wb_clk_i <= not wb_clk_i after 5 ns;
   clk1x    <= clk1x_i;
   wb_clk   <= wb_clk_i;

   cd_hps_req      <= req_i;
   cd_hps_lba      <= lba_i;
   cd_hps_ack      <= ack_i;
   cd_hps_write    <= write_i;
   cd_hps_data     <= data_i;
   trackinfo_write <= ti_write;
   trackinfo_addr  <= ti_addr;
   trackinfo_data  <= ti_data;
   hasCD           <= hasCD_i;

   ibridge : entity work.cd_bridge
   port map
   (
      wb_clk_i          => wb_clk_i,
      wb_rst_i          => wb_rst,
      wb_cyc_i          => wb_cyc,
      wb_stb_i          => wb_stb,
      wb_we_i           => wb_we,
      wb_adr_i          => wb_adr,
      wb_dat_i          => wb_dat_w,
      wb_stall_o        => wb_stall,
      wb_ack_o          => wb_ack,
      wb_dat_o          => wb_dat_r,
      irq_o             => cd_irq,

      clk1x             => clk1x_i,
      psx_reset_i       => psx_reset,

      hasCD_o           => hasCD_i,
      LIDopen_o         => LIDopen_i,
      fastCD_o          => fastCD_i,

      trackinfo_data_o  => ti_data,
      trackinfo_addr_o  => ti_addr,
      trackinfo_write_o => ti_write,

      cd_hps_req_i      => req_i,
      cd_hps_lba_i      => lba_i,
      cd_hps_ack_o      => ack_i,
      cd_hps_write_o    => write_i,
      cd_hps_data_o     => data_i
   );

   icd_top : entity work.cd_top
   port map
   (
      clk1x                => clk1x_i,
      ce                   => '1',
      reset                => psx_reset,

      INSTANTSEEK          => INSTANTSEEK,
      FORCECDSPEED         => "000",
      LIMITREADSPEED       => '0',
      hasCD                => hasCD_i,
      LIDopen              => LIDopen_i,
      fastCD               => fastCD_i,
      testSeek             => '0',
      pauseOnCDSlow        => '0',
      region               => "00",
      region_out           => open,

      pauseCD              => open,
      Pause_idle_cd        => open,
      fullyIdle            => open,
      cdSlow               => open,
      error                => open,
      LBAdisplay           => open,

      irqOut               => irqOut,

      spu_tick             => '0',
      cd_left              => open,
      cd_right             => open,

      mdec_idle            => '1',

      bus_addr             => unsigned(bus_addr),
      bus_dataWrite        => bus_dataWrite,
      bus_read             => bus_read,
      bus_write            => bus_write,
      bus_dataRead         => bus_dataRead,

      dma_read             => '0',
      dma_readdata         => dma_readdata,

      cd_hps_req           => req_i,
      cd_hps_lba           => lba_i,
      cd_hps_lba_sim       => open,
      cd_hps_ack           => ack_i,
      cd_hps_write         => write_i,
      cd_hps_data          => data_i,

      trackinfo_data       => ti_data,
      trackinfo_addr       => ti_addr,
      trackinfo_write      => ti_write,
      resetFromCD          => open,

      SS_reset             => SS_reset,
      SS_DataWrite         => (others => '0'),
      SS_Adr               => (others => '0'),
      SS_wren              => '0',
      SS_rden              => '0',
      SS_DataRead          => open,
      SS_idle              => open
   );

end architecture;
