library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

use work.pGTE.all;

library GW;

entity gte_mac123 is
   port 
   (
      clk2x          : in  std_logic;
      MACreq         : in  tMAC123req;
      mac_result     : out signed(31 downto 0);
      mac_writeback  : out std_logic := '0';
      ir_result      : out signed(15 downto 0);
      ir_writeback   : out std_logic := '0';
      macLast        : out signed(44 downto 0);
      macShifted     : out signed(31 downto 0);
      flagMacUF      : out std_logic;
      flagMacOF      : out std_logic;
      flagIR         : out std_logic
   );
end entity;

architecture arch of gte_mac123 is
   
   constant MINVAL      : signed(44 downto 0) := '1' & x"80000000000";
   constant MAXVAL      : signed(44 downto 0) := '0' & x"7FFFFFFFFFF";
   
   signal macResult_1   : signed(44 downto 0);
   
   signal checkOvf      : std_logic := '0';
   
   signal IRshift_1     : std_logic; 
   signal IRshiftFlag_1 : std_logic; 
   signal satIR_1       : std_logic; 
   signal satIRFlag_1   : std_logic; 
--    signal mac_mul2      : signed(17 downto 0); -- reduce input 2 to 18 bit, largest input width is 17 bits anyway
   signal mac_mul2_sgn_ext : std_logic_vector(17 downto 0); -- sign extend the mul2 input
   signal mac_mul1_sgn_ext : std_logic_vector(53 downto 0); -- 27 bits, two times.

   signal dsp1out        : std_logic_vector(47 downto 0);
   signal dsp2out        : std_logic_vector(47 downto 0);

   signal full_dsp_out   : std_logic_vector(44 downto 0);
   signal dsp1out_hi_resized : std_logic_vector(47 downto 0);
--    signal dsp1_dsp2_sum : std_logic_vector(47 downto 0);

   signal addVal         : signed(44 downto 0);
   signal inv_mult       : std_logic; -- invert the mul1*mul2 multiplier output
   signal inv_addval     : std_logic; -- invert the adder input

begin 

   flagMacUF <= '1' when (checkOvf = '1' and macResult_1 < MINVAL) else '0';
   flagMacOF <= '1' when (checkOvf = '1' and macResult_1 > MAXVAL) else '0';

--    mac_mul2 <= resize(MACreq.mul2, 18);
    mac_mul2_sgn_ext <= std_logic_vector(resize(MACreq.mul2, 18));
    mac_mul1_sgn_ext <= std_logic_vector(resize(MACreq.mul1, 54));

    addVal <= resize(macResult_1(43 downto 0), 45) when MACreq.useResult = '1' else MACreq.add;

    process (all)
    begin
        if (MACreq.swap = '1' and MACreq.sub = '1') then 
            inv_addval <= '1';
            inv_mult <= '0';
        elsif (MACreq.sub = '1') then
            inv_addval <= '0';
            inv_mult <= '1';
        else
            inv_addval <= '0';
            inv_mult <= '0';
        end if;
    end process;

   process (clk2x)
      variable macResult : signed(44 downto 0);
    --   variable addVal    : signed(44 downto 0);
      variable IRresult  : signed(31 downto 0);
   begin
      if rising_edge(clk2x) then
      
         mac_writeback  <= '0';
         ir_writeback   <= '0';
         checkOvf       <= '0';
         
         if (MACreq.trigger = '1') then
            macLast   <= macResult_1;
         
            -- macResult := resize(MACreq.mul1 * MACreq.mul2, 45);
            -- macResult := resize(MACreq.mul1 * mac_mul2, 45);
            macResult := signed(full_dsp_out);
         
            -- addVal := MACreq.add;
            -- if (MACreq.useResult = '1') then
            --    addVal := resize(macResult_1(43 downto 0), 45);
            -- end if;
         
            -- if (MACreq.swap = '1' and MACreq.sub = '1') then
            --    macResult := macResult - addVal;
            -- elsif (MACreq.sub = '1') then
            --    macResult := addVal - macResult;
            -- else
            --    macResult := addVal + macResult;
            -- end if;
            
            macResult_1   <= macResult(44 downto 0);
            
            if (MACreq.saveShifted = '1') then
               mac_result <= macResult(43 downto 12);
            else
               mac_result <= macResult(31 downto 0);
            end if;
            mac_writeback <= '1';
            
            macShifted <= macResult(43 downto 12);
            
            checkOvf <= '1';
            
            if (MACreq.useIR) then
               ir_writeback <= '1';
            end if;
            
            IRshift_1     <= MACreq.IRshift;  
            IRshiftFlag_1 <= MACreq.IRshiftFlag;  
            satIR_1       <= MACreq.satIR;    
            satIRFlag_1   <= MACreq.satIRFlag;
            
         end if;
         
      end if;
   end process;
   
   process (macResult_1, ir_writeback, IRshift_1, IRshiftFlag_1, satIR_1, satIRFlag_1)
      variable IRresult  : signed(31 downto 0);
   begin
   
      flagIR    <= '0';
      ir_result <= (others => '0');
      
      if (ir_writeback = '1') then
         -- result
         IRresult := macResult_1(31 downto 0);
         if (IRshift_1 = '1') then
            IRresult := macResult_1(43 downto 12);
         end if;
         
         ir_result    <= IRresult(15 downto 0);
         if (satIR_1 = '1' and IRresult < 0) then
            ir_result <= (others => '0');
         elsif (satIR_1 = '0' and IRresult < -32768) then
            ir_result <= x"8000";
         elsif (IRresult > 16#7FFF#) then
            ir_result <= x"7FFF";
         end if;
         
         -- flags
         IRresult := macResult_1(31 downto 0);
         if (IRshiftFlag_1 = '1') then
            IRresult := macResult_1(43 downto 12);
         end if;
         
         if (satIRFlag_1 = '1' and IRresult < 0) then
            flagIR <= '1';
         elsif (satIRFlag_1 = '0' and IRresult < -32768) then
            flagIR <= '1';
         elsif (IRresult > 16#7FFF#) then
            flagIR <= '1';
         end if;
      end if;
         
   end process;

    i_dsp_1 : entity GW.MULTALU27X18
    generic map(
        DYN_ADD_SUB_0 => "TRUE",
        DYN_ADD_SUB_1 => "TRUE"
    )
    port map
    (
        A => '0' & mac_mul1_sgn_ext(25 downto 0),
        SIA => (others => '0'),
        B => mac_mul2_sgn_ext,
        D => (others => '0'),
        C => std_logic_vector(resize(addVal, 48)),
        -- C => std_logic_vector(resize(addVal(7 downto 0), 48)),
        CASI => (others => '0'),
        ACCSEL => '0',
        PSEL => '0',
        ASEL => '0',
        PADDSUB => '0',
        CSEL => '0',
        CASISEL => '0',
        ADDSUB => inv_addval & inv_mult,
        CE => "00",
        CLK => "00",
        RESET => "00",
        DOUT => dsp1out,
        SOA => open,
        CASO => open
    );

    dsp1out_hi_resized <= std_logic_vector(resize(signed(dsp1out(47 downto 26)), 48));

    i_dsp_2 : entity GW.MULTALU27X18
    generic map(
        DYN_ADD_SUB_0 => "TRUE",
        DYN_ADD_SUB_1 => "TRUE"
    )
    port map
    (
        A => mac_mul1_sgn_ext(52 downto 26),
        SIA => (others => '0'),
        B => mac_mul2_sgn_ext,
        D => (others => '0'),
        C => dsp1out_hi_resized,
        CASI => (others => '0'),
        ACCSEL => '0',
        PSEL => '0',
        ASEL => '0',
        PADDSUB => '0',
        CSEL => '1',
        CASISEL => '0',
        ADDSUB => '0' & inv_mult, -- no need to invert the adder, it's the output from dsp1
        CE => "00",
        CLK => "00",
        RESET => "00",
        DOUT => dsp2out,
        SOA => open,
        CASO => open
    );

    full_dsp_out <= dsp2out(18 downto 0) & dsp1out(25 downto 0);

    -- dsp1_dsp2_sum <= std_logic_vector(signed(dsp1out_hi_resized) + signed(dsp2out));

    -- full_dsp_out <= std_logic_vector(resize(signed(dsp1_dsp2_sum & dsp1out(25 downto 0)), 45));

end architecture;





