-- SyncFifoFallThrough with DUP_EMPTY: EmptyDup must equal Empty on every clock.
-- Random writes / reads / resets, small FIFO so it runs full and empty often.
--   ghdl -a --std=08 --work=mem ../src/psx/SyncFifoFallThrough.vhd
--   ghdl -a --std=08 -Pmem tb_fifo_emptydup.vhd && ghdl -r --std=08 tb_fifo_emptydup
library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;
use IEEE.math_real.all;
library mem;

entity tb_fifo_emptydup is
end entity;

architecture sim of tb_fifo_emptydup is
   constant CYCLES : integer := 200000;
   signal clk, reset, wr, rd : std_logic := '0';
   signal din, dout : std_logic_vector(7 downto 0) := (others => '0');
   signal empty, emptydup : std_logic;
   signal done : boolean := false;
begin

   clk <= not clk after 5 ns when not done;

   dut: entity mem.SyncFifoFallThrough
   generic map (SIZE => 16, DATAWIDTH => 8, NEARFULLDISTANCE => 12, NEAREMPTYDISTANCE => 2, DUP_EMPTY => true)
   port map (clk => clk, reset => reset, Din => din, Wr => wr, Full => open, NearFull => open,
             Dout => dout, Rd => rd, Empty => empty, NearEmpty => open, EmptyDup => emptydup);

   process
      variable s1, s2 : positive := 7;
      variable r : real;
      variable bias : real := 0.5;
      variable mismatches, empties, fulls : integer := 0;
   begin
      for i in 0 to CYCLES - 1 loop
         wait until falling_edge(clk);
         if (i mod 2000) = 0 then           -- drift between filling and draining phases
            uniform(s1, s2, r); bias := 0.2 + 0.6 * r;
         end if;
         uniform(s1, s2, r); wr <= '1' when r < bias else '0';
         uniform(s1, s2, r); rd <= '1' when r < 1.0 - bias else '0';
         uniform(s1, s2, r); reset <= '1' when r < 0.001 else '0';
         uniform(s1, s2, r); din <= std_logic_vector(to_unsigned(integer(r * 255.0), 8));
         if empty /= emptydup then mismatches := mismatches + 1; end if;
         if empty = '1' then empties := empties + 1; end if;
      end loop;
      report "cycles " & integer'image(CYCLES) & ", Empty high " & integer'image(empties) &
             ", Empty /= EmptyDup " & integer'image(mismatches);
      assert mismatches = 0 report "FAIL: EmptyDup differs from Empty" severity failure;
      report "PASS";
      done <= true;
      wait;
   end process;

end architecture;
