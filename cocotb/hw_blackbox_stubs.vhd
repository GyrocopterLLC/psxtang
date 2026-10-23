-- Stand-ins for entities that psx_top_wspu.vhd instantiates but the Gowin build never compiles.
-- Gowin synthesis treats them as black boxes ("'exp2' is not compiled in library 'work'") and the
-- signals they would drive keep their initial value, which is 0 for all of them. These stubs do the
-- same, so the simulation matches the hardware rather than psx_mister's full exp2/statemanager.

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity exp2 is
   port
   (
      clk1x                : in  std_logic;
      ce                   : in  std_logic;
      reset                : in  std_logic;

      bus_addr             : in  unsigned(12 downto 0);
      bus_dataWrite        : in  std_logic_vector(7 downto 0);
      bus_read             : in  std_logic;
      bus_write            : in  std_logic;
      bus_dataRead         : out std_logic_vector(7 downto 0)
   );
end entity;

architecture stub of exp2 is
begin
   bus_dataRead <= (others => '0');
end architecture;


library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity statemanager is
   generic
   (
      Softmap_SaveState_ADDR   : integer;
      Softmap_Rewind_ADDR      : integer
   );
   port
   (
      clk                 : in    std_logic;
      ce                  : in    std_logic;
      reset               : in    std_logic;

      rewind_on           : in    std_logic;
      rewind_active       : in    std_logic;

      savestate_number    : in    integer;
      save                : in    std_logic;
      load                : in    std_logic;

      sleep_rewind        : out   std_logic := '0';
      vsync               : in    std_logic;
      system_idle         : in    std_logic;

      request_savestate   : out   std_logic := '0';
      request_loadstate   : out   std_logic := '0';
      request_address     : out   integer := 0;
      request_busy        : in    std_logic
   );
end entity;

architecture stub of statemanager is
begin
   sleep_rewind      <= '0';
   request_savestate <= '0';
   request_loadstate <= '0';
   request_address   <= 0;
end architecture;
