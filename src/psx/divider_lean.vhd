-- divider_lean: same behaviour as divider.vhd (bits_per_cycle = 1) with less logic.
--
-- Every output (busy, done, quotient, remainder) has the same value on every clock as divider.vhd, including
-- the partly written quotient during a division: the GPU reads it before done (gpu_poly CALCBOUNDARY2 takes
-- vo_diff_base / vp_diff_base from the quotient one cycle before done), so it must not change.
-- Only internal bookkeeping differs:
--  - the dividend bits enter the accumulator from a shift register, not through a mux indexed by XPointer
--  - the quotient bit written each cycle is selected by a one-hot ring, not by decoding the integer QPointer
-- As in divider.vhd, quotient_u keeps the previous result's bits until they are overwritten (MSB first).

library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

entity divider_lean is
   port
   (
      clk       : in  std_logic;
      start     : in  std_logic;
      done      : out std_logic := '0';
      busy      : out std_logic := '0';
      dividend  : in  signed;
      divisor   : in  signed;
      quotient  : out signed;
      remainder : out signed
   );
end entity;

architecture arch of divider_lean is

   signal dividend_sr   : unsigned(dividend'length - 1 downto 0) := (others => '0');  -- bits still to enter, MSB first
   signal divisor_u     : unsigned(divisor'length downto 0) := (others => '0');
   signal quotient_u    : unsigned(quotient'length downto 0) := (others => '0');
   signal qsel          : std_logic_vector(quotient'length downto 0) := (others => '0');  -- one-hot: bit written now
   signal Akku          : unsigned(divisor'left + 1 downto divisor'right) := (others => '0');
   signal running       : std_logic := '0';
   signal done_buffer   : std_logic := '0';

   signal sign_dividend : std_logic := '0';
   signal sign_divisor  : std_logic := '0';

begin

   process (clk) is
      variable AkkuNew : unsigned(Akku'range);
      variable Diff    : unsigned(Akku'range);
      variable qbit    : std_logic;
      variable qinit   : std_logic_vector(qsel'range);
      variable qrep    : unsigned(quotient_u'range);
   begin
      if rising_edge(clk) then

         done_buffer <= '0';
         busy        <= '0';
         AkkuNew     := Akku;

         if start = '1' then

            busy          <= '1';
            dividend_sr   <= unsigned(abs(dividend));
            divisor_u     <= '0' & unsigned(abs(divisor));
            sign_dividend <= dividend(dividend'left);
            sign_divisor  <= divisor(divisor'left);
            qinit         := (others => '0');
            qinit(qinit'left) := '1';                -- the MSB is written first
            qsel          <= qinit;
            running       <= '1';
            AkkuNew       := (others => '0');

         elsif running = '1' then

            busy <= '1';

            Diff := Akku - divisor_u;
            if Diff(Diff'left) = '0' then
               qbit    := '1';
               AkkuNew := unsigned(shift_left(Diff, 1));
            else
               qbit    := '0';
               AkkuNew := unsigned(shift_left(Akku, 1));
            end if;
            AkkuNew(AkkuNew'right) := dividend_sr(dividend_sr'left);   -- '0' once all dividend bits are in
            dividend_sr <= shift_left(dividend_sr, 1);

            -- the selected bit takes qbit, the rest keep their value (bitwise, one LUT per bit)
            qrep       := (others => qbit);
            quotient_u <= (quotient_u and not unsigned(qsel)) or (qrep and unsigned(qsel));
            qsel       <= '0' & qsel(qsel'left downto 1);

            if qsel(0) = '1' then   -- the last quotient bit
               running     <= '0';
               done_buffer <= '1';
            end if;

         end if;

         Akku <= AkkuNew;

         if ((sign_dividend xor sign_divisor) = '1') then
            quotient <= -signed(quotient_u(quotient'left downto 0));
         else
            quotient <= signed(quotient_u(quotient'left downto 0));
         end if;
         if (sign_dividend = '1') then
            remainder <= -signed(AkkuNew(remainder'left + 1 downto remainder'right + 1));
         else
            remainder <= signed(AkkuNew(remainder'left + 1 downto remainder'right + 1));
         end if;

         done <= done_buffer;

      end if;
   end process;

end architecture;
