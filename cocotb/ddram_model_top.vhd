library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all;     
use STD.textio.all;
use ieee.math_real.uniform;
use ieee.math_real.floor;

entity ddrram_model_top is 
   port 
   (
      DDRAM_CLK        : in  std_logic;                    
      DDRAM_BUSY       : out std_logic := '0';                    
      DDRAM_BURSTCNT   : in  std_logic_vector(7 downto 0); 
      DDRAM_ADDR       : in  std_logic_vector(28 downto 0);
      DDRAM_DOUT       : out std_logic_vector(63 downto 0) := (others => '0');
      DDRAM_DOUT_READY : out std_logic := '0';                    
      DDRAM_RD         : in  std_logic;                    
      DDRAM_DIN        : in  std_logic_vector(63 downto 0);
      DDRAM_BE         : in  std_logic_vector(7 downto 0); 
      DDRAM_WE         : in  std_logic                    
   );
end entity;

architecture arch of ddrram_model_top is
begin

    i_ddrram_model: entity work.ddrram_model
    generic map
    (
        loadVram => '0',
        SLOWTIMING => 22,
        RANDOMTIMING => '1',
        outputVRAM2 => '0',
        outputVRAM3 => '0'
    )
    port map
    (
        DDRAM_CLK           => DDRAM_CLK,
        DDRAM_BUSY          => DDRAM_BUSY,
        DDRAM_BURSTCNT      => DDRAM_BURSTCNT,
        DDRAM_ADDR          => DDRAM_ADDR,
        DDRAM_DOUT          => DDRAM_DOUT,
        DDRAM_DOUT_READY    => DDRAM_DOUT_READY,
        DDRAM_RD            => DDRAM_RD,
        DDRAM_DIN           => DDRAM_DIN,
        DDRAM_BE            => DDRAM_BE,
        DDRAM_WE            => DDRAM_WE
    );

end architecture;