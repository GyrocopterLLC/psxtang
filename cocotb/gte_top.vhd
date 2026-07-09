library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

entity gte_top is 
port (
          clk1x                : in  std_logic;
      clk2x                : in  std_logic;
      -- clk2xIndex           : in  std_logic;
      ce                   : in  std_logic;
      reset                : in  std_logic;
      
      WIDESCREEN           : in  std_logic_vector(1 downto 0);
      TURBO                : in  std_logic;
      
      gte_busy             : out std_logic;
    --   gte_busy_2           : out std_logic;
      gte_readAddr         : in  unsigned(5 downto 0);
      gte_readData         : out unsigned(31 downto 0);
    --   gte_readData_2       : out unsigned(31 downto 0);
      gte_readEna          : in  std_logic;
      gte_writeAddr_in     : in  unsigned(5 downto 0);
      gte_writeData_in     : in  unsigned(31 downto 0);
      gte_writeEna_in      : in  std_logic; 
      gte_cmdData          : in  unsigned(31 downto 0);
      gte_cmdEna           : in  std_logic
);
end entity;

architecture arch of gte_top is
begin

i_gte : entity work.gte_sim
port map (
    clk1x               => clk1x,
    clk2x               => clk2x,
    ce                  => ce,
    reset               => reset,
    WIDESCREEN          => WIDESCREEN,
    TURBO               => TURBO,
    gte_busy            => gte_busy,
    gte_readAddr        => gte_readAddr,
    gte_readData        => gte_readData,
    gte_readEna         => gte_readEna,
    gte_writeAddr_in    => gte_writeAddr_in,
    gte_writeData_in    => gte_writeData_in,
    gte_writeEna_in     => gte_writeEna_in,
    gte_cmdData         => gte_cmdData,
    gte_cmdEna          => gte_cmdEna,

    loading_savestate   => '0',
    SS_reset            => '0',
    SS_DataWrite        => x"00000000",
    SS_Adr              => "000000",
    SS_wren             => '0',
    SS_rden             => '0',
    SS_DataRead         => open,
    SS_idle             => open,

    debug_firstGTE      => open
);

-- i_gte_2 : entity work.gte_sim_late_trigger
-- port map (
--     clk1x               => clk1x,
--     clk2x               => clk2x,
--     ce                  => ce,
--     reset               => reset,
--     WIDESCREEN          => WIDESCREEN,
--     TURBO               => TURBO,
--     gte_busy            => gte_busy_2,
--     gte_readAddr        => gte_readAddr,
--     gte_readData        => gte_readData_2,
--     gte_readEna         => gte_readEna,
--     gte_writeAddr_in    => gte_writeAddr_in,
--     gte_writeData_in    => gte_writeData_in,
--     gte_writeEna_in     => gte_writeEna_in,
--     gte_cmdData         => gte_cmdData,
--     gte_cmdEna          => gte_cmdEna,

--     loading_savestate   => '0',
--     SS_reset            => '0',
--     SS_DataWrite        => x"00000000",
--     SS_Adr              => "000000",
--     SS_wren             => '0',
--     SS_rden             => '0',
--     SS_DataRead         => open,
--     SS_idle             => open,
    
--     debug_firstGTE      => open
-- );

end architecture;
