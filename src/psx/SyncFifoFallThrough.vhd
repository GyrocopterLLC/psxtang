library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 
use ieee.math_real.all;   

entity SyncFifoFallThrough is
   generic 
   (
      SIZE              : integer;
      DATAWIDTH         : integer;
      NEARFULLDISTANCE  : integer;
      NEAREMPTYDISTANCE : integer := 0;
      DUP_EMPTY         : boolean := false   -- psxtang: also drive EmptyDup (see below)
   );
   port
   (
      clk         : in  std_logic;
      reset       : in  std_logic;

      Din         : in  std_logic_vector(DATAWIDTH - 1 downto 0);
      Wr          : in  std_logic;
      Full        : out std_logic := '0';
      NearFull    : out std_logic := '0';

      Dout        : out std_logic_vector(DATAWIDTH - 1 downto 0) := (others => '0');
      Rd          : in  std_logic;
      Empty       : out std_logic := '1';
      NearEmpty   : out std_logic := '0';
      EmptyDup    : out std_logic := '1'     -- copy of Empty in its own flip-flop (DUP_EMPTY only)
   );
end;

architecture arch of SyncFifoFallThrough is

   constant SIZEBITS : integer := integer(ceil(log2(real(SIZE))));

   type t_memory is array(0 to SIZE - 1) of std_logic_vector(DATAWIDTH - 1 downto 0);
   signal memory : t_memory := (others => (others => '0'));  

   signal wrcnt   : unsigned(SIZEBITS - 1 downto 0) := (others => '0');
   signal rdcnt   : unsigned(SIZEBITS - 1 downto 0) := (others => '0');
 
   signal fifocnt : unsigned(SIZEBITS - 1 downto 0) := (others => '0');
 
   signal full_wire     : std_logic;
   signal empty_wire    : std_logic;

begin

   full_wire      <= '1' when fifocnt = (SIZEBITS - 1 downto 0 => '1')  else '0';
   empty_wire     <= '1' when fifocnt = 0                               else '0';

   process(clk)
      variable newCount : unsigned(SIZEBITS - 1 downto 0);
   begin
      if rising_edge(clk) then
         if (reset = '1') then
            wrcnt   <= (others => '0');
            rdcnt   <= (others => '0');
            fifocnt <= (others => '0');
            Full    <= '0';
            Empty   <= '1';
         else
            newCount := fifocnt;
            if (Wr = '1' and full_wire = '0') then
               if (Rd = '0' or empty_wire = '1') then
                  newCount := newCount + 1;
               end if;
            elsif (Rd = '1' and empty_wire = '0') then
               newCount := newCount - 1;
            end if;
            
            if (fifocnt < NEARFULLDISTANCE) then
               NearFull <= '0';
            else
               NearFull <= '1';
            end if;            
            
            if (fifocnt >= NEAREMPTYDISTANCE) then
               NearEmpty <= '0';
            else
               NearEmpty <= '1';
            end if;
         
            if (Wr = '1' and full_wire = '0') then
               memory(to_integer(wrcnt)) <= Din;
               wrcnt <= wrcnt+1;
            end if;
            
            if (Rd = '1' and empty_wire = '0') then
               rdcnt <= rdcnt+1;
               Dout <= memory(to_integer(rdcnt + 1)); 
            else
               Dout <= memory(to_integer(rdcnt)); 
            end if;
            
            if (newCount = 0 or empty_wire = '1' or (fifocnt = 1 and Rd = '1')) then
               Empty <= '1'; 
            else
               Empty <= '0';
            end if;
            
            if (newCount = (SIZEBITS - 1 downto 0 => '1') or full_wire = '1') then
               Full <= '1'; 
            else
               Full <= '0';
            end if;
            
            fifocnt <= newCount;

         end if;
      end if;
   end process;

   -- psxtang: a second Empty register with the same next state logic, so it holds the same value
   -- on every clock. It lets a far away load (the GPU's VRAM->CPU FIFO feeding the clk1x DMA) have
   -- a flip-flop placed next to it instead of sharing the one that drives the FIFO's own logic.
   gEmptyDup: if DUP_EMPTY generate
      signal empty_q : std_logic := '1';
      attribute syn_preserve : integer;
      attribute syn_preserve of empty_q : signal is 1;
      attribute syn_keep : integer;
      attribute syn_keep of empty_q : signal is 1;
   begin
      EmptyDup <= empty_q;

      process(clk)
         variable newCount : unsigned(SIZEBITS - 1 downto 0);
      begin
         if rising_edge(clk) then
            if (reset = '1') then
               empty_q <= '1';
            else
               newCount := fifocnt;
               if (Wr = '1' and full_wire = '0') then
                  if (Rd = '0' or empty_wire = '1') then
                     newCount := newCount + 1;
                  end if;
               elsif (Rd = '1' and empty_wire = '0') then
                  newCount := newCount - 1;
               end if;

               if (newCount = 0 or empty_wire = '1' or (fifocnt = 1 and Rd = '1')) then
                  empty_q <= '1';
               else
                  empty_q <= '0';
               end if;
            end if;
         end if;
      end process;
   end generate;

end architecture;