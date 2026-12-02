-- generated: dma (src/psx/dma.vhd) and dma_ref (an earlier copy) side by side on the same inputs.
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity dma_lockstep_tb is
   port (
      ce : in std_logic;
      reset : in std_logic;
      TURBO : in std_logic;
      TURBO_CACHE : in std_logic;
      ram8mb : in std_logic;
      ignoreCDTiming : in std_logic;
      canDMA : in std_logic;
      cpuPaused : in std_logic;
      dma_wr : in std_logic;
      dma_reqprocessed : in std_logic;
      dma_data : in std_logic_vector(31 downto 0);
      ram_dmafifo_read : in std_logic;
      gpu_dmaRequest : in std_logic;
      gpu_dmaDrawActive : in std_logic;
      DMA_GPU_read : in std_logic_vector(31 downto 0);
      mdec_dmaWriteRequest : in std_logic;
      mdec_dmaReadRequest : in std_logic;
      DMA_MDEC_read : in std_logic_vector(31 downto 0);
      cd_memctrl : in unsigned(13 downto 0);
      com0_delay : in unsigned(3 downto 0);
      DMA_CD_read : in std_logic_vector(7 downto 0);
      spu_timing_on : in std_logic;
      spu_timing_value : in unsigned(3 downto 0);
      spu_dmaRequest : in std_logic;
      DMA_SPU_read : in std_logic_vector(15 downto 0);
      bus_addr : in unsigned(6 downto 0);
      bus_dataWrite : in std_logic_vector(31 downto 0);
      bus_read : in std_logic;
      bus_write : in std_logic;
      loading_savestate : in std_logic;
      SS_reset : in std_logic;
      SS_DataWrite : in std_logic_vector(31 downto 0);
      SS_Adr : in unsigned(5 downto 0);
      SS_wren : in std_logic;
      SS_rden : in std_logic;
      clk1x_o : out std_logic;
      mismatches : out integer;
      first_mismatch : out integer
   );
end entity;

architecture sim of dma_lockstep_tb is
   signal clk1x : std_logic := '0';
   signal clk3x : std_logic := '0';
   signal clk3xIndex : std_logic := '0';
   signal clk1xToggle, clk1xToggle3x, clk1xToggle3x_1 : std_logic := '0';
   signal mm : integer := 0;
   signal firstmm : integer := -1;
   signal a_errorCHOP, b_errorCHOP : std_logic;
   signal a_errorDMACPU, b_errorDMACPU : std_logic;
   signal a_errorDMAFIFO, b_errorDMAFIFO : std_logic;
   signal a_dmaRequest, b_dmaRequest : std_logic;
   signal a_dmaStallCPU, b_dmaStallCPU : std_logic;
   signal a_dmaPrioRequest, b_dmaPrioRequest : std_logic;
   signal a_dmaOn, b_dmaOn : std_logic;
   signal a_irqOut, b_irqOut : std_logic;
   signal a_ram_Adr, b_ram_Adr : std_logic_vector(22 downto 0);
   signal a_ram_cnt, b_ram_cnt : std_logic_vector(1 downto 0);
   signal a_ram_ena, b_ram_ena : std_logic;
   signal a_ram_dmafifo_adr, b_ram_dmafifo_adr : std_logic_vector(22 downto 0);
   signal a_ram_dmafifo_data, b_ram_dmafifo_data : std_logic_vector(31 downto 0);
   signal a_ram_dmafifo_empty, b_ram_dmafifo_empty : std_logic;
   signal a_dma_cache_Adr, b_dma_cache_Adr : std_logic_vector(20 downto 0);
   signal a_dma_cache_data, b_dma_cache_data : std_logic_vector(31 downto 0);
   signal a_dma_cache_write, b_dma_cache_write : std_logic;
   signal a_DMA_GPU_waiting, b_DMA_GPU_waiting : std_logic;
   signal a_DMA_GPU_writeEna, b_DMA_GPU_writeEna : std_logic;
   signal a_DMA_GPU_readEna, b_DMA_GPU_readEna : std_logic;
   signal a_DMA_GPU_write, b_DMA_GPU_write : std_logic_vector(31 downto 0);
   signal a_DMA_MDEC_writeEna, b_DMA_MDEC_writeEna : std_logic;
   signal a_DMA_MDEC_readEna, b_DMA_MDEC_readEna : std_logic;
   signal a_DMA_MDEC_write, b_DMA_MDEC_write : std_logic_vector(31 downto 0);
   signal a_DMA_CD_readEna, b_DMA_CD_readEna : std_logic;
   signal a_DMA_SPU_writeEna, b_DMA_SPU_writeEna : std_logic;
   signal a_DMA_SPU_readEna, b_DMA_SPU_readEna : std_logic;
   signal a_DMA_SPU_write, b_DMA_SPU_write : std_logic_vector(15 downto 0);
   signal a_bus_dataRead, b_bus_dataRead : std_logic_vector(31 downto 0);
   signal a_SS_DataRead, b_SS_DataRead : std_logic_vector(31 downto 0);
   signal a_SS_idle, b_SS_idle : std_logic;
begin
   clk3x <= not clk3x after 4923 ps;
   process begin wait for 4923 ps; loop clk1x <= not clk1x; wait for 3*9846 ps / 2; end loop; end process;
   clk1x_o <= clk1x;
   process (clk1x) begin if rising_edge(clk1x) then clk1xToggle <= not clk1xToggle; end if; end process;
   process (clk3x) begin if rising_edge(clk3x) then clk1xToggle3x <= clk1xToggle; clk1xToggle3x_1 <= clk1xToggle3x; clk3xIndex <= '0'; if (clk1xToggle3x_1 = clk1xToggle) then clk3xIndex <= '1'; end if; end if; end process;
   i_dma: entity work.dma port map (
      clk1x => clk1x, clk3x => clk3x, clk3xIndex => clk3xIndex,
      ce => ce,
      reset => reset,
      TURBO => TURBO,
      TURBO_CACHE => TURBO_CACHE,
      ram8mb => ram8mb,
      ignoreCDTiming => ignoreCDTiming,
      canDMA => canDMA,
      cpuPaused => cpuPaused,
      dma_wr => dma_wr,
      dma_reqprocessed => dma_reqprocessed,
      dma_data => dma_data,
      ram_dmafifo_read => ram_dmafifo_read,
      gpu_dmaRequest => gpu_dmaRequest,
      gpu_dmaDrawActive => gpu_dmaDrawActive,
      DMA_GPU_read => DMA_GPU_read,
      mdec_dmaWriteRequest => mdec_dmaWriteRequest,
      mdec_dmaReadRequest => mdec_dmaReadRequest,
      DMA_MDEC_read => DMA_MDEC_read,
      cd_memctrl => cd_memctrl,
      com0_delay => com0_delay,
      DMA_CD_read => DMA_CD_read,
      spu_timing_on => spu_timing_on,
      spu_timing_value => spu_timing_value,
      spu_dmaRequest => spu_dmaRequest,
      DMA_SPU_read => DMA_SPU_read,
      bus_addr => bus_addr,
      bus_dataWrite => bus_dataWrite,
      bus_read => bus_read,
      bus_write => bus_write,
      loading_savestate => loading_savestate,
      SS_reset => SS_reset,
      SS_DataWrite => SS_DataWrite,
      SS_Adr => SS_Adr,
      SS_wren => SS_wren,
      SS_rden => SS_rden,
      errorCHOP => a_errorCHOP,
      errorDMACPU => a_errorDMACPU,
      errorDMAFIFO => a_errorDMAFIFO,
      dmaRequest => a_dmaRequest,
      dmaStallCPU => a_dmaStallCPU,
      dmaPrioRequest => a_dmaPrioRequest,
      dmaOn => a_dmaOn,
      irqOut => a_irqOut,
      ram_Adr => a_ram_Adr,
      ram_cnt => a_ram_cnt,
      ram_ena => a_ram_ena,
      ram_dmafifo_adr => a_ram_dmafifo_adr,
      ram_dmafifo_data => a_ram_dmafifo_data,
      ram_dmafifo_empty => a_ram_dmafifo_empty,
      dma_cache_Adr => a_dma_cache_Adr,
      dma_cache_data => a_dma_cache_data,
      dma_cache_write => a_dma_cache_write,
      DMA_GPU_waiting => a_DMA_GPU_waiting,
      DMA_GPU_writeEna => a_DMA_GPU_writeEna,
      DMA_GPU_readEna => a_DMA_GPU_readEna,
      DMA_GPU_write => a_DMA_GPU_write,
      DMA_MDEC_writeEna => a_DMA_MDEC_writeEna,
      DMA_MDEC_readEna => a_DMA_MDEC_readEna,
      DMA_MDEC_write => a_DMA_MDEC_write,
      DMA_CD_readEna => a_DMA_CD_readEna,
      DMA_SPU_writeEna => a_DMA_SPU_writeEna,
      DMA_SPU_readEna => a_DMA_SPU_readEna,
      DMA_SPU_write => a_DMA_SPU_write,
      bus_dataRead => a_bus_dataRead,
      SS_DataRead => a_SS_DataRead,
      SS_idle => a_SS_idle
   );
   i_dma_ref: entity work.dma_ref port map (
      clk1x => clk1x, clk3x => clk3x, clk3xIndex => clk3xIndex,
      ce => ce,
      reset => reset,
      TURBO => TURBO,
      TURBO_CACHE => TURBO_CACHE,
      ram8mb => ram8mb,
      ignoreCDTiming => ignoreCDTiming,
      canDMA => canDMA,
      cpuPaused => cpuPaused,
      dma_wr => dma_wr,
      dma_reqprocessed => dma_reqprocessed,
      dma_data => dma_data,
      ram_dmafifo_read => ram_dmafifo_read,
      gpu_dmaRequest => gpu_dmaRequest,
      gpu_dmaDrawActive => gpu_dmaDrawActive,
      DMA_GPU_read => DMA_GPU_read,
      mdec_dmaWriteRequest => mdec_dmaWriteRequest,
      mdec_dmaReadRequest => mdec_dmaReadRequest,
      DMA_MDEC_read => DMA_MDEC_read,
      cd_memctrl => cd_memctrl,
      com0_delay => com0_delay,
      DMA_CD_read => DMA_CD_read,
      spu_timing_on => spu_timing_on,
      spu_timing_value => spu_timing_value,
      spu_dmaRequest => spu_dmaRequest,
      DMA_SPU_read => DMA_SPU_read,
      bus_addr => bus_addr,
      bus_dataWrite => bus_dataWrite,
      bus_read => bus_read,
      bus_write => bus_write,
      loading_savestate => loading_savestate,
      SS_reset => SS_reset,
      SS_DataWrite => SS_DataWrite,
      SS_Adr => SS_Adr,
      SS_wren => SS_wren,
      SS_rden => SS_rden,
      errorCHOP => b_errorCHOP,
      errorDMACPU => b_errorDMACPU,
      errorDMAFIFO => b_errorDMAFIFO,
      dmaRequest => b_dmaRequest,
      dmaStallCPU => b_dmaStallCPU,
      dmaPrioRequest => b_dmaPrioRequest,
      dmaOn => b_dmaOn,
      irqOut => b_irqOut,
      ram_Adr => b_ram_Adr,
      ram_cnt => b_ram_cnt,
      ram_ena => b_ram_ena,
      ram_dmafifo_adr => b_ram_dmafifo_adr,
      ram_dmafifo_data => b_ram_dmafifo_data,
      ram_dmafifo_empty => b_ram_dmafifo_empty,
      dma_cache_Adr => b_dma_cache_Adr,
      dma_cache_data => b_dma_cache_data,
      dma_cache_write => b_dma_cache_write,
      DMA_GPU_waiting => b_DMA_GPU_waiting,
      DMA_GPU_writeEna => b_DMA_GPU_writeEna,
      DMA_GPU_readEna => b_DMA_GPU_readEna,
      DMA_GPU_write => b_DMA_GPU_write,
      DMA_MDEC_writeEna => b_DMA_MDEC_writeEna,
      DMA_MDEC_readEna => b_DMA_MDEC_readEna,
      DMA_MDEC_write => b_DMA_MDEC_write,
      DMA_CD_readEna => b_DMA_CD_readEna,
      DMA_SPU_writeEna => b_DMA_SPU_writeEna,
      DMA_SPU_readEna => b_DMA_SPU_readEna,
      DMA_SPU_write => b_DMA_SPU_write,
      bus_dataRead => b_bus_dataRead,
      SS_DataRead => b_SS_DataRead,
      SS_idle => b_SS_idle
   );
   process (clk3x)
      variable bad : integer;
   begin
      if falling_edge(clk3x) then
         bad := -1;
         if (a_errorCHOP /= b_errorCHOP) then bad := 0; end if;
         if (a_errorDMACPU /= b_errorDMACPU) then bad := 1; end if;
         if (a_errorDMAFIFO /= b_errorDMAFIFO) then bad := 2; end if;
         if (a_dmaRequest /= b_dmaRequest) then bad := 3; end if;
         if (a_dmaStallCPU /= b_dmaStallCPU) then bad := 4; end if;
         if (a_dmaOn /= b_dmaOn) then bad := 5; end if;
         if (a_irqOut /= b_irqOut) then bad := 6; end if;
         if (a_ram_Adr /= b_ram_Adr) then bad := 7; end if;
         if (a_ram_cnt /= b_ram_cnt) then bad := 8; end if;
         if (a_ram_ena /= b_ram_ena) then bad := 9; end if;
         if (a_ram_dmafifo_adr /= b_ram_dmafifo_adr) then bad := 10; end if;
         if (a_ram_dmafifo_data /= b_ram_dmafifo_data) then bad := 11; end if;
         if (a_ram_dmafifo_empty /= b_ram_dmafifo_empty) then bad := 12; end if;
         if (a_dma_cache_Adr /= b_dma_cache_Adr) then bad := 13; end if;
         if (a_dma_cache_data /= b_dma_cache_data) then bad := 14; end if;
         if (a_dma_cache_write /= b_dma_cache_write) then bad := 15; end if;
         if (a_DMA_GPU_waiting /= b_DMA_GPU_waiting) then bad := 16; end if;
         if (a_DMA_GPU_writeEna /= b_DMA_GPU_writeEna) then bad := 17; end if;
         if (a_DMA_GPU_readEna /= b_DMA_GPU_readEna) then bad := 18; end if;
         if (a_DMA_GPU_write /= b_DMA_GPU_write) then bad := 19; end if;
         if (a_DMA_MDEC_writeEna /= b_DMA_MDEC_writeEna) then bad := 20; end if;
         if (a_DMA_MDEC_readEna /= b_DMA_MDEC_readEna) then bad := 21; end if;
         if (a_DMA_MDEC_write /= b_DMA_MDEC_write) then bad := 22; end if;
         if (a_DMA_CD_readEna /= b_DMA_CD_readEna) then bad := 23; end if;
         if (a_DMA_SPU_writeEna /= b_DMA_SPU_writeEna) then bad := 24; end if;
         if (a_DMA_SPU_readEna /= b_DMA_SPU_readEna) then bad := 25; end if;
         if (a_DMA_SPU_write /= b_DMA_SPU_write) then bad := 26; end if;
         if (a_bus_dataRead /= b_bus_dataRead) then bad := 27; end if;
         if (a_SS_DataRead /= b_SS_DataRead) then bad := 28; end if;
         if (a_SS_idle /= b_SS_idle) then bad := 29; end if;
         if (a_dmaPrioRequest /= b_dmaPrioRequest) then bad := 30; end if;
         if (bad >= 0) then
            mm <= mm + 1;
            if (firstmm < 0) then firstmm <= bad; end if;
         end if;
      end if;
   end process;
   mismatches <= mm;
   first_mismatch <= firstmm;
end architecture;
