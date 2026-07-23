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

   constant MINVAL          : signed(44 downto 0) := '1' & x"80000000000";
   constant MAXVAL          : signed(44 downto 0) := '0' & x"7FFFFFFFFFF";

   signal macResult_1       : signed(44 downto 0);

   signal checkOvf          : std_logic := '0';

   signal IRshift_1         : std_logic;
   signal IRshiftFlag_1     : std_logic;
   signal satIR_1           : std_logic;
   signal satIRFlag_1       : std_logic;

   signal dsp_lower_mul1    : std_logic_vector(17 downto 0);
   signal dsp_upper_mul1    : std_logic_vector(17 downto 0);
   signal dsp_mul2          : std_logic_vector(26 downto 0);

   signal dsp_shift_a       : std_logic_vector(26 downto 0); -- for copying A input from lower to upper DSP

   signal dsp1out           : std_logic_vector(47 downto 0);
   signal dsp2out           : std_logic_vector(47 downto 0);

   signal full_dsp_out      : std_logic_vector(44 downto 0);
   signal dsp1out_hi        : std_logic_vector(47 downto 0);

   signal addVal            : signed(44 downto 0);
   signal inv_mult          : std_logic; -- invert the mul1*mul2 multiplier output
   signal inv_addval        : std_logic; -- invert the adder input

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

    flagMacUF <= '1' when (checkOvf = '1' and macResult_1 < MINVAL) else '0';
    flagMacOF <= '1' when (checkOvf = '1' and macResult_1 > MAXVAL) else '0';

    dsp_lower_mul1 <= "00" & std_logic_vector(MACreq.mul1(15 downto 0));
    dsp_upper_mul1 <= std_logic_vector(resize(MACreq.mul1(31 downto 16), 18)); -- sign extend needed only on upper DSP input
    dsp_mul2       <= std_logic_vector(resize(MACreq.mul2, 27)); -- biggest input is 17 bit anyway. okay to truncate.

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


                macResult := signed(full_dsp_out);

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

    i_dsp_lower : MULTALU27X18
    generic map (
        AREG_CLK => "BYPASS",
        AREG_CE => "CE0",
        AREG_RESET => "RESET0",
        BREG_CLK => "BYPASS",
        BREG_CE => "CE0",
        BREG_RESET => "RESET0",
        DREG_CLK => "BYPASS",
        DREG_CE => "CE0",
        DREG_RESET => "RESET0",
        C_IREG_CLK => "BYPASS",
        C_IREG_CE => "CE0",
        C_IREG_RESET => "RESET0",
        PSEL_IREG_CLK => "BYPASS",
        PSEL_IREG_CE => "CE0",
        PSEL_IREG_RESET => "RESET0",
        PADDSUB_IREG_CLK => "BYPASS",
        PADDSUB_IREG_CE => "CE0",
        PADDSUB_IREG_RESET => "RESET0",
        ADDSUB0_IREG_CLK => "BYPASS",
        ADDSUB0_IREG_CE => "CE0",
        ADDSUB0_IREG_RESET => "RESET0",
        ADDSUB1_IREG_CLK => "BYPASS",
        ADDSUB1_IREG_CE => "CE0",
        ADDSUB1_IREG_RESET => "RESET0",
        CSEL_IREG_CLK => "BYPASS",
        CSEL_IREG_CE => "CE0",
        CSEL_IREG_RESET => "RESET0",
        CASISEL_IREG_CLK => "BYPASS",
        CASISEL_IREG_CE => "CE0",
        CASISEL_IREG_RESET => "RESET0",
        ACCSEL_IREG_CLK => "BYPASS",
        ACCSEL_IREG_CE => "CE0",
        ACCSEL_IREG_RESET => "RESET0",
        PREG_CLK => "BYPASS",
        PREG_CE => "CE0",
        PREG_RESET => "RESET0",
        ADDSUB0_PREG_CLK => "BYPASS",
        ADDSUB0_PREG_CE => "CE0",
        ADDSUB0_PREG_RESET => "RESET0",
        ADDSUB1_PREG_CLK => "BYPASS",
        ADDSUB1_PREG_CE => "CE0",
        ADDSUB1_PREG_RESET => "RESET0",
        CSEL_PREG_CLK => "BYPASS",
        CSEL_PREG_CE => "CE0",
        CSEL_PREG_RESET => "RESET0",
        CASISEL_PREG_CLK => "BYPASS",
        CASISEL_PREG_CE => "CE0",
        CASISEL_PREG_RESET => "RESET0",
        ACCSEL_PREG_CLK => "BYPASS",
        ACCSEL_PREG_CE => "CE0",
        ACCSEL_PREG_RESET => "RESET0",
        C_PREG_CLK => "BYPASS",
        C_PREG_CE => "CE0",
        C_PREG_RESET => "RESET0",
        FB_PREG_EN => "FALSE",
        SOA_PREG_EN => "FALSE",
        OREG_CLK => "BYPASS",
        OREG_CE => "CE0",
        OREG_RESET => "RESET0",
        MULT_RESET_MODE => "SYNC",
        PRE_LOAD => X"000000000000",
        DYN_P_SEL => "FALSE",
        P_SEL => '0',
        DYN_P_ADDSUB => "FALSE",
        P_ADDSUB => '0',
        DYN_A_SEL => "FALSE",
        A_SEL => '0',
        DYN_ADD_SUB_0 => "TRUE",
        ADD_SUB_0 => '0',
        DYN_ADD_SUB_1 => "TRUE",
        ADD_SUB_1 => '0',
        DYN_C_SEL => "FALSE",
        C_SEL => '1',
        DYN_CASI_SEL => "FALSE",
        CASI_SEL => '0',
        DYN_ACC_SEL => "FALSE",
        ACC_SEL => '0',
        MULT12X12_EN => "FALSE"
    )
    port map
    (
        A => dsp_mul2,
        SIA => (others => '0'),
        B => dsp_lower_mul1,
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
        SOA => dsp_shift_a,
        CASO => open
    );

    i_dsp_upper : MULTALU27X18
    generic map (
        AREG_CLK => "BYPASS",
        AREG_CE => "CE0",
        AREG_RESET => "RESET0",
        BREG_CLK => "BYPASS",
        BREG_CE => "CE0",
        BREG_RESET => "RESET0",
        DREG_CLK => "BYPASS",
        DREG_CE => "CE0",
        DREG_RESET => "RESET0",
        C_IREG_CLK => "BYPASS",
        C_IREG_CE => "CE0",
        C_IREG_RESET => "RESET0",
        PSEL_IREG_CLK => "BYPASS",
        PSEL_IREG_CE => "CE0",
        PSEL_IREG_RESET => "RESET0",
        PADDSUB_IREG_CLK => "BYPASS",
        PADDSUB_IREG_CE => "CE0",
        PADDSUB_IREG_RESET => "RESET0",
        ADDSUB0_IREG_CLK => "BYPASS",
        ADDSUB0_IREG_CE => "CE0",
        ADDSUB0_IREG_RESET => "RESET0",
        ADDSUB1_IREG_CLK => "BYPASS",
        ADDSUB1_IREG_CE => "CE0",
        ADDSUB1_IREG_RESET => "RESET0",
        CSEL_IREG_CLK => "BYPASS",
        CSEL_IREG_CE => "CE0",
        CSEL_IREG_RESET => "RESET0",
        CASISEL_IREG_CLK => "BYPASS",
        CASISEL_IREG_CE => "CE0",
        CASISEL_IREG_RESET => "RESET0",
        ACCSEL_IREG_CLK => "BYPASS",
        ACCSEL_IREG_CE => "CE0",
        ACCSEL_IREG_RESET => "RESET0",
        PREG_CLK => "BYPASS",
        PREG_CE => "CE0",
        PREG_RESET => "RESET0",
        ADDSUB0_PREG_CLK => "BYPASS",
        ADDSUB0_PREG_CE => "CE0",
        ADDSUB0_PREG_RESET => "RESET0",
        ADDSUB1_PREG_CLK => "BYPASS",
        ADDSUB1_PREG_CE => "CE0",
        ADDSUB1_PREG_RESET => "RESET0",
        CSEL_PREG_CLK => "BYPASS",
        CSEL_PREG_CE => "CE0",
        CSEL_PREG_RESET => "RESET0",
        CASISEL_PREG_CLK => "BYPASS",
        CASISEL_PREG_CE => "CE0",
        CASISEL_PREG_RESET => "RESET0",
        ACCSEL_PREG_CLK => "BYPASS",
        ACCSEL_PREG_CE => "CE0",
        ACCSEL_PREG_RESET => "RESET0",
        C_PREG_CLK => "BYPASS",
        C_PREG_CE => "CE0",
        C_PREG_RESET => "RESET0",
        FB_PREG_EN => "FALSE",
        SOA_PREG_EN => "FALSE",
        OREG_CLK => "BYPASS",
        OREG_CE => "CE0",
        OREG_RESET => "RESET0",
        MULT_RESET_MODE => "SYNC",
        PRE_LOAD => X"000000000000",
        DYN_P_SEL => "FALSE",
        P_SEL => '0',
        DYN_P_ADDSUB => "FALSE",
        P_ADDSUB => '0',
        DYN_A_SEL => "FALSE",
        A_SEL => '1', -- NOTE! select SIA input rather than A
        DYN_ADD_SUB_0 => "TRUE",
        ADD_SUB_0 => '0',
        DYN_ADD_SUB_1 => "TRUE",
        ADD_SUB_1 => '0',
        DYN_C_SEL => "FALSE",
        C_SEL => '1',
        DYN_CASI_SEL => "FALSE",
        CASI_SEL => '0',
        DYN_ACC_SEL => "FALSE",
        ACC_SEL => '0',
        MULT12X12_EN => "FALSE"
    )
    port map
    (
        A => (others => '0'),
        SIA => dsp_shift_a,
        B => dsp_upper_mul1,
        D => (others => '0'),
        C => dsp1out_hi,
        CASI => (others => '0'),
        ACCSEL => '0',
        PSEL => '0',
        ASEL => '0',
        PADDSUB => '0',
        CSEL => '0',
        CASISEL => '0',
        ADDSUB => '0' & inv_mult, -- no need to invert adder input. it is straight from lower dsp
        CE => "00",
        CLK => "00",
        RESET => "00",
        DOUT => dsp2out,
        SOA => open,
        CASO => open
    );

    dsp1out_hi <= std_logic_vector(resize(signed(dsp1out(47 downto 16)), 48));

    full_dsp_out <= dsp2out(28 downto 0) & dsp1out(15 downto 0);


end architecture;
