library IEEE;
use IEEE.std_logic_1164.all;
use IEEE.numeric_std.all;

use work.pGTE.all;

entity gte_mac123 is
    generic
    (
      MAC_ID         : integer range 1 to 3
    );
   port
   (
      clk1x          : in  std_logic;
      ce             : in  std_logic;
      reset          : in  std_logic;
      loading_savestate : in  std_logic;
      reset_flags    : in  std_logic;
      write_ena      : in  std_logic;
      write_addr     : in  unsigned(5 downto 0);
      write_data     : in  unsigned(31 downto 0);
      MACreq         : in  tMAC123req;
      mac_result     : out signed(31 downto 0);
      --mac_writeback  : out std_logic := '0';
      --ir_result      : out signed(15 downto 0);
      --ir_writeback   : out std_logic := '0';
      macLast        : out signed(44 downto 0);
      macShifted     : out signed(31 downto 0);
      flagMacUF      : out std_logic;
      flagMacOF      : out std_logic;
      flagIR         : out std_logic;
      reg_mac        : out signed(31 downto 0);
      reg_ir         : out signed(15 downto 0)
   );
end entity;

architecture arch of gte_mac123 is

   constant MINVAL      : signed(44 downto 0) := '1' & x"80000000000";
   constant MAXVAL      : signed(44 downto 0) := '0' & x"7FFFFFFFFFF";

   signal macResult_1   : signed(44 downto 0);

   --signal checkOvf      : std_logic := '0';

   --signal IRshift_1     : std_logic;
   --signal IRshiftFlag_1 : std_logic;
   --signal satIR_1       : std_logic;
   --signal satIRFlag_1   : std_logic;
--    signal mac_mul2      : signed(17 downto 0); -- reduce input 2 to 18 bit, largest input width is 17 bits anyway
--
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

--DSP component declaration
   component MULTALU27X18
       generic (
             AREG_CLK : string := "BYPASS";
             AREG_CE : string := "CE0";
             AREG_RESET : string := "RESET0";
             BREG_CLK : string := "BYPASS";
             BREG_CE : string := "CE0";
             BREG_RESET : string := "RESET0";
             DREG_CLK : string := "BYPASS";
             DREG_CE : string := "CE0";
             DREG_RESET : string := "RESET0";
             C_IREG_CLK : string := "BYPASS";
             C_IREG_CE : string := "CE0";
             C_IREG_RESET : string := "RESET0";
             PSEL_IREG_CLK : string := "BYPASS";
             PSEL_IREG_CE : string := "CE0";
             PSEL_IREG_RESET : string := "RESET0";
             PADDSUB_IREG_CLK : string := "BYPASS";
             PADDSUB_IREG_CE : string := "CE0";
             PADDSUB_IREG_RESET : string := "RESET0";
             ADDSUB0_IREG_CLK : string := "BYPASS";
             ADDSUB0_IREG_CE : string := "CE0";
             ADDSUB0_IREG_RESET : string := "RESET0";
             ADDSUB1_IREG_CLK : string := "BYPASS";
             ADDSUB1_IREG_CE : string := "CE0";
             ADDSUB1_IREG_RESET : string := "RESET0";
             CSEL_IREG_CLK : string := "BYPASS";
             CSEL_IREG_CE : string := "CE0";
             CSEL_IREG_RESET : string := "RESET0";
             CASISEL_IREG_CLK : string := "BYPASS";
             CASISEL_IREG_CE : string := "CE0";
             CASISEL_IREG_RESET : string := "RESET0";
             ACCSEL_IREG_CLK : string := "BYPASS";
             ACCSEL_IREG_CE : string := "CE0";
             ACCSEL_IREG_RESET : string := "RESET0";
             PREG_CLK : string := "BYPASS";
             PREG_CE : string := "CE0";
             PREG_RESET : string := "RESET0";
             ADDSUB0_PREG_CLK : string := "BYPASS";
             ADDSUB0_PREG_CE : string := "CE0";
             ADDSUB0_PREG_RESET : string := "RESET0";
             ADDSUB1_PREG_CLK : string := "BYPASS";
             ADDSUB1_PREG_CE : string := "CE0";
             ADDSUB1_PREG_RESET : string := "RESET0";
             CSEL_PREG_CLK : string := "BYPASS";
             CSEL_PREG_CE : string := "CE0";
             CSEL_PREG_RESET : string := "RESET0";
             CASISEL_PREG_CLK : string := "BYPASS";
             CASISEL_PREG_CE : string := "CE0";
             CASISEL_PREG_RESET : string := "RESET0";
             ACCSEL_PREG_CLK : string := "BYPASS";
             ACCSEL_PREG_CE : string := "CE0";
             ACCSEL_PREG_RESET : string := "RESET0";
             C_PREG_CLK : string := "BYPASS";
             C_PREG_CE : string := "CE0";
             C_PREG_RESET : string := "RESET0";
             FB_PREG_EN : string := "FALSE";
             SOA_PREG_EN : string := "FALSE";
             OREG_CLK : string := "BYPASS";
             OREG_CE : string := "CE0";
             OREG_RESET : string := "RESET0";
             MULT_RESET_MODE : string := "SYNC";
             PRE_LOAD : bit_vector := X"000000000000";
             DYN_P_SEL : string := "FALSE";
             P_SEL : bit := '0';
             DYN_P_ADDSUB : string := "FALSE";
             P_ADDSUB : bit := '0';
             DYN_A_SEL : string := "FALSE";
             A_SEL : bit := '0';
             DYN_ADD_SUB_0 : string := "FALSE";
             ADD_SUB_0 : bit := '0';
             DYN_ADD_SUB_1 : string := "FALSE";
             ADD_SUB_1 : bit := '0';
             DYN_C_SEL : string := "FALSE";
             C_SEL : bit := '0';
             DYN_CASI_SEL : string := "FALSE";
             CASI_SEL : bit := '0';
             DYN_ACC_SEL : string := "FALSE";
             ACC_SEL : bit := '0';
             MULT12X12_EN : string := "FALSE"
       );
       port (
           DOUT: out std_logic_vector(47 downto 0);
           CASO: out std_logic_vector(47 downto 0);
           SOA: out std_logic_vector(26 downto 0);
           A: in std_logic_vector(26 downto 0);
           B: in std_logic_vector(17 downto 0);
           C: in std_logic_vector(47 downto 0);
           D: in std_logic_vector(25 downto 0);
           SIA: in std_logic_vector(26 downto 0);
           CASI: in std_logic_vector(47 downto 0);
           ACCSEL: in std_logic;
           CASISEL: in std_logic;
           ASEL: in std_logic;
           PSEL: in std_logic;
           CSEL: in std_logic;
           ADDSUB: in std_logic_vector(1 downto 0);
           PADDSUB: in std_logic;
           CLK: in std_logic_vector(1 downto 0);
           CE: in std_logic_vector(1 downto 0);
           RESET: in std_logic_vector(1 downto 0)
       );
   end component;

begin
--
--   flagMacUF <= '1' when (checkOvf = '1' and macResult_1 < MINVAL) else '0';
--   flagMacOF <= '1' when (checkOvf = '1' and macResult_1 > MAXVAL) else '0';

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

   process (clk1x)
      variable macResult : signed(44 downto 0);
    --   variable addVal    : signed(44 downto 0);
      variable IRresult  : signed(31 downto 0);
   begin
      if rising_edge(clk1x) then

        if (reset = '1' and loading_savestate = '0') then
            reg_mac   <= (others => '0');
            reg_ir    <= (others => '0');
            flagMacUF <= '0';
            flagMacOF <= '0';
            flagIR    <= '0';
        elsif (write_ena = '1' and (ce = '1' or loading_savestate = '1')) then
            case (to_integer(write_addr)) is
            when 09 =>
                if(MAC_ID = 1) then reg_ir  <= signed(write_data(15 downto 0)); end if;
            when 10 =>
                if(MAC_ID = 2) then reg_ir  <= signed(write_data(15 downto 0)); end if;
            when 11 =>
                if(MAC_ID = 3) then reg_ir  <= signed(write_data(15 downto 0)); end if;
            when 25 =>
                if(MAC_ID = 1) then reg_mac <= signed(write_data); end if;
            when 26 =>
                if(MAC_ID = 2) then reg_mac <= signed(write_data); end if;
            when 27 =>
                if(MAC_ID = 3) then reg_mac <= signed(write_data); end if;
            when 28 =>
                if (loading_savestate = '0') then
                    if(MAC_ID = 1) then reg_ir  <= signed("0000" & write_data( 4 downto  0) & "0000000"); end if;
                    if(MAC_ID = 2) then reg_ir  <= signed("0000" & write_data( 9 downto  5) & "0000000"); end if;
                    if(MAC_ID = 3) then reg_ir  <= signed("0000" & write_data(14 downto 10) & "0000000"); end if;
                end if;
            when 63 =>
                if(MAC_ID = 1) then
                    flagIR    <= write_data(24);
                    flagMacUF <= write_data(27);
                    flagMacOF <= write_data(30);
                end if;

                if(MAC_ID = 2) then
                    flagIR    <= write_data(23);
                    flagMacUF <= write_data(26);
                    flagMacOF <= write_data(29);
                end if;

                if(MAC_ID = 3) then
                    flagIR    <= write_data(22);
                    flagMacUF <= write_data(25);
                    flagMacOF <= write_data(28);
                end if;
            when others => null;
            end case;
        else

            if (reset_flags = '1') then
                flagMacUF <= '0';
                flagMacOF <= '0';
                flagIR <= '0';
            end if;
            --mac_writeback  <= '0';
            --ir_writeback   <= '0';
            --checkOvf       <= '0';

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

                if (macResult < MINVAL) then flagMacUF <= '1'; end if;
                if (macResult > MAXVAL) then flagMacOF <= '1'; end if;

                macResult_1   <= macResult(44 downto 0);

                if (MACreq.saveShifted = '1') then
                    mac_result <= macResult(43 downto 12);
                    reg_mac    <= macResult(43 downto 12);
                else
                    mac_result <= macResult(31 downto 0);
                    reg_mac    <= macResult(31 downto 0);
                end if;
                --mac_writeback <= '1';

                macShifted <= macResult(43 downto 12);

                --checkOvf <= '1';

                if (MACreq.useIR = '1') then
                --ir_writeback <= '1';

                -- ir register value saving logic
                    IRresult := macResult(31 downto 0);
                    if (MACreq.IRshift = '1') then
                        IRresult := macResult(43 downto 12);
                    end if;
                    reg_ir <= IRresult(15 downto 0);
                    if (MACreq.satIR = '1' and IRresult < 0) then
                        reg_ir <= (others => '0');
                    elsif (MACreq.satIR = '0' and IRresult < -32768) then
                        reg_ir <= x"8000";
                    elsif (IRresult > 16#7FFF#) then
                        reg_ir <= x"7FFF";
                    end if;

                    -- ir flag saving logic
                    IRresult := macResult(31 downto 0);
                    if (MACreq.IRshiftFlag = '1') then
                        IRresult := macResult(43 downto 12);
                    end if;
                    if (MACreq.satIRFlag = '1' and IRresult < 0) then
                        flagIR <= '1';
                    elsif (MACreq.satIRFlag = '0' and IRresult < -32768) then
                        flagIR <= '1';
                    elsif (IRresult > 16#7FFF#) then
                        flagIR <= '1';
                    end if;


                end if; -- MACreq.useIR = '1'

            --IRshift_1     <= MACreq.IRshift;
            --IRshiftFlag_1 <= MACreq.IRshiftFlag;
            --satIR_1       <= MACreq.satIR;
            --satIRFlag_1   <= MACreq.satIRFlag;

            end if; -- MACreq.trigger = '1'
         end if; -- else (not reset, not write_ena)
      end if; -- rising_edge(clk1x)
   end process;

--   process (macResult_1, ir_writeback, IRshift_1, IRshiftFlag_1, satIR_1, satIRFlag_1)
--      variable IRresult  : signed(31 downto 0);
--   begin
--
--      flagIR    <= '0';
--      ir_result <= (others => '0');
--
--      if (ir_writeback = '1') then
--         -- result
--         IRresult := macResult_1(31 downto 0);
--         if (IRshift_1 = '1') then
--            IRresult := macResult_1(43 downto 12);
--         end if;
--
--         ir_result    <= IRresult(15 downto 0);
--         if (satIR_1 = '1' and IRresult < 0) then
--            ir_result <= (others => '0');
--         elsif (satIR_1 = '0' and IRresult < -32768) then
--            ir_result <= x"8000";
--         elsif (IRresult > 16#7FFF#) then
--            ir_result <= x"7FFF";
--         end if;
--
--         -- flags
--         IRresult := macResult_1(31 downto 0);
--         if (IRshiftFlag_1 = '1') then
--            IRresult := macResult_1(43 downto 12);
--         end if;
--
--         if (satIRFlag_1 = '1' and IRresult < 0) then
--            flagIR <= '1';
--         elsif (satIRFlag_1 = '0' and IRresult < -32768) then
--            flagIR <= '1';
--         elsif (IRresult > 16#7FFF#) then
--            flagIR <= '1';
--         end if;
--      end if;
--
--   end process;

    i_dsp_1 : MULTALU27X18
    generic map(
        DYN_ADD_SUB_0 => "TRUE",
        DYN_ADD_SUB_1 => "TRUE",
        C_SEL => '1'
    )
    port map
    (
        A => '0' & mac_mul1_sgn_ext(25 downto 0),
        SIA => (others => '0'),
        B => mac_mul2_sgn_ext,
        D => (others => '0'),
        C => std_logic_vector(resize(addVal, 48)),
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

    i_dsp_2 : MULTALU27X18
    generic map(
        DYN_ADD_SUB_0 => "TRUE",
        DYN_ADD_SUB_1 => "FALSE",
        C_SEL => '1'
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
        CSEL => '0',
        CASISEL => '0',
        ADDSUB => '0' & inv_mult,
        CE => "00",
        CLK => "00",
        RESET => "00",
        DOUT => dsp2out,
        SOA => open,
        CASO => open
    );

--    i_dsp_1 : entity work.Gowin_MULTALU_GTE
--    port map
--    (
--        a => '0' & mac_mul1_sgn_ext(25 downto 0),
--        b => mac_mul2_sgn_ext,
--        c => std_logic_vector(resize(addVal, 48)),
--        addsub1 => inv_addval,
--        addsub0 => inv_mult,
--        dout => dsp1out
--    );



--    i_dsp_2 : entity work.Gowin_MULTALU_GTE
--    port map
--    (
--        a => mac_mul1_sgn_ext(52 downto 26),
--        b => mac_mul2_sgn_ext,
--        c => dsp1out_hi_resized,
--        addsub1 => '0', -- no need to invert the adder, it's the output from dsp1
--        addsub0 => inv_mult,
--        dout => dsp2out
--    );

    dsp1out_hi_resized <= std_logic_vector(resize(signed(dsp1out(47 downto 26)), 48));
    full_dsp_out <= dsp2out(18 downto 0) & dsp1out(25 downto 0);

    -- dsp1_dsp2_sum <= std_logic_vector(signed(dsp1out_hi_resized) + signed(dsp2out));

    -- full_dsp_out <= std_logic_vector(resize(signed(dsp1_dsp2_sum & dsp1out(25 downto 0)), 45));

end architecture;
